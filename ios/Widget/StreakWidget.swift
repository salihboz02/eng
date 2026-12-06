import WidgetKit
import SwiftUI

/// "Seri ve görevler" widget'ı: gün serisi, seviye ve bugünün üç görevi.
/// Dokununca uygulamanın İlerleme sekmesi açılır.
struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Journey.widgetKind, provider: StreakProvider()) { entry in
            StreakWidgetView(entry: entry)
        }
        .configurationDisplayName("Seri ve görevler")
        .description("Gün serin, seviyen ve bugünkü görevlerin. Serini kilit ekranında da takip et.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct StreakEntry: TimelineEntry {
    let date: Date
    var streak: Int
    var activeToday: Bool
    var quests: [QuestKind]
    var done: [Bool]
    var level: Int
    var levelProgress: Double

    var doneCount: Int { done.filter { $0 }.count }

    static let sample = StreakEntry(date: Date(), streak: 7, activeToday: true,
                                    quests: [.listen, .learn, .share], done: [true, true, false],
                                    level: 4, levelProgress: 0.6)
}

extension StreakEntry {
    init(date: Date, journey: Journey, seed: UInt64) {
        let quests = Journey.quests(on: date, seed: seed)
        self.init(date: date,
                  streak: journey.currentStreak(now: date),
                  activeToday: journey.isActive(on: date),
                  quests: quests,
                  done: quests.map { journey.isDone($0, on: date) },
                  level: journey.level,
                  levelProgress: journey.levelProgress)
    }
}

struct StreakProvider: TimelineProvider {
    func placeholder(in context: Context) -> StreakEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (StreakEntry) -> Void) {
        // Widget galerisinde, henüz hiç çalışılmadıysa örnek göster.
        guard let journey = Journey.stored() else {
            completion(context.isPreview ? .sample : StreakEntry(date: Date(), journey: Journey(), seed: 0))
            return
        }
        completion(StreakEntry(date: Date(), journey: journey, seed: AppSettings.load().seed))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StreakEntry>) -> Void) {
        let journey = Journey.load()
        let seed = AppSettings.load().seed
        let calendar = Calendar.current
        let now = Date()
        // Gece yarısı görevler yenilenir; ertesi gece de çalışılmadıysa seri sıfırlanır.
        let tomorrow = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        let dayAfter = calendar.date(byAdding: .day, value: 1, to: tomorrow) ?? tomorrow
        let entries = [now, tomorrow, dayAfter].map { StreakEntry(date: $0, journey: journey, seed: seed) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct StreakWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StreakEntry

    var body: some View {
        content
            .containerBackground(for: .widget) { background }
            .widgetURL(URL(string: "polyglow://journey"))
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(entry.doneCount), in: 0...3) {
                Image(systemName: "flame.fill")
            } currentValueLabel: {
                VStack(spacing: -1) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text("\(entry.streak)")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6)
                }
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("\(entry.streak) günlük seri", systemImage: "flame.fill")
                    .font(.headline)
                    .widgetAccentable()
                Text("Görevler \(entry.doneCount)/3 · Seviye \(entry.level)")
                    .font(.subheadline)
                Gauge(value: Double(entry.doneCount), in: 0...3) {
                    EmptyView()
                }
                .gaugeStyle(.accessoryLinearCapacity)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .accessoryInline:
            Text("\(Image(systemName: "flame.fill")) \(entry.streak) gün · görev \(entry.doneCount)/3")

        default:
            small
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(entry.streak > 0 ? AnyShapeStyle(Glow.flame)
                                                      : AnyShapeStyle(Color.white.opacity(0.45)))
                Text("\(entry.streak)")
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("Sv \(entry.level)")
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.16), in: Capsule())
            }
            Text(entry.streak == 0 ? "Seri başlat" : "günlük seri")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.75))
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(Array(entry.quests.enumerated()), id: \.offset) { index, quest in
                    let done = entry.done.indices.contains(index) && entry.done[index]
                    Image(systemName: done ? "checkmark" : quest.symbol)
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(done ? AnyShapeStyle(Glow.gradient) : AnyShapeStyle(Color.white.opacity(0.14)),
                                    in: Circle())
                }
            }
            Text(footer)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.8))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.top, 6)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var footer: String {
        if entry.doneCount == entry.quests.count { return String(localized: "Bugünün görevleri bitti") }
        if !entry.activeToday && entry.streak > 0 { return String(localized: "Serin bugün bozulmasın") }
        return String(localized: "Bugün \(entry.doneCount)/\(entry.quests.count) görev")
    }

    @ViewBuilder
    private var background: some View {
        switch family {
        case .accessoryCircular:
            AccessoryWidgetBackground()
        case .accessoryRectangular, .accessoryInline:
            Color.clear
        default:
            NightBackground(dust: 26)
        }
    }
}

#Preview(as: .systemSmall) {
    StreakWidget()
} timeline: {
    StreakEntry.sample
}
