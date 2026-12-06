import SwiftUI
import UIKit

/// Tema aileleri; Ayarlar'daki galeri bu sırayla gösterilir.
enum ThemeFamily: String, CaseIterable, Identifiable {
    case landscape
    case cute
    case cool
    case minimal
    case color

    var id: String { rawValue }

    var title: String {
        switch self {
        case .landscape: return String(localized: "Manzaralar")
        case .cute: return String(localized: "Tatlı")
        case .cool: return String(localized: "Havalı")
        case .minimal: return String(localized: "Sade ve şık")
        case .color: return String(localized: "Renkler")
        }
    }

    var symbol: String {
        switch self {
        case .landscape: return "mountain.2.fill"
        case .cute: return "heart.fill"
        case .cool: return "bolt.fill"
        case .minimal: return "circle.lefthalf.filled"
        case .color: return "paintpalette.fill"
        }
    }

    var themes: [WordTheme] { WordTheme.allCases.filter { $0.family == self } }
}

/// Widget'ın, uygulama arka planının ve paylaşım kartlarının teması.
/// Görselli temaların gündüz ve gece hali vardır; telefon koyu moddayken gece görseli gelir.
/// Ham değerler kayıtlı ayarlarda ve widget seçeneklerinde kullanılır: değiştirme.
enum WordTheme: String, CaseIterable, Identifiable {
    // Manzaralar
    case lake
    case seaside
    case cappadocia
    case bosphorus
    case northern
    case desert
    case sakura
    // Tatlı
    case blossom
    case kitten
    case teddy
    case bunny
    case candy
    // Havalı
    case neon
    case carbon
    case galaxy
    case nightdrive
    case storm
    // Sade ve şık
    case paper
    case marble
    case mono
    case sand
    case sage
    // Renkler (ilk sürümdeki temalar)
    case auto
    case violet
    case midnight
    case sunset
    case ocean
    case forest
    case rose
    case aurora

    var id: String { rawValue }

    /// Yeni kurulumların ve Premium bitince Premium temaların yerine geçen tema.
    static let fallback: WordTheme = .lake

    var family: ThemeFamily {
        switch self {
        case .lake, .seaside, .cappadocia, .bosphorus, .northern, .desert, .sakura: return .landscape
        case .blossom, .kitten, .teddy, .bunny, .candy: return .cute
        case .neon, .carbon, .galaxy, .nightdrive, .storm: return .cool
        case .paper, .marble, .mono, .sand, .sage: return .minimal
        case .auto, .violet, .midnight, .sunset, .ocean, .forest, .rose, .aurora: return .color
        }
    }

    /// Ücretsiz sürümde açık mı? Diğer temalar Premium.
    var isFree: Bool {
        switch self {
        case .lake, .blossom, .galaxy, .paper, .auto, .violet, .midnight: return true
        default: return false
        }
    }

    var title: String {
        switch self {
        case .lake: return String(localized: "Dağ gölü")
        case .seaside: return String(localized: "Sahil")
        case .cappadocia: return String(localized: "Kapadokya")
        case .bosphorus: return String(localized: "Boğaz")
        case .northern: return String(localized: "Kuzey ışıkları")
        case .desert: return String(localized: "Çöl")
        case .sakura: return String(localized: "Sakura")
        case .blossom: return String(localized: "Çiçek bahçesi")
        case .kitten: return String(localized: "Pamuk")
        case .teddy: return String(localized: "Ayıcık")
        case .bunny: return String(localized: "Tavşan ve bulutlar")
        case .candy: return String(localized: "Şeker")
        case .neon: return String(localized: "Neon şehir")
        case .carbon: return String(localized: "Karbon")
        case .galaxy: return String(localized: "Galaksi")
        case .nightdrive: return String(localized: "Gece sürüşü")
        case .storm: return String(localized: "Fırtına")
        case .paper: return String(localized: "Kağıt")
        case .marble: return String(localized: "Mermer")
        case .mono: return String(localized: "Siyah beyaz")
        case .sand: return String(localized: "Kum")
        case .sage: return String(localized: "Adaçayı")
        case .auto: return String(localized: "Kategoriye göre")
        case .violet: return String(localized: "Mor")
        case .midnight: return String(localized: "Gece")
        case .sunset: return String(localized: "Gün batımı")
        case .ocean: return String(localized: "Okyanus")
        case .forest: return String(localized: "Orman")
        case .rose: return String(localized: "Gül kurusu")
        case .aurora: return String(localized: "Kutup ışığı")
        }
    }

    // MARK: - Görseller

