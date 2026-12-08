import Foundation

/// Uygulama ile widget arasında App Group üzerinden paylaşılan ayarlar.
struct AppSettings: Equatable {
    var onboarded: Bool = false
    var level: Level = .intermediate
    var topics: Set<Topic> = [.daily]
    /// Widget'taki kelimenin değişme aralığı (dakika). Yeni kurulumda 5; kayıtlı değer varsa o (load).
    var intervalMinutes: Int = 5
    var seed: UInt64 = 0
    var known: Set<String> = []
    /// "Sonraki"ye her basışta bir artar; uygulama ve widget aynı kelimeyi gösterir.
    var shift: Int = 0
    var theme: WordTheme = .fallback
    /// Otomatik (telefonu izle), hep gündüz ya da hep gece.
    var appearance: Appearance = .auto
    /// Anlamların gösterildiği dil.
    var nativeLanguage: Language = .tr
    /// Öğrenilen dil.
    var targetLanguage: Language = .en
    /// Kamerayla avlanan kelimeler, "kelime|anlam" biçiminde, en yenisi başta.
    var hunted: [String] = []
    /// Premium açık mı? Uygulama App Store'dan öğrenip buraya yazar; widget buradan okur.
    var premium: Bool = false
    /// Günlük hatırlatma bildirimi açık mı?
    var reminderOn: Bool = false
    /// Hatırlatma saati, gece yarısından itibaren dakika (varsayılan 20.00).
    var reminderMinutes: Int = 20 * 60
    /// Favori kelimeler (Word.id), en yenisi başta. Yedeğe girmez, widget okumaz.
    var favorites: [String] = []
    /// Seçilen sınav paketi (Dersler'deki sınav yolu); nil: sınav seçilmedi.
    var exam: ExamPack? = nil
    /// Dinamik Ada'da günün sorusu (Live Activity, App/LiveQuiz.swift). Varsayılan açık.
    var liveQuiz: Bool = true
    /// Açılıştan sonraki ilk kelime "welcome" (`pinWelcome`): bu andan önce başlayan dilimlerde, sıra
    /// sayacı `welcomeShift`'teyken sıradaki kelime yerine o gösterilir. nil: sabitleme yok.
    var welcomeUntil: Date? = nil
    var welcomeShift: Int = 0

    static let intervalOptions = [5, 15, 30, 60, 120, 240]
    /// Premium değilken en çok bu kadar favori eklenebilir.
    static let freeFavoriteLimit = 20
    /// İlk kelime ("welcome") açılış bittikten sonra en az bu kadar başlayan dilimlerde kalır; ödeme
    /// ekranı ve uygulama turundan sonra Bugün ekranında ve widget'ta da görülsün.
    static let welcomeHold: TimeInterval = 15 * 60

    var pair: LanguagePair { LanguagePair(native: nativeLanguage, target: targetLanguage) }

    /// Seçili kategoriler, sabit sırada.
    var orderedTopics: [Topic] { Topic.allCases.filter { topics.contains($0) } }

    /// Kelimelerin gerçekten geldiği kategoriler: Premium yoksa sadece ücretsiz olanlar.
    var activeTopics: [Topic] {
        let topics = premium ? orderedTopics : orderedTopics.filter(\.isFree)
        return topics.isEmpty ? [.daily] : topics
    }

    /// Gerçekte kullanılan tema: Premium yoksa Premium temalar yerine ücretsiz varsayılan.
    var activeTheme: WordTheme { usable(theme) }

    /// Premium yoksa Premium temalar yerine ücretsiz varsayılan tema. (Kayıtta artık olmayan bir
    /// tema adı varsa `WordTheme(rawValue:)` zaten nil döner ve yükleme varsayılanı kullanır.)
    func usable(_ theme: WordTheme) -> WordTheme {
        premium || theme.isFree ? theme : .fallback
    }

    /// Gerçekte kullanılan sınav paketi: sınav kelimeleri İngilizce–Türkçe olduğu için yalnızca
    /// Türkçe → İngilizce çiftinde.
    var activeExam: ExamPack? { pair.isClassic ? exam : nil }

    /// Sınav bölümü açık mı? Her paketin ilk bölümü ücretsiz, gerisi Premium.
    func allows(_ set: ExamSet) -> Bool { premium || set.isFree }

    // MARK: - Kalıcılık

    /// Ayarlar App Group'ta mı? Değilse widget uygulamadaki seçimleri göremez.
    static var isShared: Bool { appGroup != nil }

    static let defaults: UserDefaults = {
        guard let group = AppSettings.appGroup, let shared = UserDefaults(suiteName: group) else {
            return .standard
        }
        migrateFromStandard(to: shared)
        return shared
    }()

