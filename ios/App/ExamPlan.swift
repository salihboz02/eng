import Foundation

/// Bir kelime grubunda (bölüm, ünite ya da paket) ilerleme.
struct ExamProgress {
    /// Öğrenilen (yıldızlı ya da "Biliyorum" denmiş) kelime sayısı.
    let learned: Int
    /// Tekrar kutusu 3 ve üstündeki kelime sayısı (sağlam öğrenilmiş).
    let mastered: Int
    let total: Int

    /// Öğrenilen kelimelerin oranı (0…1).
    var fraction: Double { total == 0 ? 0 : Double(learned) / Double(total) }
}

/// Sınav paketlerinin planı: sıradaki bölüm, öğrenme oturumu ve bölüm testleri.
enum ExamPlan {
    /// Bir öğrenme oturumundaki kelime sayısı.
    static let sessionSize = 5
    /// Bölüm testindeki en çok soru sayısı.
    static let testLength = 10
    /// Bu kutuya ulaşan kelime "sağlam" sayılır (Leitner kutuları 1–5).
    static let masteredBox = 3

    static func isLearned(_ w: Word, journey: Journey, settings: AppSettings) -> Bool {
        settings.known.contains(w.id) || journey.stars.contains(w.id)
    }

    static func progress(_ words: [Word], journey: Journey, settings: AppSettings) -> ExamProgress {
        let learned = learnedIDs(journey: journey, settings: settings)
        let learnedCount = words.filter { learned.contains($0.id) }.count
        let mastered = words.filter { (journey.review[$0.id]?.box ?? 0) >= masteredBox }.count
        return ExamProgress(learned: learnedCount, mastered: mastered, total: words.count)
    }

    /// İzin verilen (ücretsiz ya da Premium) ve kelimeleri bitmemiş ilk bölüm; yoksa nil.
    static func nextSet(_ pack: ExamPack, store: WordStore, journey: Journey, settings: AppSettings) -> ExamSet? {
        let learned = learnedIDs(journey: journey, settings: settings)
        for unit in store.examUnits(pack) {
            for set in unit.sets where settings.allows(set) {
                if set.words.contains(where: { !learned.contains($0.id) }) { return set }
            }
        }
        return nil
    }

    /// Bölümün sıradaki en çok 5 öğrenilmemiş kelimesi (bölümdeki sırayla). Hepsi öğrenildiyse
    /// tekrar için bölümden 5 kelime; seçim gün boyunca aynı kalır.
    static func session(_ set: ExamSet, journey: Journey, settings: AppSettings, now: Date = Date()) -> [Word] {
        let learned = learnedIDs(journey: journey, settings: settings)
        let fresh = set.words.filter { !learned.contains($0.id) }
        if !fresh.isEmpty { return Array(fresh.prefix(sessionSize)) }
        var rng = SplitMix64(seed: settings.seed ^ Journey.stableHash("exam-\(set.id)-\(Journey.day(now))"))
        return Array(set.words.shuffled(using: &rng).prefix(sessionSize))
    }

    /// Yanlış şıkların havuzu: Premium'da paketin bütün kelimeleri, ücretsizde yalnızca izinli
    /// bölümlerin kelimeleri (kilitli bölümün kelimeleri şık olarak görünmesin).
    static func choicePool(_ pack: ExamPack, store: WordStore, settings: AppSettings) -> [Word] {
        if settings.premium { return store.examWords(pack) }
        return store.examUnits(pack).flatMap { unit in unit.sets.filter { settings.allows($0) } }.flatMap(\.words)
    }

    /// Kelimenin yanlış şık adayları: havuzdan kelimeyle çakışanlar (`PracticeBuilder.conflicts`:
    /// ortak anlam parçası, eş anlamlı listesinde geçme, aynı metin) çıkarılır. Sınav kelimeleri
    /// yakın anlamlı olduğundan bu süzgeç olmadan iki doğru şık çıkabilir (derive / obtain).
    static func distractors(for word: Word, in pool: [Word]) -> [Word] {
        pool.filter { !PracticeBuilder.conflicts(word, $0) }
    }

