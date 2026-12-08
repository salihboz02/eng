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

    /// Logonun gece plakası.
    static let plate = LinearGradient(colors: [Color(red: 0.06, green: 0.05, blue: 0.20),
                                               Color(red: 0.18, green: 0.08, blue: 0.37)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// LIDA logosu: gece plakasının üstünde, içinde parlayan bir yıldız olan konuşma balonu.
/// Vektör çizildiği için her boyutta keskin; uygulama simgesi (tools/make_icon.py) aynı ölçüleri kullanır.
struct PolyglowMark: View {
    var size: CGFloat = 40
    /// Yuvarlatılmış gece plakası çizilsin mi? (Koyu zeminde plakasız da kullanılabilir.)
    var plate = true

    private var corner: CGFloat { size * 0.235 }

    var body: some View {
        ZStack {
            if plate {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Brand.plate)
                RadialGradient(colors: [Glow.pink.opacity(0.32), .clear],
                               center: .bottom, startRadius: 0, endRadius: size * 0.75)
                    .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            }
            SpeechBubble()
                .fill(Glow.gradient)
                .shadow(color: Glow.pink.opacity(0.5), radius: size * 0.05)
            Sparkle()
                .fill(Color.white)
                .frame(width: size * 0.34, height: size * 0.34)
                .offset(y: -size * 0.04)
                .shadow(color: Color.white.opacity(0.7), radius: size * 0.025)
            Sparkle()
                .fill(Color.white.opacity(0.92))
                .frame(width: size * 0.12, height: size * 0.12)
                .offset(x: size * 0.31, y: -size * 0.31)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Logo ve yanında "LIDA" yazısı.
struct PolyglowWordmark: View {
    var size: CGFloat = 28

    var body: some View {
        HStack(spacing: size * 0.3) {
            PolyglowMark(size: size)
            Text(Brand.name)
                .font(.system(size: size * 0.62, weight: .heavy, design: .rounded))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Brand.name)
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

/// Konuşma balonu: bir daire ve sol altta içe kıvrık bir kuyruk, tek parça.
struct SpeechBubble: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let r = side * 0.33
        let c = CGPoint(x: rect.midX, y: rect.midY - side * 0.04)
        // Açılar derece; y aşağı doğru büyür (90° alt, 180° sol, 270° üst).
        func onCircle(_ degrees: Double) -> CGPoint {
            let a = degrees * .pi / 180
            return CGPoint(x: c.x + r * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a)))
        }
        func local(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: c.x + r * x, y: c.y + r * y) }

        var path = Path()
        // Kuyruğun iki ucu arasındaki dar dilim (105°–150°) dışında bütün daire.
        let steps = 72
        for i in 0...steps {
            let point = onCircle(150 + 315 * Double(i) / Double(steps))
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.addQuadCurve(to: local(-0.91, 1.27), control: local(-0.52, 1.03))
        path.addQuadCurve(to: onCircle(150), control: local(-0.76, 0.88))
        path.closeSubpath()
        return path
    }
}
