import WidgetKit
import SwiftUI

/// "Seri ve görevler" widget'ı: gün serisi, seviye ve bugünün üç görevi. Premium'a özel:
/// ücretsiz sürümde kilitli önizleme gösterir ve dokununca ödeme ekranını açar; Premium'da
/// dokununca uygulamanın İlerleme sekmesi açılır.
struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Journey.widgetKind, provider: StreakProvider()) { entry in
            StreakWidgetView(entry: entry)
        }
        .configurationDisplayName("Seri ve görevler")
        .description("Ana ekran widget’ları ilk 3 gün ücretsiz, sonra Premium.")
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
    /// Seri widget'ı Premium'a özel; ücretsiz sürümde kilitli görünür. Varsayılan kapalı (unutulan
    /// bir yolda kilitli görünsün); gerçek kayıtlar `settings.premium` verir, örnek açıkça `true`.
    var premium: Bool = false

    var doneCount: Int { done.filter { $0 }.count }

    static let sample = StreakEntry(date: Date(), streak: 7, activeToday: true,
                                    quests: [.listen, .learn, .share], done: [true, true, false],
                                    level: 4, levelProgress: 0.6, premium: true)
}

extension StreakEntry {
    init(date: Date, journey: Journey, seed: UInt64, premium: Bool) {
        let quests = Journey.quests(on: date, seed: seed)
        self.init(date: date,
                  streak: journey.currentStreak(now: date),
                  activeToday: journey.isActive(on: date),
                  quests: quests,
                  done: quests.map { journey.isDone($0, on: date) },
                  level: journey.level,
                  levelProgress: journey.levelProgress,
                  premium: premium)
    }
}

struct StreakProvider: TimelineProvider {
    func placeholder(in context: Context) -> StreakEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (StreakEntry) -> Void) {
        let settings = AppSettings.load()
        let accessible = settings.premium || context.isPreview || (HomeWidgetTrial.end(for: context.family, start: false) ?? .distantPast) > Date()
        // Widget galerisinde, henüz hiç çalışılmadıysa örnek göster.
        guard let journey = Journey.stored() else {
            var entry = context.isPreview ? StreakEntry.sample
                                          : StreakEntry(date: Date(), journey: Journey(), seed: 0,
                                                        premium: accessible)
            entry.premium = accessible  // örnek de Premium durumuna göre (kilitli/açık) görünsün
            completion(entry)
            return
        }
        completion(StreakEntry(date: Date(), journey: journey, seed: settings.seed, premium: accessible))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StreakEntry>) -> Void) {
        let journey = Journey.load()
        let settings = AppSettings.load()
        Task {
            // Premium App Store'dan doğrulanır (önbellekteki bayrak elle değiştirilebilir); yalnız
            // bu zaman çizelgesi için, önbelleğe yazılmaz. Cevap gecikirse önbellek kullanılır.
            let premium = await PremiumEntitlement.widgetPremium(cached: settings.premium)
            let calendar = Calendar.current
            let now = Date()
            // Gece yarısı görevler yenilenir; ertesi gece de çalışılmadıysa seri sıfırlanır.
            // Premium açılıp kapanınca uygulama widget'ları yeniler (AppModel.settings).
            let tomorrow = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now) ?? now)
            let dayAfter = calendar.date(byAdding: .day, value: 1, to: tomorrow) ?? tomorrow
            let end = HomeWidgetTrial.end(for: context.family, start: !context.isPreview)
            var dates = [now, tomorrow, dayAfter]
            if let end, end > now, end < dayAfter { dates.append(end) }
            let entries = Set(dates).sorted().map {
                StreakEntry(date: $0, journey: journey, seed: settings.seed, premium: premium || (end ?? .distantPast) > $0)
            }
            completion(Timeline(entries: entries, policy: .atEnd))
        }
    }
}

struct StreakWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StreakEntry

    var body: some View {
        Group {
            if entry.premium {
                content
            } else {
                locked
            }
        }
        .containerBackground(for: .widget) { background }
        .widgetURL(URL(string: entry.premium ? "lida://journey" : "lida://premium"))
    }

    // MARK: Ücretsiz sürüm (kilitli)

    /// Ücretsiz sürümde kilitli önizleme: kilit ekranında kilit simgesi ve kısa metin, ana ekranda
    /// bulanık seri ve "Premium ile aç".
    @ViewBuilder
    private var locked: some View {
        switch family {
        case .accessoryCircular:
            VStack(spacing: 1) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 14, weight: .bold))
                    .widgetAccentable()
                Text("Premium")
                    .font(.system(size: 10, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(4)

        case .accessoryRectangular:
            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 22, weight: .bold))
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 0) {
                    Text("Seri ve görevler")
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .widgetAccentable()
                    Text("Premium ile aç")
                        .font(.subheadline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .accessoryInline:
            Text("\(Image(systemName: "lock.fill")) Seri · Premium")

        default:
            lockedSmall
        }
    }

    /// Ana ekran (küçük): seri bulanık, görevler soluk, altta "Premium ile aç".
    private var lockedSmall: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Glow.flame)
                Text("\(entry.streak)")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .blur(radius: 6)
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.16), in: Circle())
            }
            Text("Seri ve görevler")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                ForEach(Array(entry.quests.enumerated()), id: \.offset) { _, quest in
                    Image(systemName: quest.symbol)
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 28, height: 28)
                        .background(Color.white.opacity(0.14), in: Circle())
                }
            }
            .opacity(0.5)
            HStack(spacing: 4) {
                Image(systemName: "crown.fill")
                Text("Premium ile aç")
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .font(.system(size: 11, weight: .bold))
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(WordTheme.rose.gradient(for: .love), in: Capsule())
            .padding(.top, 6)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    // MARK: Premium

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
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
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
