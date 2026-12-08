import SwiftUI
import UIKit

/// Tema kategorileri; Kişiselleştir sekmesindeki galeri bu sırayla gösterilir. Görünen kategoridir: temanın
/// görselli mi renk (gradyan) mi olduğu ayrı bir özellikte (`WordTheme.isColor`).
enum ThemeFamily: String, CaseIterable, Identifiable {
    case nature
    case night
    case cute
    case adventure
    case minimal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nature: return String(localized: "Doğa")
        case .night: return String(localized: "Gece")
        case .cute: return String(localized: "Tatlı")
        case .adventure: return String(localized: "Macera")
        case .minimal: return String(localized: "Sade")
        }
    }

    var symbol: String {
        switch self {
        case .nature: return "mountain.2.fill"
        case .night: return "moon.stars.fill"
        case .cute: return "heart.fill"
        case .adventure: return "bolt.fill"
        case .minimal: return "circle.lefthalf.filled"
        }
    }

    /// Kategorinin temaları, galerideki sırayla.
    var themes: [WordTheme] { WordTheme.allCases.filter { $0.family == self } }
}

/// Widget'ın, uygulama arka planının ve paylaşım kartlarının teması.
/// Çizilen (eski) görselli temaların gündüz ve gece hali vardır; telefon koyu moddayken gece görseli
/// gelir. Fotoğraf temalarında (`isPhoto`) tek görsel var, gündüz ve gece aynı.
/// Ham değerler kayıtlı ayarlarda ve widget seçeneklerinde kullanılır: değiştirme.
enum WordTheme: String, CaseIterable, Identifiable {
    // Doğa
    case lake
    case seaside
    case cappadocia
    case desert
    case sakura
    case mistlake
    case kyoto
    case tropical
    case autumnwood
    case cabin
    case pastelsky
    case eclipse
    // Gece
    case northern
    case bosphorus
    case neon
    case galaxy
    case storm
    case polar
    case nebula
    case lighthouse
    case istanbul
    case neonstreet
    // Tatlı
    case blossom
    case kitten
    case teddy
    case bunny
    case candy
    case cloudcat
    case butterflies
    case meadowbunny
    case galaxyjar
    // Macera
    case nightdrive
    case rainycar
    case flight
    case steamtrain
    case desertbike
    case formula
    case drift
    case hypercar
    case musclecar
    case offroad
    case supercar
    case caferacer
    case jet
    case speedboat
    case campsite
    case summit
    case stormship
    case watch
    case boxing
    case setup
    // Sade
    case paper
    case marble
    case mono
    case sand
    case sage
    case carbon
    // Sade: renk temaları (görselsiz gradyan; ilk sürümdeki temalar)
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
        case .lake, .seaside, .cappadocia, .desert, .sakura, .mistlake, .kyoto, .tropical, .autumnwood,
             .cabin, .pastelsky, .eclipse: return .nature
        case .northern, .bosphorus, .neon, .galaxy, .storm, .polar, .nebula, .lighthouse, .istanbul,
             .neonstreet: return .night
        case .blossom, .kitten, .teddy, .bunny, .candy, .cloudcat, .butterflies, .meadowbunny,
             .galaxyjar: return .cute
        case .nightdrive, .rainycar, .flight, .steamtrain, .desertbike, .formula, .drift, .hypercar,
             .musclecar, .offroad, .supercar, .caferacer, .jet, .speedboat, .campsite, .summit,
             .stormship, .watch, .boxing, .setup: return .adventure
        case .paper, .marble, .mono, .sand, .sage, .carbon, .auto, .violet, .midnight, .sunset, .ocean,
             .forest, .rose, .aurora: return .minimal
        }
    }

    /// Ücretsiz sürümde açık mı? Diğer temalar Premium.
    var isFree: Bool {
        switch self {
        case .lake, .sakura, .northern, .galaxy, .blossom, .bunny, .nightdrive, .paper, .auto, .violet: return true
        default: return false
        }
    }

    /// Renk teması mı? Görseli yok, gradyan çizilir (görünen kategorisi Sade).
    var isColor: Bool {
        switch self {
        case .auto, .violet, .midnight, .sunset, .ocean, .forest, .rose, .aurora: return true
        default: return false
        }
    }

    /// Kullanıcının getirdiği fotoğraf teması mı (tools/import_themes.py)? Tek görsel: gece sürümü yok.
    var isPhoto: Bool {
        switch self {
        case .mistlake, .kyoto, .tropical, .autumnwood, .cabin, .pastelsky, .eclipse, .polar, .nebula,
             .lighthouse, .istanbul, .neonstreet, .cloudcat, .butterflies, .meadowbunny, .galaxyjar,
             .rainycar, .flight, .steamtrain, .desertbike, .formula, .drift, .hypercar, .musclecar,
             .offroad, .supercar, .caferacer, .jet, .speedboat, .campsite, .summit, .stormship, .watch,
             .boxing, .setup:
            return true
        default:
            return false
        }
    }

    var title: String {
        switch self {
        case .lake: return String(localized: "Dağ gölü")
        case .seaside: return String(localized: "Sahil")
        case .cappadocia: return String(localized: "Kapadokya")
        case .desert: return String(localized: "Çöl")
        case .sakura: return String(localized: "Sakura")
        case .mistlake: return String(localized: "Sisli göl")
        case .kyoto: return String(localized: "Kyoto")
        case .tropical: return String(localized: "Tropikal sahil")
        case .autumnwood: return String(localized: "Sonbahar ormanı")
        case .cabin: return String(localized: "Karlı kulübe")
        case .pastelsky: return String(localized: "Pastel bulutlar")
        case .eclipse: return String(localized: "Güneş tutulması")
        case .northern: return String(localized: "Kuzey ışıkları")
        case .bosphorus: return String(localized: "Boğaz")
        case .neon: return String(localized: "Neon şehir")
        case .galaxy: return String(localized: "Galaksi")
        case .storm: return String(localized: "Fırtına")
        case .polar: return String(localized: "Kutup gecesi")
        case .nebula: return String(localized: "Nebula")
        case .lighthouse: return String(localized: "Deniz feneri")
        case .istanbul: return String(localized: "İstanbul gecesi")
        case .neonstreet: return String(localized: "Neon sokak")
        case .blossom: return String(localized: "Çiçek bahçesi")
        case .kitten: return String(localized: "Pamuk")
        case .teddy: return String(localized: "Ayıcık")
        case .bunny: return String(localized: "Tavşan ve bulutlar")
        case .candy: return String(localized: "Şeker")
        case .cloudcat: return String(localized: "Bulutta kedi")
        case .butterflies: return String(localized: "Kelebekler")
        case .meadowbunny: return String(localized: "Çayırda tavşan")
        case .galaxyjar: return String(localized: "Kavanozda galaksi")
        case .nightdrive: return String(localized: "Gece sürüşü")
        case .rainycar: return String(localized: "Yağmurda klasik")
        case .flight: return String(localized: "Bulutların üstünde")
        case .steamtrain: return String(localized: "Buharlı tren")
        case .desertbike: return String(localized: "Çöl yolu")
        case .formula: return String(localized: "Formula")
        case .drift: return String(localized: "Drift")
        case .hypercar: return String(localized: "Hiper araba")
        case .musclecar: return String(localized: "Muscle")
        case .offroad: return String(localized: "Off-road")
        case .supercar: return String(localized: "Süper araba")
        case .caferacer: return String(localized: "Cafe racer")
        case .jet: return String(localized: "Savaş uçağı")
        case .speedboat: return String(localized: "Sürat teknesi")
        case .campsite: return String(localized: "Yıldızlı kamp")
        case .summit: return String(localized: "Zirve")
        case .stormship: return String(localized: "Fırtınada gemi")
        case .watch: return String(localized: "Mekanik saat")
        case .boxing: return String(localized: "Boks salonu")
        case .setup: return String(localized: "Oyun masası")
        case .paper: return String(localized: "Kağıt")
        case .marble: return String(localized: "Mermer")
        case .mono: return String(localized: "Siyah beyaz")
        case .sand: return String(localized: "Kum")
        case .sage: return String(localized: "Adaçayı")
        case .carbon: return String(localized: "Karbon")
        case .auto: return String(localized: "Kategoriye göre")
        case .violet: return String(localized: "Mor")
        case .midnight: return String(localized: "Gece mavisi")
        case .sunset: return String(localized: "Gün batımı")
        case .ocean: return String(localized: "Okyanus")
        case .forest: return String(localized: "Orman")
        case .rose: return String(localized: "Gül kurusu")
        case .aurora: return String(localized: "Kutup ışığı")
        }
    }

    // MARK: - Görseller

    /// Kare görselin adı (Art.xcassets). Renk temalarında görsel yok, gradyan çizilir.
    var artName: String? { isColor ? nil : rawValue }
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

    /// Gündüz görseli açık renkli mi? Öyleyse gündüz yazılar koyu renk olur (çizilen temalar).
    var isLightByDay: Bool {
        switch self {
        case .paper, .marble, .mono, .sand, .sage, .blossom, .kitten, .teddy, .bunny, .candy,
             .northern, .galaxy:
            return true
        default:
            return false
        }
    }

    /// Açık renkli fotoğraf teması: gündüz de gece de koyu yazı (fotoğrafın gece hali yok).
    var isLightPhoto: Bool {
        switch self {
        case .pastelsky, .eclipse, .cloudcat, .tropical: return true
        default: return false
        }
    }

    /// Bu görünümde yazılar koyu mu? Çizilen temalarda açık renkli gündüz görseli; fotoğraf
    /// temalarında görünümden bağımsız (tek görsel).
    func usesDarkInk(for scheme: ColorScheme) -> Bool {
        if isPhoto { return isLightPhoto }
        return scheme == .light && isLightByDay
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
        case .mistlake: return [c(0.20, 0.22, 0.17), c(0.47, 0.48, 0.48), c(0.88, 0.83, 0.81)]
        case .kyoto: return [c(0.15, 0.11, 0.09), c(0.52, 0.36, 0.42), c(0.95, 0.72, 0.82)]
        case .tropical: return [c(0.34, 0.26, 0.18), c(0.79, 0.56, 0.47), c(0.96, 0.72, 0.56)]
        case .autumnwood: return [c(0.25, 0.18, 0.09), c(0.62, 0.38, 0.14), c(0.90, 0.66, 0.30)]
        case .cabin: return [c(0.08, 0.10, 0.16), c(0.26, 0.28, 0.36), c(0.85, 0.62, 0.35)]
        case .pastelsky: return [c(0.47, 0.41, 0.54), c(0.75, 0.52, 0.60), c(0.95, 0.75, 0.78)]
        case .eclipse: return [c(0.40, 0.30, 0.22), c(0.75, 0.54, 0.36), c(0.98, 0.80, 0.52)]
        case .polar: return [c(0.06, 0.10, 0.16), c(0.12, 0.35, 0.35), c(0.40, 0.90, 0.60)]
        case .nebula: return [c(0.05, 0.04, 0.12), c(0.16, 0.11, 0.30), c(0.45, 0.32, 0.70)]
        case .lighthouse: return [c(0.05, 0.08, 0.14), c(0.18, 0.27, 0.40), c(0.85, 0.82, 0.70)]
        case .istanbul: return [c(0.04, 0.08, 0.15), c(0.14, 0.20, 0.32), c(0.90, 0.66, 0.35)]
        case .neonstreet: return [c(0.08, 0.06, 0.12), c(0.40, 0.16, 0.45), c(0.95, 0.40, 0.75)]
        case .cloudcat: return [c(0.40, 0.40, 0.62), c(0.62, 0.55, 0.78), c(0.98, 0.90, 0.85)]
        case .butterflies: return [c(0.10, 0.18, 0.18), c(0.30, 0.40, 0.38), c(0.95, 0.78, 0.85)]
        case .meadowbunny: return [c(0.30, 0.38, 0.25), c(0.62, 0.52, 0.70), c(0.95, 0.85, 0.72)]
        case .galaxyjar: return [c(0.14, 0.10, 0.18), c(0.40, 0.25, 0.55), c(0.85, 0.65, 0.95)]
        case .rainycar: return [c(0.05, 0.07, 0.08), c(0.18, 0.30, 0.34), c(0.75, 0.62, 0.45)]
        case .flight: return [c(0.30, 0.30, 0.45), c(0.70, 0.52, 0.55), c(0.98, 0.72, 0.55)]
        case .steamtrain: return [c(0.08, 0.12, 0.09), c(0.25, 0.33, 0.25), c(0.70, 0.72, 0.66)]
        case .desertbike: return [c(0.23, 0.17, 0.12), c(0.62, 0.40, 0.25), c(0.98, 0.72, 0.40)]
        case .formula: return [c(0.15, 0.12, 0.12), c(0.55, 0.15, 0.13), c(0.92, 0.85, 0.78)]
        case .drift: return [c(0.04, 0.06, 0.06), c(0.20, 0.22, 0.22), c(0.90, 0.25, 0.20)]
        case .hypercar: return [c(0.06, 0.07, 0.09), c(0.20, 0.26, 0.32), c(0.60, 0.72, 0.82)]
        case .musclecar: return [c(0.10, 0.10, 0.08), c(0.38, 0.34, 0.28), c(0.85, 0.70, 0.45)]
        case .offroad: return [c(0.10, 0.10, 0.07), c(0.35, 0.28, 0.20), c(0.95, 0.70, 0.35)]
        case .supercar: return [c(0.06, 0.06, 0.12), c(0.35, 0.18, 0.50), c(0.30, 0.85, 0.95)]
        case .caferacer: return [c(0.12, 0.10, 0.09), c(0.45, 0.25, 0.18), c(0.80, 0.72, 0.66)]
        case .jet: return [c(0.12, 0.14, 0.18), c(0.32, 0.35, 0.42), c(0.95, 0.60, 0.35)]
        case .speedboat: return [c(0.06, 0.10, 0.14), c(0.30, 0.36, 0.42), c(0.98, 0.70, 0.45)]
        case .campsite: return [c(0.04, 0.06, 0.10), c(0.18, 0.22, 0.30), c(0.98, 0.60, 0.25)]
        case .summit: return [c(0.12, 0.18, 0.28), c(0.38, 0.48, 0.62), c(0.95, 0.85, 0.72)]
        case .stormship: return [c(0.06, 0.12, 0.14), c(0.22, 0.32, 0.36), c(0.70, 0.72, 0.74)]
        case .watch: return [c(0.15, 0.13, 0.12), c(0.50, 0.46, 0.44), c(0.88, 0.70, 0.55)]
        case .boxing: return [c(0.08, 0.06, 0.04), c(0.40, 0.24, 0.15), c(0.85, 0.70, 0.52)]
        case .setup: return [c(0.02, 0.03, 0.05), c(0.12, 0.20, 0.28), c(0.35, 0.85, 0.95)]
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
        case .mistlake: return (0.12, 0.47, 0.52)
        case .kyoto: return (0.82, 0.32, 0.52)
        case .tropical: return (0.86, 0.38, 0.22)
        case .autumnwood: return (0.78, 0.38, 0.10)
        case .cabin: return (0.70, 0.40, 0.12)
        case .pastelsky: return (0.72, 0.36, 0.56)
        case .eclipse: return (0.72, 0.46, 0.10)
        case .polar: return (0.05, 0.55, 0.38)
        case .nebula: return (0.45, 0.30, 0.82)
        case .lighthouse: return (0.18, 0.40, 0.66)
        case .istanbul: return (0.70, 0.46, 0.14)
        case .neonstreet: return (0.82, 0.18, 0.62)
        case .cloudcat: return (0.52, 0.38, 0.82)
        case .butterflies: return (0.78, 0.35, 0.55)
        case .meadowbunny: return (0.55, 0.40, 0.78)
        case .galaxyjar: return (0.62, 0.30, 0.78)
        case .rainycar: return (0.05, 0.50, 0.58)
        case .flight: return (0.85, 0.40, 0.30)
        case .steamtrain: return (0.20, 0.45, 0.28)
        case .desertbike: return (0.82, 0.42, 0.14)
        case .formula: return (0.80, 0.12, 0.12)
        case .drift: return (0.80, 0.16, 0.16)
        case .hypercar: return (0.20, 0.42, 0.62)
        case .musclecar: return (0.70, 0.42, 0.14)
        case .offroad: return (0.72, 0.48, 0.06)
        case .supercar: return (0.62, 0.22, 0.80)
        case .caferacer: return (0.66, 0.30, 0.20)
        case .jet: return (0.30, 0.38, 0.55)
        case .speedboat: return (0.84, 0.42, 0.18)
        case .campsite: return (0.86, 0.38, 0.10)
        case .summit: return (0.18, 0.44, 0.72)
        case .stormship: return (0.10, 0.42, 0.52)
        case .watch: return (0.70, 0.42, 0.26)
        case .boxing: return (0.64, 0.30, 0.18)
        case .setup: return (0.04, 0.50, 0.66)
        }
    }

    /// Gündüz ve gece için ayrı renk; telefonun (ya da Kişiselleştir → Görünüm'ün) moduna göre seçilir.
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
