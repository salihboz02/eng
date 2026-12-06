import SwiftUI

/// İlk açılış: hoş geldin → seviye → kategoriler.
struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @State private var step = 0
    @State private var level: Level = .intermediate
    @State private var topics: Set<Topic> = []
    @State private var showPaywall = false

    var body: some View {
        VStack(spacing: 0) {
            header
            Group {
                switch step {
                case 0: welcome
                case 1: levelStep
                default: topicStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            footer
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .animation(.spring(response: 0.4, dampingFraction: 0.9), value: step)
        .sheet(isPresented: $showPaywall, onDismiss: { finish() }) {
            PaywallView(highlight: "Seçtiğin kategorilerin bazıları Premium'a özel")
                .environmentObject(premium)
        }
    }

    // MARK: - Parçalar

    private var header: some View {
        HStack {
            if step > 0 {
                Button { step -= 1 } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                }
                .foregroundStyle(.secondary)
            } else {
                Color.clear.frame(width: 36, height: 36)
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(0..<3) { i in
                    Capsule()
                        .fill(i <= step ? Theme.accent : Color.secondary.opacity(0.25))
                        .frame(width: i == step ? 22 : 8, height: 8)
                }
            }
            Spacer()
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer().frame(height: 40)
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Theme.accent.gradient)
                    .frame(width: 84, height: 84)
                Text("Aa")
                    .font(.system(size: 38, weight: .bold, design: .serif))
                    .foregroundStyle(.white)
            }
            Text("Her gün yeni\nbir kelime.")
                .font(.system(size: 40, weight: .bold))
            Text("Kilit ekranına bakarken İngilizce öğren. Sana uygun kelimeleri seçmemiz için iki kısa soru soracağız.")
                .font(.title3)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var levelStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                title("İngilizce seviyen ne?", "Sonradan ayarlardan değiştirebilirsin.")
                ForEach(Level.allCases) { item in
                    SelectCard(selected: level == item) {
                        level = item
                    } content: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(item.title).font(.headline)
                                Text(item.cefr).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Text(item.detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private var topicStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                title("Ne için öğreniyorsun?", "Birden fazla seçebilirsin.")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Topic.allCases) { item in
                        TopicTile(topic: item,
                                  selected: topics.contains(item),
                                  locked: !premium.isActive && !item.isFree) {
                            if topics.contains(item) { topics.remove(item) } else { topics.insert(item) }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private var footer: some View {
        Button(action: advance) {
            Text(step == 0 ? "Başlayalım" : step == 1 ? "Devam" : "Bitir")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(canAdvance ? Theme.accent : Color.secondary.opacity(0.3),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .foregroundStyle(.white)
        }
        .disabled(!canAdvance)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private func title(_ text: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.system(size: 30, weight: .bold))
            Text(subtitle).foregroundStyle(.secondary)
        }
        .padding(.top, 24)
        .padding(.bottom, 8)
    }

    private var canAdvance: Bool { step < 2 || !topics.isEmpty }

    private func advance() {
        if step < 2 {
            step += 1
            return
        }
        // Premium bir kategori seçtiyse önce ödeme ekranını göster; kapanınca bitir.
        if !premium.isActive && topics.contains(where: { !$0.isFree }) {
            showPaywall = true
        } else {
            finish()
        }
    }

    private func finish() {
        var chosen = topics
        // Premium almadıysa en az bir ücretsiz kategori olsun; Premium seçimleri de saklanır,
        // Premium alınınca kendiliğinden açılır.
        if !premium.isActive && !chosen.contains(where: { $0.isFree }) {
            chosen.insert(.daily)
        }
        var s = model.settings
        s.level = level
        s.topics = chosen
        s.onboarded = true
        model.settings = s
    }
}

/// Seçilebilir kart (seviye seçimi).
struct SelectCard<Content: View>: View {
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                content()
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(selected ? Theme.accent : Color.secondary.opacity(0.4))
            }
            .padding(18)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(selected ? Theme.accent : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// Kategori kutucuğu.
struct TopicTile: View {
    let topic: Topic
    let selected: Bool
    let locked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: topic.symbol)
                        .font(.title3)
                        .foregroundStyle(selected ? .white : Theme.accent)
                        .frame(width: 40, height: 40)
                        .background(selected ? Theme.accent : Theme.accentSoft,
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Theme.accent)
                    }
                }
                Text(topic.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(topic.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if locked {
                    PremiumBadge()
                }
            }
            .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(selected ? Theme.accent : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
    }
}
