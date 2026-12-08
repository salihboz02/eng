import Foundation
import UserNotifications

/// Yerel bildirimler; hiçbir sunucu yok, hepsi telefonda kurulur.
/// - Günlük hatırlatma: seçilen saatte, o günün kelimesiyle.
/// - Gün içi hatırlatmalar (günlük hatırlatma açıkken her zaman; ayrı düğmesi yok): 11.00–20.30
///   arasında rastgele bir saatte kısa, merak uyandıran bir bildirim (sıradaki kelimeden ipucu,
///   seri, tekrar kutusu, kısa test…). Çoğu gün bir tane, bazı günler iki; sessiz gelir.
/// Uygulama her arka plana geçtiğinde önümüzdeki günler yeniden kurulur, böylece o gün zaten
/// çalışıldıysa bugünkü gelmez.
enum Reminders {
    private static let prefix = "daily-reminder-"
    private static let days = 7
    /// Gün içi hatırlatma kimlikleri "day-nudge-<gün>-<sıra>"; yeniden kurulumda hepsi silinir.
    private static let nudgePrefix = "day-nudge-"
    /// Bir günde en çok kaç gün içi hatırlatma.
    private static let nudgesPerDay = 2
    /// iOS bekleyen yerel bildirimlerden yalnızca en yakın 64'ünü saklar.
    private static let pendingLimit = 64
    /// Gün içi hatırlatmaların saat aralığı, gece yarısından dakika (11.00–20.30).
    private static let nudgeWindow = (11 * 60)...(20 * 60 + 30)
    /// Gün içi hatırlatma, günlük hatırlatma saatine ve uygulamanın son kullanıldığı ana en az bu
    /// kadar dakika uzak olur.
    private static let nudgeGap = 120
    /// Aynı günün iki gün içi hatırlatması arasında en az bu kadar dakika olur.
    private static let nudgeSpacing = 180

