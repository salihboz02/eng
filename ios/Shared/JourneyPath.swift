import Foundation

// MARK: - Yol haritası (İlerleme sekmesi)

/// Yol haritasındaki görev türleri. Oyunların ham değerleri `PracticeMode` ile aynıdır (quiz, listen,
/// blank, letters, match, truefalse, dictation, rain, memory): pratik olayının `mode`'u görevle bu adla
/// eşleşir. Ham değerler kayıtlarda (pathTasks) durur: değiştirilmez, yeni türler sona eklenir.
enum PathTaskKind: String, Codable, CaseIterable {
    case lesson
    case review
    case quiz
    case listen
    case blank
    case letters
    case match
    case coach
    case hunt
    case trueFalse = "truefalse"
    case dictation
    case rain
    case memory

    /// Pratik oyunu olan görevler (pratik olayının `mode`'u bunlardan biri olmalı).
    static let games: Set<PathTaskKind> = [.quiz, .listen, .blank, .letters, .match,
                                           .trueFalse, .dictation, .rain, .memory]

    /// Oyunun kısa adı (birden çok turlu görevin başlığında); oyun olmayan görevlerde nil.
    var gameName: String? {
        switch self {
        case .quiz: return String(localized: "Hızlı test")
        case .listen: return String(localized: "Dinle ve bul")
        case .blank: return String(localized: "Boşluk doldur")
        case .letters: return String(localized: "Harfleri diz")
        case .match: return String(localized: "Eşleştir")
        case .trueFalse: return String(localized: "Doğru mu, yanlış mı?")
        case .dictation: return String(localized: "Dikte")
        case .rain: return String(localized: "Kelime yağmuru")
        case .memory: return String(localized: "Hafıza kartları")
        case .lesson, .review, .coach, .hunt: return nil
        }
    }

    func title(target: Int) -> String {
        let count = target
        // Birden çok turlu oyun görevi: "Eşleştir · 2 tur".
        if count >= 2, let title = gameName {
            return String(localized: "\(title) · \(count) tur")
        }
        switch self {
        case .lesson: return String(localized: "Günün dersini bitir")
        case .review: return String(localized: "\(count) kelimeyi tekrar et")
        case .quiz: return String(localized: "Bir hızlı test çöz")
        case .listen: return String(localized: "Dinleyip kelimeleri bul")
        case .blank: return String(localized: "Cümlelerdeki boşlukları doldur")
        case .letters: return String(localized: "Harflerden kelime kur")
        case .match: return String(localized: "Kelimeleri anlamlarıyla eşleştir")
        case .coach: return String(localized: "Telaffuz koçundan 70+ puan al")
        case .hunt: return String(localized: "Kamerayla bir nesne avla")
        case .trueFalse: return String(localized: "Bir doğru mu, yanlış mı turu oyna")
        case .dictation: return String(localized: "Dinleyip kelimeleri yaz")
        case .rain: return String(localized: "Kelime yağmurunda doğruları yakala")
        case .memory: return String(localized: "Hafıza kartlarını eşleştir")
        }
    }

    var symbol: String {
        switch self {
        case .lesson: return "book.fill"
        case .review: return "arrow.triangle.2.circlepath"
        case .quiz: return "bolt.fill"
        case .listen: return "ear.fill"
        case .blank: return "pencil.line"
        case .letters: return "textformat.abc"
        case .match: return "square.grid.2x2.fill"
        case .coach: return "mic.fill"
        case .hunt: return "camera.viewfinder"
        case .trueFalse: return "checkmark.circle.fill"
        case .dictation: return "keyboard"
        case .rain: return "cloud.rain.fill"
        case .memory: return "rectangle.on.rectangle.angled"
        }
    }
}

/// Bir plan gününün görevi. `bonus` görev günü bitirmek için gerekmez; yapılırsa +1 yıldız.
struct PathTask: Codable, Hashable {
    var kind: PathTaskKind
    var target: Int
    var bonus: Bool

    var title: String { kind.title(target: target) }
}

/// Biten bir plan günü: bittiği takvim günü ("yyyy-MM-dd") ve kazanılan yıldız (1–3).
struct PathDayRecord: Codable, Equatable {
    var day: String
    var stars: Int
}

