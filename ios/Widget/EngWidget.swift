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
        ])
    }
}

// MARK: - Zaman çizelgesi

struct WordEntry: TimelineEntry {
    let date: Date
    let word: Word?
}

struct WordProvider: TimelineProvider {
    func placeholder(in context: Context) -> WordEntry {
        WordEntry(date: Date(), word: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (WordEntry) -> Void) {
        let settings = AppSettings.load()
        let word = WordStore.shared.word(at: settings.wordIndex(forSlot: settings.slot()),
                                         settings: settings) ?? .sample
        completion(WordEntry(date: Date(), word: word))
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
                                                         settings: settings))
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
            Text("\(word.text) · \(word.meaning)")

        case .accessoryCircular:
            VStack(spacing: 1) {
                Text(word.text)
                    .font(.system(size: 13, weight: .semibold, design: .serif))
                    .minimumScaleFactor(0.5)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(4)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(word.text)
                    .font(.system(.headline, design: .serif))
                    .widgetAccentable()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(word.meaning)
                    .font(.caption)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .systemMedium:
            VStack(alignment: .leading, spacing: 6) {
                topicRow
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(word.text)
                        .font(.system(size: 30, weight: .bold, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(word.posLabel)
                        .font(.caption.italic())
                        .foregroundStyle(.white.opacity(0.6))
                }
                Text(word.meaning)
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !word.example.isEmpty {
                    Text(word.example)
                        .font(.caption)
                        .italic()
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(2)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

        default: // systemSmall
            VStack(alignment: .leading, spacing: 4) {
                topicRow
                Spacer(minLength: 0)
                Text(word.text)
                    .font(.system(size: 26, weight: .bold, design: .serif))
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                Text(word.posLabel)
                    .font(.caption2.italic())
                    .foregroundStyle(.white.opacity(0.6))
                Text(word.meaning)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private var topicRow: some View {
        HStack(spacing: 5) {
            Image(systemName: word.topic.symbol)
            Text(word.topic.shortTitle)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.white.opacity(0.7))
    }

    @ViewBuilder
    private var background: some View {
        switch family {
        case .accessoryCircular:
            AccessoryWidgetBackground()
        case .accessoryRectangular, .accessoryInline:
            Color.clear
        default:
            LinearGradient(
                colors: [Color(red: 0.20, green: 0.18, blue: 0.52), Color(red: 0.36, green: 0.27, blue: 0.78)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

#Preview(as: .systemSmall) {
    WordWidget()
} timeline: {
    WordEntry(date: .now, word: .sample)
}