    /// İzin ister; daha önce verildiyse sormadan true döner.
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        default:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
    }

    /// Kullanıcı bildirimleri iOS Ayarlar'ından kapatmış mı?
    static func isDenied() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Bekleyen hatırlatmaları siler ve açıksa önümüzdeki 7 günü yeniden kurar.
    static func reschedule(settings: AppSettings, journey: Journey, store: WordStore, now: Date = Date()) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: (0...days).map { "\(prefix)\($0)" } + nudgeIDs)
        // Uygulama kullanıldı: bildirim merkezinde kalmış eski gün içi hatırlatmalar artık bayat.
        center.removeDeliveredNotifications(withIdentifiers: nudgeIDs)
        guard settings.reminderOn, settings.onboarded else { return }

        let calendar = Calendar.current
        let hour = settings.reminderMinutes / 60, minute = settings.reminderMinutes % 60
        let streak = journey.currentStreak(now: now)
        var scheduled = 0
        for offset in 0...days where scheduled < days {
            // Bugün zaten çalıştıysan bugünün hatırlatması gelmez.
            if offset == 0 && journey.isActive(on: now) { continue }
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fire > now
            else { continue }

            let content = UNMutableNotificationContent()
            if let word = store.word(at: settings.wordIndex(forSlot: settings.slot(at: fire)), settings: settings) {
                content.title = "\(word.language.flag) \(word.text)"
                content.body = word.meaning
            } else {
                content.title = String(localized: "Günün kelimesi hazır")
            }
            if offset == 0 && streak > 0 {
                content.subtitle = String(localized: "🔥 \(streak) günlük serin bugün bozulmasın")
            } else {
                content.subtitle = String(localized: "Bugünkü görevlerin seni bekliyor")
            }
            content.sound = .default
            content.threadIdentifier = "daily"

            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(UNNotificationRequest(identifier: "\(prefix)\(offset)", content: content, trigger: trigger))
            scheduled += 1
        }

        // Gün içi dürtmeler günlük hatırlatmaya bağlı: hatırlatma açıksa (yukarıdaki guard) kurulur.
        scheduleNudges(settings: settings, journey: journey, store: store, now: now,
                       budget: pendingLimit - scheduled)
    }

    // MARK: - Gün içi hatırlatmalar

    /// Gün içi hatırlatma türleri; ağırlık seçilme sıklığıdır (gerçek kelime ve seri daha sık gelir).
    private enum NudgeKind: CaseIterable {
        case word, streak, review, level, quest, sky, quiz, lesson

        var weight: Int {
            switch self {
            case .word, .streak: return 3
            case .review, .level: return 2
            case .quest, .sky, .quiz, .lesson: return 1
            }
        }
    }

    /// Kurulabilecek bütün gün içi hatırlatma kimlikleri.
    private static var nudgeIDs: [String] {
        (0...days).flatMap { day in (0..<nudgesPerDay).map { "\(nudgePrefix)\(day)-\($0)" } }
    }

    /// Önümüzdeki 7 günün gün içi hatırlatmalarını kurar (en çok `budget` tane). Saatler gün ve
    /// kullanıcının tohumundan seçilir: aynı gün için her yeniden kurulumda aynı saatler çıkar,
    /// yalnızca içerik tazelenir.
    private static func scheduleNudges(settings: AppSettings, journey: Journey, store: WordStore,
                                       now: Date, budget: Int) {
        let center = UNUserNotificationCenter.current()
        let calendar = Calendar.current
        // Bugün uygulamada bir şey yapıldıysa (kelime, dinleme, ders, pratik…) bugünkü gelmez.
        let usedToday = journey.isActive(on: now) || journey.lessonsDone(on: now) > 0
            || journey.questDay == Journey.day(now)
        // Uygulamadan yeni çıkan kullanıcıya hemen bildirim gitmesin.
        let earliest = now.addingTimeInterval(TimeInterval(nudgeGap * 60))
        var added = 0
        var plannedDays = 0
        var last: NudgeKind?
        for offset in 0...days where plannedDays < days && added < budget {
            if offset == 0 && usedToday { continue }
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            var planned = false
            for (index, minutes) in nudgeTimes(on: day, settings: settings).enumerated() where added < budget {
                guard let fire = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day),
                      fire > earliest
                else { continue }
                var rng = SplitMix64(seed: settings.seed ^ Journey.stableHash("nudge-pick|\(Journey.day(day))|\(index)"))
                guard let picked = nudge(at: fire, avoiding: last, rng: &rng,
                                         settings: settings, journey: journey, store: store)
                else { continue }
                picked.content.threadIdentifier = "nudge"

                let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                center.add(UNNotificationRequest(identifier: "\(nudgePrefix)\(offset)-\(index)",
                                                 content: picked.content, trigger: trigger))
                added += 1
                planned = true
                last = picked.kind
            }
            if planned { plannedDays += 1 }
        }
    }

    /// Günün gün içi hatırlatma saatleri (gece yarısından dakika, artan sırada). Gün ve kullanıcının
    /// tohumundan seçilir; günlük hatırlatma saatine 2 saatten yakın olmaz.
    private static func nudgeTimes(on day: Date, settings: AppSettings) -> [Int] {
        let key = Journey.day(day)
        var rng = SplitMix64(seed: settings.seed ^ Journey.stableHash("nudge-time|\(key)"))
        let reminder = settings.reminderMinutes
        let candidates = stride(from: nudgeWindow.lowerBound, through: nudgeWindow.upperBound, by: 5)
            .filter { abs($0 - reminder) >= nudgeGap }
        guard !candidates.isEmpty else { return [] }
        let first = candidates[Int(rng.next() % UInt64(candidates.count))]
        // Bazı günler (yaklaşık dörtte bir) ikinci bir hatırlatma gelir; iki gün üst üste olmaz.
        guard wantsSecondNudge(on: key, seed: settings.seed),
              !wantsSecondNudge(on: Journey.day(day, offset: -1), seed: settings.seed)
        else { return [first] }
        let rest = candidates.filter { abs($0 - first) >= nudgeSpacing }
        guard !rest.isEmpty else { return [first] }
        return [first, rest[Int(rng.next() % UInt64(rest.count))]].sorted()
    }

    private static func wantsSecondNudge(on day: String, seed: UInt64) -> Bool {
        var rng = SplitMix64(seed: seed ^ Journey.stableHash("nudge-two|\(day)"))
        return rng.next() % 4 == 0
    }

    /// Bu an için bir gün içi hatırlatma. Tür ağırlıklı rastgele seçilir, bir öncekiyle aynı tür
    /// gelmez; seçilen tür o an uygun değilse (seri yok, tekrar kutusu boş…) başka tür denenir.
    private static func nudge(at fire: Date, avoiding last: NudgeKind?, rng: inout SplitMix64,
                              settings: AppSettings, journey: Journey, store: WordStore)
        -> (kind: NudgeKind, content: UNMutableNotificationContent)? {
        var options = NudgeKind.allCases.filter { $0 != last }
        while !options.isEmpty {
            let total = options.reduce(0) { $0 + $1.weight }
            var roll = Int(rng.next() % UInt64(total))
            var chosen = options[options.count - 1]
            for option in options {
                if roll < option.weight {
                    chosen = option
                    break
                }
                roll -= option.weight
            }
            if let content = nudgeContent(chosen, at: fire, rng: &rng, settings: settings,
                                          journey: journey, store: store) {
                return (chosen, content)
            }
            options.removeAll { $0 == chosen }
        }
        return nil
    }

    /// Türün bildirim içeriği; o an uygun değilse nil. Hepsi gerçek veriden: kelime WordStore'dan,
    /// seri, tekrar kutusu, seviye ve görevler Journey'den (o güne kadar yeni etkinlik yok sayılarak;
    /// etkinlik olursa uygulama zaten yeniden kurar).
    private static func nudgeContent(_ kind: NudgeKind, at fire: Date, rng: inout SplitMix64,
                                     settings: AppSettings, journey: Journey,
                                     store: WordStore) -> UNMutableNotificationContent? {
        let content = UNMutableNotificationContent()
        switch kind {
        case .word:
            // O saatte widget'ta ve Bugün ekranında görünecek kelime.
            guard let word = store.word(at: settings.wordIndex(forSlot: settings.slot(at: fire)), settings: settings)
            else { return nil }
            let cloze = PracticeBuilder.blank(word)?.sentence
            let letters = letterHint(word)
            if (cloze != nil || letters != nil) && rng.next() % 3 != 0 {
                // Anlamı ver, kelimeyi sor; ipucu örnek cümledeki boşluk ya da ilk harf.
                content.title = String(localized: "\(word.language.flag) “\(word.shortMeaning)” nasıl denir?")
                if let cloze {
                    content.body = cloze
                } else if let detail = letters {
                    content.body = String(localized: "İpucu: \(detail)")
                }
            } else {
                // Kelimeyi ver, anlamını sor.
                content.title = String(localized: "\(word.language.flag) “\(word.text)” ne demek?")
                if let reading = word.readingLine { content.subtitle = reading }
                content.body = String(localized: "Biliyorsan harika; bilmiyorsan öğrenmesi 10 saniye.")
            }
        case .streak:
            // Seri o gün hâlâ sürüyorsa: önceki gün çalışılmış, o gün henüz değil.
            let streak = journey.currentStreak(now: fire)
            guard streak > 0 else { return nil }
            content.title = String(localized: "🔥 \(streak) günlük serini koru")
            content.body = String(localized: "Tek bir kelimeye göz atmak bile yeter.")
        case .review:
            let count = journey.dueReviews(now: fire).count
            guard count > 0 else { return nil }
            content.title = String(localized: "🔁 Tekrar kutunda \(count) kelime var")
            content.body = String(localized: "Unutmadan önce hızlı bir tekrar; bir dakika bile sürmez.")
        case .level:
            guard journey.xpToNextLevel <= 50 else { return nil }
            content.title = String(localized: "🚀 Seviye atlamana \(journey.xpToNextLevel) XP kaldı")
            content.body = String(localized: "Kısa bir tur yeter. Sıradaki unvanını merak etmiyor musun?")
        case .quest:
            let open = Journey.quests(on: fire, seed: settings.seed).filter { !journey.isDone($0, on: fire) }
            guard !open.isEmpty else { return nil }
            let quest = open[Int(rng.next() % UInt64(open.count))]
            content.title = "🎯 \(quest.title)"
            content.body = String(localized: "Bugünkü görevlerinden biri. Bitirince +\(QuestKind.reward) XP.")
        case .sky:
            guard journey.stars.count >= 3 else { return nil }
            content.title = String(localized: "✨ Gökyüzünde \(journey.stars.count) yıldızın var")
            content.body = String(localized: "Her öğrendiğin kelime yeni bir yıldız. Bugün bir tane daha?")
        case .quiz:
            content.title = String(localized: "⚡ 1 dakikalık test")
            content.body = String(localized: "Kaç kelimeyi hatırlıyorsun? Kısa bir tur atıp gör.")
        case .lesson:
            guard journey.lessonsDone(on: fire) == 0 else { return nil }
            content.title = String(localized: "📖 Bugünkü dersin hazır")
            content.body = String(localized: "Yeni kelimeler, kartlar ve kısa bir test. Birkaç dakika yeter.")
        }
        return content
    }

    /// Latin yazılı kelimede ilk harf ve harf sayısı: "r _ _ _ _ _ _ _ _"; artikel açık kalır
    /// ("el p _ _ _ _"). Japonca ve Korecede ya da üç harften kısa kelimede nil.
    private static func letterHint(_ word: Word) -> String? {
        guard !word.language.showsReading else { return nil }
        let bare = word.bareText
        guard bare.filter(\.isLetter).count >= 3 else { return nil }
        let article = String(word.text.dropLast(bare.count))
        var parts: [String] = []
        for piece in bare.split(separator: " ") {
            var marks: [String] = []
            for (index, character) in piece.enumerated() {
                marks.append(index == 0 || !character.isLetter ? String(character) : "_")
            }
            parts.append(marks.joined(separator: " "))
        }
        return article + parts.joined(separator: "   ")
    }
}
