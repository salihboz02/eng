import Foundation

// MARK: - Yol haritası (İlerleme sekmesi)

/// Yol haritasındaki görev türleri. Oyunların ham değerleri `PracticeMode` ile aynıdır (quiz, listen,
/// blank, letters, match): pratik olayının `mode`'u görevle bu adla eşleşir.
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

    /// Pratik oyunu olan görevler (pratik olayının `mode`'u bunlardan biri olmalı).
    static let games: Set<PathTaskKind> = [.quiz, .listen, .blank, .letters, .match]

    func title(target: Int) -> String {
        let count = target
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

/// Plan günlerinin şablonu ve ödülleri. Şablon 7 günde bir döner; her 7. gün sandık.
enum PathPlan {
    static let taskXP = 10, dayXP = 20, chestXP = 50
    /// "Tekrar" görevinin hedefi (cevap sayısı).
    static let reviewTarget = 5
    /// Tekrar zamanı gelmiş kelime bundan azsa "tekrar" görevi hızlı teste dönüşür.
    static let minimumDue = 3
    /// Yolda gösterilen biten ve kilitli gün sayıları.
    static let shownDone = 4, shownLocked = 6

    static func template(for planDay: Int) -> [PathTask] {
        let lesson = PathTask(kind: .lesson, target: 1, bonus: false)
        let review = PathTask(kind: .review, target: reviewTarget, bonus: false)
        func game(_ kind: PathTaskKind) -> PathTask { PathTask(kind: kind, target: 1, bonus: false) }
        switch (max(planDay, 1) - 1) % 7 {
        case 0: return [lesson, game(.letters)]
        case 1: return [lesson, game(.quiz)]
        case 2: return [review, game(.listen)]
        case 3: return [lesson, game(.match)]
        case 4: return [lesson, game(.blank), PathTask(kind: .coach, target: 1, bonus: true)]
        case 5: return [review, game(.letters), PathTask(kind: .hunt, target: 1, bonus: true)]
        default: return [lesson, game(.match), game(.quiz)]
        }
    }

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
}

// MARK: - Motor

extension Journey {
    /// Bir plan günü sürüyor mu?
    var isPathDayActive: Bool { pathStarted != nil }

    /// Şimdi yeni plan günü başlayabilir mi? (Ücretsiz kural: takvim gününde en çok bir yeni gün.)
    func canStartPathDay(now: Date = Date()) -> Bool {
        guard pathStarted == nil else { return false }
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
    /// (Premium "Hemen devam et"; çağıran Premium'u denetler). Başladıysa true.
    @discardableResult
    mutating func startPathDay(now: Date = Date(), force: Bool = false) -> Bool {
        guard pathStarted == nil, force || canStartPathDay(now: now) else { return false }
        pathStarted = Self.day(now)
        pathProgress = [:]
        pathTasks = PathPlan.resolve(PathPlan.template(for: pathDay), dueCount: dueReviews(now: now).count)
        return true
    }

    /// `record` içinden çağrılır: gün başlamamışsa ve açılma günü geldiyse başlatır, olayın ilerlettiği
    /// görevi işler, günü bitirir. Kazanılan yol XP'sini döner (olayın XP'sine eklenir).
    mutating func advancePath(_ event: JourneyEvent, now: Date, update: inout JourneyUpdate) -> Int {
        if pathStarted == nil && canStartPathDay(now: now) {
            startPathDay(now: now)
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

    /// Günü bitirir: yıldızlar, kayıt, sıradaki gün (açılışı yarın), gün ve sandık XP'si.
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
        return gained
    }
}
