import ActivityKit
import UIKit

/// "Günün sorusu": Dinamik Ada'da (Ada'sız iPhone'da kilit ekranında) iki şıklı kelime testi.
/// Otomatik akış (Ayarlar → Hatırlatma → `AppSettings.liveQuiz`): uygulama öne gelince günün
/// sorusu bir kez başlatılır (Activity.request yalnızca uygulama öndeyken çalışır); uygulamadan
/// çıkınca günde bir kez uyarıyla güncellenir, uyarı Ada'yı kendiliğinden genişletir.
/// Görünüm Widget/QuizLiveActivity.swift, cevap AnswerQuizIntent (Shared/QuizActivity.swift).
@MainActor
final class LiveQuiz {
    static let shared = LiveQuiz()

    private let store = WordStore.shared
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    private init() {}

    /// Telefonda Live Activity'ler açık mı (Ayarlar → LIDA → Canlı Etkinlikler).
    var isEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    // MARK: - Otomatik akış

    /// Uygulama öne geldi: ayar açıksa, bugün cevaplanmadıysa ve bugün henüz başlatılmadıysa soruyu
    /// başlatır. Önceki günlerden kalan sorular kaldırılır.
    func appBecameActive() {
        let today = LiveQuizStore.today
        for activity in activities where activity.attributes.day != today {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        let settings = AppSettings.load()
        guard settings.liveQuiz, settings.onboarded, isEnabled,
              !LiveQuizStore.answeredToday, !LiveQuizStore.startedToday,
              todayActivity == nil else { return }
        if start() != nil { LiveQuizStore.markStarted() }
    }

    /// Uygulama arka plana geçti: bugünün sorusu duruyorsa ve bugün henüz açılmadıysa Ada'da açar.
    func appEnteredBackground() {
        guard AppSettings.load().liveQuiz, !LiveQuizStore.alertedToday, !LiveQuizStore.answeredToday,
              let activity = todayActivity else { return }
        LiveQuizStore.markAlerted()
        holdBackgroundTime()
        Task { @MainActor in
            await alert(activity)
            endBackgroundTime()
        }
    }

    /// Ayar kapatıldı: duran sorular kaldırılır.
    func stop() {
        for activity in activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    // MARK: - Başlatma ve uyarı

    /// Önceki soruları kaldırır ve günün kelimesiyle yeni bir soru başlatır. Uygulama öndeyken
    /// çağrılmalı. Etkinlikler kapalıysa ya da soru kurulamazsa nil.
    @discardableResult
    func start() -> Activity<QuizActivityAttributes>? {
        guard isEnabled else { return nil }
        stop()
        guard let question = makeQuestion() else { return nil }
        let content = ActivityContent(state: question.state, staleDate: Self.endOfDay)
        do {
            return try Activity<QuizActivityAttributes>.request(attributes: question.attributes, content: content, pushType: nil)
        } catch {
            return nil
        }
    }

    /// Soruyu uyarıyla günceller: Dinamik Ada'da genişlemiş görünüm kendiliğinden açılır
    /// (Ada'sız iPhone'da kilit ekranı afişi). Uygulama öndeyken görünmez.
    func alert(_ activity: Activity<QuizActivityAttributes>) async {
        guard activity.activityState == .active else { return }
        let state = activity.content.state
        guard state.answered == nil else { return }
        let alert = AlertConfiguration(title: LocalizedStringResource("Günün sorusu"),
                                       body: LocalizedStringResource("\(state.text) ne demek?"),
                                       sound: .default)
        await activity.update(ActivityContent(state: state, staleDate: Self.endOfDay), alertConfiguration: alert)
    }

    /// Ayarlar'daki "3 saniye sonra dene": yeni bir soru başlatır, 3 saniye sonra uyarı verir.
    /// Kullanıcı bu sürede uygulamadan çıkarsa soru Ada'da açılır. Etkinlikler kapalıysa false.
    @discardableResult
    func testInThreeSeconds() -> Bool {
        guard let activity = start() else { return false }
        // Arka plana geçince kendiliğinden gelen uyarı bununla çakışmasın.
        LiveQuizStore.markAlerted()
        LiveQuizStore.markStarted()
        holdBackgroundTime()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await alert(activity)
            endBackgroundTime()
        }
        return true
    }

    // MARK: - Soru

    private struct Question {
        let attributes: QuizActivityAttributes
        let state: QuizActivityAttributes.ContentState
    }

    /// Bugün ekranındaki kelime (HomeView ile aynı sıra); yanlış şık aynı dildeki başka bir
    /// kelimenin anlamı. Akraba kelimeler (PracticeBuilder.conflicts) şık olmaz, iki doğru çıkmasın.
    private func makeQuestion() -> Question? {
        let settings = AppSettings.load()
        let index = settings.wordIndex(forSlot: settings.slot())
        guard let word = store.word(at: index, settings: settings) else { return nil }
        var pool = PracticeBuilder.deck(settings: settings, store: store)
        if pool.count < 4 { pool = store.siblings(of: word, native: settings.nativeLanguage) }
        pool = pool.filter { !PracticeBuilder.conflicts(word, $0) }
        let correct = word.shortMeaning
        guard !correct.isEmpty,
              let question = PracticeBuilder.choice(word, prompt: .word, correct: correct, pool: pool,
                                                    value: { $0.shortMeaning }),
              let wrong = question.options.indices.first(where: { $0 != question.answer })
                  .map({ question.options[$0] })
        else { return nil }
        let correctIndex = Bool.random() ? 0 : 1
        let options = correctIndex == 0 ? [correct, wrong] : [wrong, correct]
        let state = QuizActivityAttributes.ContentState(wordID: word.id, prompt: word.text,
                                                         reading: word.readingLine, options: options,
                                                         correctIndex: correctIndex, answered: nil)
        return Question(attributes: QuizActivityAttributes(day: LiveQuizStore.today, sticker: word.sticker),
                        state: state)
    }

    // MARK: - Yardımcılar

    private var activities: [Activity<QuizActivityAttributes>] { Activity<QuizActivityAttributes>.activities }

    /// Bugünün cevaplanmamış, duran sorusu.
    private var todayActivity: Activity<QuizActivityAttributes>? {
        activities.first {
            $0.attributes.day == LiveQuizStore.today && $0.activityState == .active
                && $0.content.state.answered == nil
        }
    }

    /// Gece yarısı: soru o saatten sonra bayat sayılır.
    private static var endOfDay: Date {
        let start = Calendar.current.startOfDay(for: Date())
        return Calendar.current.date(byAdding: .day, value: 1, to: start) ?? Date().addingTimeInterval(86_400)
    }

    /// Uyarı arka planda gönderilebilsin diye kısa süre çalışma izni alır.
    private func holdBackgroundTime() {
        endBackgroundTime()
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "LiveQuiz") {  // l10n-ignore
            // Apple: süre dolunca endBackgroundTask kapanış dönmeden çağrılmalı (kapanış ana iş parçacığında).
            MainActor.assumeIsolated { LiveQuiz.shared.endBackgroundTime() }
        }
    }

    private func endBackgroundTime() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
