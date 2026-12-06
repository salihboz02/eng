import Foundation

/// Kelime listelerini paket içindeki JSON dosyalarından okur ve sıradaki kelimeyi seçer.
///
/// İki kaynak var:
/// - İngilizce → Türkçe: ilk sürümün zengin listesi, `<kategori>.json` (7 kategori).
/// - Diğer bütün dil çiftleri: çok dilli sözlük. `lang-concepts.json` kavramları
///   (kimlik, kategori, seviye, tür), `lang-<dil>.json` her dildeki karşılıkları tutar.
final class WordStore {
    static let shared = WordStore()

    private var cache: [Topic: [Word]] = [:]
    private var pairCache: [LanguagePair: [Word]] = [:]
    private var rowsCache: [Language: [String: [String]]] = [:]
    private var conceptsCache: [ConceptRecord]?
    private var englishIndex: [String: String]?
    private var index: [String: Word]?
    private let lock = NSRecursiveLock()

    // MARK: - Diller

    /// Sözlük dosyası pakette olan diller (bir kez bakılır).
    private static let bundledLanguages: Set<Language> = Set(Language.allCases.filter {
        Bundle.main.url(forResource: "lang-\($0.rawValue)", withExtension: "json") != nil
    })

    private static let hasConcepts =
        Bundle.main.url(forResource: "lang-concepts", withExtension: "json") != nil

    /// Dilin sözlük dosyası pakette var mı?
    static func hasLanguageFile(_ language: Language) -> Bool { bundledLanguages.contains(language) }

    /// Bu çift seçilebilir mi? (İngilizce–Türkçe her zaman; diğerleri iki dilin dosyası varsa.)
    func isAvailable(_ pair: LanguagePair) -> Bool {
        if pair.isClassic { return true }
        guard pair.native != pair.target, Self.hasConcepts else { return false }
        return Self.hasLanguageFile(pair.native) && Self.hasLanguageFile(pair.target)
    }

    /// Ana dil olarak seçilebilecek diller.
    func nativeLanguages() -> [Language] {
        Language.allCases.filter { language in
            language == .tr || Language.allCases.contains { isAvailable(LanguagePair(native: language, target: $0)) }
        }
    }

    /// Bu ana dille öğrenilebilecek diller.
    func targetLanguages(for native: Language) -> [Language] {
        Language.allCases.filter { isAvailable(LanguagePair(native: native, target: $0)) }
    }

    /// Gerçekte kullanılan çift: seçilen çiftin sözlüğü pakette yoksa İngilizce–Türkçe.
    func effectivePair(_ settings: AppSettings) -> LanguagePair {
        isAvailable(settings.pair) ? settings.pair : .classic
    }

    /// Çiftte kelimesi olan kategoriler, sabit sırada.
    func topics(for pair: LanguagePair) -> [Topic] {
        if pair.isClassic { return Topic.allCases }
        let present = Set(concepts().compactMap { Topic(rawValue: $0.c) })
        return Topic.allCases.filter { present.contains($0) }
    }

    // MARK: - Kelimeler

    /// İngilizce–Türkçe listesinde kelimeyi arar (büyük/küçük harf duyarsız).
    func lookup(_ text: String) -> Word? {
        let key = text.lowercased()
        lock.lock()
        defer { lock.unlock() }
        if let index { return index[key] }
        var built: [String: Word] = [:]
        for topic in Topic.allCases {
            for word in words(in: topic) where built[word.text.lowercased()] == nil {
                built[word.text.lowercased()] = word
            }
        }
        index = built
        return built[key]
    }

    /// Kameranın verdiği İngilizce etiketin seçili çiftteki karşılığı.
    func hunt(_ english: String, pair: LanguagePair) -> Word? {
        if pair.isClassic { return lookup(english) }
        let key = english.lowercased()
        lock.lock()
        defer { lock.unlock() }
        if englishIndex == nil {
            var built: [String: String] = [:]
            for (id, row) in rows(for: .en) {
                guard let word = row.first?.lowercased(), !word.isEmpty else { continue }
                for variant in [word] + Language.en.articles.compactMap({ word.hasPrefix($0) ? String(word.dropFirst($0.count)) : nil })
                where built[variant] == nil {
                    built[variant] = id
                }
            }
            englishIndex = built
        }
        guard let id = englishIndex?[key] else { return nil }
        return words(for: pair).first { $0.conceptID == id }
    }

    /// İngilizce–Türkçe listesinde bir kategorinin kelimeleri.
    func words(in topic: Topic) -> [Word] {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[topic] { return cached }
        let loaded = Self.load(topic)
        cache[topic] = loaded
        return loaded
    }

