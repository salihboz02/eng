import Foundation

/// Kullanıcının yolculuğu: deneyim puanı (XP), seviye, gün serisi, günlük görevler, rozetler,
/// öğrenilen kelimeler (gökyüzündeki yıldızlar) ve aralıklı tekrar kutuları.
/// App Group'ta JSON olarak durur; seri widget'ı da buradan okur.
struct Journey: Equatable {
    var xp = 0
    var streak = 0
    var bestStreak = 0
    /// Son etkin gün ("yyyy-MM-dd").
    var lastActiveDay: String?
    /// Gün → o gün kazanılan XP (son 120 gün).
    var history: [String: Int] = [:]
    /// Öğrenilen kelimelerin kimlikleri, öğrenilme sırasıyla. Her biri gökyüzünde bir yıldız.
    var stars: [String] = []
    /// Rozet → kazanıldığı an.
    var badges: [String: Double] = [:]
    /// Görevlerin ait olduğu gün ve bugünkü ilerleme.
    var questDay = ""
    var questProgress: [String: Int] = [:]
    var questsDone: [String] = []
    var bonusDone = false
    /// Bugün her olay türünden kaç tane oldu (günlük XP sınırı için).
    var todayCounts: [String: Int] = [:]
    /// Ömür boyu sayaçlar: hunt, share, practice, perfect, coach70, allQuests.
    var counters: [String: Int] = [:]
    /// Aralıklı tekrar: kelime kimliği → kutu ve sıradaki tekrar günü.
    var review: [String: ReviewCard] = [:]
    /// Gün → o gün bitirilen ders sayısı (Dersler sekmesi; son 120 gün).
    var lessons: [String: Int] = [:]

    // Yol haritası (JourneyPath.swift). Kaçırılan gün kaybettirmez; plan günleri ardışıktır.
    /// Sıradaki (ya da süren) plan günü, 1'den.
    var pathDay = 1
    /// Süren plan gününün başladığı takvim günü; nil ise gün başlamadı (ya da bitti).
    var pathStarted: String?
    /// Süren (ya da bugün biten) plan gününün görevleri; gün başlarken çözülüp kaydedilir.
    var pathTasks: [PathTask] = []
    /// Görev sırası ("0", "1"…) → ilerleme; "right"/"asked": günün doğru ve soru sayısı.
    var pathProgress: [String: Int] = [:]
    /// Sıradaki plan gününün en erken başlayabileceği gün; nil ise hemen.
    var pathUnlock: String?
    /// Plan günü ("1", "2"…) → bittiği gün ve yıldızı.
    var pathLog: [String: PathDayRecord] = [:]

    /// Seri widget'ının türü; uygulama ilerleme değişince bu widget'ı yeniler.
    static let widgetKind = "StreakWidget"

    // MARK: - Seviye

    /// n. seviyenin başladığı XP: 0, 100, 250, 450, 700, 1000…
    static func threshold(_ level: Int) -> Int { 25 * (level - 1) * (level + 2) }

    var level: Int {
        var n = 1
        while Self.threshold(n + 1) <= xp { n += 1 }
        return n
    }

    /// Bu seviyenin içinde ne kadar ilerlendi (0…1).
    var levelProgress: Double {
        let low = Self.threshold(level), high = Self.threshold(level + 1)
        return Double(xp - low) / Double(max(high - low, 1))
    }

    var xpToNextLevel: Int { Self.threshold(level + 1) - xp }

    static func rankName(_ level: Int) -> String {
        let names = [String(localized: "Kıvılcım"), String(localized: "Yıldız tozu"), String(localized: "Kuyruklu yıldız"), String(localized: "Takımyıldız"), String(localized: "Nova"),
                     String(localized: "Süpernova"), String(localized: "Nebula"), String(localized: "Galaksi"), String(localized: "Kuasar"), String(localized: "Evren")]
        return names[min(max(level, 1), names.count) - 1]
    }

    var rank: String { Self.rankName(level) }

    // MARK: - Seri

    /// Bugün ya da dün etkinse seri sürüyor; daha eskiyse kopmuş (0).
    func currentStreak(now: Date = Date()) -> Int {
        guard let last = lastActiveDay else { return 0 }
        return last == Self.day(now) || last == Self.day(now, offset: -1) ? streak : 0
    }

