import SwiftUI
import WidgetKit

// iOS, uygulamaların widget'ı kendiliğinden eklemesine izin vermez (tek dokunuşla ekleme yok).
// Bu yüzden: kurulu widget'ları WidgetCenter'dan öğrenip, yoksa Bugün ekranında küçük bir
// hatırlatma ve adım adım, önizlemeli bir rehber gösteriyoruz.

/// LIDA widget'larının nerede kurulu olduğu. Yalnızca gerçekten çalışan widget'lar sayılır:
/// ücretsizde kilitli önizleme gösteren widget'lar (Günün Kelimesi orta/büyük, Seri ve görevler)
/// kurulu sayılmaz, yoksa Bugün'deki hatırlatma hiç çıkmazdı.
struct WidgetPresence: Equatable {
    var home = false
    var lock = false

    /// Ücretsiz sürümde kilitsiz çalışan tek widget türü (Günün Kelimesi).
    private static let freeKind = "WordWidget"  // l10n-ignore

    static func current(premium: Bool = AppSettings.load().premium) async -> WidgetPresence {
        await withCheckedContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { result in
                var presence = WidgetPresence()
                if case .success(let widgets) = result {
                    for info in widgets {
                        switch info.family {
                        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
                            if premium || info.kind == Self.freeKind { presence.lock = true }
                        case .systemSmall:
                            if premium || info.kind == Self.freeKind { presence.home = true }
                        default:
                            if premium { presence.home = true }
                        }
                    }
                }
                continuation.resume(returning: presence)
            }
        }
    }
}