    /// Uygulamanın gerçekten yetkili olduğu App Group.
    /// Ücretsiz hesapla yeniden imzalayan araçlar (iloader, AltStore, SideStore) grubu
    /// hesaba özel bir adla yeniden oluşturur, örn. `group.com.example.eng.ABCDE12345`.
    /// Bu yüzden adayları şu sırayla dener: Info.plist'teki `ALTAppGroups`, imza dosyasındaki
    /// (embedded.mobileprovision) gruplar, paket kimliğinden türetilen ad, son olarak `AppGroup`.
    /// Hiçbirine yetki yoksa (containerURL nil) nil döner ve ayarlar sadece bu hedefte kalır.
    private static let appGroup: String? = {
        let info = Bundle.main.infoDictionary ?? [:]
        var candidates = (info["ALTAppGroups"] as? [String]) ?? []
        candidates += provisionedAppGroups()
        if let mainID = mainAppBundleID() { candidates.append("group.\(mainID)") }
        if let group = info["AppGroup"] as? String { candidates.append(group) }
        return candidates.first { group in
            !group.isEmpty &&
                FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil
        }
    }()

    /// İmza dosyasının (embedded.mobileprovision) izin verdiği App Group'lar.
    private static func provisionedAppGroups() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex)
        else { return [] }
        let xml = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: xml, format: nil),
              let dict = plist as? [String: Any],
              let entitlements = dict["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String]
        else { return [] }
        return groups.filter { !$0.contains("*") }
    }

    /// Ana uygulamanın paket kimliği (widget içinden çağrılınca son parçayı atar).
    private static func mainAppBundleID() -> String? {
        guard var id = Bundle.main.bundleIdentifier else { return nil }
        if Bundle.main.bundleURL.pathExtension == "appex",
           let dot = id.lastIndex(of: ".") {
            id = String(id[..<dot])
        }
        return id
    }

    /// Önceki sürümler ayarları gruba yazamamış olabilir; varsa onları gruba taşı.
    private static func migrateFromStandard(to shared: UserDefaults) {
        let standard = UserDefaults.standard
        guard shared.object(forKey: Key.onboarded) == nil,
              standard.bool(forKey: Key.onboarded) else { return }
        for key in Key.all {
            if let value = standard.object(forKey: key) { shared.set(value, forKey: key) }
        }
    }

    private enum Key {
        static let onboarded = "onboarded"
        static let level = "level"
        static let topics = "topics"
        static let interval = "intervalMinutes"
        static let seed = "seed"
        static let known = "known"
        static let shift = "shift"
        static let theme = "theme"
        static let hunted = "hunted"
        static let premium = "premium"
        static let appearance = "appearance"
        static let themeMigrated = "themeMigrated"
        static let nativeLanguage = "nativeLanguage"
        static let targetLanguage = "targetLanguage"
        static let reminderOn = "reminderOn"
        static let reminderMinutes = "reminderMinutes"
        static let favorites = "favorites"
        /// Eski "Gün içi hatırlatmalar" düğmesi (kaldırıldı); yalnız eski değeri silmek için.
        static let legacyDayNudges = "dayNudges"
        static let exam = "exam"
        static let liveQuiz = "liveQuiz"
        static let welcomeUntil = "welcomeUntil"
        static let welcomeShift = "welcomeShift"
        static let all = [onboarded, level, topics, interval, seed, known, shift, theme, hunted, premium,
                          appearance, themeMigrated, nativeLanguage, targetLanguage,
                          reminderOn, reminderMinutes, favorites, exam, liveQuiz, welcomeUntil, welcomeShift]
    }

    static func load() -> AppSettings {
        let d = defaults
        var s = AppSettings()
        s.onboarded = d.bool(forKey: Key.onboarded)
        if let level = Level(rawValue: d.integer(forKey: Key.level)) {
            s.level = level
        }
        if let raw = d.stringArray(forKey: Key.topics) {
            let topics = Set(raw.compactMap(Topic.init(rawValue:)))
            if !topics.isEmpty { s.topics = topics }
        }
        let interval = d.integer(forKey: Key.interval)
        if interval > 0 { s.intervalMinutes = interval }
        if let seedString = d.string(forKey: Key.seed), let seed = UInt64(seedString) {
            s.seed = seed
        } else {
            s.seed = UInt64.random(in: 1...UInt64.max)
            d.set(String(s.seed), forKey: Key.seed)
        }
        s.known = Set(d.stringArray(forKey: Key.known) ?? [])
        s.shift = d.integer(forKey: Key.shift)
        if let raw = d.string(forKey: Key.theme), let theme = WordTheme(rawValue: raw) {
            s.theme = theme
        }
        // Manzara temaları gelince eski varsayılan "Kategoriye göre" bir kez Dağ gölü'ne geçer.
        if !d.bool(forKey: Key.themeMigrated) {
            if s.theme == .auto { s.theme = .fallback }
            d.set(s.theme.rawValue, forKey: Key.theme)
            d.set(true, forKey: Key.themeMigrated)
        }
        if let raw = d.string(forKey: Key.appearance), let appearance = Appearance(rawValue: raw) {
            s.appearance = appearance
        }
        if let native = d.string(forKey: Key.nativeLanguage).flatMap(Language.init(rawValue:)),
           let target = d.string(forKey: Key.targetLanguage).flatMap(Language.init(rawValue:)) {
            s.nativeLanguage = native
            s.targetLanguage = target
        } else if !s.onboarded {
            // Yeni kurulum: ana dil telefonun dili; karşılama ekranında değiştirilebilir.
            s.nativeLanguage = Language.device
            s.targetLanguage = s.nativeLanguage == .en ? .es : .en
        }
        // Önceki sürümleri kullananlar Türkçe → İngilizce'de kalır (varsayılan değerler).
        s.hunted = d.stringArray(forKey: Key.hunted) ?? []
        s.premium = d.bool(forKey: Key.premium)
        s.reminderOn = d.bool(forKey: Key.reminderOn)
        if d.object(forKey: Key.reminderMinutes) != nil {
            s.reminderMinutes = min(max(d.integer(forKey: Key.reminderMinutes), 0), 24 * 60 - 1)
        }
        s.favorites = d.stringArray(forKey: Key.favorites) ?? []
        // Gün içi dürtmeler artık günlük hatırlatmayla birlikte gelir; eski düğmenin değeri bir kez silinir.
        if d.object(forKey: Key.legacyDayNudges) != nil { d.removeObject(forKey: Key.legacyDayNudges) }
        s.exam = d.string(forKey: Key.exam).flatMap(ExamPack.init(rawValue:))
        if d.object(forKey: Key.liveQuiz) != nil { s.liveQuiz = d.bool(forKey: Key.liveQuiz) }
        if d.object(forKey: Key.welcomeUntil) != nil {
            s.welcomeUntil = Date(timeIntervalSince1970: d.double(forKey: Key.welcomeUntil))
            s.welcomeShift = d.integer(forKey: Key.welcomeShift)
        }
        return s
    }

    func save() {
        let d = Self.defaults
        d.set(onboarded, forKey: Key.onboarded)
        d.set(level.rawValue, forKey: Key.level)
        d.set(orderedTopics.map(\.rawValue), forKey: Key.topics)
        d.set(intervalMinutes, forKey: Key.interval)
        d.set(String(seed), forKey: Key.seed)
        d.set(Array(known).sorted(), forKey: Key.known)
        d.set(shift, forKey: Key.shift)
        d.set(theme.rawValue, forKey: Key.theme)
        d.set(hunted, forKey: Key.hunted)
        d.set(premium, forKey: Key.premium)
        d.set(appearance.rawValue, forKey: Key.appearance)
        d.set(nativeLanguage.rawValue, forKey: Key.nativeLanguage)
        d.set(targetLanguage.rawValue, forKey: Key.targetLanguage)
        d.set(reminderOn, forKey: Key.reminderOn)
        d.set(reminderMinutes, forKey: Key.reminderMinutes)
        d.set(favorites, forKey: Key.favorites)
        if let exam {
            d.set(exam.rawValue, forKey: Key.exam)
        } else {
            d.removeObject(forKey: Key.exam)
        }
        d.set(liveQuiz, forKey: Key.liveQuiz)
        if let welcomeUntil {
            d.set(welcomeUntil.timeIntervalSince1970, forKey: Key.welcomeUntil)
            d.set(welcomeShift, forKey: Key.welcomeShift)
        } else {
            d.removeObject(forKey: Key.welcomeUntil)
            d.removeObject(forKey: Key.welcomeShift)
        }
    }

    /// Widget'taki "Sonraki" (NextWordIntent): yalnızca sıra sayacını (shift) diskte bir ilerletir.
    /// Bütün ayarları yeniden yazmaz; böylece widget süreci eski bir kopyayla Premium, tema gibi
    /// ayarları ezmez. Uygulama açılınca `AppModel.syncFromWidget()` yeni değeri alır.
    static func advanceShift() {
        let d = defaults
        d.set(d.integer(forKey: Key.shift) + 1, forKey: Key.shift)
    }

    // MARK: - Zaman dilimi

    /// Verilen anın hangi kelime dilimine düştüğü. Widget ve uygulama aynı kelimeyi gösterir.
    func slot(at date: Date = Date()) -> Int {
        let length = Double(max(intervalMinutes, 1) * 60)
        return Int(date.timeIntervalSince1970 / length)
    }

    /// Verilen dilimde gösterilecek kelimenin sırası.
    func wordIndex(forSlot slot: Int) -> Int { slot + shift }

    /// Açılış bitti: ilk kelime "welcome" olsun. O anki dilim ve `welcomeHold` içinde başlayan dilimler
    /// sabitlenir; "Sonraki" (shift değişir) ya da süre dolunca normal sıra devam eder.
    mutating func pinWelcome(now: Date = Date()) {
        welcomeShift = shift
        welcomeUntil = now.addingTimeInterval(Self.welcomeHold)
    }

    /// Bu sıradaki (`wordIndex(forSlot:)`) kelimenin yerine "welcome" mı gösterilmeli?
    func showsWelcome(atIndex index: Int) -> Bool {
        guard let welcomeUntil, shift == welcomeShift else { return false }
        return slotStart(index - shift) < welcomeUntil
    }

    func slotStart(_ slot: Int) -> Date {
        Date(timeIntervalSince1970: Double(slot) * Double(max(intervalMinutes, 1) * 60))
    }
}
