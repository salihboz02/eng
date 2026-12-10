import SwiftUI

/// İlerleme sekmesi: gün gün yol haritası, seviye, gün serisi, bugünün görevleri, gökyüzün, rozetler ve son haftalar.
/// Telefonun açık/koyu ayarından bağımsız olarak hep gece gökyüzü görünümündedir.
struct JourneyView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(CoachTour.self) private var tour: CoachTour?
    @State private var shareRequest: ShareRequest?

    private var journey: Journey { model.journey }
    private var seed: UInt64 { model.settings.seed }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("İlerleme")
                        .font(.system(size: 34, weight: .bold))
                        .padding(.top, 8)
                    // Gün gün yol haritası en üstte; mevcut kartlar altında.
                    PathView()
                        .id(CoachMarkID.journeyPath)
                    LevelCard(journey: journey)
                    StreakCard(journey: journey)
                    QuestsCard(journey: journey, seed: seed)
                    SkyCard(stars: journey.stars, seed: seed,
                            recalled: Set(journey.stars.filter { (journey.review[$0]?.box ?? 0) >= 2 })) {
                        shareRequest = ShareRequest(subject: .sky)
                    }
                    BadgesCard(journey: journey) { badge in
                        shareRequest = ShareRequest(subject: .badge(badge))
                    }
                    ActivityCard(history: journey.history)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            // Uygulama turu yol haritasını isterse en üste kaydırılır (başlık ve bugünkü gün görünsün).
            .onChange(of: tour?.scrollTarget, initial: true) { _, target in
                guard target == .journeyPath else { return }
                withAnimation(.easeInOut(duration: 0.35)) {
                    proxy.scrollTo(CoachMarkID.journeyPath, anchor: .top)
                }
            }
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.white)
        .background { NightBackground(dust: 70).ignoresSafeArea() }
        // Gezinme çubuğu yok: kaydırınca içerik saatin ve pilin altına girmesin diye durum çubuğunun
        // arkasında cam şerit ve altında yumuşak bir geçiş.
        .overlay(alignment: .top) { StatusBarShade() }
        .environment(\.colorScheme, .dark)
        .sheet(item: $shareRequest) { request in
            ShareStudioView(request: request)
                .environmentObject(model)
                .environmentObject(premium)
        }
    }
}

/// Durum çubuğunun arkasındaki cam şerit (yalnız güvenli alanın üstünü örter) ve altında kısa,
/// yumuşak bir karartma. Dokunmaları ve VoiceOver'ı etkilemez.
private struct StatusBarShade: View {
    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: 0)
                .background(.ultraThinMaterial, ignoresSafeAreaEdges: .top)
            LinearGradient(colors: [Color.black.opacity(0.35), Color.black.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 16)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Kartlar

/// İlerleme ekranındaki yarı saydam kart.
private struct Card<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: symbol)
                .font(.headline)
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        }
    }
}

private struct LevelCard: View {
    let journey: Journey

    var body: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: max(0.02, journey.levelProgress))
                    .stroke(Glow.ring, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: -2) {
                    Text("\(journey.level)")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                    Text("seviye")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.7))
                }
            }
            .frame(width: 96, height: 96)

            VStack(alignment: .leading, spacing: 6) {
                Text(journey.rank)
                    .font(.title2.weight(.bold))
                Text("\(journey.xp) XP")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.85))
                Text("\(Journey.rankName(journey.level + 1)) için \(journey.xpToNextLevel) XP")
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.65))
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Glow.gradient.opacity(0.5), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StreakCard: View {
    let journey: Journey

    private var streak: Int { journey.currentStreak() }

    var body: some View {
        Card(title: String(localized: "Gün serisi"), symbol: "flame.fill") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(streak)")
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .foregroundStyle(streak > 0 ? AnyShapeStyle(Glow.flame) : AnyShapeStyle(Color.white))
                Text("\(streak) gün (birim)")  // yalnızca "gün"; sayı solda büyük yazılı
                    .font(.title3.weight(.semibold))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("En iyi")
                        .font(.caption)
                        .foregroundStyle(Color.white.opacity(0.65))
                    Text("\(journey.bestStreak) gün")
                        .font(.subheadline.weight(.bold))
                }
            }
            WeekRow(journey: journey)
            Text(hint)
                .font(.footnote)
                .foregroundStyle(Color.white.opacity(0.75))
        }
    }

    private var hint: String {
        if journey.isActive() { return String(localized: "Bugünü tamamladın. Yarın görüşürüz!") }
        if streak > 0 { return String(localized: "Serin bugün bozulmasın: bir kelimeye göz atman yeter.") }
        return String(localized: "Bugün bir kelimeyle yeni bir seri başlat.")
    }
}

