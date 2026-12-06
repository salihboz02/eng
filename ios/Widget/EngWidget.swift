import WidgetKit
import SwiftUI

@main
struct EngWidgetBundle: WidgetBundle {
    var body: some Widget {
        WordWidget()
    }
}

struct WordWidget: Widget {
    let kind = "WordWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: WordProvider()) { entry in
            WordWidgetView(entry: entry)
        }
        .configurationDisplayName("Günün Kelimesi")
        .description("Seçtiğin kategori ve seviyeden yeni bir İngilizce kelime.")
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

// MARK: - Zaman çizelgesi

struct WordEntry: TimelineEntry {
    let date: Date
    let word: Word?
    var theme: WordTheme = .auto
    /// Büyük widget Premium'a özel; ücretsiz sürümde tanıtım gösterir.
    var premium: Bool = true
}

struct WordProvider: TimelineProvider {
    func placeholder(in context: Context) -> WordEntry {
        WordEntry(date: Date(), word: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (WordEntry) -> Void) {
        let settings = AppSettings.load()
        let word = WordStore.shared.word(at: settings.wordIndex(forSlot: settings.slot()),
                                         settings: settings) ?? .sample
        completion(WordEntry(date: Date(), word: word,
                             theme: settings.activeTheme, premium: settings.premium))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WordEntry>) -> Void) {
        let settings = AppSettings.load()
        let first = settings.slot()
        // En az ~12 saati kapsa ki iOS'un yenileme hakkı erken bitmesin.
        let count = min(max(24, 720 / max(settings.intervalMinutes, 1)), 150)
        let entries = (0..<count).map { i -> WordEntry in
            let slot = first + i
            return WordEntry(date: settings.slotStart(slot),
                             word: WordStore.shared.word(at: settings.wordIndex(forSlot: slot),
                                                         settings: settings),
                             theme: settings.activeTheme,
                             premium: settings.premium)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

// MARK: - Görünümler

struct WordWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WordEntry

    private var word: Word { entry.word ?? .sample }

    var body: some View {
        content
            .containerBackground(for: .widget) { background }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryInline:
            Text("\(Image(systemName: word.topic.symbol)) \(word.text) · \(word.meaning)")

        case .accessoryCircular:
            VStack(spacing: 0) {
                Image(systemName: word.topic.symbol)
                    .font(.system(size: 10, weight: .bold))
                    .widgetAccentable()
                Text(word.text)
                    .font(.system(size: 13, weight: .bold, design: .serif))
                    .minimumScaleFactor(0.5)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(4)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Image(systemName: word.topic.symbol)
                        .font(.system(size: 11, weight: .bold))
                    Text(word.text)
                        .font(.system(size: 19, weight: .bold, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .widgetAccentable()
                Text(word.meaning)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .systemMedium:
            VStack(alignment: .leading, spacing: 4) {
                header
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(word.text)
                        .font(.system(size: 34, weight: .heavy, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    Text(word.posLabel)
                        .font(.caption.italic())
                        .foregroundStyle(.white.opacity(0.65))
                }
                Text(word.meaning)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !word.example.isEmpty {
                    Text("“\(word.example)”")
                        .font(.system(size: 12, design: .serif))
                        .italic()
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(2)
                        .padding(.top, 2)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        case .systemLarge where !entry.premium:
            lockedLarge

        case .systemLarge:
            VStack(alignment: .leading, spacing: 10) {
                header
                Spacer(minLength: 0)
                Text(word.text)
                    .font(.system(size: 50, weight: .heavy, design: .serif))
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                Text("\(word.posLabel) · \(word.level.cefr)")
                    .font(.subheadline.italic())
                    .foregroundStyle(.white.opacity(0.7))
                Capsule()
                    .fill(.white.opacity(0.35))
                    .frame(width: 44, height: 3)
                Text(word.meaning)
                    .font(.system(size: 24, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !word.example.isEmpty {
                    Text("“\(word.example)”")
                        .font(.system(size: 17, design: .serif))
                        .italic()
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Text("eng · her gün yeni bir kelime")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        default: // systemSmall
            VStack(alignment: .leading, spacing: 3) {
                header
                Spacer(minLength: 0)
                Text(word.text)
                    .font(.system(size: 28, weight: .heavy, design: .serif))
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                Text(word.meaning)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.95))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(word.posLabel)
                    .font(.caption2.italic())
                    .foregroundStyle(.white.opacity(0.6))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    /// Ücretsiz sürümde büyük widget: kelime bulanık, dokununca ödeme ekranı açılır.
    private var lockedLarge: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Spacer(minLength: 0)
            Text(word.text)
                .font(.system(size: 50, weight: .heavy, design: .serif))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .blur(radius: 7)
            Text(word.meaning)
                .font(.system(size: 22, weight: .semibold))
                .lineLimit(1)
                .blur(radius: 6)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Image(systemName: "crown.fill")
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Büyük widget Premium'a özel")
                        .font(.headline)
                    Text("Açmak için dokun")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "eng://premium"))
    }

    private var header: some View {
        HStack(spacing: 5) {
            Image(systemName: word.topic.symbol)
            Text(word.topic.shortTitle.uppercased())
                .tracking(0.8)
        }
        .font(.system(size: 10, weight: .bold))
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.white.opacity(0.18), in: Capsule())
    }

    @ViewBuilder
    private var background: some View {
        switch family {
        case .accessoryCircular:
            AccessoryWidgetBackground()
        case .accessoryRectangular, .accessoryInline:
            Color.clear
        case .systemLarge:
            ThemedBackground(theme: entry.theme, topic: word.topic, symbolSize: 190)
        case .systemMedium:
            ThemedBackground(theme: entry.theme, topic: word.topic, symbolSize: 130)
        default:
            ThemedBackground(theme: entry.theme, topic: word.topic, symbolSize: 100)
        }
    }
}

#Preview(as: .systemSmall) {
    WordWidget()
} timeline: {
    WordEntry(date: .now, word: .sample)
}