/// Plan günlerinin şablonu ve ödülleri. Yol 50 gündür: 1–10 ücretsiz, 11–50 Premium; her 7. gün sandık,
/// 50. gün final. 50. gün bitince yol tamamlanır (`pathDay == totalDays + 1`).
enum PathPlan {
    static let taskXP = 10, dayXP = 20, chestXP = 50
    /// Son günün (50.) ek ödülü.
    static let finaleXP = 100
    /// Yolun gün sayısı ve ücretsiz gün sayısı.
    static let totalDays = 50, freeDays = 10
    /// "Tekrar" görevinin varsayılan hedefi (cevap sayısı).
    static let reviewTarget = 5
    /// Tekrar zamanı gelmiş kelime bundan azsa "tekrar" görevi hızlı teste dönüşür.
    static let minimumDue = 3
    /// Yolda gösterilen biten ve kilitli gün sayıları.
    static let shownDone = 4, shownLocked = 6

    /// Bu gün Premium'a mı özel? (11–50)
    static func isPremiumDay(_ planDay: Int) -> Bool { planDay > freeDays }

    /// Yolun son günü mü?
    static func isFinale(_ planDay: Int) -> Bool { planDay == totalDays }

    /// Günün görevleri (çözülmemiş). Yolun dışındaki günlerde boş.
    static func template(for planDay: Int) -> [PathTask] {
        guard planDay >= 1, planDay <= table.count else { return [] }
        return table[planDay - 1]
    }

    /// 50 günün görevleri (sıra: gün 1, 2…). Değişirse yalnızca henüz başlamamış günler etkilenir;
    /// süren günün görevleri kayıtta (pathTasks) durur.
    private static let table: [[PathTask]] = {
        // Kısaltmalar: l ders, g(oyun, tur) oyun görevi, r(n) n cevaplık tekrar, bonus(tür) bonus görev.
        let l = PathTask(kind: .lesson, target: 1, bonus: false)
        func g(_ kind: PathTaskKind, _ rounds: Int = 1) -> PathTask {
            PathTask(kind: kind, target: rounds, bonus: false)
        }
        func r(_ answers: Int) -> PathTask { PathTask(kind: .review, target: answers, bonus: false) }
        func bonus(_ kind: PathTaskKind) -> PathTask { PathTask(kind: kind, target: 1, bonus: true) }
        let days: [[PathTask]] = [
            // 1–10 (ücretsiz)
            [l, g(.quiz)],
            [l, g(.letters)],
            [r(5), g(.listen)],
            [l, g(.match), bonus(.coach)],
            [l, g(.trueFalse)],
            [r(5), g(.blank), bonus(.hunt)],
            [l, g(.memory), g(.quiz)],
            [l, g(.dictation)],
            [r(5), g(.rain), bonus(.coach)],
            [l, g(.trueFalse), g(.match), bonus(.hunt)],
            // 11–20
            [l, g(.letters), g(.listen)],
            [l, g(.dictation), g(.quiz), bonus(.coach)],
            [r(8), g(.memory), g(.blank)],
            [l, g(.rain), g(.match), bonus(.hunt)],
            [l, g(.trueFalse), g(.letters)],
            [r(8), g(.listen), g(.dictation), bonus(.coach)],
            [l, g(.blank), g(.memory)],
            [l, g(.quiz), g(.rain), bonus(.hunt)],
            [r(8), g(.match), g(.trueFalse)],
            [l, g(.dictation), g(.letters), bonus(.coach)],
            // 21–35
            [l, g(.memory), g(.listen), bonus(.hunt)],
            [l, g(.trueFalse, 2), g(.blank)],
            [r(10), g(.rain), g(.letters), bonus(.coach)],
            [l, g(.dictation), g(.match, 2)],
            [l, g(.quiz, 2), g(.memory), bonus(.hunt)],
            [r(10), g(.listen), g(.dictation)],
            [l, g(.blank, 2), g(.rain), bonus(.coach)],
            [l, g(.trueFalse, 2), g(.memory), bonus(.hunt)],
            [l, g(.letters, 2), g(.dictation)],
            [r(10), g(.match), g(.rain, 2), bonus(.coach)],
            [l, g(.quiz), g(.listen, 2)],
            [l, g(.dictation, 2), g(.blank), bonus(.hunt)],
            [r(10), g(.memory, 2), g(.trueFalse)],
            [l, g(.rain), g(.letters), bonus(.coach)],
            [l, g(.match, 2), g(.dictation, 2), bonus(.hunt)],
            // 36–50
            [l, r(12), g(.trueFalse), g(.listen)],
            [l, g(.dictation), g(.memory), g(.quiz), bonus(.coach)],
            [r(12), g(.rain, 2), g(.blank), g(.letters)],
            [l, g(.match), g(.trueFalse, 2), g(.dictation), bonus(.hunt)],
            [l, g(.listen), g(.memory), g(.rain), bonus(.coach)],
            [r(12), g(.quiz, 2), g(.letters), g(.blank)],
            [l, g(.dictation, 2), g(.match), g(.trueFalse), bonus(.hunt)],
            [l, g(.rain, 2), g(.listen), g(.memory)],
            [r(15), g(.blank), g(.dictation), g(.quiz), bonus(.coach)],
            [l, g(.letters, 2), g(.trueFalse), g(.rain), bonus(.hunt)],
            [l, g(.memory, 2), g(.match), g(.listen)],
            [r(15), g(.dictation, 2), g(.quiz), g(.blank), bonus(.coach)],
            [l, g(.trueFalse, 2), g(.rain), g(.letters), bonus(.hunt)],
            [l, g(.memory), g(.match, 2), g(.dictation)],
            [l, r(15), g(.trueFalse, 2), g(.rain), g(.memory), bonus(.coach), bonus(.hunt)],
        ]
        assert(days.count == PathPlan.totalDays)
        return days
    }()