    func isActive(on date: Date = Date()) -> Bool { lastActiveDay == Self.day(date) }

    // MARK: - Görevler

    /// Görev grupları: her gün her gruptan bir görev gelir (kolay, öğrenme, eğlence).
    static let questGroups: [[QuestKind]] = [[.browse, .listen], [.learn, .coach, .review],
                                             [.hunt, .practice, .share]]

    /// Bugünün üç görevi. Tarihten ve kullanıcının tohumundan seçilir; herkeste farklı.
    static func quests(on date: Date = Date(), seed: UInt64) -> [QuestKind] {
        var rng = SplitMix64(seed: seed ^ stableHash(day(date)))
        return questGroups.map { group in group[Int(rng.next() % UInt64(group.count))] }
    }

    func progress(of quest: QuestKind, on date: Date = Date()) -> Int {
        questDay == Self.day(date) ? min(questProgress[quest.rawValue] ?? 0, quest.target) : 0
    }

    func isDone(_ quest: QuestKind, on date: Date = Date()) -> Bool {
        questDay == Self.day(date) && questsDone.contains(quest.rawValue)
    }

    func doneCount(seed: UInt64, on date: Date = Date()) -> Int {
        Self.quests(on: date, seed: seed).filter { isDone($0, on: date) }.count
    }

    func bonusEarned(on date: Date = Date()) -> Bool { questDay == Self.day(date) && bonusDone }

    /// O gün bitirilen ders sayısı.
    func lessonsDone(on date: Date = Date()) -> Int { lessons[Self.day(date)] ?? 0 }

    // MARK: - Olaylar

    /// Bir öğrenme olayını işler; kazanılan XP'yi, biten görevleri ve yeni rozetleri döner.
    /// `premium`: yol haritasının 11–50. günleri yalnızca Premium'da başlar.
    @discardableResult
    mutating func record(_ event: JourneyEvent, seed: UInt64, premium: Bool, now: Date = Date()) -> JourneyUpdate {
        let today = Self.day(now)
        if questDay != today {
            questDay = today
            questProgress = [:]
            questsDone = []
            bonusDone = false
            todayCounts = [:]
        }
        let levelBefore = level
        var update = JourneyUpdate()

        // Aynı şeyi tekrar tekrar yapıp XP toplanmasın: her türün günlük bir ödül sınırı var.
        let count = (todayCounts[event.kind] ?? 0) + 1
        todayCounts[event.kind] = count
        var gained = count <= event.dailyCap ? event.baseXP : 0
        var steps: [QuestKind: Int] = [:]

        switch event {
        case .browse:
            steps[.browse] = 1
        case .listen:
            steps[.listen] = 1
        case .learn(let id):
            if stars.contains(id) {
                gained = 0
            } else {
                stars.append(id)
                if review[id] == nil {
                    review[id] = ReviewCard(box: 1, due: Self.day(now, offset: 1))
                }
            }
            steps[.learn] = 1
        case .review:
            steps[.review] = 1
        case .coach(let score):
            if score >= 70 {
                steps[.coach] = 1
                counters["coach70", default: 0] += 1
            }
        case .hunt:
            steps[.hunt] = 1
            counters["hunt", default: 0] += 1
        case .practice(let correct, let total, _):
            counters["practice", default: 0] += 1
            if total > 0 && correct * 5 >= total * 4 { steps[.practice] = 1 }
            // "Kusursuz" rozeti kısa turlarla (ör. tek soru) kolayca alınmasın.
            if total >= 5 && correct == total { counters["perfect", default: 0] += 1 }
        case .share:
            steps[.share] = 1
            counters["share", default: 0] += 1
        case .lesson:
            lessons[today, default: 0] += 1
            counters["lesson", default: 0] += 1
            if lessons.count > 120 {
                let cutoff = Self.day(now, offset: -120)
                lessons = lessons.filter { $0.key >= cutoff }
            }
        }

        let todays = Self.quests(on: now, seed: seed)
        for quest in todays {
            guard let amount = steps[quest], !questsDone.contains(quest.rawValue) else { continue }
            let value = (questProgress[quest.rawValue] ?? 0) + amount
            questProgress[quest.rawValue] = value
            if value >= quest.target {
                questsDone.append(quest.rawValue)
                gained += QuestKind.reward
                update.quests.append(quest)
            }
        }
        if !bonusDone && todays.allSatisfy({ questsDone.contains($0.rawValue) }) {
            bonusDone = true
            gained += QuestKind.bonus
            update.allQuests = true
            counters["allQuests", default: 0] += 1
        }

        // Yol haritası: gün kendiliğinden başlar, görev ilerler, gün biter (XP olayınkine eklenir).
        gained += advancePath(event, now: now, premium: premium, update: &update)

        if gained > 0 {
            xp += gained
            history[today, default: 0] += gained
            if lastActiveDay != today {
                streak = lastActiveDay == Self.day(now, offset: -1) ? streak + 1 : 1
                lastActiveDay = today
                bestStreak = max(bestStreak, streak)
            }
            trimHistory(now: now)
        }
        update.xp = gained
        update.badges = awardBadges(now: now)
        if level > levelBefore { update.levelUp = level }
        return update
    }

