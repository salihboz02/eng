import SwiftUI
import StoreKit

/// LIDA Premium ödeme ekranı: gece zemini, başta 4 saniyelik tanıtım (PaywallDemoView),
/// yıllık (varsayılan, "En avantajlı") ve aylık plan, altta hep görünen satın alma düğmesi.
///
/// Fiyat, aylığa vurulmuş tutar, yüzde ve yıllık kazanç ürünlerin gerçek fiyatlarından
/// (`Product.price`) hesaplanır ve mağazanın biçimiyle (`priceFormatStyle`) yazılır; para birimi
/// ülkeye göre kendiliğinden gelir. Apple 3.1.2: faturalanan tutar (kartın sağındaki fiyat) aylığa
/// vurulmuş tutardan daha belirgin; kapatma düğmesi en baştan görünür; geri yükleme, otomatik
/// yenileme açıklaması, Kullanım Koşulları ve Gizlilik bağlantıları ekranda.
///
/// Satın alma Premium'u açınca ekran önce teşekkür ekranına (PremiumWelcomeView) döner; "Başla"
/// ile ya da geri yüklemede hemen, giriş yapılmamışsa ve bu derlemede giriş mümkünse giriş
/// davetine (AccountPromptView) geçer: kapatma düğmesi ve kaydırarak kapatma yok, yalnız en altta
/// "Sonra". Değilse ekran kapanır. Hepsi aynı sayfada; iki sayfa üst üste açılmaz.
struct PaywallView: View {
    @EnvironmentObject private var premium: PremiumStore
    @EnvironmentObject private var model: AppModel
    /// İsteğe bağlı ortam değeri (AccountPrompt.swift): ödeme ekranı pek çok yerden açıldığı için
    /// `@EnvironmentObject` yerine bu; yoksa giriş daveti atlanır, çökme olmaz.
    @Environment(\.accountStore) private var accountStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectedID = PremiumStore.yearlyID
    @State private var phase: Phase = .offer
    /// Sürmekte olan işlem. Satın alma ya da geri yükleme sürerken `isActive` değişse de davete
    /// işlem bitince geçilir: başlık işlemin sonucuna göre seçilir ("Premium'un hazır" yalnız
    /// `purchase()` true döndüğünde).
    @State private var action: Action = .none
    @State private var finished = false
    let highlight: String?

    private enum Action {
        case none, purchasing, restoring
    }

    private enum Phase: Equatable {
        /// Planlar ve satın alma.
        case offer
        /// Premium satın alındı: teşekkür ekranı (sonra giriş daveti ya da kapanış).
        case welcome
        /// Premium açıldı: giriş daveti.
        case account(AccountPromptView.Reason)
    }

    /// - Parameter highlight: Ekranın neden açıldığını anlatan kısa not (örn. kilitli özellik).
    init(highlight: String? = nil) {
        self.highlight = highlight
    }

    /// Satıştaki planlar: yalnızca yıllık ve aylık, bu sırayla.
    private var planProducts: [Product] {
        [PremiumStore.yearlyID, PremiumStore.monthlyID].compactMap { premium.product($0) }
    }

    private var selected: Product? {
        premium.product(selectedID) ?? planProducts.first
    }

    private var pair: LanguagePair { model.store.effectivePair(model.settings) }

    /// İngilizce–Türkçe listede 7 kategori ve 6.000+ kelime var. Diğer dil çiftlerinde kategori
    /// ve kelime daha az; orada sayı vermeden, o çiftte gerçekten açılan kategorileri sayıyoruz.
    private var isClassic: Bool { pair.isClassic }

    private var premiumTopics: String {
        model.store.topics(for: pair).filter { $0 != .daily }
            .map(\.shortTitle).joined(separator: ", ")
    }

    /// Tanıtımdaki widget'ın kelimesi: Duygular ve ilişkiler kategorisinden "soulmate" (ruh eşi), öğrenilen dilde.
    /// Bulunamazsa o kategoriden duygusal bir kelime, o da yoksa şu anki kelime.
    private var demoWord: Word {
        let s = model.settings
        let love = model.store.words(in: .love, pair: pair)
        let pick = love.first(where: { $0.conceptID == "l0066" || ($0.conceptID == nil && $0.text == "soulmate") })
            ?? love.first(where: { $0.feel && $0.level == s.level })
            ?? love.first(where: { $0.feel })
        return pick ?? model.store.word(at: s.wordIndex(forSlot: s.slot()), settings: s) ?? .sample
    }

