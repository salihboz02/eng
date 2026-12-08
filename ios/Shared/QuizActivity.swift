import Foundation
import ActivityKit
import AppIntents

// MARK: - Günün sorusu (Live Activity)

/// Dinamik Ada'daki ve kilit ekranındaki iki şıklı "Günün sorusu". Uygulama başlatır
/// (App/LiveQuiz.swift), görünümü widget çizer (Widget/QuizLiveActivity.swift), cevabı
/// `AnswerQuizIntent` işler. İki hedefe de girer.
struct QuizActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Sorulan kelimenin kimliği (Word.id).
        var wordID: String
        /// Öğrenilen dildeki kelime.
        var prompt: String
        /// Okunuş (Japonca, Korece); yoksa nil.
        var reading: String?
        /// Tam iki anlam; biri doğru.
        var options: [String]
        var correctIndex: Int
        /// Seçilen şık; cevaplanmadıysa nil.
        var answered: Int?

        /// Kelimenin kendisi (çeviri anahtarlarında `.text` biçim belirteci %@ olarak tanınır).
        var text: String { prompt }

        /// Cevap verildi ve doğru mu?
        var isCorrect: Bool { answered == correctIndex }
    }

    /// Sorunun günü ("yyyy-MM-dd", Journey.day); günde bir soru.
    var day: String
    /// Kelimenin çıkartması (Word.sticker).
    var sticker: String
}

/// Ada'da verilen cevabın sonucu. Uygulama sonraki açılışta okuyup XP verir (AppModel.syncLiveQuiz).
struct LiveQuizResult: Codable {
    var day: String
    var wordID: String
    var correct: Bool
    var date: Date
}

/// Günün sorusunun App Group'taki işaretleri (AppSettings.defaults; widget ve uygulama aynısını görür).
enum LiveQuizStore {
    private static let resultKey = "liveQuizResult"
    /// Bugün cevaplandı mı (gün).
    private static let answeredKey = "liveQuizAnswered"
    /// Bugün Ada'da açıldı mı (gün; günde bir kez kendiliğinden).
    private static let alertedKey = "liveQuizAlerted"
    /// Bugün kendiliğinden başlatıldı mı (gün; kullanıcı kapattıysa aynı gün tekrar açılmaz).
    private static let startedKey = "liveQuizStarted"
    /// Bugün XP verildi mi (gün; deneme düğmesiyle tekrar tekrar XP toplanmasın).
    private static let rewardedKey = "liveQuizRewarded"

    static var today: String { Journey.day(Date()) }

    static func save(_ result: LiveQuizResult) {
        let d = AppSettings.defaults
        if let data = try? JSONEncoder().encode(result) { d.set(data, forKey: resultKey) }
        d.set(result.day, forKey: answeredKey)
    }

    /// Bekleyen sonucu alır ve siler.
    static func takeResult() -> LiveQuizResult? {
        let d = AppSettings.defaults
        guard let data = d.data(forKey: resultKey) else { return nil }
        d.removeObject(forKey: resultKey)
        return try? JSONDecoder().decode(LiveQuizResult.self, from: data)
    }

    static var answeredToday: Bool { AppSettings.defaults.string(forKey: answeredKey) == today }
    static var alertedToday: Bool { AppSettings.defaults.string(forKey: alertedKey) == today }
    static var startedToday: Bool { AppSettings.defaults.string(forKey: startedKey) == today }

    static func markAlerted() { AppSettings.defaults.set(today, forKey: alertedKey) }
    static func markStarted() { AppSettings.defaults.set(today, forKey: startedKey) }

    /// Günün ilk cevabıysa true döner ve günü işaretler; sonraki cevaplar XP almaz.
    static func claimReward(day: String) -> Bool {
        let d = AppSettings.defaults
        guard d.string(forKey: rewardedKey) != day else { return false }
        d.set(day, forKey: rewardedKey)
        return true
    }
}

/// Ada'daki ya da kilit ekranındaki şık düğmesi. Live Activity niyeti uygulamanın sürecinde çalışır:
/// cevabı etkinliğe yazar (doğru yeşil, yanlış kırmızı), sonucu kaydeder ve etkinliği birkaç saniye
/// sonra kaldırır.
struct AnswerQuizIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Günün sorusunu cevapla"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Şık")
    var choice: Int

    @Parameter(title: "Etkinlik")
    var activityID: String

    init() {}

    init(choice: Int, activityID: String) {
        self.choice = choice
        self.activityID = activityID
    }

    func perform() async throws -> some IntentResult {
        guard let activity = Activity<QuizActivityAttributes>.activities.first(where: { $0.id == activityID })
        else { return .result() }
        var state = activity.content.state
        // İki kez basılırsa ilk cevap geçerli.
        guard state.answered == nil, state.options.indices.contains(choice) else { return .result() }
        state.answered = choice
        let content = ActivityContent(state: state, staleDate: nil)
        await activity.update(content)
        LiveQuizStore.save(LiveQuizResult(day: activity.attributes.day, wordID: state.wordID,
                                          correct: state.isCorrect, date: Date()))
        // Sonuç Ada'da biraz görünsün; kilit ekranında 8 saniye daha kalır.
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(8)))
        return .result()
    }
}
