import SwiftUI

/// Açılış ekranlarındaki vurgu rengi (gece manzarası üstünde parlayan mor). Tanıtım turu da kullanır.
let onboardingGlow = Color(red: 0.66, green: 0.58, blue: 1.0)
let onboardingGradient = LinearGradient(
    colors: [Color(red: 0.45, green: 0.38, blue: 0.98), Color(red: 0.86, green: 0.42, blue: 0.92)],
    startPoint: .leading, endPoint: .trailing)

/// İlk açılış: gece manzaraları üstünde kısa sorular. Önce ana dil, sonra öğrenilecek dil sorulur.
/// Merhaba → ana dil → öğrenilecek dil → hedef (sınav; yalnızca İngilizce–Türkçe çiftinde) → seviye →
/// amaç (kategoriler) → hız → manzara → hatırlatma → ilk kelime → tanıtım turu (FeatureTourView) →
/// ödeme ekranı → ana ekran.
/// Her adımda arkadaki gece manzarası değişir; başlıklar harf harf yazılır (dokununca tamamlanır).
/// Ödeme ekranı yalnızca turun sonunda, Premium değilse her zaman açılır; kapatınca ya da satın
/// alınca seçimler kaydedilir ve ana ekrana geçilir.
struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: Step = .welcome
    @State private var native: Language = .tr
    @State private var target: Language = .en
    @State private var level: Level = .intermediate
    /// Sınav hedefi; nil: Genel İngilizce.
    @State private var exam: ExamPack?
    @State private var topics: Set<Topic> = []
    @State private var interval = 30
    @State private var theme: WordTheme = .fallback
    @State private var reminderTime = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var reminderOn = false
    @State private var firstWord: Word?
    /// Son adımda ilk kelimenin kartı başlık yazılınca belirir.
    @State private var wordShown = false
    /// Sorular bitti, tanıtım turu gösteriliyor.
    @State private var touring = false
    @State private var showPaywall = false
    @State private var showPlacement = false

    private enum Step: Int, CaseIterable {
        case welcome, native, target, exam, level, topics, pace, scenery, reminder, ready
    }

    /// Sınav adımı yalnızca İngilizce–Türkçe çiftinde (sınav kelimeleri İngilizce–Türkçe).
    private var visibleSteps: [Step] {
        Step.allCases.filter { $0 != .exam || pair.isClassic }
    }

    private static let paces: [Pace] = [
        Pace(minutes: 60, title: String(localized: "Saatte bir"), detail: String(localized: "Rahat: günde birkaç yeni kelime"), icon: "tortoise.fill"),
        Pace(minutes: 30, title: String(localized: "Yarım saatte bir"), detail: String(localized: "Dengeli, önerilen"), icon: "figure.walk"),
        Pace(minutes: 15, title: String(localized: "15 dakikada bir"), detail: String(localized: "Hızlı: her bakışta yeni kelime"), icon: "hare.fill"),
        Pace(minutes: 5, title: String(localized: "5 dakikada bir"), detail: String(localized: "Çok hızlı: bol tekrar"), icon: "bolt.fill"),
    ]

    /// Açılışta seçilebilen manzaralar: ücretsiz görselli temalar.
    private static let freeScenes: [WordTheme] = WordTheme.allCases.filter { $0.isFree && $0.artName != nil }

    private var store: WordStore { model.store }
    private var pair: LanguagePair { LanguagePair(native: native, target: target) }

    /// Her adımın arkasındaki gece manzarası; manzara sorusundan sonra seçilen tema.
    private var scene: WordTheme {
        switch step {
        case .welcome: return .northern
        case .native: return .lake
        case .target: return .bosphorus
        case .exam: return .desert
        case .level: return .cappadocia
        case .topics: return .sakura
        case .pace: return .seaside
        case .scenery, .reminder, .ready: return theme
        }
    }

    var body: some View {
        ZStack {
            if touring {
                FeatureTourView(word: firstWord, pair: pair, theme: theme, onFinish: tourFinished)
                    .transition(.opacity)
            } else {
                ZStack {
                    backdrop
                    VStack(spacing: 0) {
                        header
                        Group {
                            switch step {
                            case .welcome: WelcomeIntro()
                            case .native: nativeStep
                            case .target: targetStep
                            case .exam: examStep
                            case .level: levelStep
                            case .topics: topicStep
                            case .pace: paceStep
                            case .scenery: sceneryStep
                            case .reminder: reminderStep
                            case .ready: readyStep
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .move(edge: .leading).combined(with: .opacity)))
                        footer
                    }
                    // Gece manzarası üstünde her şey koyu görünümde: beyaz yazı, koyu cam.
                    .environment(\.colorScheme, .dark)
                }
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.9), value: step)
        .onAppear(perform: chooseDefaults)
        // Turun sonunda; kapatınca da satın alınca da seçimler kaydedilip ana ekrana geçilir.
        .sheet(isPresented: $showPaywall, onDismiss: finish) {
            PaywallView(highlight: paywallNote)
                .environmentObject(premium)
                .environmentObject(model)
        }
    }

    // MARK: - Parçalar

    /// Gece manzarası; adım değişince yumuşakça değişir. Yazılar okunsun diye üstte ve altta karartma.
    private var backdrop: some View {
        ZStack {
            ThemedBackground(theme: scene, topic: .daily, symbolSize: 280, tall: true, scrim: 0)
                .id(scene)
                .transition(.opacity)
            LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.1), .black.opacity(0.7)],
                           startPoint: .top, endPoint: .bottom)
        }
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack {
            if step != .welcome {
                Button { go(-1) } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .frame(width: 36, height: 36)
                        .background(Material.ultraThinMaterial, in: Circle())
                }
                .foregroundStyle(.primary)
                .accessibilityLabel("Geri")
            } else {
                Color.clear.frame(width: 36, height: 36)
            }
            Spacer()
            HStack(spacing: 6) {
                ForEach(visibleSteps, id: \.self) { item in
                    Capsule()
                        .fill(item.rawValue <= step.rawValue ? Color.white : Color.white.opacity(0.25))
                        .frame(width: item == step ? 20 : 7, height: 7)
                }
            }
            Spacer()
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var nativeStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                title(String(localized: "Ana dilin hangisi?"), String(localized: "Kelimelerin anlamlarını bu dilde göstereceğim."))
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
                title(String(localized: "Hangi dili öğrenmek istiyorsun?"), String(localized: "İstediğin zaman Ayarlar'dan değiştirebilirsin."))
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

    /// "Hedefin ne?": Genel İngilizce ya da bir sınav paketi.
    private var examStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                title(String(localized: "Hedefin ne?"), String(localized: "Sınava hazırlanıyorsan sana özel kelime paketini açalım. Sonradan Ayarlar'dan değiştirebilirsin."))
                SelectCard(selected: exam == nil) {
                    exam = nil
                } content: {
                    goalRow(symbol: "globe.europe.africa.fill", gradient: onboardingGradient,
                            title: String(localized: "Genel İngilizce"),
                            detail: String(localized: "Günlük hayat, iş, seyahat: seçtiğin kategorilerden"))
                }
                ForEach(ExamPack.allCases) { pack in
                    let available = store.hasExam(pack)
                    SelectCard(selected: exam == pack) {
                        exam = pack
                    } content: {
                        goalRow(symbol: pack.symbol, gradient: ExamStyle(pack: pack).gradient,
                                title: pack.title,
                                detail: available ? pack.subtitle : String(localized: "\(pack.title) · yakında"))
                    }
                    .disabled(!available)
                    .opacity(available ? 1 : 0.45)
                }
                if exam != nil && !premium.isActive {
                    Label("Her paketin ilk bölümü ücretsiz; paketin tamamı Premium'la açılır.", systemImage: "crown.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ExamTrademarkNote()
                    .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private func goalRow(symbol: String, gradient: LinearGradient, title: String, detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(gradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var levelStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                title(String(localized: "\(target.nameInSentence) seviyen ne?"), String(localized: "Emin değilsen kısa testle bulalım. Sonradan Ayarlar'dan da değiştirebilirsin."))
                placementCard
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

    /// "Seviyemi bul": 12 soruluk test; sonucu seviye seçimine yazılır.
    private var placementCard: some View {
        Button {
            showPlacement = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "sparkle.magnifyingglass")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(onboardingGlow)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Seviyemi bul")
                        .font(.headline)
                    Text("12 soruluk kısa test, yaklaşık bir dakika")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(18)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(onboardingGradient)
                    .opacity(0.28)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(onboardingGlow.opacity(0.7), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showPlacement) {
            PlacementView(pair: pair, current: level, onApply: { found in level = found })
                .environmentObject(model)
        }
    }

    private var topicStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                title(String(localized: "Ne için öğreniyorsun?"), String(localized: "Birden fazla seçebilirsin."))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(store.topics(for: pair)) { item in
                        TopicTile(topic: item,
                                  selected: topics.contains(item),
                                  locked: !premium.isActive && !item.isFree) {
                            if topics.contains(item) { topics.remove(item) } else { topics.insert(item) }
                        }
                    }
                }
                // Ödeme ekranı burada açılmaz (turun sonunda bir kez açılır); seçimin saklandığını söyle.
                if !premium.isActive && topics.contains(where: { !$0.isFree }) {
                    Label("Premium kategoriler Premium'la açılır; seçimin saklanır.", systemImage: "crown.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private var paceStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                title(String(localized: "Kelimeler ne sıklıkla değişsin?"), String(localized: "Kilit ekranındaki widget her seferinde yeni bir kelime gösterir."))
                ForEach(Self.paces) { pace in
                    SelectCard(selected: interval == pace.minutes) {
                        interval = pace.minutes
                    } content: {
                        HStack(spacing: 14) {
                            Image(systemName: pace.icon)
                                .font(.title3)
                                .foregroundStyle(onboardingGlow)
                                .frame(width: 42, height: 42)
                                .background(Color.white.opacity(0.12),
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(pace.title).font(.headline)
                                Text(pace.detail)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private var sceneryStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                title(String(localized: "Hangi manzarayı seversin?"), String(localized: "Uygulamanın ve widget'ın arka planı olur. Gündüz açık, gece bu koyu hali gelir."))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Self.freeScenes) { item in
                        SceneTile(theme: item, selected: theme == item) { theme = item }
                    }
                }
                Text("Daha fazla tema Ayarlar'da; çoğu Premium'a özel.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private var reminderStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                title(String(localized: "Her gün hatırlatayım mı?"), String(localized: "Seçtiğin saatte günün kelimesini gönderirim; serin de bozulmaz."))
                HStack(spacing: 14) {
                    Image(systemName: "bell.badge.fill")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(onboardingGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Günde bir hatırlatma ve kısa ipuçları")
                            .font(.headline)
                        Text("Gün içinde de bir iki kısa ipucu gelir. O gün zaten çalıştıysan gelmezler. Ayarlar'dan kapatabilirsin.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                DatePicker("Saat", selection: $reminderTime, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .background(Material.ultraThinMaterial,
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    private var readyStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                title(String(localized: "Hazırsın! 🎉"),
                      String(localized: "İşte ilk kelimen. Widget'ı ekleyince kilit ekranında her gün yenileri gelecek."),
                      onTyped: { wordShown = true })
                if let word = firstWord {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("\(target.flag) \(target.title)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button { model.speak(word.text, language: target) } label: {
                                Image(systemName: "speaker.wave.2.fill")
                                    .foregroundStyle(.white)
                                    .frame(width: 40, height: 40)
                                    .background(Color.white.opacity(0.14), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Okunuşu dinle")
                        }
                        Text(word.text)
                            .font(.system(size: 40, weight: .heavy, design: .serif))
                            .lineLimit(2)
                            .minimumScaleFactor(0.5)
                        if let reading = word.readingLine {
                            Text(reading)
                                .foregroundStyle(.secondary)
                        }
                        Text(word.meaning)
                            .font(.title3.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        if !word.example.isEmpty {
                            Text("“\(word.example)”")
                                .italic()
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Material.ultraThinMaterial,
                                in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    // Başlık yazılınca kart hafifçe büyüyerek belirir.
                    .opacity(wordShown ? 1 : 0)
                    .scaleEffect(wordShown || reduceMotion ? 1 : 0.92)
                    .animation(.spring(response: 0.5, dampingFraction: 0.72), value: wordShown)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Label("Kilit ekranı: basılı tut → Özelleştir → widget ekle", systemImage: "lock.fill")
                    Label("Ana ekran: boş bir yere basılı tut → + → LIDA", systemImage: "apps.iphone")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .opacity(wordShown ? 1 : 0)
                .animation(.easeOut(duration: 0.4).delay(0.25), value: wordShown)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: wordShown) { _, shown in shown }
        .onAppear {
            firstWord = previewWord
            wordShown = false
        }
    }

    private var footer: some View {
        VStack(spacing: 2) {
            Button(action: advance) {
                Text(buttonTitle)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(canAdvance ? AnyShapeStyle(onboardingGradient) : AnyShapeStyle(Color.white.opacity(0.18)),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .foregroundStyle(.white)
                    .shadow(color: canAdvance ? onboardingGlow.opacity(0.45) : Color.clear, radius: 16, y: 6)
            }
            .disabled(!canAdvance)
            if step == .reminder {
                Button("Şimdilik değil") {
                    reminderOn = false
                    go(1)
                }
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
        case .welcome: return String(localized: "Başlayalım")
        case .reminder: return String(localized: "Hatırlat")
        case .ready: return String(localized: "Başla")
        default: return String(localized: "Devam")
        }
    }

    /// Soru başlığı: harf harf yazılır, açıklaması yazı bitince belirir (bkz. StepTitle).
    private func title(_ text: String, _ subtitle: String, onTyped: (() -> Void)? = nil) -> some View {
        StepTitle(text: text, subtitle: subtitle, onTyped: onTyped)
    }

    private var canAdvance: Bool {
        switch step {
        case .native, .target: return store.isAvailable(pair)
        case .topics: return !topics.isEmpty
        default: return true
        }
    }

    /// Premium almadıysa en az bir ücretsiz kategori olsun; Premium seçimleri de saklanır,
    /// Premium alınınca kendiliğinden açılır.
    private var chosenTopics: Set<Topic> {
        var chosen = topics
        if !premium.isActive && !chosen.contains(where: { $0.isFree }) {
            chosen.insert(.daily)
        }
        return chosen
    }

    /// Seçimlere göre ilk kelime (son adımda gösterilir).
    private var previewWord: Word? {
        var s = model.settings
        s.nativeLanguage = native
        s.targetLanguage = target
        s.level = level
        s.topics = chosenTopics
        return store.word(at: s.wordIndex(forSlot: s.slot()), settings: s)
    }

    /// Bir adım ileri ya da geri; görünmeyen adım (sınav, İngilizce–Türkçe dışında) atlanır.
    private func go(_ delta: Int) {
        var next = Step(rawValue: step.rawValue + delta) ?? step
        while !visibleSteps.contains(next), let skipped = Step(rawValue: next.rawValue + delta) {
            next = skipped
        }
        step = next
    }

    /// Telefonun dili destekleniyorsa ana dil o olur; öğrenilecek dil İngilizce (ana dil
    /// İngilizceyse İspanyolca). Sözlüğü henüz pakette olmayan diller seçilemez.
    private func chooseDefaults() {
        let natives = store.nativeLanguages()
        native = natives.contains(model.settings.nativeLanguage) ? model.settings.nativeLanguage
            : (natives.contains(.tr) ? .tr : natives.first ?? .tr)
        let targets = store.targetLanguages(for: native)
        let preferred: Language = native == .en ? .es : .en
        target = targets.contains(preferred) ? preferred : targets.first ?? .en
        let minutes = model.settings.intervalMinutes
        interval = Self.paces.contains(where: { $0.minutes == minutes }) ? minutes : 30
        theme = Self.freeScenes.contains(model.settings.theme) ? model.settings.theme : .fallback
        exam = model.settings.exam
    }

    private func advance() {
        switch step {
        case .reminder:
            Task { @MainActor in
                reminderOn = await Reminders.requestPermission()
                go(1)
            }
        case .ready:
            // Ana ekrana geçmeden önce kısa tanıtım turu; turun sonunda ödeme ekranı.
            withAnimation(.easeInOut(duration: 0.45)) { touring = true }
        default:
            go(1)
        }
    }

    /// Tur bitti ya da geçildi: Premium değilse ödeme ekranı her zaman açılır (kapatma düğmesiyle);
    /// kapanınca `finish`. Premium zaten açıksa (ör. geri yüklenen abonelik) doğrudan ana ekran.
    private func tourFinished() {
        if premium.isActive {
            finish()
        } else {
            showPaywall = true
        }
    }

    /// Ödeme ekranındaki not: Premium bir kategori ya da sınav paketi seçildiyse onu hatırlatır.
    private var paywallNote: String? {
        guard !premium.isActive else { return nil }
        if topics.contains(where: { !$0.isFree }) {
            return String(localized: "Seçtiğin kategorilerin bazıları Premium'a özel")
        }
        if let exam, pair.isClassic {
            return String(localized: "\(exam.title) paketinin tamamı Premium'a özel")
        }
        return nil
    }

    private func finish() {
        var s = model.settings
        s.nativeLanguage = native
        s.targetLanguage = target
        s.level = level
        s.topics = chosenTopics
        s.exam = pair.isClassic ? exam : nil
        s.intervalMinutes = interval
        s.theme = theme
        s.reminderOn = reminderOn
        let parts = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        s.reminderMinutes = (parts.hour ?? 20) * 60 + (parts.minute ?? 0)
        s.onboarded = true
        model.settings = s
        // Turdaki "ilk kelimeni öğrendin" anı gerçek olsun: kelime gökyüzüne ilk yıldız olarak ve
        // tekrar kutusuna girer (dersteki gibi; "Biliyorum" listesine girmez, sırada kalır).
        // Kutlama (ilk rozet) ana ekranda görünür.
        if let word = firstWord {
            model.record(.learn(word.id))
        }
    }
}

/// Kelimelerin değişme sıklığı seçeneği.
private struct Pace: Identifiable {
    let minutes: Int
    let title: String
    let detail: String
    let icon: String
    var id: Int { minutes }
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
                    Text(available ? language.title : String(localized: "\(language.title) · yakında"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .disabled(!available)
        .opacity(available ? 1 : 0.45)
    }
}

/// Seçilebilir cam kart (açılış soruları).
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
                    .foregroundStyle(selected ? onboardingGlow : Color.white.opacity(0.35))
            }
            .padding(18)
            .background(Material.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(selected ? onboardingGlow : Color.white.opacity(0.08), lineWidth: selected ? 2 : 1)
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
                        .foregroundStyle(selected ? Color.white : onboardingGlow)
                        .frame(width: 40, height: 40)
                        .background(selected ? onboardingGlow : Color.white.opacity(0.12),
                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(onboardingGlow)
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
            .background(Material.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(selected ? onboardingGlow : Color.white.opacity(0.08), lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// Manzara seçimi: küçük resim (koyu görünümde gece hali) ve adı.
private struct SceneTile: View {
    let theme: WordTheme
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if let thumb = theme.thumbName {
                            Image(thumb)
                                .resizable()
                                .scaledToFill()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Color.white, onboardingGlow)
                                .padding(8)
                        }
                    }
                Text(theme.title)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(10)
            .background(Material.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(selected ? onboardingGlow : Color.white.opacity(0.08), lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityLabel(theme.title)
    }
}

/// Karşılama: "Merhaba!" harf harf yazılır, gerisi yazı bitince belirir. Ekrana dokununca hemen
/// tamamlanır; geri dönülünce baştan oynar.
private struct WelcomeIntro: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var typed = false
    @State private var skip = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Spacer()
            HStack(spacing: 14) {
                LidaMark(size: 84, color: .white)
                    .shadow(color: onboardingGlow.opacity(0.6), radius: 24)
                Text(Brand.name)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
            }
            TypewriterText(String(localized: "Merhaba!\nHadi tanışalım."),
                           startDelay: 0.4, completeTrigger: skip, onFinish: { typed = true })
                .font(.system(size: 40, weight: .bold))
            VStack(alignment: .leading, spacing: 18) {
                Text("Kilit ekranına her baktığında yeni bir kelime öğreneceksin. Sana uygun kelimeleri seçebilmem için birkaç kısa soru soracağım.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    feature("globe.europe.africa.fill", String(localized: "8 dil: ana dilinden istediğin dile"))
                    feature("moon.stars.fill", String(localized: "Gündüz ve gece değişen manzaralar"))
                    feature("camera.viewfinder", String(localized: "Kamerayla çevrendeki nesneleri öğren"))
                }
                .padding(.top, 4)
            }
            .opacity(typed ? 1 : 0)
            .offset(y: typed || reduceMotion ? 0 : 12)
            .animation(.easeOut(duration: 0.5), value: typed)
            Spacer().frame(height: 16)
        }
        .padding(.horizontal, 28)
        .shadow(color: .black.opacity(0.35), radius: 8)
        .contentShape(Rectangle())
        .onTapGesture { skip += 1 }
    }

    private func feature(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(onboardingGlow)
                .frame(width: 26)
            Text(text)
                .font(.subheadline.weight(.medium))
        }
    }
}

/// Soru başlığı: başlık harf harf yazılır (harflerde hafif titreşim), açıklaması yazı bitince
/// belirir. Başlığa ya da açıklamaya dokununca hemen tamamlanır; sorulara cevap vermeyi beklemez.
private struct StepTitle: View {
    let text: String
    let subtitle: String
    /// Başlık yazılınca (ya da tamamlatılınca) bir kez.
    var onTyped: (() -> Void)?
    @State private var typed = false
    @State private var skip = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TypewriterText(text, startDelay: 0.2, completeTrigger: skip, onFinish: {
                typed = true
                onTyped?()
            })
            .font(.system(size: 30, weight: .bold))
            Text(subtitle)
                .foregroundStyle(.secondary)
                .opacity(typed ? 1 : 0)
                .animation(.easeOut(duration: 0.35), value: typed)
        }
        .padding(.top, 24)
        .padding(.bottom, 8)
        .shadow(color: .black.opacity(0.35), radius: 8)
        .contentShape(Rectangle())
        .onTapGesture { skip += 1 }
    }
}
