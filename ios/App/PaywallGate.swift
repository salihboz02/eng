import SwiftUI
import UIKit
import Observation

/// Ders veya oyun turundan sonra açılabilen ödeme ekranı için günlük sınır.
/// Sayaçlar cihazda saklanır. Ders ve oyun hakkı ekranları da aynı sayaca girer.
enum PaywallSchedule {
    private enum Key {
        static let day = "paywall.day"  // l10n-ignore
        static let count = "paywall.count"  // l10n-ignore
    }

    /// Kendiliğinden açılan ekran takvim gününde en çok kaç kez.
    static let dailyLimit = 1

    private static var defaults: UserDefaults { .standard }

    /// Deneme sürümündeki "Açılışı yeniden göster" işlemi günlük sayacı sıfırlar.
    static func reset() {
        for key in [Key.day, Key.count] {
            defaults.removeObject(forKey: key)
        }
    }

    static func allows(now: Date = Date()) -> Bool {
        let today = Journey.day(now)
        let count = defaults.string(forKey: Key.day) == today ? defaults.integer(forKey: Key.count) : 0
        return count < dailyLimit
    }

    /// Ekran gerçekten açıldı: günün sayacı artar.
    static func recordShown(now: Date = Date()) {
        let today = Journey.day(now)
        let count = defaults.string(forKey: Key.day) == today ? defaults.integer(forKey: Key.count) : 0
        defaults.set(today, forKey: Key.day)
        defaults.set(count + 1, forKey: Key.count)
    }
}

/// Ders veya oyun tamamlandıktan sonra ödeme ekranını açmadan önce Premium durumunu,
/// uygulama turunu, diğer açık sayfaları ve günlük sınırı kontrol eder.
@Observable
@MainActor
final class PaywallGate {
    /// Kapının açtığı ekrandaki not (Premium kategori ya da sınav seçiliyse onu hatırlatır).
    private(set) var note: String?
    /// Şu an açık ödeme ekranını kapı mı açtı? (Sayaç yalnız bunlarda artar.)
    private var opened = false
    private var counted = false
    init() {}

    /// Engel yoksa ve kural izin veriyorsa ödeme ekranını açar; açtıysa true.
    @discardableResult
    func present(model: AppModel, premium: PremiumStore, tour: CoachTour?) -> Bool {
        guard premium.entitlementsChecked,
              !premium.isActive, !model.isPremium,
              model.settings.onboarded,
              UserDefaults.standard.bool(forKey: CoachTourView.doneKey),
              tour?.isActive != true,
              !model.paywallRequested,
              !PresentationProbe.somethingPresented
        else { return false }
        guard PaywallSchedule.allows() else { return false }
        note = Self.note(for: model)
        opened = true
        counted = false
        model.paywallRequested = true
        return true
    }

    /// Ödeme ekranı göründü: kapı açtıysa sayaç bir kez artar.
    func sheetAppeared() {
        guard opened, !counted else { return }
        counted = true
        PaywallSchedule.recordShown()
    }

    /// Ödeme ekranı kapandı: not temizlenir (başka yerden açılan ekranda görünmesin).
    func sheetDismissed() {
        opened = false
        counted = false
        note = nil
    }

    /// Premium bir kategori ya da (İngilizce–Türkçe çiftinde) sınav paketi seçiliyse onu hatırlatan not.
    private static func note(for model: AppModel) -> String? {
        let s = model.settings
        if s.topics.contains(where: { !$0.isFree }) {
            return String(localized: "Seçtiğin kategorilerin bazıları Premium'a özel")
        }
        if let exam = s.activeExam {
            return String(localized: "\(exam.title) paketinin tamamı Premium'a özel")
        }
        return nil
    }
}

/// Kendiliğinden açılan ödeme ekranının engel denetimi.
@MainActor
enum PresentationProbe {
    /// Ekranda başka bir sayfa (sheet, tam ekran, uyarı) açık mı?
    static var somethingPresented: Bool {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        guard let key = windows.first(where: { $0.isKeyWindow }) else { return false }
        return key.rootViewController?.presentedViewController != nil
    }
}