    static func isChest(_ planDay: Int) -> Bool { planDay > 0 && planDay % 7 == 0 }

    /// Gün başlarken görevler çözülür: tekrar zamanı gelmiş kelime azsa "tekrar" → hızlı test.
    static func resolve(_ tasks: [PathTask], dueCount: Int) -> [PathTask] {
        guard dueCount < minimumDue else { return tasks }
        return tasks.map { task in
            task.kind == .review ? PathTask(kind: .quiz, target: 1, bonus: task.bonus) : task
        }
    }
}

/// Biten plan günü için kutlama ekranının bilgileri (AppModel yayınlar, PathView gösterir).
struct PathCelebration: Identifiable, Equatable {
    let id = UUID()
    let day: Int
    let stars: Int
    let xp: Int
    let chest: Bool
    /// Yolun son günü (50.) bitti.
    let finale: Bool
}

// MARK: - Motor

extension Journey {
    /// Bir plan günü sürüyor mu?
    var isPathDayActive: Bool { pathStarted != nil }

    /// 50 günün hepsi bitti mi?
    var pathFinished: Bool { pathDay > PathPlan.totalDays }

    /// Sıradaki gün Premium'a özel olduğu için başlayamıyor mu? (Ücretsiz, gün sürmüyor, 11–50. gün.)
    /// Süren gün Premium bitse de bitirilebilir; yalnızca yeni günün başlaması engellenir.
    func pathLockedByPremium(premium: Bool) -> Bool {
        !premium && pathStarted == nil && !pathFinished && PathPlan.isPremiumDay(pathDay)
    }

    /// Şimdi yeni plan günü başlayabilir mi? (Yol bitmemiş; 11. günden sonrası Premium; takvim gününde
    /// en çok bir yeni gün.)
    func canStartPathDay(now: Date, premium: Bool) -> Bool {
        guard pathStarted == nil, !pathFinished, !pathLockedByPremium(premium: premium) else { return false }
        guard let unlock = pathUnlock else { return true }
        return unlock <= Self.day(now)
    }

    /// Görevin ilerlemesi (hedefle sınırlı).
    func pathTaskProgress(_ index: Int) -> Int {
        guard pathTasks.indices.contains(index) else { return 0 }
        return min(pathProgress[String(index)] ?? 0, pathTasks[index].target)
    }

    func isPathTaskDone(_ index: Int) -> Bool {
        guard pathTasks.indices.contains(index) else { return false }
        return (pathProgress[String(index)] ?? 0) >= pathTasks[index].target
    }

    /// Biten görev sayısı (bonus dahil).
    var pathTasksDone: Int { pathTasks.indices.filter { isPathTaskDone($0) }.count }

    /// Gerekli görevlerin hepsi bitti mi?
    var pathRequiredDone: Bool {
        pathTasks.indices.filter { !pathTasks[$0].bonus }.allSatisfy { isPathTaskDone($0) }
    }

    /// Biten plan gününün kaydı.
    func pathRecord(for planDay: Int) -> PathDayRecord? { pathLog[String(planDay)] }

    /// Bugün biten son günün bonus görevi hâlâ yapılabilir mi? (Sıradaki gün henüz başlamadı.)
    func pathBonusOpen(now: Date = Date()) -> Bool {
        pathStarted == nil && !pathTasks.isEmpty && pathDay > 1
            && pathLog[String(pathDay - 1)]?.day == Self.day(now)
    }

    /// Yolda kazanılan yıldızların toplamı.
    var pathStarsTotal: Int { pathLog.values.reduce(0) { $0 + $1.stars } }

