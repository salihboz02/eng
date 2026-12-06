import SwiftUI

/// Widget'ın, kelime kartının ve paylaşım kartının renk teması.
enum WordTheme: String, CaseIterable, Identifiable {
    case auto
    case violet
    case midnight
    case sunset
    case ocean
    case forest
    case rose
    case aurora

    var id: String { rawValue }

    /// Ücretsiz sürümde açık mı? Diğer temalar Premium.
    var isFree: Bool { self == .auto || self == .violet || self == .midnight }

    var title: String {
        switch self {
        case .auto: return "Kategoriye göre"
        case .violet: return "Mor"
        case .midnight: return "Gece"
        case .sunset: return "Gün batımı"
        case .ocean: return "Okyanus"
        case .forest: return "Orman"
        case .rose: return "Gül kurusu"
        case .aurora: return "Kutup ışığı"
        }
    }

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

    /// Gradyan renkleri, koyudan açığa.
    func colors(for topic: Topic) -> [Color] {
        switch resolved(for: topic) {
        case .auto, .violet:
            return [Self.rgb(0.16, 0.13, 0.45), Self.rgb(0.33, 0.25, 0.76), Self.rgb(0.58, 0.38, 0.93)]
        case .midnight:
            return [Self.rgb(0.03, 0.05, 0.13), Self.rgb(0.09, 0.13, 0.30), Self.rgb(0.22, 0.25, 0.50)]
        case .sunset:
            return [Self.rgb(0.45, 0.14, 0.45), Self.rgb(0.88, 0.29, 0.42), Self.rgb(0.99, 0.60, 0.36)]
        case .ocean:
            return [Self.rgb(0.02, 0.18, 0.38), Self.rgb(0.04, 0.42, 0.66), Self.rgb(0.22, 0.72, 0.82)]
        case .forest:
            return [Self.rgb(0.04, 0.18, 0.13), Self.rgb(0.10, 0.38, 0.28), Self.rgb(0.36, 0.60, 0.40)]
        case .rose:
            return [Self.rgb(0.30, 0.06, 0.17), Self.rgb(0.60, 0.15, 0.32), Self.rgb(0.93, 0.47, 0.55)]
        case .aurora:
            return [Self.rgb(0.04, 0.08, 0.22), Self.rgb(0.07, 0.40, 0.48), Self.rgb(0.42, 0.86, 0.62)]
        }
    }

    func gradient(for topic: Topic) -> LinearGradient {
        LinearGradient(colors: colors(for: topic), startPoint: .bottomLeading, endPoint: .topTrailing)
    }

    /// Ayarlardaki örnek renk için.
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

/// Tema gradyanı + yumuşak ışık + kategorinin büyük, soluk simgesi.
struct ThemedBackground: View {
    let theme: WordTheme
    let topic: Topic
    var symbolSize: CGFloat = 110

    var body: some View {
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