    /// Hak edilip henüz verilmemiş rozetleri verir; yeni verilenleri döner.
    @discardableResult
    mutating func awardBadges(now: Date = Date()) -> [Badge] {
        var earned: [Badge] = []
        for badge in Badge.allCases where badges[badge.rawValue] == nil && badge.isEarned(by: self) {
            badges[badge.rawValue] = now.timeIntervalSince1970
            earned.append(badge)
        }
        return earned
    }

    /// Önceki sürümde "Biliyorum" denen kelimeler gökyüzüne yıldız olarak taşınır.
    mutating func adopt(known: Set<String>, now: Date = Date()) {
        let existing = Set(stars)
        let fresh = known.sorted().filter { !existing.contains($0) }
        guard !fresh.isEmpty else { return }
        stars += fresh
        xp += fresh.count * JourneyEvent.learn("").baseXP
        awardBadges(now: now)
    }

    private mutating func trimHistory(now: Date) {
        guard history.count > 120 else { return }
        let cutoff = Self.day(now, offset: -120)
        history = history.filter { $0.key >= cutoff }
    }

    // MARK: - Aralıklı tekrar

    /// Tekrar sonucu: doğruysa bir üst kutu, yanlışsa 1. kutu.
    mutating func grade(_ id: String, correct: Bool, now: Date = Date()) {
        let box = correct ? min((review[id]?.box ?? 0) + 1, 5) : 1
        review[id] = ReviewCard(box: box, due: Self.day(now, offset: ReviewCard.interval(for: box)))
    }

    /// Tekrar zamanı gelmiş kelimeler, en çok bekleyen önce.
    func dueReviews(now: Date = Date()) -> [String] {
        let today = Self.day(now)
        return review.filter { $0.value.due <= today }
            .sorted { ($0.value.due, $0.key) < ($1.value.due, $1.key) }
            .map(\.key)
    }

    // MARK: - Gün ve kalıcılık

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// Yerel saate göre gün ("yyyy-MM-dd"); offset gün ekler ya da çıkarır.
    static func day(_ date: Date, offset: Int = 0) -> String {
        let shifted = Calendar.current.date(byAdding: .day, value: offset, to: date) ?? date
        return dayFormatter.string(from: shifted)
    }

    /// Süreçten sürece değişmeyen FNV-1a özeti (Swift'in hashValue'su her açılışta değişir).
    static func stableHash(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100_0000_01b3
        }
        return hash
    }

    private static let key = "journey"

    /// Kayıtlı yolculuk; hiç kaydedilmemişse nil.
    static func stored() -> Journey? {
        guard let data = AppSettings.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Journey.self, from: data)
    }

    static func load() -> Journey { stored() ?? Journey() }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            AppSettings.defaults.set(data, forKey: Self.key)
        }
    }
}

extension Journey: Codable {
    private enum CodingKeys: String, CodingKey {
        case xp, streak, bestStreak, lastActiveDay, history, stars, badges
        case questDay, questProgress, questsDone, bonusDone, todayCounts, counters, review, lessons
        case pathDay, pathStarted, pathTasks, pathProgress, pathUnlock, pathLog
    }