    /// Sıradaki plan gününü başlatır ve görevlerini çözüp kaydeder. `force`: bekleme yok sayılır
    /// (Premium "Hemen devam et"; çağıran Premium'u denetler). `force` yol sonunu ve Premium kilidini
    /// aşmaz. Başladıysa true.
    @discardableResult
    mutating func startPathDay(now: Date, force: Bool, premium: Bool) -> Bool {
        guard pathStarted == nil, !pathFinished, !pathLockedByPremium(premium: premium),
              force || canStartPathDay(now: now, premium: premium) else { return false }
        pathStarted = Self.day(now)
        pathProgress = [:]
        pathTasks = PathPlan.resolve(PathPlan.template(for: pathDay), dueCount: dueReviews(now: now).count)
        return true
    }

    /// `record` içinden çağrılır: gün başlamamışsa ve açılma günü geldiyse başlatır, olayın ilerlettiği
    /// görevi işler, günü bitirir. Kazanılan yol XP'sini döner (olayın XP'sine eklenir).
    mutating func advancePath(_ event: JourneyEvent, now: Date, premium: Bool, update: inout JourneyUpdate) -> Int {
        if pathStarted == nil && canStartPathDay(now: now, premium: premium) {
            startPathDay(now: now, force: false, premium: premium)
        }
        let active = pathStarted != nil
        let bonusOnly = !active && pathBonusOpen(now: now)
        guard active || bonusOnly else { return 0 }

        // Ortalama başarı (yıldız için): gün sürerken pratik ve tekrar cevapları.
        if active {
            switch event {
            case .practice(let correct, let total, _) where total > 0:
                pathProgress["right", default: 0] += max(0, min(correct, total))
                pathProgress["asked", default: 0] += total
            case .review(let correct):
                pathProgress["right", default: 0] += correct ? 1 : 0
                pathProgress["asked", default: 0] += 1
            default:
                break
            }
        }

        guard let kind = Self.pathKind(of: event) else { return 0 }
        var gained = 0
        // Olay, türü eşleşen ilk bitmemiş görevi bir adım ilerletir.
        for index in pathTasks.indices where pathTasks[index].kind == kind && !isPathTaskDone(index) {
            if bonusOnly && !pathTasks[index].bonus { continue }
            let key = String(index)
            let value = (pathProgress[key] ?? 0) + 1
            pathProgress[key] = value
            if value >= pathTasks[index].target {
                gained += PathPlan.taskXP
                update.pathTasks.append(pathTasks[index])
                if bonusOnly, var record = pathLog[String(pathDay - 1)] {
                    // Gün bittikten sonra aynı gün yapılan bonus: o günün yıldızı artar.
                    record.stars = min(3, record.stars + 1)
                    pathLog[String(pathDay - 1)] = record
                }
            }
            break
        }
        if active && pathRequiredDone {
            gained += finishPathDay(now: now, update: &update)
        }
        return gained
    }

    /// Olayın ilerlettiği görev türü.
    private static func pathKind(of event: JourneyEvent) -> PathTaskKind? {
        switch event {
        case .lesson:
            return .lesson
        case .review:
            return .review
        case .practice(_, let total, let mode):
            guard total > 0, let mode, let kind = PathTaskKind(rawValue: mode),
                  PathTaskKind.games.contains(kind) else { return nil }
            return kind
        case .coach(let score):
            return score >= 70 ? .coach : nil
        case .hunt:
            return .hunt
        default:
            return nil
        }
    }

    /// Günü bitirir: yıldızlar, kayıt, sıradaki gün (açılışı yarın), gün, sandık ve final XP'si.
    private mutating func finishPathDay(now: Date, update: inout JourneyUpdate) -> Int {
        let planDay = pathDay
        let asked = pathProgress["asked"] ?? 0
        let right = pathProgress["right"] ?? 0
        var stars = 1
        if asked == 0 || right * 5 >= asked * 4 { stars += 1 }
        if pathTasks.indices.contains(where: { pathTasks[$0].bonus && isPathTaskDone($0) }) { stars += 1 }
        pathLog[String(planDay)] = PathDayRecord(day: Self.day(now), stars: stars)
        if pathLog.count > 400 {
            let cutoff = planDay - 365
            pathLog = pathLog.filter { (Int($0.key) ?? 0) > cutoff }
        }
        counters["pathDays", default: 0] += 1
        pathDay = planDay + 1
        pathStarted = nil
        pathUnlock = Self.day(now, offset: 1)
        update.pathDayDone = planDay
        var gained = PathPlan.dayXP
        if PathPlan.isChest(planDay) {
            gained += PathPlan.chestXP
            update.pathChest = true
        }
        if PathPlan.isFinale(planDay) {
            gained += PathPlan.finaleXP
            update.pathFinale = true
        }
        return gained
    }
}
