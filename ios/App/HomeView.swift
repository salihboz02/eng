import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var offset = 0
    @State private var showSettings = false
    @State private var knownTick = 0

    private var slot: Int { model.settings.slot() }
    private var word: Word? { model.store.word(at: slot + offset, settings: model.settings) }
    private var poolCount: Int { model.store.pool(for: model.settings).count }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let word {
                    WordCard(word: word) { model.speak(word.text) }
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
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { offset += 1 }
                    }
                }
                .disabled(word == nil)
                .sensoryFeedback(.success, trigger: knownTick)

                Spacer(minLength: 0)

                Text("\(model.settings.known.count) kelime biliyorsun · \(poolCount) kelime sırada")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(offset == 0 ? "Şu anki kelime" : "Keşfet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if offset != 0 {
                        Button("Başa dön") {
                            withAnimation { offset = 0 }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(model)
            }
        }
    }
}

struct WordCard: View {
    let word: Word
    let onSpeak: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 8) {
                Label(word.topic.shortTitle, systemImage: word.topic.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Theme.accentSoft, in: Capsule())
                Text(word.level.cefr)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(action: onSpeak) {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.body)
                        .foregroundStyle(Theme.accent)
                        .frame(width: 40, height: 40)
                        .background(Theme.accentSoft, in: Circle())
                }
                .accessibilityLabel("Okunuşu dinle")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(word.text)
                    .font(.system(size: 42, weight: .bold, design: .serif))
                    .minimumScaleFactor(0.5)
                    .lineLimit(2)
                Text(word.posLabel)
                    .font(.subheadline.italic())
                    .foregroundStyle(.secondary)
            }

            Rectangle()
                .fill(Color.secondary.opacity(0.15))
                .frame(height: 1)

            Text(word.meaning)
                .font(.title2.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)

            if !word.example.isEmpty {
                Text("“\(word.example)”")
                    .font(.body)
                    .italic()
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 20, y: 8)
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