    /// Yeni alanlar eklendikçe eski kayıtlar da okunabilsin diye her alan isteğe bağlı.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        xp = try c.decodeIfPresent(Int.self, forKey: .xp) ?? 0
        streak = try c.decodeIfPresent(Int.self, forKey: .streak) ?? 0
        bestStreak = try c.decodeIfPresent(Int.self, forKey: .bestStreak) ?? 0
        lastActiveDay = try c.decodeIfPresent(String.self, forKey: .lastActiveDay)
        history = try c.decodeIfPresent([String: Int].self, forKey: .history) ?? [:]
        stars = try c.decodeIfPresent([String].self, forKey: .stars) ?? []
        badges = try c.decodeIfPresent([String: Double].self, forKey: .badges) ?? [:]
        questDay = try c.decodeIfPresent(String.self, forKey: .questDay) ?? ""
        questProgress = try c.decodeIfPresent([String: Int].self, forKey: .questProgress) ?? [:]
        questsDone = try c.decodeIfPresent([String].self, forKey: .questsDone) ?? []
        bonusDone = try c.decodeIfPresent(Bool.self, forKey: .bonusDone) ?? false
        todayCounts = try c.decodeIfPresent([String: Int].self, forKey: .todayCounts) ?? [:]
        counters = try c.decodeIfPresent([String: Int].self, forKey: .counters) ?? [:]
        review = try c.decodeIfPresent([String: ReviewCard].self, forKey: .review) ?? [:]
        lessons = try c.decodeIfPresent([String: Int].self, forKey: .lessons) ?? [:]
        let storedPathDay = try c.decodeIfPresent(Int.self, forKey: .pathDay) ?? 1
        // Yol 50 gün: eski sürümde (sonsuz yol) 51'i geçen kayıt "tamamlandı"ya (51) çekilir.
        pathDay = min(max(1, storedPathDay), PathPlan.totalDays + 1)
        pathStarted = try c.decodeIfPresent(String.self, forKey: .pathStarted)
        // Tanınmayan görev türü (daha yeni bir sürümden) bütün kaydı bozmasın.
        pathTasks = (try? c.decodeIfPresent([PathTask].self, forKey: .pathTasks)) ?? []
        pathProgress = try c.decodeIfPresent([String: Int].self, forKey: .pathProgress) ?? [:]
        pathUnlock = try c.decodeIfPresent(String.self, forKey: .pathUnlock)
        pathLog = (try? c.decodeIfPresent([String: PathDayRecord].self, forKey: .pathLog)) ?? [:]
        // Yolun dışında kalan gün (sınırlanan ya da eski sürümde başlamış 51+. gün) sürmez. Yeni sürümde
        // 50. gün biten kayıt (51, gün sürmüyor) olduğu gibi kalır: aynı gün bonus görevi açık kalsın.
        if storedPathDay > PathPlan.totalDays + 1 || (pathDay > PathPlan.totalDays && pathStarted != nil) {
            pathStarted = nil
            pathTasks = []
            pathProgress = [:]
        }
    }
}

/// Öğrenme olayları.
enum JourneyEvent {
    case browse
    case listen
    case learn(String)
    case review(correct: Bool)
    case coach(Int)
    case hunt
    /// Pratik turu bitti. `mode`: oyunun ham değeri (PracticeMode.rawValue); ders içi test nil.
    case practice(correct: Int, total: Int, mode: String? = nil)
    case share
    /// Dersler sekmesinde bir ders bitti.
    case lesson

    var kind: String {
        switch self {
        case .browse: return "browse"
        case .listen: return "listen"
        case .learn: return "learn"
        case .review: return "review"
        case .coach: return "coach"
        case .hunt: return "hunt"
        case .practice: return "practice"
        case .share: return "share"
        case .lesson: return "lesson"
        }
    }

    var baseXP: Int {
        switch self {
        case .browse, .listen: return 1
        case .learn: return 5
        case .review(let correct): return correct ? 2 : 1
        case .coach(let score): return score >= 70 ? 5 : 1
        case .hunt, .share: return 10
        case .practice(let correct, _, _): return min(max(correct, 0), 10) * 2
        case .lesson: return 15
        }
    }