    /// Kare görselin adı (Art.xcassets). Renk temalarında görsel yok, gradyan çizilir.
    var artName: String? { family == .color ? nil : rawValue }
    /// Tema seçicideki küçük resim.
    var thumbName: String? { artName.map { "\($0)-thumb" } }
    /// Dikey görsel (Scenes.xcassets): uygulama arka planı ve hikaye kartı. Sadece uygulamada var.
    var tallName: String? { artName.map { "\($0)-tall" } }

    /// Karakterli temalarda karakter sağ üstte durur: kırpılırken üst kısım görünsün.
    var artAlignment: Alignment {
        switch self {
        case .kitten, .teddy, .bunny: return .top
        default: return .center
        }
    }

    /// Gündüz görseli açık renkli mi? Öyleyse gündüz yazılar koyu renk olur.
    var isLightByDay: Bool {
        switch self {
        case .paper, .marble, .mono, .sand, .sage, .blossom, .kitten, .teddy, .bunny, .candy,
             .northern, .galaxy:
            return true
        default:
            return false
        }
    }

    /// Bu görünümde yazılar koyu mu? (açık renkli gündüz görseli)
    func usesDarkInk(for scheme: ColorScheme) -> Bool {
        scheme == .light && isLightByDay
    }

    /// Görselin üstündeki yazı rengi.
    func ink(for scheme: ColorScheme) -> Color {
        usesDarkInk(for: scheme) ? Self.darkInk : .white
    }

    static let darkInk = Color(red: 0.13, green: 0.11, blue: 0.17)

    /// Görselin üstündeki cam yüzeylerin görünümü: koyu yazıya açık cam, beyaz yazıya koyu cam.
    func glassScheme(for scheme: ColorScheme) -> ColorScheme {
        usesDarkInk(for: scheme) ? .light : .dark
    }

    /// Görselin üstündeki küçük etiketlerin ve düğmelerin zemini.
    func chip(for scheme: ColorScheme) -> Color {
        usesDarkInk(for: scheme) ? .white.opacity(0.55) : .white.opacity(0.18)
    }

