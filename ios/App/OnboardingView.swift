import SwiftUI

/// İlk açılış: hoş geldin → ana dil → öğrenilecek dil → seviye → kategoriler → hatırlatma.
struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @State private var step = 0
    @State private var native: Language = .tr
    @State private var target: Language = .en
    @State private var level: Level = .intermediate
    @State private var topics: Set<Topic> = []
    @State private var reminderTime = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var showPaywall = false
    @State private var paywallShown = false

    private static let topicsIndex = 4
    private static let lastStep = 5
    private var store: WordStore { model.store }
    private var pair: LanguagePair { LanguagePair(native: native, target: target) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Group {
                switch step {
                case 0: welcome
                case 1: nativeStep
                case 2: targetStep
                case 3: levelStep
                case 4: topicStep
                default: reminderStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            footer
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .animation(.spring(response: 0.4, dampingFraction: 0.9), value: step)
        .onAppear(perform: chooseDefaultLanguages)
        .sheet(isPresented: $showPaywall, onDismiss: { step = Self.lastStep }) {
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
                ForEach(0...Self.lastStep, id: \.self) { i in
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
            Text("Kilit ekranına her baktığında yeni bir dil öğren. Sana uygun kelimeleri seçmemiz için birkaç kısa soru soracağız.")
                .font(.title3)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var nativeStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                title("Ana dilin hangisi?", "Kelimelerin anlamlarını bu dilde göstereceğiz.")
                ForEach(Language.allCases) { language in
                    let available = store.nativeLanguages().contains(language)
                    LanguageRow(language: language, selected: native == language, available: available) {
                        native = language
                        if target == native || !store.isAvailable(pair) {
                            target = store.targetLanguages(for: native).first ?? .en
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private var targetStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                title("Hangi dili öğrenmek istiyorsun?", "İstediğin zaman ayarlardan değiştirebilirsin.")
                ForEach(Language.allCases.filter { $0 != native }) { language in
                    let available = store.isAvailable(LanguagePair(native: native, target: language))
                    LanguageRow(language: language, selected: target == language, available: available) {
                        target = language
                        topics = topics.filter { store.topics(for: pair).contains($0) }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private var levelStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                title("\(target.title) seviyen ne?", "Sonradan ayarlardan değiştirebilirsin.")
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
                    ForEach(store.topics(for: pair)) { item in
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

    private var reminderStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                title("Her gün hatırlatayım mı?", "Seçtiğin saatte günün kelimesini gönderirim; serin de bozulmaz.")
                HStack(spacing: 14) {
                    Image(systemName: "bell.badge.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(Theme.accent.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Günde bir bildirim")
                            .font(.headline)
                        Text("O gün zaten çalıştıysan hatırlatma gelmez. Ayarlar'dan kapatabilirsin.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                DatePicker("Saat", selection: $reminderTime, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .background(Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private var footer: some View {
        VStack(spacing: 2) {
            Button(action: advance) {
                Text(buttonTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(canAdvance ? Theme.accent : Color.secondary.opacity(0.3),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .foregroundStyle(.white)
            }
            .disabled(!canAdvance)
            if step == Self.lastStep {
                Button("Şimdilik değil") { finish(reminder: false) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 10)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private var buttonTitle: String {
        switch step {
        case 0: return "Başlayalım"
        case Self.lastStep: return "Hatırlat"
        default: return "Devam"
        }
    }

    private func title(_ text: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.system(size: 30, weight: .bold))
            Text(subtitle).foregroundStyle(.secondary)
        }
        .padding(.top, 24)
        .padding(.bottom, 8)
    }

    private var canAdvance: Bool {
        switch step {
        case 1, 2: return store.isAvailable(pair)
        case Self.topicsIndex: return !topics.isEmpty
        default: return true
        }
    }

    /// Telefonun dili destekleniyorsa ana dil o olur; öğrenilecek dil İngilizce (ana dil
    /// İngilizceyse İspanyolca). Sözlüğü henüz pakette olmayan diller seçilemez.
    private func chooseDefaultLanguages() {
        let natives = store.nativeLanguages()
        native = natives.contains(model.settings.nativeLanguage) ? model.settings.nativeLanguage
            : (natives.contains(.tr) ? .tr : natives.first ?? .tr)
        let targets = store.targetLanguages(for: native)
        let preferred: Language = native == .en ? .es : .en
        target = targets.contains(preferred) ? preferred : targets.first ?? .en
    }

    private func advance() {
        // Premium bir kategori seçtiyse ödeme ekranını bir kez göster; kapanınca hatırlatma adımı gelir.
        if step == Self.topicsIndex && !paywallShown && !premium.isActive && topics.contains(where: { !$0.isFree }) {
            paywallShown = true
            showPaywall = true
            return
        }
        if step < Self.lastStep {
            step += 1
            return
        }
        Task { @MainActor in
            let granted = await Reminders.requestPermission()
            finish(reminder: granted)
        }
    }

    private func finish(reminder: Bool) {
        var chosen = topics
        // Premium almadıysa en az bir ücretsiz kategori olsun; Premium seçimleri de saklanır,
        // Premium alınınca kendiliğinden açılır.
        if !premium.isActive && !chosen.contains(where: { $0.isFree }) {
            chosen.insert(.daily)
        }
        var s = model.settings
        s.nativeLanguage = native
        s.targetLanguage = target
        s.level = level
        s.topics = chosen
        s.reminderOn = reminder
        let parts = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        s.reminderMinutes = (parts.hour ?? 20) * 60 + (parts.minute ?? 0)
        s.onboarded = true
        model.settings = s
    }
}

/// Dil seçimi satırı: bayrak, dilin kendi adı, arayüz dilindeki adı.
struct LanguageRow: View {
    let language: Language
    let selected: Bool
    let available: Bool
    let action: () -> Void

    var body: some View {
        SelectCard(selected: selected, action: action) {
            HStack(spacing: 14) {
                Text(language.flag)
                    .font(.system(size: 34))
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.nativeName)
                        .font(.headline)
                    Text(available ? language.title : "\(language.title) · yakında")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .disabled(!available)
        .opacity(available ? 1 : 0.45)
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
