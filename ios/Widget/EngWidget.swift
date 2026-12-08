import WidgetKit
import SwiftUI
import AppIntents

@main
struct EngWidgetBundle: WidgetBundle {
    var body: some Widget {
        WordWidget()
        StreakWidget()
        // Dinamik Ada'da "Günün sorusu" (Live Activity; QuizLiveActivity.swift).
        QuizLiveActivity()
    }
}

struct WordWidget: Widget {
    let kind = "WordWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: WordWidgetIntent.self, provider: WordProvider()) { entry in
            WordWidgetView(entry: entry)
        }
        .configurationDisplayName("Günün Kelimesi")
        // Küçük boy ve kilit ekranı ücretsiz; orta ve büyük boy Premium'da (ücretsizde kilitli önizleme).
        .description("Seçtiğin kategori ve seviyede yeni bir kelime. Küçük boy ve kilit ekranı ücretsiz; orta ve büyük boy Premium.")
        .supportedFamilies([
            .accessoryRectangular,
            .accessoryInline,
            .accessoryCircular,
            .systemSmall,
            .systemMedium,
            .systemLarge,
        ])
    }
}

// MARK: - Widget ayarı ("Widget'ı Düzenle")

/// Widget'a basılı tutup "Widget'ı Düzenle"ye girince açılan ayar: bu widget'ın teması.
struct WordWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Widget teması"
    static var description = IntentDescription("Bu widget için bir tema seç.")

    @Parameter(title: "Tema", default: .app)
    var theme: WidgetThemeOption
}

/// Widget'ın tema seçenekleri: "Uygulamadaki tema" ve tüm temalar.
/// Ham değerler WordTheme ile aynıdır. App Intents bu listeyi derleme sırasında okuduğu için
/// başlıklar düz metin yazılır (WordTheme.title'dan hesaplanamaz).
enum WidgetThemeOption: String, AppEnum {
    case app
    // Doğa
    case lake, seaside, cappadocia, desert, sakura, mistlake, kyoto, tropical, autumnwood, cabin,
         pastelsky, eclipse
    // Gece
    case northern, bosphorus, neon, galaxy, storm, polar, nebula, lighthouse, istanbul, neonstreet
    // Tatlı
    case blossom, kitten, teddy, bunny, candy, cloudcat, butterflies, meadowbunny, galaxyjar
    // Macera
    case nightdrive, rainycar, flight, steamtrain, desertbike, formula, drift, hypercar, musclecar,
         offroad, supercar, caferacer, jet, speedboat, campsite, summit, stormship, watch, boxing, setup
    // Sade
    case paper, marble, mono, sand, sage, carbon
    // Sade: renk temaları (görselsiz gradyan; ilk sürümdeki temalar)
    case auto, violet, midnight, sunset, ocean, forest, rose, aurora

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Tema"

