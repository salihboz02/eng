import SwiftUI
import Observation

// Premium'dan sonra giriş daveti: satın alma ya da geri yükleme biter bitmez ödeme ekranının içinde,
// giriş yapılmadıysa sonraki açılışlarda da (MainTabView) gelir. Kapatma düğmesi ve kaydırarak
// kapatma yok; en altta küçük "Sonra". Giriş bu derlemede mümkün değilse (Firebase ayarı yok,
// imzasız derlemede Google da Facebook da yok: `AccountStore.signInAvailable`) hiç açılmaz. Giriş isteğe bağlıdır;
// Premium Apple Hesabına bağlıdır, girişsiz de açık kalır.

// MARK: - Sıklık

/// Giriş davetinin sıklık kuralı. Sayaçlar `UserDefaults.standard`'da (yalnız bu cihazda).
///
/// - Soğuk açılışta (bu çalışmada henüz gösterilmediyse) her zaman.
/// - Bu çalışmada gösterildiyse, öne dönüşte son gösterimden en az 1 saat sonra.
/// - Hesabını silen kullanıcıya bir daha hiç (`optOut`).
@MainActor
enum AccountPromptSchedule {
    private enum Key {
        static let optOut = "accountPrompt.optOut"  // l10n-ignore
        static let lastShown = "accountPrompt.lastShown"  // l10n-ignore
    }

    /// Aynı çalışmada iki gösterim arası en kısa süre.
    static let gap: TimeInterval = 60 * 60

    /// Bu çalışmada (uygulama açıldığından beri) gösterildi mi?
    private static var shownThisLaunch = false

    private static var defaults: UserDefaults { .standard }

    /// Davet gösterildi (ya da kullanıcı az önce kendi isteğiyle çıkış yaptı): saat yeniden başlar.
    static func recordShown(now: Date = Date()) {
        shownThisLaunch = true
        defaults.set(now.timeIntervalSince1970, forKey: Key.lastShown)
    }

    /// Bir daha hiç gösterme (hesap silindi).
    static func optOut() {
        defaults.set(true, forKey: Key.optOut)
    }

    static var optedOut: Bool { defaults.bool(forKey: Key.optOut) }

    /// Kurala göre şimdi gösterilebilir mi? (Premium, giriş, tur, açık ekran gibi engellere
    /// `AccountPromptGate` bakar.)
    static func allows(now: Date = Date()) -> Bool {
        guard !optedOut else { return false }
        guard shownThisLaunch, defaults.object(forKey: Key.lastShown) != nil else { return true }
        let last = Date(timeIntervalSince1970: defaults.double(forKey: Key.lastShown))
        return now.timeIntervalSince(last) >= gap
    }
}

// MARK: - Kapı

/// Kendiliğinden açılan giriş davetinin kapısı (MainTabView'da bir tane). Ödeme ekranının içinden
/// açılan davet bu kapıdan geçmez (PaywallView.finishPurchase).
@Observable
@MainActor
final class AccountPromptGate {
    var isPresented = false

    init() {}

    /// Engel yoksa ve kural izin veriyorsa daveti açar; açtıysa true.
    @discardableResult
    func present(model: AppModel, premium: PremiumStore, account: AccountStore, tour: CoachTour?) -> Bool {
        guard !isPresented,
              premium.entitlementsChecked,
              premium.isActive,
              account.user == nil,
              account.signInAvailable,
              model.settings.onboarded,
              UserDefaults.standard.bool(forKey: CoachTourView.doneKey),
              tour?.isActive != true,
              !model.paywallRequested,
              !PresentationProbe.somethingPresented,
              AccountPromptSchedule.allows()
        else { return false }
        AccountPromptSchedule.recordShown()
        isPresented = true
        return true
    }
}

// MARK: - Ortam

/// Ortamdaki hesap deposu, isteğe bağlı: `@EnvironmentObject` gibi eksikse çökmez, nil gelir.
/// Kökte (EngApp) verilir; ödeme ekranı bunu okur, çünkü ödeme ekranı pek çok yerden açılıyor.
private struct AccountStoreKey: EnvironmentKey {
    static let defaultValue: AccountStore? = nil
}

extension EnvironmentValues {
    var accountStore: AccountStore? {
        get { self[AccountStoreKey.self] }
        set { self[AccountStoreKey.self] = newValue }
    }
}

// MARK: - Görünüm

