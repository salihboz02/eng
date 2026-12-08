import SwiftUI

/// Pratik oyunları. Tekrar herkese ücretsiz; diğerleri ücretsiz sürümde günde 3 tur
/// (`DailyUsage.Feature.practice`, bütün oyunlar ortak). Ham değerler yol haritasındaki
/// `PathTaskKind` ile aynıdır ("truefalse" dahil) ve pratik olayının `mode` metni olarak kaydedilir.
enum PracticeMode: String, CaseIterable, Identifiable {
    case review
    case quiz
    case listen
    case blank
    case letters
    case match
    /// Doğru mu yanlış mı: kelime + anlam gösterilir, 60 saniyede olabildiğince çok kart (`timeLimit`).
    case trueFalse = "truefalse"
    /// Yazım (dikte): kelime seslendirilir, kullanıcı yazar (`PracticeBuilder.dictationMatch`).
    case dictation
    /// Kelime yağmuru: kelime üstte, düşen dört anlamdan doğrusu yere düşmeden seçilir.
    case rain
    /// Hafıza kartları: kapalı kartlarda kelime ve anlam çiftleri (6 çift, 12 kart).
    case memory

    var id: String { rawValue }

    var isFree: Bool { self == .review }

    static var games: [PracticeMode] { allCases.filter { $0 != .review } }

    /// Bu sürümde eklenen oyunlar; arayüz bir kez oynanana dek "Yeni" rozeti gösterir.
    var isNew: Bool { [.trueFalse, .dictation, .rain, .memory].contains(self) }

    /// Süreli oyunlarda turun saniyesi (yalnızca Doğru mu yanlış mı: 60). Diğerlerinde nil.
    var timeLimit: Int? { self == .trueFalse ? 60 : nil }

