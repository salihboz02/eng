import SwiftUI

/// Polyglow'un ışıltı renkleri: altın → pembe → mor. İlerleme ekranı, seri widget'ı ve
/// kutlama bildirimlerinde kullanılır.
enum Glow {
    static let gold = Color(red: 1.0, green: 0.80, blue: 0.38)
    static let pink = Color(red: 0.98, green: 0.47, blue: 0.72)
    static let violet = Color(red: 0.56, green: 0.45, blue: 1.0)

    static let gradient = LinearGradient(colors: [gold, pink, violet],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
    static let ring = AngularGradient(colors: [violet, pink, gold], center: .center,
                                      startAngle: .degrees(0), endAngle: .degrees(360))
    static let flame = LinearGradient(colors: [Color(red: 1.0, green: 0.80, blue: 0.32),
                                               Color(red: 1.0, green: 0.42, blue: 0.22)],
                                      startPoint: .top, endPoint: .bottom)
}

/// Gece gökyüzü arka planı: lacivertten mora geçiş, iki hafif bulutsu ve serpiştirilmiş yıldızlar.
struct NightBackground: View {
    var dust = 40

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.04, green: 0.05, blue: 0.16),
                                    Color(red: 0.09, green: 0.07, blue: 0.26),
                                    Color(red: 0.17, green: 0.09, blue: 0.31)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Glow.violet.opacity(0.35), .clear],
                           center: .topTrailing, startRadius: 10, endRadius: 420)
            RadialGradient(colors: [Glow.pink.opacity(0.16), .clear],
                           center: .bottomLeading, startRadius: 10, endRadius: 380)
            if dust > 0 {
                StarDust(count: dust)
            }
        }
    }
}

/// Sabit biçimde serpiştirilmiş küçük yıldızlar (widget'ta da çalışır, Canvas kullanmaz).
struct StarDust: View {
    var count = 40
    var seed: UInt64 = 7

    var body: some View {
        GeometryReader { geo in
            let dots = Self.dots(count: count, seed: seed)
            ZStack(alignment: .topLeading) {
                ForEach(dots.indices, id: \.self) { i in
                    Circle()
                        .fill(Color.white.opacity(dots[i].opacity))
                        .frame(width: dots[i].size, height: dots[i].size)
                        .position(x: dots[i].x * geo.size.width, y: dots[i].y * geo.size.height)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    struct Dot {
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let opacity: Double
    }

    static func dots(count: Int, seed: UInt64) -> [Dot] {
        var rng = SplitMix64(seed: seed)
        var dots: [Dot] = []
        for _ in 0..<count {
            let x = CGFloat(rng.unit()), y = CGFloat(rng.unit())
            let size = CGFloat(1 + rng.unit() * 1.8)
            dots.append(Dot(x: x, y: y, size: size, opacity: 0.2 + rng.unit() * 0.6))
        }
        return dots
    }
}

extension SplitMix64 {
    /// 0 ile 1 arasında (1 hariç) sayı.
    mutating func unit() -> Double { Double(next() >> 11) / Double(UInt64(1) << 53) }
}
