import Foundation

/// Uygulama ile widget arasında App Group üzerinden paylaşılan ayarlar.
struct AppSettings: Equatable {
    var onboarded: Bool = false
    var level: Level = .intermediate
    var topics: Set<Topic> = [.daily]
    var intervalMinutes: Int = 30
    var seed: UInt64 = 0
    var known: Set<String> = []

    static let intervalOptions = [15, 30, 60, 120, 240]

    /// Seçili kategoriler, sabit sırada.
    var orderedTopics: [Topic] { Topic.allCases.filter { topics.contains($0) } }

    // MARK: - Kalıcılık

    static var defaults: UserDefaults {
        if let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String,
           !group.isEmpty,
           let shared = UserDefaults(suiteName: group) {
            return shared
        }
        return .standard
    }

    private enum Key {
        static let onboarded = "onboarded"
        static let level = "level"
        static let topics = "topics"
        static let interval = "intervalMinutes"
        static let seed = "seed"
        static let known = "known"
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
    }

    // MARK: - Zaman dilimi

    /// Verilen anın hangi kelime dilimine düştüğü. Widget ve uygulama aynı kelimeyi gösterir.
    func slot(at date: Date = Date()) -> Int {
        let length = Double(max(intervalMinutes, 1) * 60)
        return Int(date.timeIntervalSince1970 / length)
    }

    func slotStart(_ slot: Int) -> Date {
        Date(timeIntervalSince1970: Double(slot) * Double(max(intervalMinutes, 1) * 60))
    }
}