    var title: String {
        switch self {
        case .review: return String(localized: "Tekrar")
        case .quiz: return String(localized: "Hızlı test")
        case .listen: return String(localized: "Dinle ve bul")
        case .blank: return String(localized: "Boşluk doldur")
        case .letters: return String(localized: "Harfleri diz")
        case .match: return String(localized: "Eşleştir")
        case .trueFalse: return String(localized: "Doğru mu, yanlış mı?")
        case .dictation: return String(localized: "Dikte")
        case .rain: return String(localized: "Kelime yağmuru")
        case .memory: return String(localized: "Hafıza kartları")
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
        case .trueFalse: return String(localized: "Anlam doğru mu? 60 saniyede olabildiğince çok kart")
        case .dictation: return String(localized: "Dinle, duyduğun kelimeyi yaz")
        case .rain: return String(localized: "Doğru anlam yere düşmeden yakala")
        case .memory: return String(localized: "Kartları çevir, kelimeyi anlamıyla eşle")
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
        case .trueFalse: return "checkmark.circle.fill"
        case .dictation: return "keyboard"
        case .rain: return "cloud.rain.fill"
        case .memory: return "rectangle.on.rectangle.angled"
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
        case .trueFalse: colors = [Color(red: 0.30, green: 0.82, blue: 0.45), Color(red: 0.95, green: 0.35, blue: 0.40)]
        case .dictation: colors = [Color(red: 0.40, green: 0.48, blue: 0.62), Color(red: 0.22, green: 0.28, blue: 0.45)]
        case .rain: colors = [Color(red: 0.36, green: 0.78, blue: 0.98), Color(red: 0.20, green: 0.36, blue: 0.80)]
        case .memory: colors = [Color(red: 0.62, green: 0.36, blue: 0.95), Color(red: 0.92, green: 0.38, blue: 0.72)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Bir turdaki soru sayısı. Doğru mu yanlış mı'da hazırlanan kart sayısı (süre bitince kalanlar
    /// gösterilmez), hafızada çift sayısı (kart sayısı bunun iki katı).
    var length: Int {
        switch self {
        case .letters, .match, .memory: return 6
        case .trueFalse: return 40
        case .dictation: return 8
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

/// Doğru mu yanlış mı kartı: kelime ve bir anlam; anlam kelimenin kendi kısa anlamıysa `isTrue`.
struct TrueFalseItem: Identifiable {
    let id = UUID()
    let word: Word
    /// Kartta kelimenin altında gösterilen anlam.
    let shown: String
    /// `shown` kelimenin gerçek anlamı mı? Yanlış kartta başka bir kelimenin kısa anlamıdır
    /// (anlamı kesişen kelimeler `PracticeBuilder.conflicts` ile elenir).
    let isTrue: Bool
}

/// Dikte cevabının değerlendirmesi (`PracticeBuilder.dictationMatch`).
enum DictationVerdict {
    /// Birebir doğru (büyük/küçük harf, baştaki/sondaki boşluk ve kesme işareti yok sayılır).
    case exact
    /// Yalnızca aksanlar eksik ya da farklı ("cafe" ↔ "café"): doğru sayılır, doğru yazılış gösterilir.
    case accentsOff
    case wrong

    /// Doğru sayılır mı (`exact` ya da `accentsOff`)?
    var isCorrect: Bool { self != .wrong }
}

enum PracticeContent {
    case choices([ChoiceQuestion], note: String?)
    case letters([LetterPuzzle])
    case match([Word])
    /// Doğru mu yanlış mı kartları (`PracticeMode.trueFalse`), yaklaşık yarısı doğru.
    case statements([TrueFalseItem])
    /// Dikte edilecek kelimeler (`PracticeMode.dictation`); cevaplar `PracticeBuilder.dictationAnswers`.
    case dictation([Word])
    /// Kelime yağmuru soruları (`PracticeMode.rain`): kelime gösterilir (`.word`), dört anlamdan biri seçilir.
    case rain([ChoiceQuestion])
    /// Hafıza kartlarının kelimeleri (`PracticeMode.memory`); her kelime bir kelime + bir anlam kartı,
    /// metinleri ve kısa anlamları birbirinden farklı. Normalde 6 kelime (12 kart), en az 3.
    case memory([Word])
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
            let words = uniquePairs(pool, count)
            return words.count < 3 ? .empty(shortage) : .match(words)

        case .memory:
            let words = uniquePairs(pool, count)
            return words.count < 3 ? .empty(shortage) : .memory(words)

        case .trueFalse:
            let items = statements(pool, count: count)
            return items.count < 10 ? .empty(shortage) : .statements(items)

        case .dictation:
            var words: [Word] = []
            var answers = Set<String>()
            for word in pool.shuffled() {
                guard let typed = dictationAnswers(word).last,
                      (2...20).contains(typed.count),
                      answers.insert(normalized(typed)).inserted
                else { continue }
                words.append(word)
                if words.count == count { break }
            }
            return words.count < 3
                ? .empty(String(localized: "Bu dilde dikteye uygun kelime az. Başka bir oyun dene."))
                : .dictation(words)

        case .rain:
            let questions = sample(pool, count).compactMap { word in
                choice(word, prompt: .word, correct: word.shortMeaning, pool: pool, value: { $0.shortMeaning })
            }
            return questions.count < 3 ? .empty(shortage) : .rain(questions)
        }
    }

    /// Metni ve kısa anlamı birbirinden farklı en çok `count` kelime (Eşleştir ve Hafıza kartları;
    /// aynı metin ya da anlam iki kez çıkarsa iki doğru eşleşme olurdu).
    static func uniquePairs(_ pool: [Word], _ count: Int) -> [Word] {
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
        return words
    }

    /// Doğru mu yanlış mı kartları: havuz karıştırılıp gerekirse tekrarlanarak `count` kart; yaklaşık
    /// yarısı doğru anlamla, yarısı anlamı kesişmeyen (`conflicts`) başka bir kelimenin kısa anlamıyla.
    /// Uygun yanlış anlam bulunamayan kart doğru kart olur. Aynı kelime art arda gelmez.
    static func statements(_ pool: [Word], count: Int) -> [TrueFalseItem] {
        let usable = pool.filter { !$0.shortMeaning.isEmpty }
        guard usable.count >= 2 else { return [] }
        var order: [Word] = []
        while order.count < count {
            var batch = usable.shuffled()
            if let last = order.last, batch.first?.id == last.id, batch.count > 1 { batch.swapAt(0, 1) }
            order += batch
        }
        var items: [TrueFalseItem] = []
        for word in order.prefix(count) {
            if Bool.random() {
                items.append(TrueFalseItem(word: word, shown: word.shortMeaning, isTrue: true))
                continue
            }
            let others = usable.filter { !conflicts(word, $0) }
            let sameKind = others.filter { $0.pos == word.pos }
            if let other = (sameKind.isEmpty ? others : sameKind).randomElement() {
                items.append(TrueFalseItem(word: word, shown: other.shortMeaning, isTrue: false))
            } else {
                items.append(TrueFalseItem(word: word, shown: word.shortMeaning, isTrue: true))
            }
        }
        return items
    }

    /// Diktede kabul edilen yazılışlar: kelimenin kendisi, artikelsiz hali ve Japoncada okunuşun
    /// kana kısmı ("ねこ · neko" → "ねこ"). Tekrarsız; son eleman yazılması beklenen biçimdir
    /// (Japoncada kana, diğerlerinde artikelsiz hali), uzunluk süzgeci ona bakar.
    static func dictationAnswers(_ w: Word) -> [String] {
        var answers: [String] = []
        var candidates = [w.text, w.bareText]
        if w.language == .ja {
            let kana = w.reading.components(separatedBy: "·").first?
                .trimmingCharacters(in: .whitespaces) ?? ""
            if !kana.isEmpty { candidates.append(kana) }
        }
        for candidate in candidates {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            answers.removeAll { $0 == trimmed }
            answers.append(trimmed)
        }
        return answers
    }

    /// Dikte cevabını değerlendirir. Büyük/küçük harf, baştaki/sondaki boşluk, art arda boşluk ve
    /// kesme işaretleri (’ ' ‘) yok sayılır. Japoncada hiragana ile katakana eşit sayılır. Latin
    /// alfabeli dillerde yalnızca aksan farkı `.accentsOff` (doğru sayılır); Japonca ve Korecede
    /// aksan katlaması yapılmaz (dakuten/jamo bozulmasın).
    static func dictationMatch(_ input: String, _ w: Word) -> DictationVerdict {
        let given = normalized(input, japanese: w.language == .ja)
        guard !given.isEmpty else { return .wrong }
        let answers = dictationAnswers(w).map { normalized($0, japanese: w.language == .ja) }
        if answers.contains(given) { return .exact }
        guard w.language != .ja, w.language != .ko else { return .wrong }
        let folded = accentFolded(given)
        if answers.contains(where: { accentFolded($0) == folded }) {
            return .accentsOff
        }
        return .wrong
    }

    /// Aksan katlaması. Önce aksan sayılmayan ama klavyede aksan gibi duran harfler eşlenir
    /// (ı, İ → i; ß, ẞ → ss); sonra aksanlar atılır ("İ" küçültülünce kalan birleşik nokta da).
    private static func accentFolded(_ text: String) -> String {
        var value = text
        for (from, to) in [("ı", "i"), ("İ", "i"), ("ß", "ss"), ("ẞ", "ss")] {  // l10n-ignore
            value = value.replacingOccurrences(of: from, with: to)
        }
        return value.folding(options: [.diacriticInsensitive], locale: nil)
    }

    /// Dikte karşılaştırması için sadeleştirme: küçük harf, kesme işaretsiz, tek boşluklu; Japoncada
    /// tam/yarım genişlik eşitlenir ve hiragana katakanaya çevrilir.
    private static func normalized(_ text: String, japanese: Bool = false) -> String {
        var value = text.lowercased()
        for mark in ["’", "'", "‘", "`"] { value = value.replacingOccurrences(of: mark, with: "") }
        value = value.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        if japanese {
            value = value.folding(options: [.widthInsensitive], locale: nil)
            value = value.applyingTransform(.hiraganaToKatakana, reverse: false) ?? value
        }
        return value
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