    /// Bir çiftte bir kategorinin kelimeleri.
    func words(in topic: Topic, pair: LanguagePair) -> [Word] {
        pair.isClassic ? words(in: topic) : words(for: pair).filter { $0.topic == topic }
    }

    func count(in topic: Topic, level: Level, pair: LanguagePair = .classic) -> Int {
        words(in: topic, pair: pair).filter { $0.level == level }.count
    }

    /// Seçili dil çifti, kategori ve seviyedeki, henüz "biliyorum" denmemiş kelimeler.
    func pool(for settings: AppSettings) -> [Word] {
        let pair = effectivePair(settings)
        let available = Set(topics(for: pair))
        var chosen = settings.activeTopics.filter { available.contains($0) }
        if chosen.isEmpty { chosen = [.daily] }
        let all = chosen.flatMap { words(in: $0, pair: pair) }.filter { $0.level == settings.level }
        let fresh = all.filter { !settings.known.contains($0.id) }
        return fresh.isEmpty ? all : fresh
    }

    /// Kimliği verilen kelime: "daily:resilient" (İngilizce–Türkçe listesi) ya da "es:d0001"
    /// (çok dilli sözlük; anlamı verilen ana dilde). Tekrar kartları ve gökyüzü için.
    func word(id: String, native: Language) -> Word? {
        guard let colon = id.firstIndex(of: ":") else { return nil }
        let head = String(id[..<colon])
        let tail = String(id[id.index(after: colon)...])
        if let topic = Topic(rawValue: head) {
            return words(in: topic).first { $0.text == tail }
        }
        guard let language = Language(rawValue: head), language != native else { return nil }
        return words(for: LanguagePair(native: native, target: language)).first { $0.conceptID == tail }
    }

    /// Kelimeyle aynı listedeki kelimeler (oyunlarda yanlış şıklar için).
    func siblings(of word: Word, native: Language) -> [Word] {
        guard word.conceptID != nil, word.language != native else { return words(in: word.topic) }
        return words(for: LanguagePair(native: native, target: word.language))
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

    // MARK: - Yükleme

    /// Çok dilli sözlükten bir çiftin bütün kelimeleri.
    private func words(for pair: LanguagePair) -> [Word] {
        lock.lock()
        defer { lock.unlock() }
        if let cached = pairCache[pair] { return cached }
        let target = rows(for: pair.target)
        let native = rows(for: pair.native)
        var out: [Word] = []
        out.reserveCapacity(target.count)
        for concept in concepts() {
            guard let topic = Topic(rawValue: concept.c),
                  let level = Level(rawValue: concept.l),
                  let t = target[concept.i], t.count >= 4, !t[0].isEmpty,
                  let n = native[concept.i], n.count >= 4
            else { continue }
            let meaning = n[1].isEmpty ? n[0] : n[1]
            guard !meaning.isEmpty else { continue }
            out.append(Word(text: t[0], level: level, pos: concept.p, meaning: meaning,
                            example: t[3], topic: topic, reading: t[2], exampleMeaning: n[3],
                            language: pair.target, conceptID: concept.i, feel: concept.f == 1))
        }
        pairCache[pair] = out
        return out
    }

    private func concepts() -> [ConceptRecord] {
        lock.lock()
        defer { lock.unlock() }
        if let conceptsCache { return conceptsCache }
        var loaded: [ConceptRecord] = []
        if let url = Bundle.main.url(forResource: "lang-concepts", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let records = try? JSONDecoder().decode([ConceptRecord].self, from: data) {
            loaded = records
        }
        conceptsCache = loaded
        return loaded
    }

    /// `lang-<dil>.json`: kavram kimliği → [kelime, anlam, okunuş, örnek].
    private func rows(for language: Language) -> [String: [String]] {
        lock.lock()
        defer { lock.unlock() }
        if let cached = rowsCache[language] { return cached }
        var loaded: [String: [String]] = [:]
        if let url = Bundle.main.url(forResource: "lang-\(language.rawValue)", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) {
            loaded = decoded
        }
        rowsCache[language] = loaded
        return loaded
    }

    private static func load(_ topic: Topic) -> [Word] {
        guard let url = Bundle.main.url(forResource: topic.rawValue, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let records = try? JSONDecoder().decode([WordRecord].self, from: data)
        else { return [] }
        return records.compactMap { r in
            guard let level = Level(rawValue: r.l) else { return nil }
            return Word(text: r.w, level: level, pos: r.p, meaning: r.t, example: r.e, topic: topic,
                        feel: r.f == 1)
        }
    }
}

/// `lang-concepts.json` kaydı: {"i": "d0001", "c": "daily", "l": 1, "p": "n"}; duygusal ise "f": 1.
struct ConceptRecord: Decodable {
    let i: String
    let c: String
    let l: Int
    let p: String
    let f: Int?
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
