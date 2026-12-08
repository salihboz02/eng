import SwiftUI

/// Pratik oyunları. Tekrar herkese ücretsiz; diğerleri ücretsiz sürümde günde 3 tur.
enum PracticeMode: String, CaseIterable, Identifiable {
    case review
    case quiz
    case listen
    case blank
    case letters
    case match

    var id: String { rawValue }

    var isFree: Bool { self == .review }

    static var games: [PracticeMode] { allCases.filter { $0 != .review } }

    var title: String {
        switch self {
        case .review: return String(localized: "Tekrar")
        case .quiz: return String(localized: "Hızlı test")
        case .listen: return String(localized: "Dinle ve bul")
        case .blank: return String(localized: "Boşluk doldur")
        case .letters: return String(localized: "Harfleri diz")
        case .match: return String(localized: "Eşleştir")
        }
    }

    var subtitle: String {
        switch self {
        case .review: return String(localized: "Unutmak üzere olduğun kelimeler, tam zamanında")
        case .quiz: return String(localized: "Kelimeyi gör anlamını seç, anlamı gör kelimeyi seç")
        case .listen: return String(localized: "Dinle, duyduğun kelimeyi bul")
        case .blank: return String(localized: "Örnek cümledeki boşluğa doğru kelimeyi koy")
        case .letters: return String(localized: "Karışık harflerden kelimeyi kur")
        case .match: return String(localized: "Kelimeleri anlamlarıyla saate karşı eşleştir")
        }
    }

    var symbol: String {
        switch self {
        case .review: return "arrow.triangle.2.circlepath"
        case .quiz: return "bolt.fill"
        case .listen: return "ear.fill"
        case .blank: return "pencil.line"
        case .letters: return "textformat.abc"
        case .match: return "square.grid.2x2.fill"
        }
    }

