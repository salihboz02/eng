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
    private var searchCache: [LanguagePair: [SearchEntry]] = [:]
    private var examUnitsCache: [ExamPack: [ExamUnit]] = [:]
    private var examWordsCache: [ExamPack: [Word]] = [:]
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
        if let pack = ExamPack(rawValue: head) {
            return examWords(pack).first { $0.text == tail }
        }
        guard let language = Language(rawValue: head), language != native else { return nil }
        return words(for: LanguagePair(native: native, target: language)).first { $0.conceptID == tail }
    }

    /// Seçili çiftte favori kelimeler (en yenisi başta). Yalnızca şu anki öğrenilen dile ait olanlar.
    func favoriteWords(settings: AppSettings) -> [Word] {
        let pair = effectivePair(settings)
        return settings.favorites
            .compactMap { word(id: $0, native: pair.native) }
            .filter { $0.language == pair.target && (pair.isClassic ? $0.conceptID == nil : $0.conceptID != nil) }
    }

    /// Çiftin bütün kelimelerinde arama (seviye süzgeci yok; `topics` verilirse yalnızca o
    /// kategoriler, Premium kuralı için). Sıra: kelime başı, kelime içi, anlam, okunuş.
    /// Latin yazıda en az 2 harf, CJK'de 1 karakter gerekir.
    func search(_ query: String, pair: LanguagePair, topics: Set<Topic>? = nil, limit: Int = 50) -> [Word] {
        let key = Self.searchKey(query).trimmingCharacters(in: .whitespacesAndNewlines)
        let minimum = key.unicodeScalars.contains(where: { Self.isCJK($0) }) ? 1 : 2
        guard key.count >= minimum, limit > 0 else { return [] }
        let entries = searchEntries(for: pair)
        var hits: [(rank: Int, index: Int, word: Word)] = []
        for (index, entry) in entries.enumerated() {
            if let topics, !topics.contains(entry.word.topic) { continue }
            guard let rank = Self.rank(of: entry, key: key) else { continue }
            hits.append((rank, index, entry.word))
        }
        hits.sort { $0.rank != $1.rank ? $0.rank < $1.rank : $0.index < $1.index }
        return hits.prefix(limit).map(\.word)
    }

    /// Kelimeyle aynı listedeki kelimeler (oyunlarda yanlış şıklar için).
    func siblings(of word: Word, native: Language) -> [Word] {
        if let pack = word.exam { return examWords(pack) }
        guard word.conceptID != nil, word.language != native else { return words(in: word.topic) }
        return words(for: LanguagePair(native: native, target: word.language))
    }

    /// n. sıradaki kelime. Havuz her turda farklı karıştırılır; bir tur bitmeden tekrar yok.
    /// Açılış yeni bittiyse ilk kelime "welcome" (`AppSettings.showsWelcome`); kategori ve seviyeye bakılmaz.
    func word(at index: Int, settings: AppSettings) -> Word? {
        if settings.showsWelcome(atIndex: index), let welcome = welcomeWord(settings: settings),
           !settings.known.contains(welcome.id) {
            return welcome
        }
        let pool = pool(for: settings)
        guard !pool.isEmpty else { return nil }
        let n = max(index, 0)
        let round = n / pool.count
        var rng = SplitMix64(seed: settings.seed &+ UInt64(round) &* 0x9E37_79B9_7F4A_7C15)
        let order = Array(pool.indices).shuffled(using: &rng)
        return pool[order[n % pool.count]]
    }

    /// Açılıştan sonraki ilk kelime "welcome": İngilizce–Türkçe listesinde `travel:welcome`, çok dilli
    /// sözlükte `d0377` kavramının öğrenilen dildeki karşılığı. Sözlükte yoksa nil (normal sıra).
    func welcomeWord(settings: AppSettings) -> Word? {
        let pair = effectivePair(settings)
        let id = pair.isClassic ? "travel:welcome" : "\(pair.target.rawValue):d0377"  // l10n-ignore
        return word(id: id, native: pair.native)
    }

    // MARK: - Sınav paketleri

    /// Paketin üniteleri, sırayla. Dosya yoksa boş.
    func examUnits(_ pack: ExamPack) -> [ExamUnit] {
        lock.lock()
        defer { lock.unlock() }
        if let cached = examUnitsCache[pack] { return cached }
        let loaded = Self.loadExam(pack)
        examUnitsCache[pack] = loaded
        return loaded
    }

    /// Paketin bütün kelimeleri, ünite sırasıyla.
    func examWords(_ pack: ExamPack) -> [Word] {
        lock.lock()
        defer { lock.unlock() }
        if let cached = examWordsCache[pack] { return cached }
        let all = examUnits(pack).flatMap(\.words)
        examWordsCache[pack] = all
        return all
    }

    /// Paketin kelimeleri pakette var mı?
    func hasExam(_ pack: ExamPack) -> Bool { !examUnits(pack).isEmpty }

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

    /// Arama için hazır biçim: çiftin her kelimesinin normalleştirilmiş alanları (bir kez hesaplanır).
    private func searchEntries(for pair: LanguagePair) -> [SearchEntry] {
        lock.lock()
        defer { lock.unlock() }
        if let cached = searchCache[pair] { return cached }
        let all: [Word] = pair.isClassic ? Topic.allCases.flatMap { words(in: $0) } : words(for: pair)
        let entries = all.map {
            SearchEntry(word: $0, text: Self.searchKey($0.text), meaning: Self.searchKey($0.meaning),
                        reading: Self.searchKey($0.reading))
        }
        searchCache[pair] = entries
        return entries
    }

    /// ı/İ → i, ß → ss; sonra büyük-küçük harf, aksan ve tam/yarım genişlik farkı yok sayılır.
    private static func searchKey(_ text: String) -> String {
        let mapped = text
            .replacingOccurrences(of: "ı", with: "i")
            .replacingOccurrences(of: "İ", with: "i")
            .replacingOccurrences(of: "ß", with: "ss")
        return mapped.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// Eşleşmenin sırası (küçük önce); eşleşme yoksa nil.
    private static func rank(of entry: SearchEntry, key: String) -> Int? {
        let tokens = entry.text.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        if entry.text.hasPrefix(key) || tokens.contains(where: { $0.hasPrefix(key) }) { return 0 }
        if entry.text.range(of: key) != nil { return 1 }
        if entry.meaning.range(of: key) != nil { return 2 }
        if entry.reading.range(of: key) != nil { return 3 }
        return nil
    }

    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x1100...0x11FF, 0x3040...0x30FF, 0x3130...0x318F, 0x3400...0x4DBF,
             0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF:
            return true
        default:
            return false
        }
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

