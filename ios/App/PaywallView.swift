import SwiftUI
import StoreKit

/// eng Premium ödeme ekranı.
struct PaywallView: View {
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID = PremiumStore.yearlyID
    let highlight: String?

    /// - Parameter highlight: Ekranın neden açıldığını anlatan kısa not (örn. kilitli özellik).
    init(highlight: String? = nil) {
        self.highlight = highlight
    }

    private var selected: Product? {
        premium.product(selectedID) ?? premium.products.first
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                hero
                features
                plans
                purchaseButton
                legal
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(.black.opacity(0.25), in: Circle())
            }
            .padding(.top, 24)
            .padding(.trailing, 32)
            .accessibilityLabel("Kapat")
        }
        .overlay {
            if premium.busy {
                ProgressView()
                    .controlSize(.large)
                    .padding(28)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .task {
            await premium.loadIfNeeded()
        }
        .onChange(of: premium.isActive) { _, active in
            if active { dismiss() }
        }
        .alert("Polyglow Premium", isPresented: $premium.showsMessage) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(premium.message ?? "")
        }
    }

    // MARK: - Parçalar

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            PolyglowMark(size: 46)
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
            HStack(spacing: 6) {
                Image(systemName: "crown.fill")
                Text("POLYGLOW PREMIUM")
                    .tracking(1.4)
            }
            .font(.caption.weight(.heavy))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.white.opacity(0.2), in: Capsule())

            Text("Kelimelerin hepsi.\nRenklerin hepsi.")
                .font(.system(size: 30, weight: .heavy, design: .serif))
                .fixedSize(horizontal: false, vertical: true)
            Text("Aşk & Duygular dahil 7 kategori, bütün temalar ve sınırsız pratik.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            if let highlight {
                Label(highlight, systemImage: "lock.fill")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.2), in: Capsule())
            }
        }
        .foregroundStyle(.white)
        .padding(22)
        .padding(.top, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ThemedBackground(theme: .rose, topic: .love, symbolSize: 170)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 14) {
            FeatureRow(symbol: "heart.fill", color: .pink,
                       title: "7 kategori, 6.000+ kelime",
                       detail: "Aşk & Duygular, İş, Mühendislik, Akademik/YDS, Seyahat, Sağlık")
            FeatureRow(symbol: "paintpalette.fill", color: .orange,
                       title: "Tüm temalar ve büyük widget",
                       detail: "Kilit ve ana ekranın sana özel renklerde")
            FeatureRow(symbol: "mic.fill", color: .purple,
                       title: "Sınırsız telaffuz koçu",
                       detail: "Günde \(DailyUsage.freeLimit) deneme sınırı kalkar")
            FeatureRow(symbol: "camera.viewfinder", color: .teal,
                       title: "Sınırsız kelime avı",
                       detail: "Etrafındaki her şeyin öğrendiğin dildeki adı")
            FeatureRow(symbol: "gamecontroller.fill", color: .blue,
                       title: "Sınırsız pratik oyunları",
                       detail: "Hızlı test, dinle ve bul, boşluk doldur, harfleri diz, eşleştir")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    @ViewBuilder
    private var plans: some View {
        switch premium.loadState {
        case .loaded:
            VStack(spacing: 10) {
                ForEach(premium.products, id: \.id) { product in
                    PlanCard(title: title(for: product),
                             detail: detail(for: product),
                             badge: badge(for: product),
                             selected: product.id == selected?.id) {
                        selectedID = product.id
                    }
                }
            }
        case .failed:
            VStack(spacing: 10) {
                Text("Satın alma seçenekleri yüklenemedi.")
                    .font(.subheadline.weight(.semibold))
                Text(unavailableHint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Tekrar dene") {
                    Task { await premium.loadProducts() }
                }
                .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity)
            .padding(18)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        default:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(30)
        }
    }

    private var purchaseButton: some View {
        Button {
            guard let product = selected else { return }
            Task {
                if await premium.purchase(product) { dismiss() }
            }
        } label: {
            Text(buttonTitle)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .foregroundStyle(.white)
                .background(WordTheme.rose.gradient(for: .love),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(selected == nil || premium.busy)
        .opacity(selected == nil ? 0.5 : 1)
    }

    private var legal: some View {
        VStack(spacing: 12) {
            if !termsText.isEmpty {
                Text(termsText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 18) {
                Button("Geri yükle") {
                    Task { await premium.restore() }
                }
                Link("Kullanım Koşulları", destination: Links.terms)
                Link("Gizlilik", destination: Links.privacy)
            }
            .font(.caption.weight(.semibold))
        }
    }

    // MARK: - Metinler

    private var unavailableHint: String {
        #if SIDELOAD
        return "Bu deneme sürümünde satın alma çalışmaz. Premium'u Ayarlar → Geliştirici bölümünden açıp kapatabilirsin."
        #else
        return "İnternet bağlantını kontrol edip tekrar dene."
        #endif
    }

    private var buttonTitle: String {
        guard let product = selected else { return "Premium'a geç" }
        if let trial = trialText(for: product) { return "\(trial) ücretsiz dene" }
        return product.id == PremiumStore.lifetimeID ? "Ömür boyu Premium al" : "Premium'a geç"
    }

    private var termsText: String {
        guard let product = selected else { return "" }
        if product.id == PremiumStore.lifetimeID {
            return "Tek seferlik ödeme, abonelik değildir. Ödeme Apple Kimliği hesabından alınır."
        }
        var text = "Ödeme Apple Kimliği hesabından alınır. Abonelik, dönem bitmeden en az 24 saat önce iptal edilmezse otomatik yenilenir. İstediğin zaman Ayarlar → Apple Kimliği → Abonelikler'den iptal edebilirsin."
        if trialText(for: product) != nil {
            text = "Deneme bitmeden iptal edersen ücret alınmaz. " + text
        }
        return text
    }

    private func title(for product: Product) -> String {
        switch product.id {
        case PremiumStore.yearlyID: return "Yıllık"
        case PremiumStore.monthlyID: return "Aylık"
        case PremiumStore.lifetimeID: return "Ömür boyu"
        default: return product.displayName
        }
    }

    private func detail(for product: Product) -> String {
        switch product.id {
        case PremiumStore.yearlyID:
            let perMonth = (product.price / 12).formatted(product.priceFormatStyle)
            return "\(product.displayPrice) / yıl · aylık \(perMonth)"
        case PremiumStore.monthlyID:
            return "\(product.displayPrice) / ay"
        default:
            return "\(product.displayPrice) · tek sefer öde, hep senin"
        }
    }

    private func badge(for product: Product) -> String? {
        switch product.id {
        case PremiumStore.yearlyID:
            if let trial = trialText(for: product) {
                return "\(trial.uppercased(with: Locale(identifier: "tr_TR"))) ÜCRETSİZ"
            }
            return "EN AVANTAJLI"
        case PremiumStore.lifetimeID:
            return "ABONELİK YOK"
        default:
            return nil
        }
    }

    /// "7 gün" gibi deneme süresi; deneme hakkı yoksa nil.
    private func trialText(for product: Product) -> String? {
        guard premium.trialEligible,
              product.id == PremiumStore.yearlyID,
              let offer = product.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial
        else { return nil }
        return offer.period.turkish
    }
}

private struct FeatureRow: View {
    let symbol: String
    let color: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(color.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct PlanCard: View {
    let title: String
    let detail: String
    let badge: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.4)))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.headline)
                        if let badge {
                            Text(badge)
                                .font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(WordTheme.rose.gradient(for: .love), in: Capsule())
                        }
                    }
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear), lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// Kilitli şeylerin yanındaki "PREMIUM" etiketi.
struct PremiumBadge: View {
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "crown.fill")
            Text("PREMIUM")
        }
        .font(.system(size: 10, weight: .heavy))
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(WordTheme.rose.gradient(for: .love), in: Capsule())
    }
}

/// Ana ekrandaki küçük Premium daveti (sadece ücretsiz sürümde).
struct PremiumNudge: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "crown.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(WordTheme.rose.gradient(for: .love),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Polyglow Premium")
                        .font(.subheadline.weight(.bold))
                    Text("Aşk & Duygular, tüm temalar, sınırsız pratik")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

extension Product.SubscriptionPeriod {
    /// "7 gün", "1 ay", "1 yıl" gibi.
    var turkish: String {
        switch unit {
        case .day: return "\(value) gün"
        case .week: return "\(value * 7) gün"
        case .month: return "\(value) ay"
        case .year: return "\(value) yıl"
        @unknown default: return "\(value)"
        }
    }
}
