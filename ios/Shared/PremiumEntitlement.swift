import Foundation
import StoreKit

/// Premium ürün kimlikleri ve App Store'daki geçerli hak denetimi. Uygulama (`PremiumStore`) ve
/// widget aynı kodu kullanır; widget Premium'u App Group'taki önbelleğe değil App Store'a sorar.
///
/// Ürünler App Store Connect'te aynı abonelik grubunda bu kimliklerle açılmalı (bkz. docs/PREMIUM.md).
enum PremiumEntitlement {
    /// Yıllık abonelik (1 hafta ücretsiz deneme: tanıtım teklifi).
    static let yearlyID = "lida.premium.yearly"
    /// Aylık abonelik.
    static let monthlyID = "lida.premium.monthly"
    /// Sıra ödeme ekranındaki sıradır (önce yıllık).
    static var productIDs: [String] { [yearlyID, monthlyID] }

    /// Premium'u sağlayan geçerli hakkın ürün kimliği; yoksa nil.
    /// `currentEntitlements` süresi bitmiş abonelikleri zaten döndürmez; ödeme sorunu yaşayan ama
    /// ek süredeki (Billing Grace Period) aboneler döner ve Premium'u korur. Yalnız doğrulanmış,
    /// kimliği bizim ürünlerimizden biri olan ve iade edilmemiş haklar sayılır.
    static func activeProductID() async -> String? {
        let ids = productIDs
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  ids.contains(transaction.productID),
                  transaction.revocationDate == nil
            else { continue }
            return transaction.productID
        }
        return nil
    }

    /// Geçerli bir Premium hakkı var mı?
    static func hasActiveEntitlement() async -> Bool {
        await activeProductID() != nil
    }

    /// Widget için Premium durumu. App Store'a sorar; cevap `timeout` içinde gelmezse
    /// `cached` (App Group'taki önbellek) kullanılır. Sonuç önbelleğe YAZILMAZ: önbelleği yalnız
    /// uygulama yazar. İmzasız deneme derlemesinde (SIDELOAD) satın alma olmadığı için doğrudan
    /// önbellek (Ayarlar → Geliştirici'deki seçim) kullanılır.
    static func widgetPremium(cached: Bool, timeout: Duration = .milliseconds(1500)) async -> Bool {
        #if SIDELOAD
        return cached
        #else
        // Görev grubu, iptal edilen sorgunun bitmesini beklerdi; burada hangisi önce gelirse o
        // cevap olur, geç kalan sorgu arkada kendiliğinden biter.
        return await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let once = ResumeOnce(continuation)
            Task {
                let active = await PremiumEntitlement.hasActiveEntitlement()
                once.resume(active)
            }
            Task {
                try? await Task.sleep(for: timeout)
                once.resume(cached)
            }
        }
        #endif
    }
}

/// Devamı (continuation) yalnız bir kez sürdürür; ikinci çağrı yok sayılır.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Bool, Never>?

    init(_ continuation: CheckedContinuation<Bool, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: Bool) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(returning: value)
    }
}