    /// Bölüm testi: en çok 10 soru; sırayla anlamı seç, kelimeyi seç, eş anlamlısını seç.
    /// Yanlış şıklar izinli bölümlerin kelimelerinden gelir (`choicePool`, `distractors`). Kelime ya da
    /// eş anlamlı sorusu kurulamazsa anlam sorusu sorulur; o da kurulamazsa (3'ten az şık) soru atlanır.
    static func test(_ set: ExamSet, store: WordStore, settings: AppSettings) -> [ChoiceQuestion] {
        let pool = choicePool(set.pack, store: store, settings: settings)
        let words = Array(set.words.shuffled().prefix(testLength))
        return words.enumerated().compactMap { i, word -> ChoiceQuestion? in
            let options = distractors(for: word, in: pool)
            let byMeaning = PracticeBuilder.choice(word, prompt: .word, correct: word.shortMeaning,
                                                   pool: options, value: { $0.shortMeaning })
            switch i % 3 {
            case 1:
                return PracticeBuilder.choice(word, prompt: .meaning, correct: word.text,
                                              pool: options, value: { $0.text }) ?? byMeaning
            case 2:
                return PracticeBuilder.synonymChoice(word, pool: options) ?? byMeaning
            default:
                return byMeaning
            }
        }
    }

    /// "Çalış" oturumunun mini testi: her kelimeye bir soru, sırayla anlamını ya da kelimenin
    /// kendisini seçtirir (`LessonPlan.quiz` gibi). Yanlış şıklar yalnızca izinli bölümlerden
    /// (`choicePool`) ve kelimeyle çakışmayanlardan (`distractors`) gelir.
    static func studyQuiz(_ words: [Word], set: ExamSet, store: WordStore, settings: AppSettings) -> [ChoiceQuestion] {
        let pool = choicePool(set.pack, store: store, settings: settings)
        let questions = words.enumerated().compactMap { i, word -> ChoiceQuestion? in
            let options = distractors(for: word, in: pool)
            let byMeaning = PracticeBuilder.choice(word, prompt: .word, correct: word.shortMeaning,
                                                   pool: options, value: { $0.shortMeaning })
            guard i % 2 == 1 else { return byMeaning }
            return PracticeBuilder.choice(word, prompt: .meaning, correct: word.text,
                                          pool: options, value: { $0.text }) ?? byMeaning
        }
        return questions.shuffled()
    }

    /// Eş anlamlı testi: eş anlamlısı olan kelimelerden en çok 10 soru (karışık sırayla).
    /// Şık havuzu kelimenin kendi listesi; sınav kelimesinde izinli bölümler (`choicePool`).
    /// Şıkları kurulamayan (3'ten az) kelime atlanır.
    static func synonymTest(_ words: [Word], store: WordStore, settings: AppSettings) -> [ChoiceQuestion] {
        var questions: [ChoiceQuestion] = []
        var pools: [ExamPack: [Word]] = [:]
        for word in words.shuffled() where !word.synonyms.isEmpty {
            let pool: [Word]
            if let pack = word.exam {
                if let cached = pools[pack] {
                    pool = cached
                } else {
                    pool = choicePool(pack, store: store, settings: settings)
                    pools[pack] = pool
                }
            } else {
                pool = store.siblings(of: word, native: .tr)
            }
            if let question = PracticeBuilder.synonymChoice(word, pool: pool) {
                questions.append(question)
                if questions.count == testLength { break }
            }
        }
        return questions
    }

    /// Öğrenilen kelimelerin kimlikleri: gökyüzündeki yıldızlar ve "Biliyorum" listesi.
    private static func learnedIDs(journey: Journey, settings: AppSettings) -> Set<String> {
        Set(journey.stars).union(settings.known)
    }
}