    static var caseDisplayRepresentations: [WidgetThemeOption: DisplayRepresentation] = [
        .app: DisplayRepresentation(title: "Uygulamadaki tema", subtitle: "Kişiselleştir'de seçtiğin tema"),
        .lake: DisplayRepresentation(title: "Dağ gölü", subtitle: "Doğa"),
        .seaside: DisplayRepresentation(title: "Sahil", subtitle: "Doğa · Premium"),
        .cappadocia: DisplayRepresentation(title: "Kapadokya", subtitle: "Doğa · Premium"),
        .desert: DisplayRepresentation(title: "Çöl", subtitle: "Doğa · Premium"),
        .sakura: DisplayRepresentation(title: "Sakura", subtitle: "Doğa"),
        .mistlake: DisplayRepresentation(title: "Sisli göl", subtitle: "Doğa · Premium"),
        .kyoto: DisplayRepresentation(title: "Kyoto", subtitle: "Doğa · Premium"),
        .tropical: DisplayRepresentation(title: "Tropikal sahil", subtitle: "Doğa · Premium"),
        .autumnwood: DisplayRepresentation(title: "Sonbahar ormanı", subtitle: "Doğa · Premium"),
        .cabin: DisplayRepresentation(title: "Karlı kulübe", subtitle: "Doğa · Premium"),
        .pastelsky: DisplayRepresentation(title: "Pastel bulutlar", subtitle: "Doğa · Premium"),
        .eclipse: DisplayRepresentation(title: "Güneş tutulması", subtitle: "Doğa · Premium"),
        .northern: DisplayRepresentation(title: "Kuzey ışıkları", subtitle: "Gece"),
        .bosphorus: DisplayRepresentation(title: "Boğaz", subtitle: "Gece · Premium"),
        .neon: DisplayRepresentation(title: "Neon şehir", subtitle: "Gece · Premium"),
        .galaxy: DisplayRepresentation(title: "Galaksi", subtitle: "Gece"),
        .storm: DisplayRepresentation(title: "Fırtına", subtitle: "Gece · Premium"),
        .polar: DisplayRepresentation(title: "Kutup gecesi", subtitle: "Gece · Premium"),
        .nebula: DisplayRepresentation(title: "Nebula", subtitle: "Gece · Premium"),
        .lighthouse: DisplayRepresentation(title: "Deniz feneri", subtitle: "Gece · Premium"),
        .istanbul: DisplayRepresentation(title: "İstanbul gecesi", subtitle: "Gece · Premium"),
        .neonstreet: DisplayRepresentation(title: "Neon sokak", subtitle: "Gece · Premium"),
        .blossom: DisplayRepresentation(title: "Çiçek bahçesi", subtitle: "Tatlı"),
        .kitten: DisplayRepresentation(title: "Pamuk", subtitle: "Tatlı · Premium"),
        .teddy: DisplayRepresentation(title: "Ayıcık", subtitle: "Tatlı · Premium"),
        .bunny: DisplayRepresentation(title: "Tavşan ve bulutlar", subtitle: "Tatlı"),
        .candy: DisplayRepresentation(title: "Şeker", subtitle: "Tatlı · Premium"),
        .cloudcat: DisplayRepresentation(title: "Bulutta kedi", subtitle: "Tatlı · Premium"),
        .butterflies: DisplayRepresentation(title: "Kelebekler", subtitle: "Tatlı · Premium"),
        .meadowbunny: DisplayRepresentation(title: "Çayırda tavşan", subtitle: "Tatlı · Premium"),
        .galaxyjar: DisplayRepresentation(title: "Kavanozda galaksi", subtitle: "Tatlı · Premium"),
        .nightdrive: DisplayRepresentation(title: "Gece sürüşü", subtitle: "Macera"),
        .rainycar: DisplayRepresentation(title: "Yağmurda klasik", subtitle: "Macera · Premium"),
        .flight: DisplayRepresentation(title: "Bulutların üstünde", subtitle: "Macera · Premium"),
        .steamtrain: DisplayRepresentation(title: "Buharlı tren", subtitle: "Macera · Premium"),
        .desertbike: DisplayRepresentation(title: "Çöl yolu", subtitle: "Macera · Premium"),
        .formula: DisplayRepresentation(title: "Formula", subtitle: "Macera · Premium"),
        .drift: DisplayRepresentation(title: "Drift", subtitle: "Macera · Premium"),
        .hypercar: DisplayRepresentation(title: "Hiper araba", subtitle: "Macera · Premium"),
        .musclecar: DisplayRepresentation(title: "Muscle", subtitle: "Macera · Premium"),
        .offroad: DisplayRepresentation(title: "Off-road", subtitle: "Macera · Premium"),
        .supercar: DisplayRepresentation(title: "Süper araba", subtitle: "Macera · Premium"),
        .caferacer: DisplayRepresentation(title: "Cafe racer", subtitle: "Macera · Premium"),
        .jet: DisplayRepresentation(title: "Savaş uçağı", subtitle: "Macera · Premium"),
        .speedboat: DisplayRepresentation(title: "Sürat teknesi", subtitle: "Macera · Premium"),
        .campsite: DisplayRepresentation(title: "Yıldızlı kamp", subtitle: "Macera · Premium"),
        .summit: DisplayRepresentation(title: "Zirve", subtitle: "Macera · Premium"),
        .stormship: DisplayRepresentation(title: "Fırtınada gemi", subtitle: "Macera · Premium"),
        .watch: DisplayRepresentation(title: "Mekanik saat", subtitle: "Macera · Premium"),
        .boxing: DisplayRepresentation(title: "Boks salonu", subtitle: "Macera · Premium"),
        .setup: DisplayRepresentation(title: "Oyun masası", subtitle: "Macera · Premium"),
        .paper: DisplayRepresentation(title: "Kağıt", subtitle: "Sade"),
        .marble: DisplayRepresentation(title: "Mermer", subtitle: "Sade · Premium"),
        .mono: DisplayRepresentation(title: "Siyah beyaz", subtitle: "Sade · Premium"),
        .sand: DisplayRepresentation(title: "Kum", subtitle: "Sade · Premium"),
        .sage: DisplayRepresentation(title: "Adaçayı", subtitle: "Sade · Premium"),
        .carbon: DisplayRepresentation(title: "Karbon", subtitle: "Sade · Premium"),
        .auto: DisplayRepresentation(title: "Kategoriye göre", subtitle: "Sade"),
        .violet: DisplayRepresentation(title: "Mor", subtitle: "Sade"),
        .midnight: DisplayRepresentation(title: "Gece mavisi", subtitle: "Sade · Premium"),
        .sunset: DisplayRepresentation(title: "Gün batımı", subtitle: "Sade · Premium"),
        .ocean: DisplayRepresentation(title: "Okyanus", subtitle: "Sade · Premium"),
        .forest: DisplayRepresentation(title: "Orman", subtitle: "Sade · Premium"),
        .rose: DisplayRepresentation(title: "Gül kurusu", subtitle: "Sade · Premium"),
        .aurora: DisplayRepresentation(title: "Kutup ışığı", subtitle: "Sade · Premium"),
    ]