extension WordStore {
    /// `exam-<paket>.json`: kayıtlar "n" (ünite sırası) ile gruplanır; aynı paket içinde tekrar
    /// eden kelime (büyük-küçük harf duyarsız) yalnızca ilk geçtiği yerde kalır, kimlik tek olsun.
    fileprivate static func loadExam(_ pack: ExamPack) -> [ExamUnit] {
        guard let url = Bundle.main.url(forResource: "exam-\(pack.rawValue)", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let records = try? JSONDecoder().decode([ExamRecord].self, from: data)
        else { return [] }
        var groups: [Int: (kind: String, words: [Word])] = [:]
        var seen = Set<String>()
        for r in records {
            let text = r.w.trimmingCharacters(in: .whitespaces)
            guard !text.isEmpty, let level = Level(rawValue: r.l),
                  seen.insert(text.lowercased()).inserted else { continue }
            let synonyms = (r.s ?? []).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let word = Word(text: text, level: level, pos: r.p, meaning: r.t, example: r.e ?? "", topic: .academic,
                            language: .en, exam: pack, synonyms: synonyms)
            groups[r.n, default: (kind: r.u, words: [])].words.append(word)
        }
        let ordered = groups.keys.sorted().compactMap { groups[$0] }
        return ordered.enumerated().map { position, group -> ExamUnit in
            // "u" ünitenin türü ("verbs"); "1-verbs" gibi bir ad gelirse içindeki tür alınır.
            let key = group.kind.lowercased()
            let kind = ExamUnitKind(rawValue: key)
                ?? ExamUnitKind.allCases.first { key.contains($0.rawValue) }
                ?? .essentials
            return ExamUnit(pack: pack, index: position, kind: kind, words: group.words)
        }
    }
}

/// `exam-<paket>.json` kaydı: {"n": 1, "u": "verbs", "w": ..., "l": 2, "p": "v", "t": ..., "e": ...,
/// "s": ["evaluate", ...]}.
struct ExamRecord: Decodable {
    let n: Int
    let u: String
    let w: String
    let l: Int
    let p: String
    let t: String
    let e: String?
    let s: [String]?
}

/// Aramada kullanılan, normalleştirilmiş alanlarıyla bir kelime.
private struct SearchEntry {
    let word: Word
    let text: String
    let meaning: String
    let reading: String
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