    /// Günde en çok kaç kez XP verir (görev ilerlemesi sınırsız).
    var dailyCap: Int {
        switch self {
        case .browse, .listen: return 30
        case .learn: return Int.max
        case .review: return 200
        case .coach, .practice: return 20
        case .hunt: return 10
        case .share: return 3
        case .lesson: return 10
        }
    }
}

/// Bir olayın sonucu: kutlama bildirimleri için.
struct JourneyUpdate {
    var xp = 0
    var quests: [QuestKind] = []
    var allQuests = false
    var badges: [Badge] = []
    var levelUp: Int?
    /// Bu olayla biten yol görevleri.
    var pathTasks: [PathTask] = []
    /// Bu olayla biten plan günü.
    var pathDayDone: Int?
    /// Biten gün sandık günüydü (her 7. gün).
    var pathChest = false
    /// Biten gün yolun son günüydü (50.); yol tamamlandı.
    var pathFinale = false
}

/// Günlük görev türleri.
enum QuestKind: String, CaseIterable, Codable {
    case browse
    case listen
    case learn
    case review
    case coach
    case hunt
    case practice
    case share

    static let reward = 20
    static let bonus = 30

    var target: Int {
        switch self {
        case .browse: return 5
        case .listen: return 3
        case .learn: return 3
        case .review: return 5
        case .coach, .hunt, .practice, .share: return 1
        }
    }

    var title: String {
        switch self {
        case .browse: return String(localized: "5 kelimeye göz at")
        case .listen: return String(localized: "3 kelimenin okunuşunu dinle")
        case .learn: return String(localized: "3 kelimeyi “Biliyorum” diye işaretle")
        case .review: return String(localized: "5 kelimeyi tekrar et")
        case .coach: return String(localized: "Telaffuz koçundan 70+ puan al")
        case .hunt: return String(localized: "Kamerayla bir nesne avla")
        case .practice: return String(localized: "Bir pratik turunu %\(80) ile bitir")
        case .share: return String(localized: "Bir kart paylaş")
        }
    }

    var symbol: String {
        switch self {
        case .browse: return "arrow.right.circle.fill"
        case .listen: return "speaker.wave.2.fill"
        case .learn: return "checkmark.seal.fill"
        case .review: return "arrow.triangle.2.circlepath"
        case .coach: return "mic.fill"
        case .hunt: return "camera.viewfinder"
        case .practice: return "gamecontroller.fill"
        case .share: return "square.and.arrow.up.fill"
        }
    }
}

/// Rozetler.
enum Badge: String, CaseIterable, Identifiable {
    case firstStar
    case constellation
    case cluster
    case hundred
    case galaxy
    case streak3
    case streak7
    case streak30
    case questMaster
    case hunter
    case nightingale
    case ambassador
    case athlete
    case flawless
    case polyglot
    // Yeni rozetler hep sona eklenir (ham değerler kayıtlarda anahtar).
    case pathWeek
    case pathMonth
    case pathComplete

    var id: String { rawValue }

    var title: String {
        switch self {
        case .firstStar: return String(localized: "İlk yıldız")
        case .constellation: return String(localized: "Takımyıldız")
        case .cluster: return String(localized: "Yıldız kümesi")
        case .hundred: return String(localized: "Yüz yıldız")
        case .galaxy: return String(localized: "Galaksi")
        case .streak3: return String(localized: "Isınma turu")
        case .streak7: return String(localized: "Bir hafta")
        case .streak30: return String(localized: "Ay ışığı")
        case .questMaster: return String(localized: "Görev ustası")
        case .hunter: return String(localized: "Avcı")
        case .nightingale: return String(localized: "Bülbül")
        case .ambassador: return String(localized: "Elçi")
        case .athlete: return String(localized: "Antrenman")
        case .flawless: return String(localized: "Kusursuz")
        case .polyglot: return String(localized: "Poliglot")
        case .pathWeek: return String(localized: "Yolcu")
        case .pathMonth: return String(localized: "Uzun yol")
        case .pathComplete: return String(localized: "Yolun sonu")
        }
    }