/// Giriş daveti. Ortamda `AccountStore` ve `AppModel` olmalı (çağıran açıkça verir).
/// Giriş tamamlanınca (çakışma seçimi ve mesaj da bitince) kendiliğinden kapanır ve bildirim çıkar.
struct AccountPromptView: View {
    enum Reason: Equatable {
        /// Premium az önce satın alındı.
        case purchased
        /// Premium az önce geri yüklendi.
        case restored
        /// Sonraki açılışlarda hatırlatma.
        case reminder
    }

    let reason: Reason
    let onClose: () -> Void

    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var model: AppModel
    @State private var closed = false

    /// Giriş bitti: kullanıcı var, çakışma seçimi ve hesap mesajı kapanmış, iş sürmüyor.
    private var signedIn: Bool {
        account.user != nil && account.conflict == nil && !account.busy && !account.showsMessage
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                crown
                    .padding(.top, 36)
                header
                bullets
                VStack(spacing: 12) {
                    SignInButtons(card: true)
                }
                Text("Giriş isteğe bağlı. İstediğin zaman Ayarlar → Hesap'tan çıkabilir ya da hesabını silebilirsin.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { laterButton }
        .background { NightBackground(dust: 50).ignoresSafeArea() }
        .foregroundStyle(.white)
        .accountDialogs()
        .environment(\.colorScheme, .dark)
        .interactiveDismissDisabled(true)
        .onChange(of: signedIn, initial: true) { _, done in
            if done { finish() }
        }
        // Davet açıkken Ayarlar → Hesap'taki pencereler bağlanmasın (AccountSection).
        .onAppear { account.openPrompts += 1 }
        .onDisappear { account.openPrompts = max(0, account.openPrompts - 1) }
    }

    // MARK: Parçalar

    private var crown: some View {
        Image(systemName: "crown.fill")
            .font(.system(size: 34, weight: .semibold))
            .foregroundStyle(Color(red: 0.10, green: 0.06, blue: 0.22))
            .frame(width: 76, height: 76)
            .background(Glow.gradient, in: Circle())
            .shadow(color: Glow.pink.opacity(0.45), radius: 16, y: 6)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var header: some View {
        VStack(spacing: 10) {
            Group {
                switch reason {
                case .purchased: Text("Premium'un hazır")
                case .restored: Text("Tekrar hoş geldin")
                case .reminder: Text("İlerlemeni güvene al")
                }
            }
            .font(.system(.title, design: .serif, weight: .heavy))
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)

            Text("Bir hesapla giriş yap; ilerlemen hiç kaybolmasın.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var bullets: some View {
        VStack(alignment: .leading, spacing: 16) {
            bullet(symbol: "icloud.and.arrow.up", tint: .teal,
                   title: Text("İlerlemen buluta yedeklenir"),
                   detail: Text("XP, seri, yıldızlar ve tekrar kutuların"))
            bullet(symbol: "iphone", tint: .purple,
                   title: Text("Yeni telefonunda geri gelir"),
                   detail: Text("Aynı hesapla giriş yap, kaldığın yerden devam et"))
            bullet(symbol: "crown.fill", tint: .orange,
                   title: Text("Premium Apple Hesabına bağlıdır"),
                   detail: Text("Giriş yapmasan da Premium açık kalır; başka bir iPhone'da “Satın alımları geri yükle” ile açılır"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.1), lineWidth: 1)
        }
    }

    private func bullet(symbol: String, tint: Color, title: Text, detail: Text) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.subheadline.weight(.semibold))
                detail
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// En alttaki küçük "Sonra" (dokunma alanı en az 44 pt).
    private var laterButton: some View {
        Button {
            close()
        } label: {
            Text("Sonra")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.6))
                .frame(minWidth: 88, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Giriş sürerken kapanırsa çakışma seçimi ve hata mesajı gösterilemez.
        .disabled(account.busy || account.conflict != nil)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
    }

    // MARK: Kapanış

    private func finish() {
        guard !closed else { return }
        // Yedek okunamadı ya da yüklenemediyse hata uyarısı zaten gösterildi; başarı bildirimi yok.
        guard account.signInSynced else {
            close()
            return
        }
        model.showToast(Toast(symbol: "checkmark.icloud.fill",
                              title: String(localized: "Giriş yapıldı"),
                              detail: String(localized: "İlerlemen artık buluta yedekleniyor")))
        close()
    }

    private func close() {
        guard !closed else { return }
        closed = true
        onClose()
    }
}