/// Son 7 gün: çalışılan günler alevli.
private struct WeekRow: View {
    let journey: Journey

    private struct Day: Identifiable {
        let id: String
        let label: String
        let active: Bool
        let isToday: Bool
    }

    private var days: [Day] {
        let now = Date()
        return (0..<7).reversed().map { back in
            let date = Calendar.current.date(byAdding: .day, value: -back, to: now) ?? now
            let key = Journey.day(date)
            return Day(id: key,
                       label: date.formatted(.dateTime.weekday(.abbreviated)),
                       active: (journey.history[key] ?? 0) > 0,
                       isToday: back == 0)
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    Text(day.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(day.isToday ? 1 : 0.6))
                    ZStack {
                        Circle()
                            .fill(day.active ? AnyShapeStyle(Glow.flame) : AnyShapeStyle(Color.white.opacity(0.1)))
                        if day.active {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 13, weight: .bold))
                        }
                    }
                    .frame(width: 30, height: 30)
                    .overlay {
                        if day.isToday {
                            Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.label): \(day.active ? "çalışıldı" : "çalışılmadı")")
            }
        }
    }
}

private struct QuestsCard: View {
    let journey: Journey
    let seed: UInt64

    var body: some View {
        let quests = Journey.quests(seed: seed)
        Card(title: String(localized: "Bugünün görevleri"), symbol: "checklist") {
            ForEach(quests, id: \.self) { quest in
                QuestRow(quest: quest, progress: journey.progress(of: quest), done: journey.isDone(quest))
            }
            HStack(spacing: 12) {
                Image(systemName: journey.bonusEarned() ? "sparkles" : "gift.fill")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(journey.bonusEarned() ? AnyShapeStyle(Glow.gradient)
                                                      : AnyShapeStyle(Color.white.opacity(0.1)),
                                in: Circle())
                    .accessibilityHidden(true)
                Text(journey.bonusEarned() ? "Bonus kazanıldı" : "Üçünü de bitir")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("+\(QuestKind.bonus) XP")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Glow.gold)
            }
            Text("Görevler her gece yarısı yenilenir.")
                .font(.caption)
                .foregroundStyle(Color.white.opacity(0.6))
        }
    }
}

private struct QuestRow: View {
    let quest: QuestKind
    let progress: Int
    let done: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: done ? "checkmark" : quest.symbol)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 38, height: 38)
                .background(done ? AnyShapeStyle(Glow.gradient) : AnyShapeStyle(Color.white.opacity(0.1)),
                            in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(quest.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white.opacity(done ? 0.7 : 1))
                    .fixedSize(horizontal: false, vertical: true)
                GlowBar(value: Double(progress) / Double(quest.target))
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(done ? "Tamam" : "\(progress)/\(quest.target)")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                Text("+\(QuestKind.reward) XP")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Glow.gold)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// İnce, ışıltılı ilerleme çubuğu.
private struct GlowBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(Glow.gradient)
                    .frame(width: geo.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 6)
    }
}

private struct SkyCard: View {
    let stars: [String]
    let seed: UInt64
    let recalled: Set<String>
    let onShare: () -> Void

    var body: some View {
        Card(title: String(localized: "Gökyüzün"), symbol: "sparkles") {
            StarSkyView(stars: stars, seed: seed, recalled: recalled)
                .frame(height: 250)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            Text(summary)
                .font(.footnote)
                .foregroundStyle(Color.white.opacity(0.8))
            if !recalled.isEmpty {
                Text("Tekrarda hatırlanan: \(recalled.count)")
                    .font(.footnote)
                    .foregroundStyle(Color.white.opacity(0.8))
            }
        }
        .overlay(alignment: .topTrailing) {
            ShareCornerButton(label: String(localized: "Gökyüzünü paylaş"), action: onShare)
        }
    }

    private var summary: String {
        let n = stars.count
        let size = SkyLayout.groupSize
        if n == 0 {
            return String(localized: "Öğrendiğin her kelime gökyüzünde bir yıldız olur; \(size) yıldız bir takımyıldız.")
        }
        return String(localized: "\(n) yıldız · \(n / size) takımyıldız · yeni takımyıldıza \(size - n % size) yıldız kaldı")
    }
}