    /// Yazının olduğu alt kısmı okunur yapan yumuşak katman.
    func scrim(for scheme: ColorScheme, strength: Double = 1) -> LinearGradient {
        let tone: Color = usesDarkInk(for: scheme) ? .white : .black
        let peak = (usesDarkInk(for: scheme) ? 0.55 : 0.5) * strength
        return LinearGradient(stops: [
            .init(color: tone.opacity(peak * 0.15), location: 0),
            .init(color: tone.opacity(peak * 0.2), location: 0.35),
            .init(color: tone.opacity(peak), location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }

    // MARK: - Renkler

    /// "Kategoriye göre" seçiliyse kelimenin kategorisine ait tema.
    func resolved(for topic: Topic) -> WordTheme {
        guard self == .auto else { return self }
        switch topic {
        case .daily: return .violet
        case .business: return .midnight
        case .engineering: return .ocean
        case .academic: return .forest
        case .travel: return .sunset
        case .health: return .aurora
        case .love: return .rose
        }
    }

    /// Temanın üç rengi, koyudan açığa: gradyanlar, düğmeler ve gölgeler için.
    func colors(for topic: Topic) -> [Color] {
        let c = Self.rgb
        switch resolved(for: topic) {
        case .auto, .violet: return [c(0.16, 0.13, 0.45), c(0.33, 0.25, 0.76), c(0.58, 0.38, 0.93)]
        case .midnight: return [c(0.03, 0.05, 0.13), c(0.09, 0.13, 0.30), c(0.22, 0.25, 0.50)]
        case .sunset: return [c(0.45, 0.14, 0.45), c(0.88, 0.29, 0.42), c(0.99, 0.60, 0.36)]
        case .ocean: return [c(0.02, 0.18, 0.38), c(0.04, 0.42, 0.66), c(0.22, 0.72, 0.82)]
        case .forest: return [c(0.04, 0.18, 0.13), c(0.10, 0.38, 0.28), c(0.36, 0.60, 0.40)]
        case .rose: return [c(0.30, 0.06, 0.17), c(0.60, 0.15, 0.32), c(0.93, 0.47, 0.55)]
        case .aurora: return [c(0.04, 0.08, 0.22), c(0.07, 0.40, 0.48), c(0.42, 0.86, 0.62)]
        case .lake: return [c(0.05, 0.12, 0.27), c(0.14, 0.33, 0.55), c(0.45, 0.66, 0.85)]
        case .seaside: return [c(0.02, 0.20, 0.33), c(0.00, 0.45, 0.60), c(0.30, 0.75, 0.80)]
        case .cappadocia: return [c(0.35, 0.15, 0.30), c(0.85, 0.45, 0.35), c(0.98, 0.75, 0.50)]
        case .bosphorus: return [c(0.20, 0.10, 0.25), c(0.75, 0.35, 0.30), c(0.98, 0.70, 0.40)]
        case .northern: return [c(0.02, 0.10, 0.15), c(0.05, 0.45, 0.45), c(0.30, 0.95, 0.70)]
        case .desert: return [c(0.35, 0.20, 0.10), c(0.85, 0.55, 0.30), c(0.98, 0.80, 0.55)]
        case .sakura: return [c(0.40, 0.20, 0.40), c(0.85, 0.45, 0.65), c(1.00, 0.75, 0.85)]
        case .blossom: return [c(0.45, 0.25, 0.45), c(0.95, 0.50, 0.65), c(1.00, 0.80, 0.60)]
        case .kitten: return [c(0.45, 0.30, 0.55), c(0.95, 0.55, 0.70), c(1.00, 0.80, 0.85)]
        case .teddy: return [c(0.45, 0.28, 0.18), c(0.80, 0.55, 0.38), c(1.00, 0.80, 0.65)]
        case .bunny: return [c(0.30, 0.35, 0.70), c(0.55, 0.65, 0.95), c(0.95, 0.75, 0.90)]
        case .candy: return [c(0.60, 0.20, 0.50), c(1.00, 0.45, 0.65), c(1.00, 0.80, 0.55)]
        case .neon: return [c(0.15, 0.03, 0.30), c(0.65, 0.15, 0.60), c(1.00, 0.40, 0.60)]
        case .carbon: return [c(0.06, 0.06, 0.07), c(0.22, 0.22, 0.25), c(0.88, 0.05, 0.05)]
        case .galaxy: return [c(0.08, 0.04, 0.20), c(0.35, 0.20, 0.75), c(0.95, 0.45, 0.75)]
        case .nightdrive: return [c(0.05, 0.05, 0.15), c(0.35, 0.20, 0.45), c(1.00, 0.45, 0.40)]
        case .storm: return [c(0.05, 0.07, 0.12), c(0.25, 0.30, 0.45), c(0.55, 0.60, 0.85)]
        case .paper: return [c(0.30, 0.27, 0.22), c(0.55, 0.50, 0.42), c(0.80, 0.75, 0.65)]
        case .marble: return [c(0.15, 0.14, 0.13), c(0.45, 0.42, 0.38), c(0.80, 0.65, 0.30)]
        case .mono: return [c(0.05, 0.05, 0.05), c(0.30, 0.30, 0.30), c(0.60, 0.60, 0.60)]
        case .sand: return [c(0.35, 0.28, 0.20), c(0.60, 0.50, 0.38), c(0.82, 0.72, 0.58)]
        case .sage: return [c(0.20, 0.28, 0.22), c(0.42, 0.52, 0.42), c(0.65, 0.74, 0.62)]
        }
    }

    // MARK: - Düğme rengi

    /// Düğmelerin, seçili sekmenin ve vurguların rengi; tema değişince bütün düğmeler değişir.
    /// Gece hali biraz daha açık. "Kategoriye göre" temada kelimenin kategorisinden gelir.
    func accent(for topic: Topic = .daily) -> Color {
        let theme = resolved(for: topic)
        if theme == .mono {
            // Siyah beyaz: gündüz siyah, gece beyaz düğme (yazısı koyu, bkz. accentInk).
            return Self.dynamic(light: (0.16, 0.16, 0.18), dark: (0.90, 0.90, 0.92))
        }
        let (r, g, b) = theme.accentRGB
        let lift = 0.14
        return Self.dynamic(light: (r, g, b),
                            dark: (r + (1 - r) * lift, g + (1 - g) * lift, b + (1 - b) * lift))
    }

    /// Tema rengiyle dolu düğmenin üstündeki yazı ve simge rengi.
    func accentInk(for topic: Topic = .daily) -> Color {
        resolved(for: topic) == .mono ? Self.dynamic(light: (1, 1, 1), dark: (0.08, 0.08, 0.09)) : .white
    }

    /// Beyaz yazıyla en az 3:1 karşıtlık verecek, temanın en canlı tonu.
    private var accentRGB: (Double, Double, Double) {
        switch self {
        case .auto, .violet: return (0.40, 0.30, 0.86)
        case .midnight: return (0.25, 0.35, 0.78)
        case .sunset: return (0.88, 0.30, 0.38)
        case .ocean: return (0.03, 0.46, 0.72)
        case .forest: return (0.17, 0.48, 0.32)
        case .rose: return (0.78, 0.25, 0.40)
        case .aurora: return (0.05, 0.53, 0.51)
        case .lake: return (0.16, 0.45, 0.82)
        case .seaside: return (0.00, 0.50, 0.60)
        case .cappadocia: return (0.80, 0.36, 0.26)
        case .bosphorus: return (0.76, 0.31, 0.25)
        case .northern: return (0.03, 0.52, 0.43)
        case .desert: return (0.74, 0.42, 0.12)
        case .sakura: return (0.84, 0.31, 0.54)
        case .blossom: return (0.88, 0.33, 0.50)
        case .kitten: return (0.86, 0.35, 0.58)
        case .teddy: return (0.62, 0.38, 0.20)
        case .bunny: return (0.36, 0.44, 0.88)
        case .candy: return (0.91, 0.28, 0.53)
        case .neon: return (0.82, 0.16, 0.60)
        case .carbon: return (0.80, 0.07, 0.09)
        case .galaxy: return (0.48, 0.33, 0.90)
        case .nightdrive: return (0.88, 0.31, 0.28)
        case .storm: return (0.30, 0.40, 0.68)
        case .paper: return (0.42, 0.35, 0.26)
        case .marble: return (0.60, 0.46, 0.16)
        case .mono: return (0.16, 0.16, 0.18)
        case .sand: return (0.60, 0.45, 0.27)
        case .sage: return (0.32, 0.48, 0.36)
        }
    }

    /// Gündüz ve gece için ayrı renk; telefonun (ya da Ayarlar → Görünüm'ün) moduna göre seçilir.
    private static func dynamic(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        Color(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat(c.0), green: CGFloat(c.1), blue: CGFloat(c.2), alpha: 1)
        })
    }

    func gradient(for topic: Topic) -> LinearGradient {
        LinearGradient(colors: colors(for: topic), startPoint: .bottomLeading, endPoint: .topTrailing)
    }

    /// Renk temalarının seçicideki örneği.
    var swatch: LinearGradient {
        if self == .auto {
            let topics: [Topic] = [.love, .travel, .engineering, .academic]
            return LinearGradient(colors: topics.map { colors(for: $0)[1] },
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        return gradient(for: .daily)
    }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r, green: g, blue: b)
    }
}

/// Görünüm tercihi: telefonu izle ya da hep gündüz / hep gece.
enum Appearance: String, CaseIterable, Identifiable {
    case auto
    case day
    case night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .auto: return String(localized: "Otomatik")
        case .day: return String(localized: "Gündüz")
        case .night: return String(localized: "Gece")
        }
    }

    /// nil: telefonun ayarını izle.
    var colorScheme: ColorScheme? {
        switch self {
        case .auto: return nil
        case .day: return .light
        case .night: return .dark
        }
    }
}