    var gradient: LinearGradient {
        let colors: [Color]
        switch self {
        case .review: colors = [Color(red: 0.33, green: 0.30, blue: 0.86), Color(red: 0.62, green: 0.45, blue: 1.0)]
        case .quiz: colors = [Color(red: 1.0, green: 0.62, blue: 0.20), Color(red: 1.0, green: 0.38, blue: 0.36)]
        case .listen: colors = [Color(red: 0.16, green: 0.67, blue: 0.95), Color(red: 0.28, green: 0.42, blue: 0.95)]
        case .blank: colors = [Color(red: 0.20, green: 0.76, blue: 0.55), Color(red: 0.08, green: 0.56, blue: 0.62)]
        case .letters: colors = [Color(red: 0.96, green: 0.42, blue: 0.68), Color(red: 0.72, green: 0.36, blue: 0.95)]
        case .match: colors = [Color(red: 0.98, green: 0.78, blue: 0.25), Color(red: 0.98, green: 0.52, blue: 0.20)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Bir turdaki soru sayısı.
    var length: Int {
        switch self {
        case .letters, .match: return 6
        default: return 10
        }
    }
}

/// Çoktan seçmeli soru.
struct ChoiceQuestion: Identifiable {
    enum Prompt {
        /// Kelime gösterilir, anlamı seçilir.
        case word
        /// Anlam gösterilir, kelime seçilir.
        case meaning
        /// Kelime seslendirilir, yazılışı seçilir.
        case audio
        /// Örnek cümle boşluklu gösterilir, eksik kelime seçilir.
        case sentence(String)
        /// Kelime gösterilir, eş anlamlısı seçilir (sınav paketleri).
        case synonym
    }

    let id = UUID()
    let word: Word
    let prompt: Prompt
    let options: [String]
    let answer: Int
}

/// Harfleri diz bulmacası.
struct LetterPuzzle: Identifiable {
    struct Tile: Identifiable, Hashable {
        let id: Int
        let letter: String
    }

    let id = UUID()
    let word: Word
    let answer: String
    let tiles: [Tile]
}

enum PracticeContent {
    case choices([ChoiceQuestion], note: String?)
    case letters([LetterPuzzle])
    case match([Word])
    case empty(String)
}

/// Bir turun sonucu.
struct PracticeOutcome {
    var correct: Int
    var total: Int
    var missed: [Word]
    var seconds: Int?
}

/// Oyunların sorularını hazırlar: seçili dil çifti, seviye ve kategorilerden.
enum PracticeBuilder {
    static func make(_ mode: PracticeMode, settings: AppSettings, journey: Journey, store: WordStore,
                     favoritesOnly: Bool = false) -> PracticeContent {
        let pool = deck(settings: settings, store: store, favoritesOnly: favoritesOnly)
        let shortage = favoritesOnly
            ? String(localized: "Favorilerde en az 4 kelime olmalı. Bugün kartındaki kalple favori ekle.")
            : String(localized: "Bu seviye ve kategorilerde yeterli kelime yok. Kişiselleştir'den başka bir kategori ya da Ayarlar'dan başka bir seviye seç.")
        guard pool.count >= 4 else { return .empty(shortage) }
        let count = mode.length

        switch mode {
        case .review:
            return review(settings: settings, journey: journey, store: store, pool: pool,
                          favoritesOnly: favoritesOnly)

        case .quiz:
            let questions = sample(pool, count).enumerated().compactMap { index, word in
                index.isMultiple(of: 2)
                    ? choice(word, prompt: .word, correct: word.shortMeaning, pool: pool, value: { $0.shortMeaning })
                    : choice(word, prompt: .meaning, correct: word.text, pool: pool, value: { $0.text })
            }
            return questions.isEmpty ? .empty(shortage) : .choices(questions, note: nil)

        case .listen:
            let questions = sample(pool, count).compactMap { word in
                choice(word, prompt: .audio, correct: word.text, pool: pool, value: { $0.text })
            }
            return questions.isEmpty ? .empty(shortage) : .choices(questions, note: nil)

        case .blank:
            var questions: [ChoiceQuestion] = []
            for word in pool.shuffled() {
                guard let found = blank(word),
                      let question = choice(word, prompt: .sentence(found.sentence), correct: found.form,
                                            pool: pool, value: { $0.bareText })
                else { continue }
                questions.append(question)
                if questions.count == count { break }
            }
            return questions.count < 3
                ? .empty(String(localized: "Bu kelimelerde boşluk doldurmaya uygun örnek cümle az. Başka bir oyun dene."))
                : .choices(questions, note: nil)

        case .letters:
            var puzzles = letterPuzzles(pool, count: count, minimum: 3)
            if puzzles.count < count {
                // Uzun kelime azsa (Korecede çoğu kelime iki hece) iki harfliler de girer.
                let taken = Set(puzzles.map { $0.word.id })
                let extra = letterPuzzles(pool.filter { !taken.contains($0.id) },
                                          count: count - puzzles.count, minimum: 2)
                puzzles += extra
            }
            return puzzles.count < 3
                ? .empty(String(localized: "Bu dilde harf oyununa uygun kelime az. Başka bir oyun dene."))
                : .letters(puzzles)

        case .match:
            var words: [Word] = []
            var texts = Set<String>(), meanings = Set<String>()
            for word in pool.shuffled() {
                let text = word.text.lowercased(), meaning = word.shortMeaning.lowercased()
                guard !texts.contains(text), !meanings.contains(meaning) else { continue }
                texts.insert(text)
                meanings.insert(meaning)
                words.append(word)
                if words.count == count { break }
            }
            return words.count < 3 ? .empty(shortage) : .match(words)
        }
    }

    /// Oyunların kelime havuzu: seviyedeki kelimeler; çok azsa kategorinin tamamı.
    static func deck(settings: AppSettings, store: WordStore, favoritesOnly: Bool = false) -> [Word] {
        if favoritesOnly { return store.favoriteWords(settings: settings) }
        let pair = store.effectivePair(settings)
        let available = store.topics(for: pair)
        var topics = settings.activeTopics.filter { available.contains($0) }
        if topics.isEmpty { topics = Array(available.prefix(1)) }
        let all = topics.flatMap { store.words(in: $0, pair: pair) }
        let atLevel = all.filter { $0.level == settings.level }
        return atLevel.count >= 24 ? atLevel : all
    }

    /// Tekrar: önce zamanı gelen kartlar; az ise öğrenilen kelimeler, o da yoksa havuz.
    private static func review(settings: AppSettings, journey: Journey, store: WordStore,
                               pool: [Word], favoritesOnly: Bool) -> PracticeContent {
        let native = settings.nativeLanguage
        let count = PracticeMode.review.length
        // Favoriler modunda yalnızca favori havuzundaki kartlar girer.
        let poolIDs = Set(pool.map(\.id))
        let allowed: (Word) -> Bool = { !favoritesOnly || poolIDs.contains($0.id) }
        var words: [Word] = []
        var seen = Set<String>()
        for id in journey.dueReviews() where words.count < count {
            if let word = store.word(id: id, native: native), allowed(word), seen.insert(word.id).inserted {
                words.append(word)
            }
        }
        let due = words.count
        if words.count < 5 {
            for id in journey.stars.shuffled() where words.count < count {
                if let word = store.word(id: id, native: native), allowed(word), seen.insert(word.id).inserted {
                    words.append(word)
                }
            }
        }
        if words.count < 5 {
            for word in pool.shuffled() where words.count < count {
                if seen.insert(word.id).inserted { words.append(word) }
            }
        }
        // Sınav kelimesinin yanlış şıkları yalnızca izinli bölümlerden (kilitli bölüm görünmesin) ve
        // anlamı kesişmeyen kelimelerden gelir (`ExamPlan.distractors`, iki doğru cevap çıkmasın).
        var examPools: [ExamPack: [Word]] = [:]
        var questions: [ChoiceQuestion] = []
        for word in words {
            let options: [Word]
            if let pack = word.exam {
                let packPool = examPools[pack] ?? ExamPlan.choicePool(pack, store: store, settings: settings)
                examPools[pack] = packPool
                options = ExamPlan.distractors(for: word, in: packPool)
            } else {
                options = store.siblings(of: word, native: native)
            }
            if let question = choice(word, prompt: .word, correct: word.shortMeaning,
                                     pool: options, value: { $0.shortMeaning }) {
                questions.append(question)
            }
        }
        guard !questions.isEmpty else { return .empty(String(localized: "Tekrar edilecek kelime bulunamadı.")) }
        let note = due == 0 ? String(localized: "Bugün tekrar zamanı gelen kelime yok; öğrendiklerinden karışık sorular.") : nil
        return .choices(questions, note: note)
    }

    private static func sample(_ pool: [Word], _ count: Int) -> [Word] {
        Array(pool.shuffled().prefix(count))
    }

    /// Doğru cevap ve aynı türden (yoksa herhangi) üç yanlış şık. Seviye testi de kullanır.
    static func choice(_ word: Word, prompt: ChoiceQuestion.Prompt, correct: String, pool: [Word],
                               value: (Word) -> String) -> ChoiceQuestion? {
        var options = [correct]
        // Aynı kelimeyi ya da aynı anlamı taşıyan başka kavram şık olursa iki doğru cevap çıkar
        // (fr "le souvenir": hatıra ve hediyelik eşya), o yüzden onlar şık yapılmaz.
        let others = pool.filter {
            $0.id != word.id && !sameText($0.bareText, word.bareText)
                && !sameText($0.shortMeaning, word.shortMeaning)
        }
        let ordered = others.filter { $0.pos == word.pos }.shuffled() + others.filter { $0.pos != word.pos }.shuffled()
        for candidate in ordered {
            let option = value(candidate)
            guard !option.isEmpty, !options.contains(where: { sameText($0, option) }) else { continue }
            options.append(option)
            if options.count == 4 { break }
        }
        guard options.count >= 3 else { return nil }
        options.shuffle()
        guard let answer = options.firstIndex(of: correct) else { return nil }
        return ChoiceQuestion(word: word, prompt: prompt, options: options, answer: answer)
    }

    private static func sameText(_ a: String, _ b: String) -> Bool {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    /// İki kelime aynı soruda biri doğru, öbürü yanlış şık olursa iki doğru cevap çıkabilir mi?
    /// Aynı kelime; aynı metin; aynı kısa anlam; ortak bir anlam parçası (derive "türetmek, elde
    /// etmek" ile obtain "elde etmek"); birinin adı ya da eş anlamlısı öbürünün eş anlamlı listesinde.
    static func conflicts(_ a: Word, _ b: Word) -> Bool {
        if a.id == b.id { return true }
        if sameText(a.bareText, b.bareText) || sameText(a.shortMeaning, b.shortMeaning) { return true }
        // Adlar ve eş anlamlılar birlikte: biri öbürünün listesinde ya da iki liste ortak bir kelimede.
        let relatedA = [a.text, a.bareText] + a.synonyms
        for value in [b.text, b.bareText] + b.synonyms where relatedA.contains(where: { sameText($0, value) }) {
            return true
        }
        return !meaningParts(a).isDisjoint(with: meaningParts(b))
    }

    /// Eş anlamlı sorusu: doğru şık kelimenin eş anlamlılarından biri; yanlış şıklar havuzdaki
    /// başka kelimelerin eş anlamlıları ya da kendileri. Kelimeyle akraba olan (`conflicts`)
    /// kelimeler şık yapılmaz, iki doğru cevap çıkmasın.
    static func synonymChoice(_ word: Word, pool: [Word]) -> ChoiceQuestion? {
        let forbidden = [word.text, word.bareText] + word.synonyms
        let clashes: (String) -> Bool = { option in forbidden.contains { Self.sameText($0, option) } }
        let candidates = word.synonyms.filter { !sameText($0, word.text) && !sameText($0, word.bareText) }
        guard let correct = candidates.randomElement() else { return nil }
        let others = pool.filter { !conflicts(word, $0) }
        let ordered = others.filter { $0.pos == word.pos }.shuffled() + others.filter { $0.pos != word.pos }.shuffled()
        var options = [correct]
        for candidate in ordered {
            // Çoğunlukla başka bir kelimenin eş anlamlısı (sınav havuzuna benzer, akademik); yoksa kelimenin kendisi.
            let values = (candidate.synonyms + [candidate.text]).shuffled()
            guard let option = values.first(where: { value in
                !value.isEmpty && !clashes(value) && !options.contains { sameText($0, value) }
            }) else { continue }
            options.append(option)
            if options.count == 4 { break }
        }
        guard options.count >= 3 else { return nil }
        options.shuffle()
        guard let answer = options.firstIndex(of: correct) else { return nil }
        return ChoiceQuestion(word: word, prompt: .synonym, options: options, answer: answer)
    }

    /// Anlamın virgül ve noktalı virgülle ayrılmış parçaları, küçük harfle ("göstermek, işaret etmek").
    private static func meaningParts(_ word: Word) -> Set<String> {
        Set(word.meaning.split(whereSeparator: { $0 == "," || $0 == ";" }).compactMap { part in
            let trimmed = part.trimmingCharacters(in: .whitespaces).lowercased()
            return trimmed.isEmpty ? nil : trimmed
        })
    }

    /// Örnek cümlede kelimeyi bulup boşluk bırakır. Boşluklu dillerde kelime sınırına bakılır;
    /// Türkçe ve Korecede ek alabildiği için sadece başına bakılır, Japoncada hiç bakılmaz.
    static func blank(_ word: Word) -> (form: String, sentence: String)? {
        let example = word.example
        guard !example.isEmpty else { return nil }
        for form in [word.bareText, word.text] where !form.isEmpty {
            var searchRange = example.startIndex..<example.endIndex
            while let range = example.range(of: form, options: [.caseInsensitive], range: searchRange) {
                let startOK = range.lowerBound == example.startIndex
                    || !example[example.index(before: range.lowerBound)].isLetter
                let endOK = range.upperBound == example.endIndex || !example[range.upperBound].isLetter
                let fits: Bool
                switch word.language {
                case .ja: fits = true
                case .tr, .ko: fits = startOK
                default: fits = startOK && endOK
                }
                if fits {
                    return (form, example.replacingCharacters(in: range, with: "＿＿＿"))
                }
                searchRange = range.upperBound..<example.endIndex
            }
        }
        return nil
    }

    /// Harf bulmacası için kelimenin dizilecek biçimi: Japoncada okunuşun kana kısmı,
    /// artikelli dillerde artikelsiz hali. Boşluklu ya da çok uzun kelimeler alınmaz.
    static func letterAnswer(_ word: Word, minimum: Int) -> String? {
        var answer = word.bareText
        if word.language == .ja {
            let kana = word.reading.components(separatedBy: "·").first?
                .trimmingCharacters(in: .whitespaces) ?? ""
            if !kana.isEmpty { answer = kana }
        }
        guard !answer.contains(" "), (minimum...9).contains(answer.count) else { return nil }
        return answer
    }

    private static func letterPuzzles(_ pool: [Word], count: Int, minimum: Int) -> [LetterPuzzle] {
        var puzzles: [LetterPuzzle] = []
        var answers = Set<String>()
        for word in pool.shuffled() {
            guard let answer = letterAnswer(word, minimum: minimum), answers.insert(answer.lowercased()).inserted
            else { continue }
            let letters = answer.map { String($0) }
            let tiles = letters.enumerated().map { LetterPuzzle.Tile(id: $0.offset, letter: $0.element) }
            var shuffled = tiles.shuffled()
            for _ in 0..<5 where shuffled.map(\.letter) == letters {
                shuffled.shuffle()
            }
            puzzles.append(LetterPuzzle(word: word, answer: answer, tiles: shuffled))
            if puzzles.count == count { break }
        }
        return puzzles
    }
}

extension Word {
    /// Anlamın ilk parçası ("dayanıklı, çabuk toparlanan" → "dayanıklı").
    var shortMeaning: String {
        let first = meaning.split(whereSeparator: { $0 == "," || $0 == ";" }).first.map(String.init) ?? meaning
        let trimmed = first.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? meaning : trimmed
    }

    /// Artikelsiz biçim ("der Hund" → "Hund", "to run" → "run").
    var bareText: String {
        let lower = text.lowercased()
        for article in language.articles where lower.hasPrefix(article) && text.count > article.count {
            return String(text.dropFirst(article.count))
        }
        return text
    }
}