private struct BadgesCard: View {
    let journey: Journey
    let onShare: (Badge) -> Void

    private var earned: Int { Badge.allCases.filter { journey.badges[$0.rawValue] != nil }.count }

    var body: some View {
        Card(title: String(localized: "Rozetler · \(earned)/\(Badge.allCases.count)"), symbol: "rosette") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 16) {
                ForEach(Badge.allCases) { badge in
                    let isEarned = journey.badges[badge.rawValue] != nil
                    BadgeTile(badge: badge, earned: isEarned)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if isEarned { onShare(badge) }
                        }
                        .accessibilityAddTraits(isEarned ? .isButton : [])
                        .accessibilityHint(isEarned ? "Rozeti paylaşır" : "")
                }
            }
            if earned > 0 {
                Text("Kazandığın bir rozete dokunup paylaşabilirsin.")
                    .font(.footnote)
                    .foregroundStyle(Color.white.opacity(0.7))
            }
        }
    }
}

/// Kartın sağ üst köşesindeki küçük paylaş düğmesi.
private struct ShareCornerButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Color.white.opacity(0.12), in: Circle())
        }
        .buttonStyle(.plain)
        .padding(12)
        .accessibilityLabel(label)
    }
}

private struct BadgeTile: View {
    let badge: Badge
    let earned: Bool

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: badge.symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(Color.white.opacity(earned ? 1 : 0.35))
                .frame(width: 58, height: 58)
                .background(earned ? AnyShapeStyle(Glow.gradient) : AnyShapeStyle(Color.white.opacity(0.07)),
                            in: Circle())
                .overlay(alignment: .bottomTrailing) {
                    if !earned {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9, weight: .bold))
                            .padding(5)
                            .background(Color.black.opacity(0.55), in: Circle())
                    }
                }
                // Durum accessibilityValue'da ("Kazanıldı"/"Henüz kazanılmadı"); simge süs.
                .accessibilityHidden(true)
            Text(badge.title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(badge.detail)
                .font(.system(size: 10))
                .foregroundStyle(Color.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .accessibilityElement(children: .combine)
        .accessibilityValue(earned ? "Kazanıldı" : "Henüz kazanılmadı")
    }
}

/// Son haftaların etkinlik ızgarası: sütunlar haftalar, satırlar günler; renk o günün XP'si.
private struct ActivityCard: View {
    let history: [String: Int]

    private static let weeks = 15

    private struct Cell: Identifiable {
        let id: Int
        let xp: Int?
    }

    /// Hafta hafta günler; gelecekteki günlerin XP'si nil.
    private var columns: [[Cell]] {
        let calendar = Calendar.current
        let now = Date()
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? calendar.startOfDay(for: now)
        return (0..<Self.weeks).map { w in
            (0..<7).map { d in
                let offset = (w - (Self.weeks - 1)) * 7 + d
                let date = calendar.date(byAdding: .day, value: offset, to: weekStart) ?? now
                return Cell(id: w * 7 + d, xp: date > now ? nil : history[Journey.day(date)] ?? 0)
            }
        }
    }

    private var weekXP: Int {
        columns.last?.compactMap(\.xp).reduce(0, +) ?? 0
    }

    private var activeDays: Int { history.values.filter { $0 > 0 }.count }

    var body: some View {
        Card(title: String(localized: "Son \(Self.weeks) hafta"), symbol: "calendar") {
            HStack(spacing: 4) {
                ForEach(Array(columns.enumerated()), id: \.offset) { _, column in
                    VStack(spacing: 4) {
                        ForEach(column) { cell in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(color(for: cell.xp))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Son \(Self.weeks) haftada \(activeDays) gün çalıştın")
            HStack {
                Text("Bu hafta \(weekXP) XP")
                    .font(.footnote.weight(.semibold))
                Spacer()
                HStack(spacing: 3) {
                    Text("Az").font(.caption2)
                    ForEach([0, 10, 40, 80], id: \.self) { xp in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(color(for: xp))
                            .frame(width: 11, height: 11)
                    }
                    Text("Çok").font(.caption2)
                }
                .foregroundStyle(Color.white.opacity(0.6))
            }
        }
    }

    private func color(for xp: Int?) -> Color {
        guard let xp else { return .clear }
        switch xp {
        case 0: return Color.white.opacity(0.08)
        case 1..<20: return Glow.violet.opacity(0.4)
        case 20..<60: return Glow.pink.opacity(0.7)
        default: return Glow.gold
        }
    }
}
