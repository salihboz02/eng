import SwiftUI

/// Kısa konfeti patlaması: LIDA'nın ışıltı renklerinde şeritler ve parıltılar (✦). Ekranın üst
/// ortasından yukarı ve yanlara saçılır, sonra düşerek kaybolur. Hareketi Azalt açıksa çağıran göstermez
/// (`accessibilityReduceMotion`). `start` anından `duration` saniye sonra boş çizer; çağıran kaldırır.
struct ConfettiBurst: View {
    let start: Date

    static let duration: Double = 2.6

    private struct Piece {
        let vx: Double
        let vy: Double
        let spin: Double
        let flip: Double
        let angle: Double
        let size: Double
        let color: Color
        let sparkle: Bool
    }

    /// Hep aynı tohumdan: her açılışta aynı, dengeli dağılım.
    private static let pieces: [Piece] = {
        var rng = SplitMix64(seed: 0x9E37_79B9)
        let colors: [Color] = [Glow.gold, Glow.pink, Glow.violet, .white,
                               Color(red: 0.45, green: 0.85, blue: 1.0)]
        return (0..<72).map { i -> Piece in
            // Yukarı doğru bir yelpaze: 10°–170°.
            let angle = (0.055 + rng.unit() * 0.89) * Double.pi
            let speed = 0.5 + rng.unit() * 0.6
            return Piece(vx: cos(angle) * speed * 0.65,
                         vy: -sin(angle) * speed,
                         spin: (rng.unit() - 0.5) * 12,
                         flip: 4 + rng.unit() * 8,
                         angle: rng.unit() * Double.pi,
                         size: 6 + rng.unit() * 6,
                         color: colors[i % colors.count],
                         sparkle: i % 4 == 0)
        }
    }()

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                guard t >= 0, t < Self.duration else { return }
                let gravity = 1.35
                let fade = min(1, (Self.duration - t) / 0.6)
                let origin = CGPoint(x: size.width * 0.5, y: size.height * 0.3)
                for piece in Self.pieces {
                    // Yanlara hız havada yavaşlar; aşağı doğru yerçekimi (ekran boyuna göre).
                    let x = origin.x + CGFloat(piece.vx * t / (1 + 0.5 * t)) * size.width
                    let y = origin.y + CGFloat(piece.vy * t + 0.5 * gravity * t * t) * size.height
                    var layer = context
                    layer.opacity = fade
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(piece.angle + piece.spin * t))
                    let s = CGFloat(piece.size)
                    if piece.sparkle {
                        layer.fill(Sparkle().path(in: CGRect(x: -s, y: -s, width: s * 2, height: s * 2)),
                                   with: .color(piece.color))
                    } else {
                        // Şerit dönerken incelip kalınlaşır (kâğıt gibi).
                        layer.scaleBy(x: 1, y: CGFloat(max(0.15, abs(cos(piece.flip * t)))))
                        layer.fill(Path(roundedRect: CGRect(x: -s / 2, y: -s / 4, width: s, height: s / 2),
                                        cornerRadius: 1.5),
                                   with: .color(piece.color))
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