    /// Seçilen tema; "Uygulamadaki tema" için nil.
    var theme: WordTheme? { WordTheme(rawValue: rawValue) }
}

// MARK: - "Sonraki" düğmesi

/// Ana ekran widget'ındaki "Sonraki": uygulamayı açmadan sıradaki kelimeye geçer. Uygulamadaki
/// "Sonraki" ile aynı sayacı (shift) ilerletir; uygulama açılınca aynı kelimeyi gösterir.
struct NextWordIntent: AppIntent {
    static var title: LocalizedStringResource = "Sonraki kelime"
    static var description = IntentDescription("Widget'ta sıradaki kelimeyi gösterir.")
    static var isDiscoverable: Bool = false

    func perform() async throws -> some IntentResult {
        var settings = AppSettings.load()
        settings.shift += 1
        settings.save()
        WidgetCenter.shared.reloadTimelines(ofKind: "WordWidget")
        return .result()
    }
}

// MARK: - Zaman çizelgesi

struct WordEntry: TimelineEntry {
    let date: Date
    let word: Word?
    var theme: WordTheme = .fallback
    /// Kişiselleştir → Görünüm: Otomatik (telefonu izle), Gündüz ya da Gece.
    var appearance: Appearance = .auto
    /// Orta ve büyük widget Premium'a özel; ücretsiz sürümde kilitli önizleme gösterir. Varsayılan
    /// kapalı (unutulan bir yolda kilitli görünsün); gerçek kayıtlar `settings.premium` verir,
    /// yalnızca örnek/yer tutucu kayıtlar açıkça `true`.
    var premium: Bool = false
}

struct WordProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WordEntry {
        WordEntry(date: Date(), word: .sample, premium: true)
    }

    func snapshot(for configuration: WordWidgetIntent, in context: Context) async -> WordEntry {
        let settings = AppSettings.load()
        let word = WordStore.shared.word(at: settings.wordIndex(forSlot: settings.slot()),
                                         settings: settings) ?? .sample
        return WordEntry(date: Date(), word: word,
                         theme: Self.theme(for: configuration, settings: settings),
                         appearance: settings.appearance,
                         premium: settings.premium)
    }

    func timeline(for configuration: WordWidgetIntent, in context: Context) async -> Timeline<WordEntry> {
        var settings = AppSettings.load()
        // Premium App Store'dan doğrulanır (önbellekteki bayrak elle değiştirilebilir); yalnız bu
        // zaman çizelgesi için, önbelleğe yazılmaz. Cevap gecikirse önbellek kullanılır.
        settings.premium = await PremiumEntitlement.widgetPremium(cached: settings.premium)
        let theme = Self.theme(for: configuration, settings: settings)
        let first = settings.slot()
        // En az ~6–12 saati kapsa ki iOS'un yenileme hakkı erken bitmesin. Görselli temalarda
        // zaman çizelgesi büyümesin diye en çok 72 kayıt (5 dakikada birde 6 saat).
        let count = min(max(24, 720 / max(settings.intervalMinutes, 1)), 72)
        let entries = (0..<count).map { i -> WordEntry in
            let slot = first + i
            return WordEntry(date: settings.slotStart(slot),
                             word: WordStore.shared.word(at: settings.wordIndex(forSlot: slot),
                                                         settings: settings),
                             theme: theme,
                             appearance: settings.appearance,
                             premium: settings.premium)
        }
        return Timeline(entries: entries, policy: .atEnd)
    }

    /// Widget'ta seçilen tema. "Uygulamadaki tema"da uygulamanınki; Premium yoksa Premium
    /// temalar yerine ücretsiz varsayılan.
    private static func theme(for configuration: WordWidgetIntent, settings: AppSettings) -> WordTheme {
        guard let chosen = configuration.theme.theme else { return settings.activeTheme }
        return settings.usable(chosen)
    }
}

