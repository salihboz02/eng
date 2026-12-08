import SwiftUI
import WidgetKit
import AVFoundation

/// Favori ekleme/çıkarma sonucu.
enum FavoriteResult {
    case added, removed, limitReached
}

/// Uygulama durumu. Ayar değişince kaydeder ve widget'ları yeniler.
final class AppModel: ObservableObject {
    @Published var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            WidgetCenter.shared.reloadAllTimelines()
            if settings.reminderOn != oldValue.reminderOn
                || settings.reminderMinutes != oldValue.reminderMinutes
                || settings.pair != oldValue.pair {
                refreshReminders()
            }
        }
    }

    /// XP, seri, görevler, rozetler ve gökyüzü.
    @Published private(set) var journey: Journey
    /// Seçili sekme (seri widget'ı İlerleme'yi açar).
    @Published var tab: AppTab = .today
    /// Sırada bekleyen kutlamalar.
    @Published private(set) var toasts: [Toast] = []
    /// Ana ekranın ödeme ekranını açması isteniyor (widget bağlantısı, davet kartı).
    @Published var paywallRequested = false
    /// Puan isteme penceresi gösterilsin (MainTabView gösterir).
    @Published var reviewRequested = false
    @Published private(set) var usage = DailyUsage.load()
    /// Biten yol günü için kutlama ekranı; İlerleme sekmesindeki yol (PathView) gösterir ve temizler.
    @Published var pathCelebration: PathCelebration?

    let store = WordStore.shared
    private let speech = AVSpeechSynthesizer()

    init() {
        let loaded = AppSettings.load()
        settings = loaded
        if let stored = Journey.stored() {
            journey = stored
        } else {
            // İlk açılış ya da önceki sürümden geçiş: bilinen kelimeler gökyüzüne yıldız olur.
            var fresh = Journey()
            fresh.adopt(known: loaded.known)
            fresh.save()
            journey = fresh
        }
    }

    var isPremium: Bool { settings.premium }

    /// Ana ekran widget'ındaki "Sonraki" düğmesi sırayı (shift) diskte ilerletir; burada alınır.
    func syncFromWidget() {
        let stored = AppSettings.load()
        if stored.shift != settings.shift { settings.shift = stored.shift }
    }

    /// Dinamik Ada'daki "Günün sorusu"nun cevabı (AnswerQuizIntent App Group'a yazar) burada alınır:
    /// aynı gün cevaplandıysa tekrar kutusunu günceller ve günün ilk cevabına tekrar olayı gibi XP verir. Önceki günden kalan sonuç yalnızca silinir (bugünün serisine sayılmasın).
    func syncLiveQuiz() {
        guard let result = LiveQuizStore.takeResult(), result.day == Journey.day(Date()) else { return }
        journey.grade(result.wordID, correct: result.correct)
        // XP günde bir kez (deneme düğmesiyle sınırsız XP toplanmasın).
        if LiveQuizStore.claimReward(day: result.day) { record(.review(correct: result.correct)) }
    }

    /// Kutlama dışındaki kısa bildirimler (ör. Ayarlar'daki uyarılar) için.
    func showToast(_ toast: Toast) {
        toasts = Array((toasts + [toast]).prefix(5))
    }

    // MARK: - Yedek (Ayarlar → Hesap)

    /// Buluta yüklenecek ilerleme.
    var backupSnapshot: Backup { Backup(settings: settings, journey: journey) }

    /// Buluttaki yedeği bu telefona uygular (Premium durumu değişmez).
    func restore(_ backup: Backup) {
        var restored = settings
        backup.apply(to: &restored)
        settings = restored
        journey = backup.journey
        journey.save()
        WidgetCenter.shared.reloadAllTimelines()
        refreshReminders()
    }

    func setPremium(_ value: Bool) {
        if settings.premium != value { settings.premium = value }
    }

    /// Bugün kalan ücretsiz hak (Premium'da sınırsız).
    func remainingUses(_ feature: DailyUsage.Feature) -> Int {
        isPremium ? Int.max : max(0, DailyUsage.freeLimit - usage.used(feature))
    }

    /// Ücretsiz haktan bir tane düşer. Hak kalmadıysa false.
    @discardableResult
    func useFeature(_ feature: DailyUsage.Feature) -> Bool {
        if isPremium { return true }
        guard remainingUses(feature) > 0 else { return false }
        usage.add(feature)
        usage.save()
        return true
    }

    /// Kelime favorilerde mi?
    func isFavorite(_ w: Word) -> Bool { settings.favorites.contains(w.id) }

    /// Favoriye ekler ya da çıkarır. Premium değilken favori sayısı sınırda ise ekleme yapılmaz.
    func toggleFavorite(_ w: Word) -> FavoriteResult {
        if isFavorite(w) {
            settings.favorites.removeAll { $0 == w.id }
            return .removed
        }
        // Sınır şu anki öğrenilen dilin favorilerine göre: başka dildeki ya da artık bulunamayan
        // kimlikler burada görünmediği için silinemez, sınırı doldurmamalı.
        guard isPremium || favoriteCount < AppSettings.freeFavoriteLimit else { return .limitReached }
        settings.favorites.insert(w.id, at: 0)
        return .added
    }

    /// Şu anki öğrenilen dile ait favori sayısı.
    var favoriteCount: Int { store.favoriteWords(settings: settings).count }

    /// Metni seslendirir; dil verilmezse öğrenilen dil.
    func speak(_ text: String, language: Language? = nil) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: (language ?? settings.targetLanguage).voiceCode)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        speech.speak(utterance)
        record(.listen)
    }

    /// Uygulamada ve widget'ta sıradaki kelimeye geç.
    func next() {
        settings.shift += 1
        record(.browse)
    }

    /// Kamerayla bulunan kelimeyi koleksiyonun başına ekler ("kelime|anlam").
    func addHunted(word: String, meaning: String) {
        var list = settings.hunted.filter { !$0.hasPrefix(word + "|") }
        list.insert("\(word)|\(meaning)", at: 0)
        settings.hunted = list
    }

    func markKnown(_ word: Word) {
        settings.known.insert(word.id)
        record(.learn(word.id))
    }

    func resetKnown() {
        settings.known.removeAll()
    }

    // MARK: - İlerleme

    /// Bir öğrenme olayını kaydeder (XP, seri, görevler, rozetler); önemli anlarda kutlar.
    func record(_ event: JourneyEvent) {
        let before = streakSnapshot
        let update = journey.record(event, seed: settings.seed)
        journey.save()
        if streakSnapshot != before {
            WidgetCenter.shared.reloadTimelines(ofKind: Journey.widgetKind)
        }
        celebrate(update)
    }

    /// Yol haritasında sıradaki günü başlatır. `skipWait`: "Hemen devam et" (yalnızca Premium'da
    /// beklemeyi atlar; ücretsizde takvim gününde en çok bir yeni gün). Başladıysa true.
    @discardableResult
    func startPathDay(skipWait: Bool = false) -> Bool {
        let started = journey.startPathDay(force: skipWait && isPremium)
        if started { journey.save() }
        return started
    }

    /// Tekrar cevabı: doğruysa kelime bir üst kutuya, yanlışsa 1. kutuya; XP ve görev işlenir.
    func review(_ word: Word, correct: Bool) {
        journey.grade(word.id, correct: correct)
        record(.review(correct: correct))
    }

    /// Oyunda bilinemeyen kelime tekrar kutusuna (1. kutu, yarın) girer.
    func missed(_ word: Word) {
        journey.grade(word.id, correct: false)
        journey.save()
    }

    func dismissToast(_ toast: Toast) {
        toasts.removeAll { $0.id == toast.id }
    }

    /// Seri widget'ında görünen değerler; değişince widget yenilenir.
    private var streakSnapshot: [Int] {
        [journey.currentStreak(), journey.doneCount(seed: settings.seed), journey.level, journey.isActive() ? 1 : 0]
    }

    private func celebrate(_ update: JourneyUpdate) {
        var queue: [Toast] = []
        for quest in update.quests {
            queue.append(Toast(symbol: quest.symbol, title: String(localized: "Görev tamam · +\(QuestKind.reward) XP"), detail: quest.title))
        }
        if update.allQuests {
            queue.append(Toast(symbol: "sparkles", title: String(localized: "Bugünün görevleri bitti!"),
                               detail: String(localized: "Bonus +\(QuestKind.bonus) XP. Yarın yeni görevler gelecek."),
                               share: .sky))
        }
        if let level = update.levelUp {
            queue.append(Toast(symbol: "star.circle.fill", title: String(localized: "Seviye \(level): \(Journey.rankName(level))"),
                               detail: String(localized: "Yeni bir seviyeye yükseldin"), share: .sky))
        }
        for task in update.pathTasks {
            let xp = PathPlan.taskXP
            queue.append(Toast(symbol: task.kind.symbol, title: String(localized: "Yol görevi tamam · +\(xp) XP"),
                               detail: task.title))
        }
        if let n = update.pathDayDone {
            queue.append(Toast(symbol: "map.fill", title: String(localized: "\(n). gün tamam!"),
                               detail: isPremium ? String(localized: "İstersen hemen \(n + 1). güne devam et.")
                                                 : String(localized: "Yarın \(n + 1). gün açılır."),
                               share: .sky))
            let dayTotal = journey.pathTasksDone * PathPlan.taskXP + PathPlan.dayXP
                + (update.pathChest ? PathPlan.chestXP : 0)
            pathCelebration = PathCelebration(day: n, stars: journey.pathRecord(for: n)?.stars ?? 1,
                                              xp: dayTotal, chest: update.pathChest)
        }
        if update.pathChest {
            let xp = PathPlan.chestXP
            queue.append(Toast(symbol: "gift.fill", title: String(localized: "Sandık açıldı · +\(xp) XP"),
                               detail: String(localized: "Yedi günü bitirdin, ödülün hazır.")))
        }
        for badge in update.badges {
            queue.append(Toast(symbol: badge.symbol, title: String(localized: "Yeni rozet: \(badge.title)"), detail: badge.detail,
                               share: .badge(badge)))
        }
        // Çok sayıda kutlama birikmesin.
        toasts = Array((toasts + queue).prefix(5))

        let happy = (update.allQuests && journey.currentStreak() >= 3)
            || (update.levelUp ?? 0) >= 3
            || update.badges.contains(.streak7)
            || update.pathChest
        if happy { askForReviewOncePerVersion() }
    }

    /// Bu sürümde daha önce sorulmadıysa puan isteme penceresini ister.
    private func askForReviewOncePerVersion() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let key = "reviewAskedVersion"
        guard UserDefaults.standard.string(forKey: key) != version else { return }
        UserDefaults.standard.set(version, forKey: key)
        reviewRequested = true
    }

    // MARK: - Hatırlatma

    func refreshReminders() {
        Reminders.reschedule(settings: settings, journey: journey, store: store)
    }
}
