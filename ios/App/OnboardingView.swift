import SwiftUI

/// Açılış ekranlarındaki vurgu rengi (gece manzarası üstünde parlayan mor). Uygulama turu da kullanır.
let onboardingGlow = Color(red: 0.66, green: 0.58, blue: 1.0)
let onboardingGradient = LinearGradient(
    colors: [Color(red: 0.45, green: 0.38, blue: 0.98), Color(red: 0.86, green: 0.42, blue: 0.92)],
    startPoint: .leading, endPoint: .trailing)

/// İlk açılış: manzara fotoğrafları üstünde kısa sorular. Önce ana dil, sonra öğrenilecek dil sorulur.
/// Merhaba → ana dil → öğrenilecek dil → hedef (sınav; yalnızca İngilizce–Türkçe çiftinde) → seviye →
/// amaç (kategoriler) → manzara (tema) → hatırlatma → ilk kelime → ana ekran.
/// Kelime değişim aralığı sorulmaz: yeni kurulumda 5 dakika (AppSettings), Kişiselleştir'den değişir.
/// Her adımda arkadaki manzara fotoğrafı değişir; başlıklar harf harf yazılır (dokununca tamamlanır).
/// "Başla" seçimleri kaydeder; ana ekranda önce ödeme ekranı kapısı (PaywallGate, `.onboarding`)
/// denenir, ekran kapanınca uygulama turu (CoachTourView) gerçek yerleri gösterir.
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
    @State private var theme: WordTheme = .fallback
    /// Kilitli (Premium) temaya dokununca açılan ödeme ekranı; o tema.
    @State private var paywallTheme: WordTheme?
    /// Ödeme ekranı kapanınca Premium açıldıysa seçilecek tema.
    @State private var wantedTheme: WordTheme?
    @State private var reminderTime = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var reminderOn = false
    @State private var firstWord: Word?
    /// Son adımda ilk kelimenin kartı başlık yazılınca belirir.
    @State private var wordShown = false
    @State private var showPlacement = false
    /// Alttaki düğmeye her basışta artar; hafif titreşim bu değere bağlı.
    @State private var advanceTick = 0

    private enum Step: Int, CaseIterable {
        case welcome, native, target, exam, level, topics, scenery, reminder, ready
    }

    /// Sınav adımı yalnızca İngilizce–Türkçe çiftinde (sınav kelimeleri İngilizce–Türkçe).
    private var visibleSteps: [Step] {
        Step.allCases.filter { $0 != .exam || pair.isClassic }
    }

    /// Açılışta seçilebilen ücretsiz manzaralar: görselli ücretsiz temalar (çizimler ve iki ücretsiz fotoğraf).
    private static let freeScenes: [WordTheme] = WordTheme.allCases.filter { $0.isFree && $0.artName != nil }
    /// Premium fotoğraf teması olan kategoriler, galerideki sırayla.
    private static let photoFamilies: [ThemeFamily] =
        ThemeFamily.allCases.filter { family in !OnboardingView.photoThemes(in: family).isEmpty }

    /// Kategorideki Premium fotoğraf temaları (ücretsiz olanlar üstteki "Ücretsiz" bölümünde).
    private static func photoThemes(in family: ThemeFamily) -> [WordTheme] {
        family.themes.filter { $0.isPhoto && !$0.isFree }
    }

    private var store: WordStore { model.store }
    private var pair: LanguagePair { LanguagePair(native: native, target: target) }

    /// Her adımın arkasındaki manzara fotoğrafı (Doğa fotoğrafları ve deniz feneri, her adımda
    /// başka biri); manzara sorusundan sonra seçilen tema. Arka plan olarak Premium tema da gösterilir.
    private var scene: WordTheme {
        switch step {
        case .welcome: return .cabin
        case .native: return .mistlake
        case .target: return .kyoto
        case .exam: return .autumnwood
        case .level: return .lighthouse
        case .topics: return .tropical
        case .scenery, .reminder, .ready: return theme
        }
    }

    /// Kilitli tema: Premium değilse fotoğraf temaları ve öteki Premium temalar.
    private func isLocked(_ item: WordTheme) -> Bool {
        !premium.isActive && !item.isFree
    }

    var body: some View {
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
            // Manzara fotoğrafı üstünde her şey koyu görünümde: beyaz yazı, koyu cam.
            .environment(\.colorScheme, .dark)
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.9), value: step)
        .onAppear(perform: chooseDefaults)
        #if DRIVER
        // Deneme derlemesi: komutla gezme (DebugDriver.swift): `onboarding-step <n>` (1'den).
        // `onboarding finish`: son adımdaki "Başla" ile aynı yol (şu anki seçimlerle).
        .onDriver { action in
            switch action {
            case .onboardingStep(let n):
                let steps = visibleSteps
                step = steps[min(max(n, 1), steps.count) - 1]
            case .onboardingFinish:
                // Kategori seçilmediyse varsayılan (Günlük Konuşma; çiftte yoksa ilk kategori).
                if topics.isEmpty {
                    let offered = store.topics(for: pair)
                    topics = [offered.contains(.daily) ? .daily : (offered.first ?? .daily)]
                }
                // İlk kelime normalde "Hazırsın" adımı açılınca seçilir; o adıma gelinmediyse burada.
                if firstWord == nil { firstWord = previewWord }
                finish()
            default:
                break
            }
        }
        #endif
        // Kilitli temaya dokununca ödeme ekranı (koyu görünüm zorlamasının dışında: kendi zemini var).
        // Satın alma sonrası giriş daveti PaywallView içinde akar; `accountStore` ortamı kökten miras.
        .sheet(item: $paywallTheme, onDismiss: paywallClosed) { item in
            PaywallView(highlight: String(localized: "\(item.title) teması Premium'a özel"))
                .environmentObject(premium)
                .environmentObject(model)
        }
    }

    // MARK: - Parçalar

    /// Manzara; adım değişince yumuşakça değişir. Yazılar okunsun diye üstte ve altta karartma.
    /// Fotoğrafların gece hali yok: beyaz yazı için hafif, açık renkli fotoğraflarda biraz daha
    /// koyu bir örtü eklenir.
    private var backdrop: some View {
        ZStack {
            ThemedBackground(theme: scene, topic: .daily, symbolSize: 280, tall: true, scrim: 0)
                .id(scene)
                .transition(.opacity)
            Color.black
                .opacity(scene.isLightPhoto ? 0.42 : (scene.isPhoto ? 0.12 : 0))
                .animation(.easeInOut(duration: 0.4), value: scene)
            LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.16), .black.opacity(0.72)],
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
                // Ödeme ekranı burada açılmaz (sorular bitince gelir); seçimin saklandığını söyle.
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

    /// Tema: önce ücretsiz manzaralar, sonra kategorilere ayrılmış Premium fotoğraf temaları.
    /// Kilitli temaya dokununca seçilmez, ödeme ekranı açılır; Premium açılınca seçilebilir.
    private var sceneryStep: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                title(String(localized: "Hangi manzarayı seversin?"), String(localized: "Uygulamanın ve widget'ın arka planı olur. İstediğin zaman Kişiselleştir sekmesinden değiştirebilirsin."))
                sceneSectionHeader(String(localized: "Ücretsiz"), symbol: "sparkles", premiumBadge: false)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(Self.freeScenes) { item in
                        SceneTile(theme: item, selected: theme == item, locked: false) { theme = item }
                    }
                }
                sceneSectionHeader(String(localized: "Fotoğraf temaları"), symbol: "photo.fill",
                                   premiumBadge: !premium.isActive)
                    .padding(.top, 10)
                ForEach(Self.photoFamilies) { family in
                    VStack(alignment: .leading, spacing: 8) {
                        Label(family.title, systemImage: family.symbol)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10),
                                            GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(Self.photoThemes(in: family)) { item in
                                SceneTile(theme: item, selected: theme == item, locked: isLocked(item),
                                          compact: true) {
                                    chooseScene(item)
                                }
                            }
                        }
                    }
                    .padding(.top, 4)
                }
                Text("Daha fazla tema Kişiselleştir sekmesinde; çoğu Premium'a özel.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
    }

    /// Tema bölümünün başlığı; ücretsiz sürümde fotoğraf temalarının yanında Premium etiketi.
    private func sceneSectionHeader(_ text: String, symbol: String, premiumBadge: Bool) -> some View {
        HStack(spacing: 8) {
            Label(text, systemImage: symbol)
                .font(.headline)
            if premiumBadge {
                PremiumBadge()
            }
            Spacer(minLength: 0)
        }
        .shadow(color: .black.opacity(0.35), radius: 6)
    }

    /// Temaya dokunuş: kilitliyse ödeme ekranı (Premium açılırsa kapanınca seçilir), değilse seçim.
    private func chooseScene(_ item: WordTheme) {
        if isLocked(item) {
            wantedTheme = item
            paywallTheme = item
        } else {
            theme = item
        }
    }

    /// Ödeme ekranı kapandı: Premium açıldıysa dokunulan tema seçilir.
    private func paywallClosed() {
        if premium.isActive, let wanted = wantedTheme {
            theme = wanted
        }
        wantedTheme = nil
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
                // İpuçları dağ silüeti gibi parlak yerlerde kaybolmasın: kelime kartı gibi cam zemin.
                VStack(alignment: .leading, spacing: 8) {
                    Label("Kilit ekranı: basılı tut → Özelleştir → widget ekle", systemImage: "lock.fill")
                    Label("Ana ekran: boş bir yere basılı tut → + → LIDA", systemImage: "apps.iphone")
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Material.ultraThinMaterial,
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .opacity(wordShown ? 1 : 0)
                .animation(.easeOut(duration: 0.4).delay(0.25), value: wordShown)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .haptic(.success, trigger: wordShown, when: { _, shown in shown })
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
            .haptic(.tap, trigger: advanceTick)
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

    /// İlk kelime (son adımda gösterilir): seçilen dilde "welcome"; sözlükte yoksa seçimlere göre sıradaki.
    private var previewWord: Word? {
        var s = model.settings
        s.nativeLanguage = native
        s.targetLanguage = target
        s.level = level
        s.topics = chosenTopics
        return store.welcomeWord(settings: s) ?? store.word(at: s.wordIndex(forSlot: s.slot()), settings: s)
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
        // Kayıtlı tema (açılış yeniden yapılıyorsa) seçilebiliyorsa korunur, değilse varsayılan.
        let saved = model.settings.theme
        let offered = Self.freeScenes.contains(saved) || saved.isPhoto
        theme = offered && !isLocked(saved) ? saved : .fallback
        exam = model.settings.exam
    }

    private func advance() {
        advanceTick += 1
        switch step {
        case .reminder:
            Task { @MainActor in
                reminderOn = await Reminders.requestPermission()
                go(1)
            }
        case .ready:
            // Seçimler kaydedilir; ana ekranda ödeme ekranı, sonra uygulama turu (MainTabView).
            finish()
        default:
            go(1)
        }
    }

    private func finish() {
        var s = model.settings
        s.nativeLanguage = native
        s.targetLanguage = target
        s.level = level
        s.topics = chosenTopics
        s.exam = pair.isClassic ? exam : nil
        // Kelime aralığına dokunulmaz: yeni kurulumda 5 dakika (AppSettings), açılışı yeniden
        // yapanın ayarı korunur.
        s.theme = theme
        s.reminderOn = reminderOn
        let parts = Calendar.current.dateComponents([.hour, .minute], from: reminderTime)
        s.reminderMinutes = (parts.hour ?? 20) * 60 + (parts.minute ?? 0)
        s.onboarded = true
        // İlk kelime "welcome": Bugün ekranında ve widget'ta da ilk o görünsün (AppSettings.pinWelcome);
        // sözlükte yoksa normal sıra.
        if store.welcomeWord(settings: s) != nil {
            s.pinWelcome()
        }
        // Bugün kurulum günü: ödeme ekranı kuralı buna göre (PaywallSchedule).
        PaywallSchedule.markNewInstall()
        // Ana ekranda önce ödeme ekranı denenir, kapanınca uygulama turu başlar (MainTabView).
        model.paywallAfterOnboarding = true
        model.settings = s
        // "Hazırsın" adımında gösterilen ilk kelime gerçekten öğrenilmiş sayılsın: gökyüzüne ilk yıldız
        // olarak ve tekrar kutusuna girer (dersteki gibi; "Biliyorum" listesine girmez, sırada kalır).
        // Kutlama (ilk rozet) uygulama turu sürerken sırada bekler, tur bitince görünür (ToastOverlay).
        if let word = firstWord {
            model.record(.learn(word.id))
        }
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
        .haptic(.select, trigger: selected, when: { _, isOn in isOn })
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
        .haptic(.select, trigger: selected, when: { _, isOn in isOn })
    }
}

/// Manzara seçimi: küçük resim (çizilen temalarda koyu görünümün gece hali; fotoğraf temalarında
/// tek görsel, kare kırpması içe aktarırken yapılır) ve adı. Kilitliyse köşede taç.
private struct SceneTile: View {
    let theme: WordTheme
    let selected: Bool
    let locked: Bool
    /// Üç sütunluk küçük kutucuk (fotoğraf temaları).
    var compact: Bool = false
    let action: () -> Void

    private var radius: CGFloat { compact ? 18 : 22 }
    private var stateText: String { selected ? String(localized: "Seçili") : (locked ? String(localized: "Premium") : "") }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if let thumb = theme.thumbName {
                            Image(thumb)
                                .resizable()
                                .scaledToFill()
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: compact ? 12 : 16, style: .continuous))
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(compact ? Font.body : Font.title3)
                                .foregroundStyle(Color.white, onboardingGlow)
                                .padding(compact ? 5 : 8)
                        } else if locked {
                            Image(systemName: "crown.fill")
                                .font(.system(size: compact ? 10 : 12, weight: .heavy))
                                .foregroundStyle(.white)
                                .padding(compact ? 5 : 6)
                                .background(WordTheme.rose.gradient(for: .love), in: Circle())
                                .padding(compact ? 5 : 8)
                        }
                    }
                Text(theme.title)
                    .font(compact ? Font.caption.weight(.semibold) : Font.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(compact ? 7 : 10)
            .background(Material.ultraThinMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(selected ? onboardingGlow : Color.white.opacity(0.08), lineWidth: selected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .haptic(.select, trigger: selected, when: { _, isOn in isOn })
        .accessibilityLabel(theme.title)
        .accessibilityValue(stateText)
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
                    // Gri (.secondary) ışıklı fotoğrafta okunmuyordu: neredeyse beyaz.
                    .foregroundStyle(Color.white.opacity(0.92))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    feature("globe.europe.africa.fill", String(localized: "8 dil: ana dilinden istediğin dile"))
                    feature("moon.stars.fill", String(localized: "Gündüz ve gece değişen manzaralar"))
                    feature("camera.viewfinder", String(localized: "Kamerayla çevrendeki nesneleri öğren"))
                }
                .padding(.top, 4)
            }
            // Parlak fotoğrafta metnin arkasında kenarı görünmeyen yumuşak karartma.
            .background { TextScrim(opacity: 0.4) }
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
                .font(.body.weight(.medium))
                // Gri (.secondary) açık fotoğraflarda zayıftı: neredeyse beyaz.
                .foregroundStyle(Color.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
                .opacity(typed ? 1 : 0)
                .animation(.easeOut(duration: 0.35), value: typed)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .shadow(color: .black.opacity(0.5), radius: 6)
        // Başlığın ve açıklamanın arkasında yumuşak karartma (gölgenin dışında: gölgesi çizilmez).
        .background { TextScrim(opacity: 0.3) }
        .padding(.top, 24)
        .padding(.bottom, 8)
        .contentShape(Rectangle())
        .onTapGesture { skip += 1 }
    }
}

/// Parlak fotoğraf üstündeki metin bloğunun arkasında kenarları görünmeyen yumuşak karartma.
/// Bloğun biraz dışına taşar ve bulanıklaşır; çerçeve gibi değil, gölge gibi durur.
private struct TextScrim: View {
    var opacity: Double = 0.3

    var body: some View {
        RoundedRectangle(cornerRadius: 28, style: .continuous)
            .fill(Color.black.opacity(opacity))
            .padding(-16)
            .blur(radius: 20)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
