import Foundation
import StoreKit

/// App Store satın alımları (StoreKit 2): ürünleri yükler, satın alır ve Premium hakkını takip eder.
///
/// Ürünler App Store Connect'te bu kimliklerle açılmalı (bkz. docs/PREMIUM.md):
/// - `polyglow.premium.yearly`  — yıllık abonelik (7 gün ücretsiz deneme)
/// - `polyglow.premium.monthly` — aylık abonelik
/// - `polyglow.premium.lifetime` — tek seferlik, ömür boyu
@MainActor
final class PremiumStore: ObservableObject {
    enum LoadState: Equatable {
        case idle, loading, loaded, failed
    }

    nonisolated static let yearlyID = "polyglow.premium.yearly"
    nonisolated static let monthlyID = "polyglow.premium.monthly"
    nonisolated static let lifetimeID = "polyglow.premium.lifetime"
    nonisolated static let productIDs = [yearlyID, monthlyID, lifetimeID]

    @Published private(set) var products: [Product] = []
    @Published private(set) var loadState: LoadState = .idle
    @Published private(set) var isActive: Bool
    /// Premium'u sağlayan ürün; ömür boyu mu abonelik mi göstermek için.
    @Published private(set) var activeProductID: String?
    /// Yıllık abonelikteki ücretsiz denemeden yararlanabilir mi?
    @Published private(set) var trialEligible = false
    @Published private(set) var busy = false
    /// Kullanıcıya gösterilecek kısa bilgi (geri yükleme sonucu, hata).
    @Published var message: String?

    private var updates: Task<Void, Never>?

    init() {
        #if SIDELOAD
        isActive = DevSwitch.premium
        #else
        isActive = AppSettings.load().premium
        #endif

        // Uygulama dışında tamamlanan alımlar, yenilemeler, iadeler.
        updates = Task { [weak self] in
            for await update in StoreKit.Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
        Task { [weak self] in
            await self?.refreshEntitlements()
        }
    }

    var isLifetime: Bool { activeProductID == Self.lifetimeID }

    /// Uyarı penceresi için: mesaj varken true; kapatılınca mesajı siler.
    var showsMessage: Bool {
        get { message != nil }
        set { if !newValue { message = nil } }
    }

    func product(_ id: String) -> Product? {
        products.first { $0.id == id }
    }

    func loadIfNeeded() async {
        if products.isEmpty { await loadProducts() }
    }

    func loadProducts() async {
        if loadState == .loading { return }
        loadState = .loading
        do {
            let loaded = try await Product.products(for: Self.productIDs)
            products = loaded.sorted { Self.rank($0.id) < Self.rank($1.id) }
            if let subscription = product(Self.yearlyID)?.subscription {
                trialEligible = await subscription.isEligibleForIntroOffer
            }
            loadState = products.isEmpty ? .failed : .loaded
        } catch {
            loadState = .failed
        }
    }

    /// Geçerli satın alımlara bakıp Premium durumunu günceller.
    func refreshEntitlements() async {
        var active: String?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  Self.productIDs.contains(transaction.productID),
                  transaction.revocationDate == nil
            else { continue }
            if let expiration = transaction.expirationDate, expiration < Date() { continue }
            if active == nil || transaction.productID == Self.lifetimeID {
                active = transaction.productID
            }
        }
        activeProductID = active
        #if SIDELOAD
        isActive = active != nil || DevSwitch.premium
        #else
        isActive = active != nil
        #endif
    }

    /// Satın alır; Premium açıldıysa true döner.
    func purchase(_ product: Product) async -> Bool {
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    message = String(localized: "Satın alma doğrulanamadı. Biraz sonra tekrar dene.")
                    return false
                }
                await transaction.finish()
                await refreshEntitlements()
                return isActive
            case .pending:
                message = String(localized: "Satın alma onay bekliyor. Onaylanınca Premium kendiliğinden açılır.")
                return false
            case .userCancelled:
                return false
            @unknown default:
                return false
            }
        } catch {
            message = String(localized: "Satın alma tamamlanamadı: \(error.localizedDescription)")
            return false
        }
    }

    /// Bu Apple Kimliği ile daha önce yapılan alımları geri getirir.
    func restore() async {
        busy = true
        defer { busy = false }
        try? await AppStore.sync()
        await refreshEntitlements()
        message = isActive
            ? String(localized: "Premium geri yüklendi.")
            : String(localized: "Bu Apple Kimliği'nde Premium satın alımı bulunamadı.")
    }

    private static func rank(_ id: String) -> Int {
        productIDs.firstIndex(of: id) ?? productIDs.count
    }
}

#if SIDELOAD
/// Sadece imzasız deneme (iloader) sürümünde: orada satın alma çalışmadığı için
/// Premium, Ayarlar → Geliştirici'den elle açılıp kapanır. App Store sürümünde yoktur.
enum DevSwitch {
    private static let key = "devPremium"

    static var premium: Bool {
        get { AppSettings.defaults.object(forKey: key) as? Bool ?? true }
        set { AppSettings.defaults.set(newValue, forKey: key) }
    }
}
#endif

/// Ödeme ekranındaki yasal bağlantılar.
enum Links {
    /// Apple'ın standart kullanım koşulları (EULA).
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacy = URL(string: "https://salihboz02.github.io/polyglow/gizlilik.html")!
}

/// Ücretsiz sürümdeki günlük kullanım hakları (telaffuz koçu, kelime avı).
struct DailyUsage {
    enum Feature: String {
        case coach
        case hunt
        case practice
    }

    static let freeLimit = 3

    private(set) var day = ""
    private(set) var counts: [String: Int] = [:]

    func used(_ feature: Feature) -> Int {
        day == Self.today() ? counts[feature.rawValue, default: 0] : 0
    }

    mutating func add(_ feature: Feature) {
        let today = Self.today()
        if day != today {
            day = today
            counts = [:]
        }
        counts[feature.rawValue, default: 0] += 1
    }

    static func load() -> DailyUsage {
        let d = AppSettings.defaults
        var usage = DailyUsage()
        usage.day = d.string(forKey: "usageDay") ?? ""
        usage.counts = d.dictionary(forKey: "usageCounts") as? [String: Int] ?? [:]
        return usage
    }

    func save() {
        let d = AppSettings.defaults
        d.set(day, forKey: "usageDay")
        d.set(counts, forKey: "usageCounts")
    }

    private static func today() -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }
}