    var body: some View {
        Group {
            if case .account(let reason) = phase, let accountStore {
                AccountPromptView(reason: reason, onClose: { dismiss() })
                    .environmentObject(accountStore)
                    .environmentObject(model)
                    .transition(.opacity)
            } else if phase == .welcome {
                PremiumWelcomeView(onContinue: { continueAfterWelcome() })
                    .environmentObject(model)
                    .transition(.opacity)
            } else {
                offer
            }
        }
        .animation(.easeInOut(duration: 0.3), value: phase)
        .interactiveDismissDisabled(phase != .offer)
        .onChange(of: premium.isActive) { _, active in
            // Satın alma ve geri yükleme kendi sonucunu bekler; burası yalnız başka yoldan açılan
            // Premium için (onaylanan bekleyen alım, başka cihazdaki abonelik).
            if active && action == .none {
                finishPurchase(premium.pendingPurchase ? .purchased : .restored)
                premium.pendingPurchase = false
            }
        }
        .alert("LIDA Premium", isPresented: $premium.showsMessage) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text(premium.message ?? "")
        }
    }

    /// Premium açıldı (satın alma, geri yükleme ya da bekleyen alımın onayı). Satın almada önce
    /// teşekkür ekranı; geri yüklemede doğrudan giriş daveti ya da kapanış. Bir kez çalışır.
    private func finishPurchase(_ reason: AccountPromptView.Reason) {
        guard !finished else { return }
        finished = true
        if reason == .purchased {
            phase = .welcome
        } else {
            offerAccountOrDismiss(.restored)
        }
    }

    /// Teşekkür ekranında "Başla"ya basıldı.
    private func continueAfterWelcome() {
        offerAccountOrDismiss(.purchased)
    }

    /// Giriş yoksa ve yapılabiliyorsa giriş davetine geçilir, değilse ekran kapanır.
    private func offerAccountOrDismiss(_ reason: AccountPromptView.Reason) {
        if let accountStore, accountStore.user == nil, accountStore.signInAvailable,
           !AccountPromptSchedule.optedOut {
            // Geri yüklemenin "Premium geri yüklendi." uyarısı davetin üstünde, giriş pencereleriyle
            // çakışarak açılmasın: davetin başlığı ("Tekrar hoş geldin") bunu zaten söylüyor.
            premium.message = nil
            phase = .account(reason)
        } else {
            dismiss()
        }
    }

    private var offer: some View {
        ScrollView {
            VStack(spacing: 26) {
                PaywallDemoView(word: demoWord, target: pair.target, native: pair.native)
                    .padding(.top, 30)
                header
                plans
                features
                legal
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { purchaseBar }
        .background { NightBackground(dust: 70).ignoresSafeArea() }
        .overlay(alignment: .topTrailing) { closeButton }
        .overlay {
            if premium.busy {
                ProgressView()
                    .controlSize(.large)
                    .padding(28)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        // Gece zemininde her şey koyu görünümde: beyaz yazı, koyu cam, temaların gece görselleri.
        .environment(\.colorScheme, .dark)
        .task {
            await premium.loadIfNeeded()
        }
    }

    // MARK: - Parçalar

    /// En baştan görünen kapatma düğmesi; kaydırınca da yerinde kalır.
    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(.white.opacity(0.16), in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 8)
        .padding(.trailing, 10)
        .accessibilityLabel("Kapat")
    }

    private var header: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "crown.fill")
                Text("LIDA PREMIUM")
                    .tracking(1.4)
            }
            .font(.caption.weight(.heavy))
            .foregroundStyle(Glow.gradient)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(Glow.gradient, lineWidth: 1).opacity(0.5))

            Text("Her baktığın yerde\nyeni bir kelime.")
                .font(.system(.largeTitle, design: .serif, weight: .heavy))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Group {
                if isClassic {
                    Text("Duygular ve ilişkiler dahil 7 kategori, bütün temalar ve sınırsız pratik.")
                } else {
                    Text("Duygular ve ilişkiler dahil bütün kategoriler, bütün temalar ve sınırsız pratik.")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.75))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            if let highlight {
                Label(highlight, systemImage: "lock.fill")
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.white.opacity(0.1), in: Capsule())
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var plans: some View {
        switch premium.loadState {
        case .loaded where !planProducts.isEmpty:
            VStack(spacing: 14) {
                if let yearly = premium.product(PremiumStore.yearlyID) {
                    yearlyCard(yearly)
                }
                if let monthly = premium.product(PremiumStore.monthlyID) {
                    monthlyCard(monthly)
                }
            }
            .padding(.top, 10)  // "En avantajlı" şeridi kartın üst kenarından taşar
        case .loaded, .failed:
            unavailableCard
        default:
            ProgressView()
                .tint(.white)
                .frame(maxWidth: .infinity)
                .padding(30)
        }
    }

    private func yearlyCard(_ product: Product) -> some View {
        // Yıllık fiyatın 12'de biri, mağazanın para birimi ve biçimiyle.
        let perMonth = (product.price / 12).formatted(product.priceFormatStyle)
        let saving = savings(yearly: product)
        var notes: [PlanCard.Note] = []
        if let trial = trialText(for: product) {
            notes.append(PlanCard.Note(symbol: "gift.fill", tint: PaywallStyle.mint,
                                       text: Text("\(trial) ücretsiz · bugün ödeme yok")))
        }
        if let saving {
            notes.append(PlanCard.Note(symbol: "sparkles", tint: Glow.gold,
                                       text: Text("Aylık plana göre yılda \(Text(saving.perYear).bold()) cebinde kalır")))
        }
        return PlanCard(title: String(localized: "Yıllık"),
                        price: product.displayPrice,
                        period: Text("/ yıl"),
                        subtitle: Text("aylık \(perMonth)"),
                        badge: saving.map { Text("\(Text($0.percent)) tasarruf") },
                        ribbon: String(localized: "EN AVANTAJLI"),
                        notes: notes,
                        selected: product.id == selected?.id) {
            selectedID = product.id
        }
    }

    private func monthlyCard(_ product: Product) -> some View {
        PlanCard(title: String(localized: "Aylık"),
                 price: product.displayPrice,
                 period: Text("/ ay"),
                 subtitle: Text("Her ay yenilenir"),
                 selected: product.id == selected?.id) {
            selectedID = product.id
        }
    }

    private var unavailableCard: some View {
        VStack(spacing: 10) {
            Text("Satın alma seçenekleri yüklenemedi.")
                .font(.subheadline.weight(.semibold))
            Text(unavailableHint)
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
            Button("Tekrar dene") {
                Task { await premium.loadProducts() }
            }
            .buttonStyle(.bordered)
            .tint(.white)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(featureList) { item in
                FeatureRow(symbol: item.symbol, tint: item.tint, title: item.title, detail: item.detail)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.1), lineWidth: 1)
        }
    }

    /// Altta hep görünen şerit: satın alma düğmesi ve hemen altında açık şart.
    private var purchaseBar: some View {
        VStack(spacing: 10) {
            purchaseButton
            if let line = purchaseTerms {
                Text(line)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background {
            // Kaydırılan içerik şeridin üstünde gecenin rengine yumuşakça karışır.
            LinearGradient(stops: [
                .init(color: PaywallStyle.night.opacity(0), location: 0),
                .init(color: PaywallStyle.night.opacity(0.92), location: 0.3),
                .init(color: PaywallStyle.night, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .padding(.top, -28)
            .ignoresSafeArea(edges: .bottom)
        }
    }

    private var purchaseButton: some View {
        Button {
            guard let product = selected else { return }
            action = .purchasing
            let wasActive = premium.isActive
            Task {
                let bought = await premium.purchase(product)
                action = .none
                if bought {
                    finishPurchase(.purchased)
                } else if premium.isActive && !wasActive {
                    // Alım tamamlanmadı ama Premium bu arada başka yoldan açıldı.
                    finishPurchase(.restored)
                }
            }
        } label: {
            Text(buttonTitle)
                .font(.headline.weight(.bold))
                .foregroundStyle(PaywallStyle.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(PaywallStyle.button, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    if !reduceMotion && selected != nil {
                        ShineSweep()
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                }
                .shadow(color: Glow.pink.opacity(0.35), radius: 14, y: 6)
        }
        .buttonStyle(.plain)
        .disabled(selected == nil || premium.busy)
        .opacity(selected == nil ? 0.5 : 1)
    }

    private var legal: some View {
        VStack(spacing: 14) {
            Button("Satın alımları geri yükle") {
                action = .restoring
                Task {
                    await premium.restore()
                    action = .none
                    if premium.isActive { finishPurchase(.restored) }
                }
            }
            .font(.subheadline.weight(.semibold))
            .disabled(premium.busy)

            if !termsText.isEmpty {
                Text(termsText)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                Link("Kullanım Koşulları", destination: Links.terms)
                Text(verbatim: "·")
                    .foregroundStyle(.white.opacity(0.4))
                Link("Gizlilik", destination: Links.privacy)
            }
            .font(.caption.weight(.semibold))
        }
        .tint(.white)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Özellikler

    private struct Feature: Identifiable {
        let symbol: String
        let tint: Color
        let title: String
        let detail: String
        var id: String { symbol }
    }

    /// Premium'un açtıkları; hepsi uygulamada gerçekten olan özellikler. Sınav paketleri satırı yalnızca
    /// İngilizce–Türkçe çiftinde (sınav kelimeleri İngilizce–Türkçe); kelime sayısı paketlerden sayılır.
    private var featureList: [Feature] {
        let n: Int = AppSettings.freeFavoriteLimit
        var list: [Feature] = [
            Feature(symbol: "books.vertical.fill", tint: .pink,
                    title: isClassic ? String(localized: "7 kategori, 6.000+ kelime")
                                     : String(localized: "Bütün kategoriler"),
                    detail: isClassic ? String(localized: "Duygular ve ilişkiler, İş, Mühendislik, Akademik/YDS, Seyahat, Sağlık")
                                      : premiumTopics),
            Feature(symbol: "infinity", tint: .purple,
                    title: String(localized: "Sınırsız ders, pratik ve kelime avı"),
                    detail: String(localized: "Telaffuz koçu da sınırsız; günlük sınırlar kalkar")),
            Feature(symbol: "map.fill", tint: .green,
                    title: String(localized: "50 günlük yol haritasının tamamı"),
                    detail: String(localized: "İlk 10 gün ücretsiz; 11–50. günler Premium'la açılır")),
            Feature(symbol: "apps.iphone", tint: .teal,
                    title: String(localized: "Orta ve büyük widget, seri widget'ı"),
                    detail: String(localized: "Kelimeler ana ekranında hep göz önünde")),
            Feature(symbol: "paintpalette.fill", tint: .orange,
                    title: String(localized: "Bütün temalar ve uygulama simgeleri"),
                    detail: String(localized: "Kilit ve ana ekranın sana özel renklerde")),
            Feature(symbol: "heart.fill", tint: .red,
                    title: String(localized: "Sınırsız favori"),
                    detail: String(localized: "Ücretsiz sürümdeki \(n) favori sınırı kalkar")),
        ]
        let count = ExamPack.allCases.reduce(0) { $0 + model.store.examWords($1).count }
        if isClassic && count > 0 {
            list.append(Feature(symbol: "graduationcap.fill", tint: .blue,
                                title: String(localized: "YDS/YÖKDİL, YDT ve IELTS/TOEFL paketleri"),
                                detail: String(localized: "\(count) sınav kelimesi; bütün bölümler, testler ve eş anlamlı testleri")))
        }
        return list
    }

    // MARK: - Fiyat hesapları

    /// Yıllık planın aylık plana göre kazancı; ikisinin de gerçek fiyatından.
    private struct Savings {
        /// Arayüz dilinin yüzde biçimiyle, aşağı yuvarlanmış ("%49"): kazanç hiç abartılmaz.
        let percent: String
        /// Aylık planla bir yılda ödenecek tutardan farkı, mağazanın para birimiyle.
        let perYear: String
    }

    private func savings(yearly: Product) -> Savings? {
        guard let monthly = premium.product(PremiumStore.monthlyID), monthly.price > 0 else { return nil }
        let monthlyYear = monthly.price * 12
        guard yearly.price < monthlyYear else { return nil }
        let ratio = NSDecimalNumber(decimal: yearly.price / monthlyYear).doubleValue
        // Küçük pay: kayan nokta artığı (49,99999…) yüzdeyi bir eksik göstermesin.
        let rawPercent: Double = (1 - ratio) * 100 + 0.000001
        let percent = Int(rawPercent.rounded(.down))
        guard percent >= 1 else { return nil }
        let fraction = Double(percent) / 100
        return Savings(percent: fraction.formatted(.percent.precision(.fractionLength(0)).locale(Locale.ui)),
                       perYear: (monthlyYear - yearly.price).formatted(yearly.priceFormatStyle))
    }

    // MARK: - Metinler

    private var unavailableHint: String {
        #if SIDELOAD
        return String(localized: "Bu deneme sürümünde satın alma çalışmaz. Premium'u Kişiselleştir → Ayarlar (dişli) → Destek ve hakkında → Geliştirici bölümünden açıp kapatabilirsin.")
        #else
        return String(localized: "İnternet bağlantını kontrol edip tekrar dene.")
        #endif
    }

    private var buttonTitle: String {
        if let product = selected, let trial = trialText(for: product) {
            return String(localized: "\(trial) ücretsiz dene")
        }
        return String(localized: "Premium'a geç")
    }

    /// Düğmenin hemen altındaki açık şart: deneme süresi, sonraki ücret, yenileme, iptal.
    private var purchaseTerms: String? {
        guard let product = selected else { return nil }
        if let trial = trialText(for: product) {
            return String(localized: "\(trial) ücretsiz, sonra \(product.displayPrice) / yıl. İstediğin zaman iptal et.")
        }
        if product.id == PremiumStore.monthlyID {
            return String(localized: "\(product.displayPrice) / ay, her ay yenilenir. İstediğin zaman iptal et.")
        }
        return String(localized: "\(product.displayPrice) / yıl, her yıl yenilenir. İstediğin zaman iptal et.")
    }

    /// Otomatik yenileme açıklaması (Apple 3.1.2).
    private var termsText: String {
        guard let product = selected else { return "" }
        var text = String(localized: "Ödeme Apple Kimliği hesabından alınır. Abonelik, dönem bitmeden en az 24 saat önce iptal edilmezse otomatik yenilenir. İstediğin zaman Ayarlar → Apple Kimliği → Abonelikler'den iptal edebilirsin.")
        if trialText(for: product) != nil {
            text = String(localized: "Deneme bitmeden iptal edersen ücret alınmaz.") + " " + text
        }
        return text
    }

    /// "1 hafta" gibi deneme süresi; deneme hakkı yoksa nil.
    private func trialText(for product: Product) -> String? {
        guard premium.trialEligible,
              product.id == PremiumStore.yearlyID,
              let offer = product.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial
        else { return nil }
        return offer.period.turkish
    }
}

// MARK: - Görünüm parçaları

/// Ödeme ekranının renkleri.
enum PaywallStyle {
    /// Işıltılı düğme ve şeritlerin üstündeki koyu yazı (gece plakasının tonu).
    static let ink = Color(red: 0.10, green: 0.06, blue: 0.22)
    /// Alttaki satın alma şeridinin zemini (gece arka planının alt tonu).
    static let night = Color(red: 0.16, green: 0.09, blue: 0.30)
    /// Tasarruf ve deneme yazılarının yeşili.
    static let mint = Color(red: 0.42, green: 0.90, blue: 0.66)
    /// Satın alma düğmesi ve "En avantajlı" şeridi: altın → pembe → mor.
    static let button = LinearGradient(colors: [Glow.gold, Glow.pink, Glow.violet],
                                       startPoint: .leading, endPoint: .trailing)
}

private struct FeatureRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Bir abonelik planı: solda seçim işareti ve ad, sağda faturalanan tutar (en belirgin fiyat).
private struct PlanCard: View {
    struct Note {
        let symbol: String
        let tint: Color
        let text: Text
    }

    let title: String
    let price: String
    let period: Text
    var subtitle: Text? = nil
    var badge: Text? = nil
    var ribbon: String? = nil
    var notes: [Note] = []
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 14) {
                    SelectionMark(selected: selected)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(title)
                                .font(.headline)
                            if let badge {
                                badge
                                    .font(.caption2.weight(.heavy))
                                    .foregroundStyle(PaywallStyle.mint)
                                    .lineLimit(1)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(PaywallStyle.mint.opacity(0.16), in: Capsule())
                            }
                        }
                        if let subtitle {
                            subtitle
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(price)
                            .font(.title3.weight(.bold))
                        period
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                }
                if !notes.isEmpty {
                    Rectangle()
                        .fill(.white.opacity(0.12))
                        .frame(height: 1)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(notes.indices, id: \.self) { i in
                            Label {
                                notes[i].text
                            } icon: {
                                Image(systemName: notes[i].symbol)
                                    .foregroundStyle(notes[i].tint)
                            }
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(selected ? 0.1 : 0.05),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(selected ? AnyShapeStyle(Glow.gradient) : AnyShapeStyle(Color.white.opacity(0.14)),
                                  lineWidth: selected ? 2 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if let ribbon {
                    Text(ribbon)
                        .font(.system(size: 11, weight: .heavy))
                        .tracking(0.6)
                        .foregroundStyle(PaywallStyle.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(PaywallStyle.button, in: Capsule())
                        .shadow(color: Glow.pink.opacity(0.4), radius: 6, y: 2)
                        .offset(x: -14, y: -11)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .haptic(.select, trigger: selected, when: { _, isOn in isOn })
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Planın seçim işareti: seçiliyse ışıltılı daire ve onay.
private struct SelectionMark: View {
    let selected: Bool

    var body: some View {
        ZStack {
            if selected {
                Circle()
                    .fill(Glow.gradient)
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(PaywallStyle.ink)
            } else {
                Circle()
                    .strokeBorder(.white.opacity(0.35), lineWidth: 1.5)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }
}

/// Satın alma düğmesinin üstünden birkaç saniyede bir geçen ışık ("Hareketi Azalt"ta gösterilmez).
private struct ShineSweep: View {
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: 3.6)
            let p = CGFloat(min(max((t - 1.4) / 0.9, 0), 1))
            GeometryReader { geo in
                let band = geo.size.width * 0.3
                LinearGradient(colors: [.white.opacity(0), .white.opacity(0.5), .white.opacity(0)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: band, height: geo.size.height * 2)
                    .rotationEffect(.degrees(18))
                    .offset(x: -band * 1.5 + p * (geo.size.width + band * 3), y: -geo.size.height / 2)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Kilitli şeylerin yanındaki "PREMIUM" etiketi.
struct PremiumBadge: View {
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "crown.fill")
                .accessibilityHidden(true)
            Text("PREMIUM")
                .lineLimit(1)
        }
        // Rozet küçük; dar yerde sıkışıp kesilmesin.
        .fixedSize()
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
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("LIDA Premium")
                        .font(.subheadline.weight(.bold))
                    Text("Duygular ve ilişkiler, tüm temalar, sınırsız pratik")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

extension Product.SubscriptionPeriod {
    /// "1 hafta", "3 gün", "1 ay", "1 yıl" gibi, arayüz dilinde.
    var turkish: String {
        switch unit {
        case .day:
            // Mağaza bir haftalık denemeyi 7 gün diye de verebilir: "1 hafta" yazılsın.
            if value >= 7 && value % 7 == 0 {
                let n = value / 7
                return String(localized: "\(n) hafta")
            }
            return String(localized: "\(value) gün")
        case .week: return String(localized: "\(value) hafta")
        case .month: return String(localized: "\(value) ay")
        case .year: return String(localized: "\(value) yıl")
        @unknown default: return "\(value)"
        }
    }
}
