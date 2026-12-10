import SwiftUI

/// Kişisel gökyüzü: öğrenilen her kelime bir yıldız, her 10 yıldız çizgilerle bağlanmış bir
/// takımyıldız. Yerleşim kullanıcının tohumundan gelir; yıldızlar eklendikçe yerleri değişmez.
/// Yarım kalan takımyıldızın gelecek yıldızları soluk noktalarla gösterilir.
struct StarSkyView: View {
    let stars: [String]
    let seed: UInt64
    var showsGhosts = true
    /// Gece zemini çizilsin mi? (Paylaşım kartında zemini kart çizer, sınır görünmesin diye.)
    var drawsBackground = true
    var recalled: Set<String> = []

    var body: some View {
        Canvas { context, size in
            let groups = SkyLayout.constellations(count: stars.count, seed: seed, in: size)
            for (index, group) in groups.enumerated() {
                let first = index * SkyLayout.groupSize

                var lines = Path()
                for (a, b) in group.edges {
                    lines.move(to: group.points[a])
                    lines.addLine(to: group.points[b])
                }
                context.stroke(lines, with: .color(.white.opacity(group.isComplete ? 0.42 : 0.26)),
                               style: StrokeStyle(lineWidth: 1, lineCap: .round))

                if showsGhosts {
                    for point in group.ghosts {
                        let rect = CGRect(x: point.x - 1.5, y: point.y - 1.5, width: 3, height: 3)
                        context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.28)), lineWidth: 0.8)
                    }
                }

                for (offset, point) in group.points.enumerated() {
                    let id = stars[first + offset]
                    let tint = SkyLayout.tint(for: id)
                    let r = CGFloat(1.5 + Double(Journey.stableHash(id) % 100) / 100 * 1.4)
                    context.fill(Path(ellipseIn: CGRect(x: point.x - r * 3.2, y: point.y - r * 3.2,
                                                        width: r * 6.4, height: r * 6.4)),
                                 with: .color(tint.opacity(0.13)))
                    context.fill(Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r,
                                                        width: r * 2, height: r * 2)),
                                 with: .color(tint))
                    if recalled.contains(id) || first + offset == stars.count - 1 {
                        // Hatırlanan kelimeler ve en yeni yıldız için altın hale.
                        let halo = CGRect(x: point.x - r * 4, y: point.y - r * 4, width: r * 8, height: r * 8)
                        context.stroke(Path(ellipseIn: halo), with: .color(Glow.gold.opacity(0.85)), lineWidth: 1)
                    }
                }
            }
        }
        .background {
            if drawsBackground { NightBackground(dust: 60) }
        }
        .accessibilityElement()
        .accessibilityLabel("Gökyüzün: \(stars.count) yıldız, \(stars.count / SkyLayout.groupSize) takımyıldız")
    }
}

/// Takımyıldızların yerleşimi. Takımyıldızlar ekrana ızgara gibi yayılır (biraz kaydırılmış);
/// her birinin yıldızları merkezinin çevresine birbirine çok yaklaşmadan serpilir ve en kısa
/// çizgilerle (en küçük yayılan ağaç) bağlanır.
enum SkyLayout {
    static let groupSize = 10

    struct Constellation {
        var points: [CGPoint]
        var edges: [(Int, Int)]
        var ghosts: [CGPoint]
        var isComplete: Bool
    }

    static func constellations(count: Int, seed: UInt64, in size: CGSize) -> [Constellation] {
        guard size.width > 1, size.height > 1 else { return [] }
        let groups = max(1, (count + groupSize - 1) / groupSize)
        let aspect = Double(size.width / size.height)
        let cols = max(1, Int((Double(groups) * aspect).squareRoot().rounded(.up)))
        let rows = max(1, (groups + cols - 1) / cols)
        let cellW = size.width / CGFloat(cols), cellH = size.height / CGFloat(rows)

        var result: [Constellation] = []
        for k in 0..<groups {
            var rng = SplitMix64(seed: seed ^ (UInt64(k + 1) &* 0x9E37_79B9_7F4A_7C15))
            let col = k % cols, row = k / cols
            let center = CGPoint(x: (CGFloat(col) + 0.5 + CGFloat(rng.unit() - 0.5) * 0.2) * cellW,
                                 y: (CGFloat(row) + 0.5 + CGFloat(rng.unit() - 0.5) * 0.2) * cellH)
            let radius = min(cellW, cellH) * 0.4
            let spots = scatter(groupSize, around: center, radius: radius, rng: &rng)
            let filled = min(max(count - k * groupSize, 0), groupSize)
            let points = Array(spots.prefix(filled))
            result.append(Constellation(points: points,
                                        edges: tree(points),
                                        ghosts: Array(spots.dropFirst(filled)),
                                        isComplete: filled == groupSize))
        }
        return result
    }

    /// Dile göre hafif renk: gökyüzü çok dilliyse yıldızlar renk renk olur.
    static func tint(for id: String) -> Color {
        switch Badge.language(of: id) {
        case "tr": return Color(red: 1.0, green: 0.82, blue: 0.82)
        case "es": return Color(red: 1.0, green: 0.87, blue: 0.62)
        case "de": return Color(red: 0.86, green: 0.96, blue: 0.80)
        case "fr": return Color(red: 0.82, green: 0.85, blue: 1.0)
        case "it": return Color(red: 0.78, green: 1.0, blue: 0.88)
        case "ja": return Color(red: 1.0, green: 0.82, blue: 0.93)
        case "ko": return Color(red: 0.90, green: 0.82, blue: 1.0)
        default: return Color(red: 0.84, green: 0.91, blue: 1.0)
        }
    }

    private static func scatter(_ n: Int, around c: CGPoint, radius r: CGFloat,
                                rng: inout SplitMix64) -> [CGPoint] {
        var points: [CGPoint] = []
        for _ in 0..<n {
            var candidate = c
            for _ in 0..<16 {
                let angle = rng.unit() * 2 * Double.pi
                let distance = rng.unit().squareRoot()
                candidate = CGPoint(x: c.x + CGFloat(cos(angle) * distance) * r,
                                    y: c.y + CGFloat(sin(angle) * distance) * r * 0.85)
                if points.allSatisfy({ hypot($0.x - candidate.x, $0.y - candidate.y) > r * 0.34 }) { break }
            }
            points.append(candidate)
        }
        return points
    }

    /// En küçük yayılan ağaç (Prim): takımyıldız çizgileri kesişmeden, doğal görünür.
    private static func tree(_ points: [CGPoint]) -> [(Int, Int)] {
        guard points.count > 1 else { return [] }
        var inTree = Array(repeating: false, count: points.count)
        inTree[0] = true
        var edges: [(Int, Int)] = []
        for _ in 1..<points.count {
            var best: (Int, Int)?
            var bestDistance = CGFloat.greatestFiniteMagnitude
            for i in points.indices where inTree[i] {
                for j in points.indices where !inTree[j] {
                    let d = hypot(points[i].x - points[j].x, points[i].y - points[j].y)
                    if d < bestDistance {
                        bestDistance = d
                        best = (i, j)
                    }
                }
            }
            guard let edge = best else { break }
            inTree[edge.1] = true
            edges.append(edge)
        }
        return edges
    }
}