// MARK: - Görünümler

struct WordWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var systemScheme
    let entry: WordEntry

    private var word: Word { entry.word ?? .sample }
    private var theme: WordTheme { entry.theme }
    /// Ayarlardaki Görünüm seçimi telefonun açık/koyu ayarından önce gelir.
    private var scheme: ColorScheme { entry.appearance.colorScheme ?? systemScheme }
    private var ink: Color { theme.ink(for: scheme) }
    private var chip: Color { theme.chip(for: scheme) }
    /// Görselin üstündeki yazıya hafif gölge: parlak yerlerde de okunsun.
    private var halo: Color {
        theme.usesDarkInk(for: scheme) ? .white.opacity(0.35) : .black.opacity(0.3)
    }

    private var isAccessory: Bool {
        switch family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: return true
        default: return false
        }
    }

    var body: some View {
        if isAccessory {
            content
                .containerBackground(for: .widget) { background }
        } else {
            content
                .shadow(color: halo, radius: 3, y: 1)
                .containerBackground(for: .widget) {
                    // Gündüz/gece görseli bu ortamdan seçilir.
                    background.environment(\.colorScheme, scheme)
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            Text("\(Image(systemName: word.topic.symbol)) \(word.text) · \(word.meaning)")

        case .accessoryCircular:
            VStack(spacing: 0) {
                Image(systemName: word.topic.symbol)
                    .font(.system(size: 14, weight: .bold))
                    .widgetAccentable()
                Text(word.text)
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .minimumScaleFactor(0.5)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(4)

        case .accessoryRectangular:
            // Kategorinin sembolü (Aşk'ta kalp) büyük ve solda: kilit ekranında ilk göze çarpan o.
            HStack(spacing: 8) {
                Image(systemName: word.topic.symbol)
                    .font(.system(size: 24, weight: .bold))
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 0) {
                    Text(word.text)
                        .font(.system(size: 18, weight: .bold, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .widgetAccentable()
                    Text(word.meaning)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .systemMedium where !entry.premium:
            lockedMedium

        case .systemMedium:
            HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                header
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(word.text)
                        .font(.system(size: 34, weight: .heavy, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    Text(word.readingLine ?? word.posLabel)
                        .font(.caption.italic())
                        .foregroundStyle(ink.opacity(0.7))
                        .lineLimit(1)
                }
                Text(word.meaning)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !word.example.isEmpty {
                    Text("“\(word.example)”")
                        .font(.system(size: 12, design: .serif))
                        .italic()
                        .foregroundStyle(ink.opacity(0.8))
                        .lineLimit(2)
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                sticker(size: 46)
                Spacer(minLength: 0)
                nextButton(compact: true)
            }
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        case .systemLarge where !entry.premium:
            lockedLarge

        case .systemLarge:
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    header
                    Spacer(minLength: 0)
                    sticker(size: 58)
                }
                Spacer(minLength: 0)
                Text(word.text)
                    .font(.system(size: 50, weight: .heavy, design: .serif))
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                if let reading = word.readingLine {
                    Text(reading)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(ink.opacity(0.85))
                }
                Text("\(word.posLabel) · \(word.level.cefr)")
                    .font(.subheadline.italic())
                    .foregroundStyle(ink.opacity(0.75))
                Capsule()
                    .fill(ink.opacity(0.35))
                    .frame(width: 44, height: 3)
                Text(word.meaning)
                    .font(.system(size: 24, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !word.example.isEmpty {
                    Text("“\(word.example)”")
                        .font(.system(size: 17, design: .serif))
                        .italic()
                        .foregroundStyle(ink.opacity(0.85))
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                    if !word.exampleMeaning.isEmpty {
                        Text(word.exampleMeaning)
                            .font(.system(size: 14))
                            .foregroundStyle(ink.opacity(0.7))
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                HStack(alignment: .center) {
                    Text("LIDA · her gün yeni bir kelime")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(ink.opacity(0.6))
                    Spacer(minLength: 0)
                    nextButton(compact: false)
                }
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        default: // systemSmall
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .top, spacing: 4) {
                    header
                    Spacer(minLength: 0)
                    sticker(size: 28)
                }
                Spacer(minLength: 0)
                Text(word.text)
                    .font(.system(size: 28, weight: .heavy, design: .serif))
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                Text(word.meaning)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ink.opacity(0.95))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                HStack(alignment: .center, spacing: 4) {
                    Text(word.readingLine ?? word.posLabel)
                        .font(.caption2.italic())
                        .foregroundStyle(ink.opacity(0.7))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    nextButton(compact: true)
                }
            }
            .foregroundStyle(ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    /// Kategoriye göre emoji çıkartması (Aşk'ta kalpler): widget'ı canlı ve dikkat çekici yapar.
    private func sticker(size: CGFloat) -> some View {
        Text(verbatim: word.sticker)
            .font(.system(size: size))
            .rotationEffect(.degrees(12))
            .shadow(color: .black.opacity(0.22), radius: 3, y: 2)
            .accessibilityHidden(true)
    }

    /// Uygulamayı açmadan sıradaki kelime.
    private func nextButton(compact: Bool) -> some View {
        Button(intent: NextWordIntent()) {
            if compact {
                Image(systemName: "arrow.forward")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 28, height: 28)
                    .background(chip, in: Circle())
            } else {
                Label("Sonraki", systemImage: "arrow.forward")
                    .font(.system(size: 13, weight: .bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(chip, in: Capsule())
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(ink)
        .accessibilityLabel("Sonraki kelime")
    }

    /// Ücretsiz sürümde büyük widget: kelime bulanık, dokununca ödeme ekranı açılır.
    private var lockedLarge: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                header
                Spacer(minLength: 0)
                sticker(size: 58)
            }
            Spacer(minLength: 0)
            Text(word.text)
                .font(.system(size: 50, weight: .heavy, design: .serif))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .blur(radius: 7)
                .accessibilityHidden(true)
            Text(word.meaning)
                .font(.system(size: 22, weight: .semibold))
                .lineLimit(1)
                .blur(radius: 6)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Image(systemName: "crown.fill")
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Premium ile aç")
                        .font(.headline)
                    Text("Büyük widget Premium'a özel")
                        .font(.caption)
                        .foregroundStyle(ink.opacity(0.75))
                }
                Spacer(minLength: 0)
                Image(systemName: "lock.fill")
                    .font(.system(size: 13, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(chip, in: Circle())
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(chip, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "lida://premium"))
    }

    /// Ücretsiz sürümde orta boy widget: büyük boydaki gibi kelime bulanık, "Sonraki"nin yerinde
    /// kilit; dokununca ödeme ekranı açılır.
    private var lockedMedium: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                header
                Spacer(minLength: 0)
                Text(word.text)
                    .font(.system(size: 28, weight: .heavy, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .blur(radius: 6)
                    .accessibilityHidden(true)
                Text(word.meaning)
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .blur(radius: 5)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Image(systemName: "crown.fill")
                    Text("Premium ile aç")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .font(.system(size: 13, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(chip, in: Capsule())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                sticker(size: 46)
                Spacer(minLength: 0)
                Image(systemName: "lock.fill")
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 28, height: 28)
                    .background(chip, in: Circle())
            }
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "lida://premium"))
    }

    private var header: some View {
        HStack(spacing: 5) {
            Text(word.language.flag)
            Image(systemName: word.topic.symbol)
            Text(word.topic.shortTitle.uppercased())
                .tracking(0.8)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(ink.opacity(0.9))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(chip, in: Capsule())
    }

    @ViewBuilder
    private var background: some View {
        switch family {
        case .accessoryCircular:
            AccessoryWidgetBackground()
        case .accessoryRectangular, .accessoryInline:
            Color.clear
        case .systemLarge:
            ThemedBackground(theme: theme, topic: word.topic, symbolSize: 190)
        case .systemMedium:
            ThemedBackground(theme: theme, topic: word.topic, symbolSize: 130)
        default:
            ThemedBackground(theme: theme, topic: word.topic, symbolSize: 100)
        }
    }
}

#Preview(as: .systemSmall) {
    WordWidget()
} timeline: {
    WordEntry(date: .now, word: .sample, premium: true)
}
