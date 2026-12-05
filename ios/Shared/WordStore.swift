import Foundation

/// Kelime listelerini paket içindeki JSON dosyalarından okur ve sıradaki kelimeyi seçer.
final class WordStore {
    static let shared = WordStore()

    private var cache: [Topic: [Word]] = [:]
    private var index: [String: Word]?
    private let lock = NSLock()

    /// Tüm kategorilerde kelimeyi arar (büyük/küçük harf duyarsız).
    func lookup(_ text: String) -> Word? {
        let key = text.lowercased()
        lock.lock()
        let ready = index
        lock.unlock()
        if let ready { return ready[key] }

        var built: [String: Word] = [:]
        for topic in Topic.allCases {
            for word in words(in: topic) where built[word.text.lowercased()] == nil {
                built[word.text.lowercased()] = word
            }
        }
        lock.lock()
        index = built
        lock.unlock()
        return built[key]
    }

    func words(in topic: Topic) -> [Word] {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[topic] { return cached }
        let loaded = Self.load(topic)
        cache[topic] = loaded
        return loaded
    }

    func count(in topic: Topic, level: Level) -> Int {
        words(in: topic).filter { $0.level == level }.count
    }

    /// Seçili kategori ve seviyedeki, henüz "biliyorum" denmemiş kelimeler.
    func pool(for settings: AppSettings) -> [Word] {
        let topics = settings.orderedTopics.isEmpty ? [.daily] : settings.orderedTopics
        let all = topics.flatMap { words(in: $0) }.filter { $0.level == settings.level }
        let fresh = all.filter { !settings.known.contains($0.id) }
        return fresh.isEmpty ? all : fresh
    }

    /// n. sıradaki kelime. Havuz her turda farklı karıştırılır; bir tur bitmeden tekrar yok.
    func word(at index: Int, settings: AppSettings) -> Word? {
        let pool = pool(for: settings)
        guard !pool.isEmpty else { return nil }
        let n = max(index, 0)
        let round = n / pool.count
        var rng = SplitMix64(seed: settings.seed &+ UInt64(round) &* 0x9E37_79B9_7F4A_7C15)
        let order = Array(pool.indices).shuffled(using: &rng)
        return pool[order[n % pool.count]]
    }

    private static func load(_ topic: Topic) -> [Word] {
        guard let url = Bundle.main.url(forResource: topic.rawValue, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let records = try? JSONDecoder().decode([WordRecord].self, from: data)
        else { return [] }
        return records.compactMap { r in
            guard let level = Level(rawValue: r.l) else { return nil }
            return Word(text: r.w, level: level, pos: r.p, meaning: r.t, example: r.e, topic: topic)
        }
    }
}

/// Tohumlu, tekrarlanabilir rastgele sayı üreteci.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
