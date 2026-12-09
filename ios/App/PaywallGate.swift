import SwiftUI
import UIKit
import Observation

/// Kendiliğinden açılan ödeme ekranının sıklık kuralı. Sayaçlar `UserDefaults.standard`'da
/// (yalnız bu cihazda; widget okumaz). Ne zaman denendiği: açılış soruları biter bitmez (uygulama
/// turundan önce; ekran kapanınca tur başlar), uygulama öne gelince ve bir ders ya da oyun turu bitip
/// ekranı kapanınca. Hepsi aynı sayaca sayılır.
///
/// - Açılış (`.onboarding`): kurulum günü açılış soruları bitince bir kez.
/// - Öne gelme ve ders/oyun sonu (`.launch`, `.milestone`): takvim gününde en çok 1 kez. O gün
///   ödeme ekranı zaten gösterildiyse (açılıştaki dahil, elle açılan ders/oyun sınırı ekranı da) açılmaz.
///
/// Ekran her zaman kapatılabilir (kapat düğmesi en baştan görünür); ücretsiz sürüm tam kullanılabilir.
enum PaywallSchedule {
    /// Ödeme ekranını ne açmak istiyor?
    enum Trigger {
        /// Açılış soruları bitti (yeni kurulum); uygulama turu ekran kapanınca başlar.
        case onboarding
        /// Uygulama öne geldi (açılış ya da geri dönüş).
        case launch
        /// Bir ders ya da oyun turu bitti ve ekranı kapandı (kullanıcının işini bölmeyen an).
        case milestone
    }

    private enum Key {
        static let firstDay = "paywall.firstDay"  // l10n-ignore
        static let day = "paywall.day"  // l10n-ignore
        static let count = "paywall.count"  // l10n-ignore
        static let lastShown = "paywall.lastShown"  // l10n-ignore
        static let legacy = "paywall.legacy"  // l10n-ignore
    }

    /// Kendiliğinden açılan ekran (açılıştaki hariç) takvim gününde en çok kaç kez.
    static let dailyLimit = 1

    private static var defaults: UserDefaults { .standard }

    /// Açılış bu sürümde bitti: bugün kurulum günü sayılır. `OnboardingView.finish` çağırır.
    static func markNewInstall(now: Date = Date()) {
        guard defaults.string(forKey: Key.firstDay) == nil else { return }
        defaults.set(Journey.day(now), forKey: Key.firstDay)
        defaults.set(false, forKey: Key.legacy)
    }

    /// Bütün sayaçları siler (kurulum günü, günlük sayı, son gösterim). Yalnız deneme sürümündeki
    /// "Açılışı yeniden göster" kullanır; açılış yeniden bitince kurulum günü baştan sayılır.
    static func reset() {
        for key in [Key.firstDay, Key.day, Key.count, Key.lastShown, Key.legacy] {
            defaults.removeObject(forKey: key)
        }
    }

    /// Kurala göre şimdi gösterilebilir mi? (Premium, tur, açık ekran gibi engellere `PaywallGate` bakar.)
    /// Her tetikleyici için aynı kural: bugün henüz gösterilmediyse. Açılıştaki gösterim de sayıldığı
    /// için kurulum günü başka açılmaz.
    static func allows(_ trigger: Trigger, now: Date = Date()) -> Bool {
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
        defaults.set(now.timeIntervalSince1970, forKey: Key.lastShown)
    }
}

/// Kendiliğinden açılan ödeme ekranının kapısı: engellere bakar (Premium, uygulama turu, açık başka
/// bir sayfa; giriş daveti artık yalnız ödeme ekranının içinde, satın almadan sonra açılır), kurala uyuyorsa mevcut `model.paywallRequested` sayfasını açar ve
/// nedenini anlatan notu verir. MainTabView'da bir tane. Tur henüz izlenmediyse yalnızca `.onboarding`
/// açabilir (tur ondan sonra başlar).
@Observable
@MainActor
final class PaywallGate {
    /// Kapının açtığı ekrandaki not (Premium kategori ya da sınav seçiliyse onu hatırlatır).
    private(set) var note: String?
    /// Şu an açık ödeme ekranını kapı mı açtı? (Sayaç yalnız bunlarda artar.)
    private var opened = false
    private var counted = false
    /// Ana ekranın ödeme ekranı şu an görünüyor mu? (Açılıştan sonraki bekleyiş buna bakar.)
    private(set) var sheetVisible = false

    init() {}

    /// Engel yoksa ve kural izin veriyorsa ödeme ekranını açar; açtıysa true.
    @discardableResult
    func present(_ trigger: PaywallSchedule.Trigger, model: AppModel, premium: PremiumStore, tour: CoachTour?) -> Bool {
        guard premium.entitlementsChecked,
              !premium.isActive, !model.isPremium,
              model.settings.onboarded,
              trigger == .onboarding || UserDefaults.standard.bool(forKey: CoachTourView.doneKey),
              tour?.isActive != true,
              !model.paywallRequested,
              !PresentationProbe.somethingPresented
        else { return false }
        guard PaywallSchedule.allows(trigger) else { return false }
        note = Self.note(for: model)
        opened = true
        counted = false
        model.paywallRequested = true
        return true
    }

    /// Ödeme ekranı göründü: kapı açtıysa sayaç bir kez artar.
    func sheetAppeared() {
        sheetVisible = true
        guard opened, !counted else { return }
        counted = true
        PaywallSchedule.recordShown()
    }

    /// Ödeme ekranı kapandı: not temizlenir (başka yerden açılan ekranda görünmesin).
    func sheetDismissed() {
        sheetVisible = false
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
