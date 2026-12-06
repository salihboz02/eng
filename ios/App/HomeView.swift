import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @State private var showSettings = false
    @State private var showCoach = false
    @State private var showHunt = false
    @State private var knownTick = 0
    @State private var shareImage: Image?

    private var slot: Int { model.settings.slot() }
    private var word: Word? {
        model.store.word(at: model.settings.wordIndex(forSlot: slot), settings: model.settings)
    }
    private var poolCount: Int { model.store.pool(for: model.settings).count }
    private var shareKey: String { "\(word?.id ?? "")|\(model.settings.activeTheme.rawValue)" }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let word {
                    WordCard(word: word,
                             theme: model.settings.activeTheme,
                             onSpeak: { model.speak(word.text) },
                             onPractice: { showCoach = true })
                        .id(word.id)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .move(edge: .leading).combined(with: .opacity)))
                } else {
                    ContentUnavailableView("Kelime bulunamadı",
                                           systemImage: "text.book.closed",
                                           description: Text("Ayarlardan başka bir seviye ya da kategori seç."))
                }

                HStack(spacing: 12) {
                    ActionButton(title: "Biliyorum", symbol: "checkmark", filled: false) {
                        guard let word else { return }
                        knownTick += 1
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                            model.markKnown(word)
                        }
                    }
                    ActionButton(title: "Sonraki", symbol: "arrow.right", filled: true) {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { model.next() }
                    }
                }
                .disabled(word == nil)
                .sensoryFeedback(.success, trigger: knownTick)

                Spacer(minLength: 0)

                if !premium.isActive {
                    PremiumNudge { model.paywallRequested = true }
                }

                Text("\(model.settings.known.count) kelime biliyorsun · \(poolCount) kelime sırada")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Şu anki kelime")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showHunt = true } label: {
                        Image(systemName: "camera.viewfinder")
                    }
                    .accessibilityLabel("Kamerayla kelime avı")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let word, let shareImage {
                        ShareLink(item: shareImage,
                                  preview: SharePreview(word.text, image: shareImage)) {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Kelime kartını paylaş")
                    }
                    Button { showSettings = true } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Ayarlar")
                }
            }
            .onChange(of: shareKey, initial: true) {
                refreshShareImage()
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(model)
                    .environmentObject(premium)
            }
            .sheet(isPresented: $showCoach) {
                if let word {
                    PronunciationView(word: word)
                        .environmentObject(model)
                        .environmentObject(premium)
                }
            }
            .fullScreenCover(isPresented: $showHunt) {
                CameraHuntView()
                    .environmentObject(model)
                    .environmentObject(premium)
            }
            .sheet(isPresented: $model.paywallRequested) {
                PaywallView()
                    .environmentObject(premium)
            }
        }
    }

    @MainActor
    private func refreshShareImage() {
        guard let word else {
            shareImage = nil
            return
        }
        shareImage = StoryCard.render(word: word, theme: model.settings.activeTheme)
    }
}

struct WordCard: View {
    let word: Word
    let theme: WordTheme
    let onSpeak: () -> Void
    let onPractice: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                Label(word.topic.shortTitle, systemImage: word.topic.symbol)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.18), in: Capsule())
                Text(word.level.cefr)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                CircleButton(symbol: "mic.fill", label: "Telaffuzunu dene", action: onPractice)
                CircleButton(symbol: "speaker.wave.2.fill", label: "Okunuşu dinle", action: onSpeak)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(word.text)
                    .font(.system(size: 44, weight: .heavy, design: .serif))
                    .minimumScaleFactor(0.5)
                    .lineLimit(2)
                Text(word.posLabel)
                    .font(.subheadline.italic())
                    .foregroundStyle(.white.opacity(0.7))
            }

            Capsule()
                .fill(.white.opacity(0.35))
                .frame(width: 44, height: 3)

            Text(word.meaning)
                .font(.title2.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)

            if !word.example.isEmpty {
                Text("“\(word.example)”")
                    .font(.system(.body, design: .serif))
                    .italic()
                    .foregroundStyle(.white.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ThemedBackground(theme: theme, topic: word.topic, symbolSize: 150)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .shadow(color: theme.colors(for: word.topic)[1].opacity(0.35), radius: 22, y: 10)
    }
}

private struct CircleButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.2), in: Circle())
        }
        .accessibilityLabel(label)
    }
}

struct ActionButton: View {
    let title: String
    let symbol: String
    let filled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .foregroundStyle(filled ? Color.white : Theme.accent)
                .background(filled ? Theme.accent : Theme.accentSoft,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
