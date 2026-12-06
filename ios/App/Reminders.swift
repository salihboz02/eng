import Foundation
import UserNotifications

/// Günlük hatırlatma: seçilen saatte, o günün kelimesiyle gelen yerel bildirim.
/// Hiçbir sunucu yok; bildirimler telefonda kurulur. Uygulama her arka plana geçtiğinde
/// önümüzdeki günler yeniden kurulur, böylece o gün zaten çalışıldıysa bugünkü gelmez.
enum Reminders {
    private static let prefix = "daily-reminder-"
    private static let days = 7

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
        center.removePendingNotificationRequests(withIdentifiers: (0...days).map { "\(prefix)\($0)" })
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
    }
}