/// Bugün ekranındaki hatırlatma: widget ana ekranda yoksa görünür, kapatılabilir.
struct WidgetTip: View {
    let onOpen: () -> Void
    let onClose: () -> Void
    /// Daha koyu cam ve daha belirgin ikincil yazı (gündüz görünümünde koyu cam + beyaz yazı; HomeView).
    var strongGlass: Bool = false
    @Environment(\.accentInk) private var ink
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // Büyük yazıda "Ekle" metnin altına iner; metin kesilmez.
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 12) {
                        icon
                        texts
                        Spacer(minLength: 0)
                        closeButton
                    }
                    addButton
                }
            } else {
                HStack(spacing: 12) {
                    icon
                    texts
                    Spacer(minLength: 0)
                    addButton
                    closeButton
                }
            }
        }
        .padding(14)
        .background {
            let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
            if strongGlass {
                ZStack {
                    shape.fill(Material.regularMaterial)
                    shape.fill(Color.black.opacity(0.22))
                }
            } else {
                shape.fill(Material.ultraThinMaterial)
            }
        }
    }

    /// Süs simgesi (VoiceOver okumaz; metin yeterli).
    private var icon: some View {
        Image(systemName: "apps.iphone.badge.plus")
            .font(.title2)
            .foregroundStyle(.tint)
            .accessibilityHidden(true)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Kelimeler ana ekranında da dursun")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text("Widget'ı eklemek bir dakika sürer")
                .font(.caption)
                .foregroundStyle(strongGlass ? AnyShapeStyle(Color.primary.opacity(0.85)) : AnyShapeStyle(HierarchicalShapeStyle.secondary))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var addButton: some View {
        Button(action: onOpen) {
            Text("Ekle")
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.tint, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var closeButton: some View {
        Button(action: onClose) {
            Image(systemName: "xmark")
                .font(.caption.weight(.bold))
                .foregroundStyle(strongGlass ? AnyShapeStyle(Color.primary.opacity(0.85)) : AnyShapeStyle(HierarchicalShapeStyle.secondary))
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Gizle")
    }
}

/// "Widget ekle" rehberi: ana ekran ve kilit ekranı için adımlar, önizleme ve kurulu mu bilgisi.
/// `onboarding`: açılıştan hemen sonra (ödeme ekranından sonra, uygulama turundan önce) açıldı;
/// üstte kısa bir giriş, sol üstte "Sonra", altta "Tamam, ekledim" düğmesi görünür (MainTabView).
struct WidgetGuideView: View {
    var onboarding: Bool = false
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase
    @State private var place: Place = .home
    @State private var presence = WidgetPresence()

    enum Place: Hashable {
        case home, lock
    }

    private var word: Word {
        let s = model.settings
        return model.store.word(at: s.wordIndex(forSlot: s.slot()), settings: s) ?? .sample
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if onboarding {
                        onboardingIntro
                    }

                    Picker("Yer", selection: $place) {
                        Text("Ana ekran").tag(Place.home)
                        Text("Kilit ekranı").tag(Place.lock)
                    }
                    .pickerStyle(.segmented)

                    Group {
                        if place == .home { homeMock } else { lockMock }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                    .accessibilityHidden(true)

                    if (place == .home ? presence.home : presence.lock) {
                        Label(place == .home ? "Ana ekranında LIDA widget'ı var"
                                             : "Kilit ekranında LIDA widget'ı var",
                              systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.green)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                            stepRow(i + 1, step.symbol, step.text)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    if !model.isPremium {
                        freePlan
                    }

                    Text("iOS, uygulamaların widget'ı kendiliğinden eklemesine izin vermiyor; bu adımlar bir kez yeterli. Temasını değiştirmek için widget'a basılı tutup Widget'ı Düzenle'yi seç.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if onboarding {
                        Button {
                            dismiss()
                        } label: {
                            // "Ekledim" yalnız widget gerçekten ana ekrandaysa.
                            (presence.home ? Text("Tamam, ekledim") : Text("Tamam"))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.accent)
                    }
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Widget ekle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if onboarding {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Sonra") { dismiss() }
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Tamam") { dismiss() }
                    }
                }
            }
        }
        .themeAccent(model.settings.activeTheme)
        // Widget'ı eklemek için uygulamadan çıkılır; geri dönünce kurulu mu bilgisi tazelenir.
        // Açılış rehberinde widget eklenmişse onay bir an görünür, rehber kendiliğinden kapanır (tur başlar).
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            presence = await WidgetPresence.current(premium: model.isPremium)
            guard onboarding, presence.home else { return }
            do {
                try await Task.sleep(for: .seconds(1.5))
            } catch {
                return
            }
            dismiss()
        }
    }

    /// Açılıştan sonraki rehberin üstündeki kısa giriş.
    private var onboardingIntro: some View {
        VStack(spacing: 8) {
            Image(systemName: "apps.iphone.badge.plus")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Kelimeler ana ekranında da dursun")
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("Widget'ı ekle, telefonuna her baktığında yeni bir kelime gör. Bu rehbere sonra Ayarlar → Widget ekle'den de ulaşabilirsin.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    // MARK: Adımlar

    private struct Step {
        let symbol: String
        let text: LocalizedStringKey
    }

    /// Ücretsiz sürümde küçük boy ve kilit ekranındaki Günün Kelimesi açık; orta ve büyük boy ile
    /// Seri ve görevler Premium'a özel (widget'lar ücretsizde kilitli görünür).
    private var steps: [Step] {
        let premium = model.isPremium
        switch place {
        case .home:
            return [
                Step(symbol: "hand.tap.fill", text: "Ana ekranda boş bir yere basılı tut; simgeler sallanmaya başlar."),
                Step(symbol: "plus.circle.fill", text: "Sol üstteki **Düzenle**'ye, sonra **Widget Ekle**'ye dokun (iOS 17'de sol üstteki **+**)."),
                Step(symbol: "magnifyingglass", text: "Listede **LIDA**'yı bul ya da arama kutusuna yaz."),
                premium
                    ? Step(symbol: "square.grid.2x2.fill", text: "Küçük, orta ya da büyük boyutu seç ve **Widget Ekle**'ye dokun.")
                    : Step(symbol: "square.grid.2x2.fill", text: "**Küçük** boyutu seç ve **Widget Ekle**'ye dokun. Orta ve büyük boy Premium'a özel."),
                Step(symbol: "arrow.forward.circle.fill", text: "Widget'taki **›** düğmesiyle uygulamayı açmadan sıradaki kelimeye geç."),
            ]
        case .lock:
            return [
                Step(symbol: "hand.tap.fill", text: "Kilit ekranında basılı tut, **Özelleştir**'e dokun."),
                Step(symbol: "lock.fill", text: "**Kilit Ekranı**'nı seç, saatin altındaki widget alanına dokun."),
                premium
                    ? Step(symbol: "plus.circle.fill", text: "Listeden **LIDA**'yı seç: Günün Kelimesi ya da Seri ve görevler.")
                    : Step(symbol: "plus.circle.fill", text: "Listeden **LIDA**'yı seç ve **Günün Kelimesi**'ni ekle. Seri ve görevler Premium'a özel."),
                Step(symbol: "checkmark.circle.fill", text: "Sağ üstteki **Bitti**'ye dokun. Kelime her açışında karşında."),
            ]
        }
    }

    /// Ücretsiz sürümde hangi widget'ların açık olduğu.
    private var freePlan: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("Günün Kelimesi: küçük boy ve kilit ekranı")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text("Ücretsiz")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Image(systemName: "crown.fill")
                    .foregroundStyle(WordTheme.rose.gradient(for: .love))
                Text("Orta ve büyük boy, Seri ve görevler")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                PremiumBadge()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func stepRow(_ number: Int, _ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(verbatim: "\(number)")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.tint)
                .frame(width: 28, height: 28)
                .background(.tint.opacity(0.14), in: Circle())
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: symbol)
                .foregroundStyle(.tint)
        }
    }

    // MARK: Önizlemeler

    /// Ana ekran: widget ve birkaç uygulama simgesi.
    private var homeMock: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.36, green: 0.33, blue: 0.86), Color(red: 0.86, green: 0.42, blue: 0.70)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    widgetMock
                    VStack(spacing: 14) {
                        HStack(spacing: 14) { appIcon; appIcon }
                        HStack(spacing: 14) { appIcon; appIcon }
                    }
                }
                HStack(spacing: 14) { appIcon; appIcon; appIcon; appIcon }
            }
        }
    }

    private var appIcon: some View {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(.white.opacity(0.28))
            .frame(width: 52, height: 52)
    }

    private var widgetMock: some View {
        let theme = model.settings.activeTheme
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .top) {
                Text(verbatim: word.language.flag)
                    .font(.caption2)
                Spacer(minLength: 0)
                Text(verbatim: word.sticker)
                    .font(.system(size: 24))
                    .rotationEffect(.degrees(12))
            }
            Spacer(minLength: 0)
            Text(word.text)
                .font(.system(size: 20, weight: .heavy, design: .serif))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(word.shortMeaning)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(theme.ink(for: scheme))
        .padding(12)
        .frame(width: 118, height: 118)
        .background {
            ThemedBackground(theme: theme, topic: word.topic, symbolSize: 70)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
    }

    /// Kilit ekranı: saat ve altındaki dikdörtgen widget.
    private var lockMock: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.08, green: 0.10, blue: 0.28), Color(red: 0.36, green: 0.20, blue: 0.52)],
                           startPoint: .top, endPoint: .bottom)
            VStack(spacing: 6) {
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.subheadline.weight(.semibold))
                Text(verbatim: "09:41")
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                HStack(spacing: 8) {
                    Image(systemName: word.topic.symbol)
                        .font(.system(size: 22, weight: .bold))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(word.text)
                            .font(.system(size: 17, weight: .bold, design: .serif))
                            .lineLimit(1)
                        Text(word.shortMeaning)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .frame(width: 190)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .foregroundStyle(.white)
        }
    }
}
