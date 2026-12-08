import SwiftUI

/// LIDA'nın adı, bağlantısı ve logosu. Uygulama, widget ve paylaşım kartları buradan okur.
enum Brand {
    static let name = "LIDA"  // l10n-ignore
    /// Adın açılımı; her dilde aynı kalır.
    static let expansion = "Learn It Daily, Anywhere"  // l10n-ignore

    /// Paylaşım kartlarındaki QR kodun açtığı sayfa (tanıtım sayfası). Uygulama mağazaya
    /// çıkınca App Store bağlantısıyla değiştirilecek. nil olursa kartlarda QR kod çıkmaz.
    static let shareURL: URL? = URL(string: "https://salihboz02.github.io/polyglow/")

    /// Kartların altında yazan kısa bağlantı ("salihboz02.github.io/polyglow").
    static var shareLinkText: String? {
        guard let url = shareURL, let host = url.host() else { return nil }
        let path = url.path().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return path.isEmpty ? host : "\(host)/\(path)"
    }

    /// Geri bildirim adresi (Ayarlar → Geri bildirim gönder).
    static let feedbackEmail = "eng.feedback@gmail.com"

    /// App Store'daki uygulama numarası (mağazaya çıkınca doldurulur). Doluysa Ayarlar'da
    /// "Uygulamayı puanla" çıkar.
    static let appStoreID: String? = nil

    static var reviewURL: URL? {
        appStoreID.flatMap { URL(string: "https://apps.apple.com/app/id\($0)?action=write-review") }
    }

    /// "1.0 (12)" biçiminde sürüm.
    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    /// Uygulama simgesinin gece zemini (LidaAppIcon).
    /// Renkler tools/make_icon.py'deki PLATE ile aynı.
    static let plate = LinearGradient(colors: [Color(red: 0.086, green: 0.118, blue: 0.243),
                                               Brand.plateDeep],
                                      startPoint: .top, endPoint: .bottom)
    /// Zeminin koyu tonu (simgedeki pencere).
    static let plateDeep = Color(red: 0.039, green: 0.055, blue: 0.125)
}

/// LIDA logosu (sade, tek renk): dört köşeli yıldız, ortasında daire pencere ve içinde yedigen.
/// Pencere boş kalır, arkadaki zemin görünür. Vektör çizildiği için her boyutta keskin;
/// uygulama simgesi (tools/make_icon.py) aynı geometriyi kullanır.
struct LidaMark: View {
    var size: CGFloat = 40
    var color: Color = .primary

    var body: some View {
        LidaMarkShape()
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// Uygulama simgesinin vektör taklidi (ör. tanıtımdaki sahte ana ekran): gece zemini, ortada
/// hafif hale; yıldız ve yedigen ışıltı renkleriyle dolu, pencere zeminin koyu tonunda.
struct LidaAppIcon: View {
    var size: CGFloat = 60

    private var tile: RoundedRectangle {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
    }

    var body: some View {
        ZStack {
            tile.fill(Brand.plate)
            RadialGradient(colors: [Color(red: 0.345, green: 0.275, blue: 0.627).opacity(0.55), .clear],
                           center: .center, startRadius: 0, endRadius: size * 0.48)
            LidaMarkShape(part: .star)
                .fill(Glow.gradient, style: FillStyle(eoFill: true))
                .frame(width: size * 0.71, height: size * 0.71)
            Circle()
                .fill(Brand.plateDeep)
                .frame(width: size * 0.238, height: size * 0.238)
            LidaMarkShape(part: .core)
                .fill(Glow.gradient)
                .frame(width: size * 0.71, height: size * 0.71)
        }
        .frame(width: size, height: size)
        .clipShape(tile)
        .accessibilityHidden(true)
    }
}

/// Logonun geometrisi. Birim koordinatlarda (merkez 0,0; y aşağı; yıldızın boyu 2 birim):
/// yıldızın uçları (0,-1), (0.84,0), (0,1), (-0.84,0); her kenar ikinci dereceden Bézier,
/// kontrol noktası 0.27 × (uçA + uçB). Pencere 0.335 yarıçaplı daire. Çekirdek çevrel yarıçapı
/// 0.235 olan düzgün yedigen (bir köşesi yukarıda), köşeleri kenarın %20'si kadar yuvarlatılmış.
/// `.all` çizimi even-odd ile doldurulmalı (yıldız dolu, pencere boş, yedigen dolu).
struct LidaMarkShape: Shape {
    enum Part {
        case all, star, core
    }

    var part: Part = .all

    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width / 1.68, rect.height / 2)
        let cx = rect.midX
        let cy = rect.midY
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: cx + x * unit, y: cy + y * unit)
        }

        var path = Path()
        if part != .core {
            let tips: [CGPoint] = [CGPoint(x: 0, y: -1), CGPoint(x: 0.84, y: 0),
                                   CGPoint(x: 0, y: 1), CGPoint(x: -0.84, y: 0)]
            path.move(to: point(tips[0].x, tips[0].y))
            for i in 0..<4 {
                let a = tips[i]
                let b = tips[(i + 1) % 4]
                let control = point(0.27 * (a.x + b.x), 0.27 * (a.y + b.y))
                path.addQuadCurve(to: point(b.x, b.y), control: control)
            }
            path.closeSubpath()
            let r: CGFloat = 0.335 * unit
            path.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        }
        if part != .star {
            let sides = 7
            let radius: CGFloat = 0.235
            let corner: CGFloat = 0.2
            var vertices: [CGPoint] = []
            for i in 0..<sides {
                let angle = -Double.pi / 2 + 2 * Double.pi * Double(i) / Double(sides)
                vertices.append(CGPoint(x: radius * CGFloat(cos(angle)), y: radius * CGFloat(sin(angle))))
            }
            for i in 0..<sides {
                let v = vertices[i]
                let prev = vertices[(i + sides - 1) % sides]
                let next = vertices[(i + 1) % sides]
                let start = point(v.x + (prev.x - v.x) * corner, v.y + (prev.y - v.y) * corner)
                let end = point(v.x + (next.x - v.x) * corner, v.y + (next.y - v.y) * corner)
                if i == 0 {
                    path.move(to: start)
                } else {
                    path.addLine(to: start)
                }
                path.addQuadCurve(to: end, control: point(v.x, v.y))
            }
            path.closeSubpath()
        }
        return path
    }
}

/// Dört köşeli parıltı (✦): kenarları içe kıvrık yıldız.
struct Sparkle: Shape {
    /// Kenarların içe kıvrılma oranı: 0 düz çizgi, 1 merkeze kadar.
    var pinch: CGFloat = 0.78

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let rx = rect.width / 2
        let ry = rect.height / 2
        let k = 1 - pinch
        let top = CGPoint(x: c.x, y: c.y - ry)
        let right = CGPoint(x: c.x + rx, y: c.y)
        let bottom = CGPoint(x: c.x, y: c.y + ry)
        let left = CGPoint(x: c.x - rx, y: c.y)
        var path = Path()
        path.move(to: top)
        path.addQuadCurve(to: right, control: CGPoint(x: c.x + rx * k, y: c.y - ry * k))
        path.addQuadCurve(to: bottom, control: CGPoint(x: c.x + rx * k, y: c.y + ry * k))
        path.addQuadCurve(to: left, control: CGPoint(x: c.x - rx * k, y: c.y + ry * k))
        path.addQuadCurve(to: top, control: CGPoint(x: c.x - rx * k, y: c.y - ry * k))
        path.closeSubpath()
        return path
    }
}