/// Temanın arka planı: görselli temalarda manzara/çizim, renk temalarında gradyan,
/// isteğe bağlı olarak altta yazıyı okutan katman.
struct ThemedBackground: View {
    let theme: WordTheme
    let topic: Topic
    var symbolSize: CGFloat = 110
    /// Dikey görsel (uygulama arka planı, hikaye kartı). Widget'ta kullanma: sadece uygulamada var.
    var tall: Bool = false
    var scrim: Double = 1
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if let name = tall ? theme.tallName : theme.artName {
            Color.clear
                .overlay(alignment: tall ? .center : theme.artAlignment) {
                    Image(name)
                        .resizable()
                        .scaledToFill()
                }
                .clipped()
                .overlay {
                    if scrim > 0 { theme.scrim(for: scheme, strength: scrim) }
                }
        } else {
            ZStack {
                theme.gradient(for: topic)
                RadialGradient(colors: [.white.opacity(0.28), .clear],
                               center: .topTrailing, startRadius: 0, endRadius: symbolSize * 2.6)
                GeometryReader { geo in
                    Image(systemName: topic.symbol)
                        .font(.system(size: symbolSize, weight: .bold))
                        .foregroundStyle(.white.opacity(0.09))
                        .rotationEffect(.degrees(-14))
                        .position(x: geo.size.width - symbolSize * 0.35,
                                  y: geo.size.height - symbolSize * 0.3)
                }
            }
        }
    }
}

// MARK: - Temadan gelen düğme rengi

private struct AccentInkKey: EnvironmentKey {
    static let defaultValue: Color = .white
}

extension EnvironmentValues {
    /// Tema rengiyle dolu düğmelerin yazı rengi (çoğu temada beyaz).
    var accentInk: Color {
        get { self[AccentInkKey.self] }
        set { self[AccentInkKey.self] = newValue }
    }
}

extension View {
    /// Düğmelerin rengini temaya bağlar: `.tint` ile çizilen her şey ve `accentInk`.
    func themeAccent(_ theme: WordTheme, topic: Topic = .daily) -> some View {
        tint(theme.accent(for: topic))
            .environment(\.accentInk, theme.accentInk(for: topic))
    }
}