    var detail: String {
        switch self {
        case .firstStar: return String(localized: "İlk kelimeni öğrendin")
        case .constellation: return String(localized: "10 kelime öğrendin")
        case .cluster: return String(localized: "50 kelime öğrendin")
        case .hundred: return String(localized: "100 kelime öğrendin")
        case .galaxy: return String(localized: "500 kelime öğrendin")
        case .streak3: return String(localized: "3 gün üst üste")
        case .streak7: return String(localized: "7 gün üst üste")
        case .streak30: return String(localized: "30 gün üst üste")
        case .questMaster: return String(localized: "Bir günün bütün görevlerini bitirdin")
        case .hunter: return String(localized: "Kamerayla 10 nesne avladın")
        case .nightingale: return String(localized: "10 kez 70+ telaffuz puanı")
        case .ambassador: return String(localized: "3 kelime kartı paylaştın")
        case .athlete: return String(localized: "10 pratik turu bitirdin")
        case .flawless: return String(localized: "Bir pratik turunda hepsini bildin")
        case .polyglot: return String(localized: "İki ayrı dilde kelime öğrendin")
        case .pathWeek: return String(localized: "Yol haritasında 7 gün bitirdin")
        case .pathMonth: return String(localized: "Yol haritasında 30 gün bitirdin")
        case .pathComplete: return String(localized: "Yol haritasının 50 gününü bitirdin")
        }
    }

    var symbol: String {
        switch self {
        case .firstStar: return "star.fill"
        case .constellation: return "sparkles"
        case .cluster: return "moon.stars.fill"
        case .hundred: return "star.circle.fill"
        case .galaxy: return "hurricane"
        case .streak3: return "flame.fill"
        case .streak7: return "calendar"
        case .streak30: return "moon.fill"
        case .questMaster: return "checklist"
        case .hunter: return "camera.viewfinder"
        case .nightingale: return "bird.fill"
        case .ambassador: return "paperplane.fill"
        case .athlete: return "figure.run"
        case .flawless: return "crown.fill"
        case .polyglot: return "globe.europe.africa.fill"
        case .pathWeek: return "map.fill"
        case .pathMonth: return "flag.checkered"
        case .pathComplete: return "trophy.fill"
        }
    }

    func isEarned(by j: Journey) -> Bool {
        switch self {
        case .firstStar: return j.stars.count >= 1
        case .constellation: return j.stars.count >= 10
        case .cluster: return j.stars.count >= 50
        case .hundred: return j.stars.count >= 100
        case .galaxy: return j.stars.count >= 500
        case .streak3: return j.bestStreak >= 3
        case .streak7: return j.bestStreak >= 7
        case .streak30: return j.bestStreak >= 30
        case .questMaster: return (j.counters["allQuests"] ?? 0) >= 1
        case .hunter: return (j.counters["hunt"] ?? 0) >= 10
        case .nightingale: return (j.counters["coach70"] ?? 0) >= 10
        case .ambassador: return (j.counters["share"] ?? 0) >= 3
        case .athlete: return (j.counters["practice"] ?? 0) >= 10
        case .flawless: return (j.counters["perfect"] ?? 0) >= 1
        case .polyglot: return Set(j.stars.map(Self.language(of:))).count >= 2
        case .pathWeek: return (j.counters["pathDays"] ?? 0) >= 7
        case .pathMonth: return (j.counters["pathDays"] ?? 0) >= 30
        case .pathComplete: return j.pathLog[String(PathPlan.totalDays)] != nil
        }
    }

    /// Kelime kimliğinin dili: "es:d0001" → es; eski biçim ("daily:resilient") İngilizce.
    static func language(of id: String) -> String {
        let prefix = id.split(separator: ":").first.map(String.init) ?? ""
        return Language(rawValue: prefix)?.rawValue ?? "en"
    }
}

/// Aralıklı tekrar kartı (Leitner): kutu 1–5; doğru cevapta bir üst kutu, yanlışta 1. kutu.
struct ReviewCard: Codable, Equatable {
    var box: Int
    /// Sıradaki tekrar günü ("yyyy-MM-dd").
    var due: String

    /// Kutuya göre bekleme: 1, 2, 4, 8, 16 gün.
    static func interval(for box: Int) -> Int { 1 << (min(max(box, 1), 5) - 1) }
}
