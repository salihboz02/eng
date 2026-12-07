import SwiftUI

/// Ödeme ekranının başındaki 4 saniyelik, döngülü tanıtım: yan yana iki küçük iPhone.
/// - Solda ana ekran: alttaki simgeler yer açar, uygulama simgelerinin arasında Günün Kelimesi
///   widget'ı (orta boy, Premium tema) yaylanarak belirir, parlar; tur sonunda yerine kapanır.
/// - Sağda kamera vizörü: köşeler kahve fincanını çevreler, tarama çizgisi geçer, köşeler yeşile
///   döner ve fincanın üstünde öğrenilen dildeki adı çıkar (altında ana dildeki anlamı).
/// İki telefon tek saatten (TimelineView) yürür, hep birlikte döner. "Hareketi Azalt" açıksa
/// her şeyin göründüğü an durağan gösterilir.
struct PaywallDemoView: View {
    /// Widget'ta görünen kelime.
    let word: Word
    /// Öğrenilen dil: fincanın üstündeki kelime.
    let target: Language
    /// Ana dil: kelimenin altındaki küçük anlam.
    let native: Language
    /// Widget'ın teması (Premium temalardan biri).
    var widgetTheme: WordTheme = .sakura
    /// Ana ekranın duvar kağıdı.
    var wallpaper: WordTheme = .lake

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    /// Bir turun süresi (saniye).
    static let loop: Double = 4
    /// "Hareketi Azalt" açıkken gösterilen an: widget yerinde, kelime fincanın üstünde.
    static let still: Double = 2.6

    var body: some View {
        if reduceMotion {
            scene(at: Self.still)
        } else {
            TimelineView(.animation) { context in
                scene(at: context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: Self.loop))
            }
        }
    }

    private func scene(at t: Double) -> some View {
        HStack(alignment: .top, spacing: 16) {
            column(Text("Kelimeler ana ekranında")) { size in
                HomeScreenDemo(size: size, t: t, word: word, widgetTheme: widgetTheme, wallpaper: wallpaper)
            }
            column(Text("Kamerayı tut, adını öğren")) { size in
                CameraDemo(size: size, t: t, target: target, native: native)
            }
        }
    }

    private func column<Screen: View>(_ caption: Text,
                                      @ViewBuilder screen: @escaping (CGSize) -> Screen) -> some View {
        VStack(spacing: 10) {
            DemoPhone(screen: screen)
                .accessibilityHidden(true)
            caption
                .font(.footnote.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Zaman eğrileri

/// Tanıtımın zaman eğrileri; t turun içindeki saniye.
private enum Ease {
    /// t, a ile b saniyeleri arasında 0'dan 1'e doğrusal ilerler (öncesi 0, sonrası 1).
    static func progress(_ t: Double, _ a: Double, _ b: Double) -> Double {
        min(max((t - a) / (b - a), 0), 1)
    }

    /// Yavaş başlayıp yavaş biten geçiş.
    static func smooth(_ x: Double) -> Double {
        x * x * (3 - 2 * x)
    }

    /// Hafifçe taşıp yerine oturan yay (en çok ~%10 taşar).
    static func pop(_ x: Double) -> Double {
        let c1 = 1.7
        let c3 = c1 + 1
        let u = x - 1
        return 1 + c3 * u * u * u + c1 * u * u
    }

    /// 0 → 1 → 0 nabız.
    static func pulse(_ x: Double) -> Double {
        sin(Double.pi * x)
    }
}

// MARK: - Telefon

/// Küçük iPhone çerçevesi: üst kısmı görünür, alt kısmı zemine karışarak kaybolur.
private struct DemoPhone<Screen: View>: View {
    let screen: (CGSize) -> Screen

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let bezel = max(4, w * 0.032)
            let corner = w * 0.19
            let inner = CGSize(width: w - bezel * 2, height: geo.size.height - bezel)
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(DemoPalette.bezel)
                screen(inner)
                    .frame(width: inner.width, height: inner.height)
                    .clipShape(RoundedRectangle(cornerRadius: corner - bezel, style: .continuous))
                    .padding(.top, bezel)
                // Dynamic Island
                Capsule()
                    .fill(Color.black)
                    .frame(width: w * 0.3, height: w * 0.085)
                    .padding(.top, bezel + w * 0.03)
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            }
        }
        .aspectRatio(1 / 1.42, contentMode: .fit)
        .frame(maxWidth: 176)
        .mask {
            LinearGradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: 0.72),
                .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
        .shadow(color: Glow.violet.opacity(0.35), radius: 18, y: 6)
    }
}

/// Telefonun üstündeki saat ve simgeler.
private struct StatusBar: View {
    let width: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Text(verbatim: "9:41")
                .font(.system(size: width * 0.072, weight: .semibold))
            Spacer(minLength: 0)
            HStack(spacing: width * 0.018) {
                Image(systemName: "cellularbars")
                Image(systemName: "wifi")
                Image(systemName: "battery.100")
            }
            .font(.system(size: width * 0.055, weight: .semibold))
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, width * 0.09)
        .padding(.top, width * 0.055)
        .frame(width: width)
    }
}

// MARK: - Ana ekran

/// Ana ekran: simge satırları ve ortada beliren Günün Kelimesi widget'ı.
private struct HomeScreenDemo: View {
    let size: CGSize
    let t: Double
    let word: Word
    let widgetTheme: WordTheme
    let wallpaper: WordTheme

    var body: some View {
        let w = size.width
        let margin = w * 0.09
        let gap = w * 0.065
        let icon = (w - margin * 2 - gap * 3) / 4
        let pitch = icon * 1.6          // simge ve altındaki adı
        let top = w * 0.27              // durum çubuğunun altı
        // Alttaki satırlar iki satır aşağı kayıp yer açar; tur sonunda geri gelir.
        let opening = Ease.smooth(Ease.progress(t, 0.2, 0.7))
        let closing = Ease.smooth(Ease.progress(t, 3.5, 3.92))
        let room = CGFloat(opening * (1 - closing))
        let shift = (1 - room) * pitch * 2
        // Widget yaylanarak belirir, bir kez parlar, tur sonunda söner.
        let pop = CGFloat(Ease.pop(Ease.progress(t, 0.5, 1.1)))
        let fade = Ease.smooth(Ease.progress(t, 3.2, 3.5))
        let shown = Ease.progress(t, 0.5, 0.7) * (1 - fade)
        let glow = Ease.pulse(Ease.progress(t, 1.0, 2.1))
        let scale = (0.5 + 0.5 * pop) * (1 - 0.05 * CGFloat(fade))

        ZStack(alignment: .topLeading) {
            ThemedBackground(theme: wallpaper, topic: .daily, symbolSize: w * 0.6, tall: true, scrim: 0)
            StatusBar(width: w)
            IconRow(icons: DemoIcon.top, size: icon, gap: gap)
                .offset(x: margin, y: top)
            DemoWidget(word: word, theme: widgetTheme)
                .frame(width: w - margin * 2, height: pitch + icon)
                .shadow(color: Glow.pink.opacity(0.75 * glow), radius: CGFloat(12 * glow))
                .scaleEffect(scale)
                .opacity(shown)
                .offset(x: margin, y: top + pitch)
            IconRow(icons: DemoIcon.middle, size: icon, gap: gap)
                .offset(x: margin, y: top + pitch * 3 - shift)
            IconRow(icons: DemoIcon.bottom, size: icon, gap: gap)
                .offset(x: margin, y: top + pitch * 4 - shift)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }
}

/// Günün Kelimesi widget'ının küçültülmüş hali (orta boy düzeni: kelime, anlam, çıkartma, "Sonraki").
private struct DemoWidget: View {
    let word: Word
    let theme: WordTheme
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let ink = theme.ink(for: scheme)
            let chip = theme.chip(for: scheme)
            HStack(alignment: .top, spacing: h * 0.08) {
                VStack(alignment: .leading, spacing: h * 0.02) {
                    HStack(spacing: h * 0.05) {
                        Text(verbatim: word.language.flag)
                        Image(systemName: word.topic.symbol)
                        Text(word.topic.shortTitle.uppercased())
                            .lineLimit(1)
                    }
                    .font(.system(size: h * 0.085, weight: .bold))
                    .padding(.horizontal, h * 0.08)
                    .padding(.vertical, h * 0.035)
                    .background(chip, in: Capsule())
                    Spacer(minLength: 0)
                    Text(word.text)
                        .font(.system(size: h * 0.25, weight: .heavy, design: .serif))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(word.shortMeaning)
                        .font(.system(size: h * 0.13, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(verbatim: word.sticker)
                        .font(.system(size: h * 0.26))
                        .rotationEffect(.degrees(12))
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.forward")
                        .font(.system(size: h * 0.1, weight: .bold))
                        .frame(width: h * 0.25, height: h * 0.25)
                        .background(chip, in: Circle())
                }
            }
            .foregroundStyle(ink)
            .padding(h * 0.13)
            .frame(width: geo.size.width, height: h, alignment: .topLeading)
            .background {
                ThemedBackground(theme: theme, topic: word.topic, symbolSize: h)
            }
            .clipShape(RoundedRectangle(cornerRadius: h * 0.28, style: .continuous))
        }
    }
}

/// Ana ekrandaki bir satır uygulama simgesi (altlarında adlarının yerine ince çizgiler).
private struct IconRow: View {
    let icons: [DemoIcon]
    let size: CGFloat
    let gap: CGFloat

    var body: some View {
        HStack(spacing: gap) {
            ForEach(icons) { icon in
                VStack(spacing: size * 0.16) {
                    AppIconTile(icon: icon, size: size)
                    Capsule()
                        .fill(Color.white.opacity(0.55))
                        .frame(width: size * 0.72, height: max(2, size * 0.09))
                }
            }
        }
    }
}

private struct AppIconTile: View {
    let icon: DemoIcon
    let size: CGFloat

    var body: some View {
        if icon.isBrand {
            PolyglowMark(size: size)
        } else {
            RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
                .fill(LinearGradient(colors: icon.colors, startPoint: .top, endPoint: .bottom))
                .frame(width: size, height: size)
                .overlay {
                    Image(systemName: icon.symbol)
                        .font(.system(size: size * 0.46, weight: .semibold))
                        .foregroundStyle(Color.white)
                }
        }
    }
}

/// Tanıtımdaki uygulama simgeleri: genel semboller ve aralarında Polyglow'un kendi simgesi.
private struct DemoIcon: Identifiable {
    let symbol: String
    let colors: [Color]

    var id: String { symbol }
    var isBrand: Bool { symbol == DemoIcon.brandSymbol }

    static let brandSymbol = "polyglow"

    static let top: [DemoIcon] = [
        DemoIcon(symbol: "message.fill", colors: [Color(red: 0.42, green: 0.88, blue: 0.47), Color(red: 0.16, green: 0.68, blue: 0.29)]),
        DemoIcon(symbol: "photo.fill", colors: [Color(red: 1.0, green: 0.80, blue: 0.32), Color(red: 0.97, green: 0.50, blue: 0.22)]),
        DemoIcon(symbol: "cloud.sun.fill", colors: [Color(red: 0.43, green: 0.72, blue: 1.0), Color(red: 0.20, green: 0.45, blue: 0.92)]),
        DemoIcon(symbol: DemoIcon.brandSymbol, colors: []),
    ]

    static let middle: [DemoIcon] = [
        DemoIcon(symbol: "music.note", colors: [Color(red: 1.0, green: 0.45, blue: 0.55), Color(red: 0.92, green: 0.20, blue: 0.36)]),
        DemoIcon(symbol: "map.fill", colors: [Color(red: 0.46, green: 0.87, blue: 0.70), Color(red: 0.15, green: 0.60, blue: 0.52)]),
        DemoIcon(symbol: "envelope.fill", colors: [Color(red: 0.38, green: 0.68, blue: 1.0), Color(red: 0.12, green: 0.42, blue: 0.95)]),
        DemoIcon(symbol: "camera.fill", colors: [Color(red: 0.64, green: 0.66, blue: 0.70), Color(red: 0.36, green: 0.38, blue: 0.43)]),
    ]

    static let bottom: [DemoIcon] = [
        DemoIcon(symbol: "calendar", colors: [Color(red: 1.0, green: 0.47, blue: 0.42), Color(red: 0.90, green: 0.24, blue: 0.25)]),
        DemoIcon(symbol: "book.fill", colors: [Color(red: 1.0, green: 0.68, blue: 0.32), Color(red: 0.94, green: 0.44, blue: 0.15)]),
        DemoIcon(symbol: "gamecontroller.fill", colors: [Color(red: 0.64, green: 0.52, blue: 1.0), Color(red: 0.42, green: 0.30, blue: 0.90)]),
        DemoIcon(symbol: "gearshape.fill", colors: [Color(red: 0.58, green: 0.60, blue: 0.65), Color(red: 0.33, green: 0.35, blue: 0.40)]),
    ]
}

// MARK: - Kamera

/// Kamera vizörü: köşeler fincanı çevreler, tarama çizgisi geçer, bulununca yeşile döner ve
/// fincanın üstünde öğrenilen dildeki "kahve" çıkar.
private struct CameraDemo: View {
    let size: CGSize
    let t: Double
    let target: Language
    let native: Language

    var body: some View {
        let w = size.width
        let h = size.height
        // Elde tutulan kameranın hafif salınımı; tur süresine bölündüğü için döngü dikişsiz.
        let phase = 2 * Double.pi * t / PaywallDemoView.loop
        let sway = CGSize(width: 1.6 * sin(phase), height: 1.1 * sin(phase * 2))
        let cup = CGPoint(x: w / 2, y: h * 0.62)
        // Vizör: ekranın ortasında geniş başlar, fincanın çevresine daralır, tur sonunda açılır.
        let closing = Ease.smooth(Ease.progress(t, 0.2, 0.95))
        let reopening = Ease.smooth(Ease.progress(t, 3.45, 3.95))
        let close = CGFloat(closing * (1 - reopening))
        let frameWidth = w * (0.84 - 0.26 * close)
        let frameHeight = h * 0.62 - (h * 0.62 - w * 0.5) * close
        let frameY = h * 0.5 + (cup.y - h * 0.5) * close
        let scan = Ease.progress(t, 0.9, 1.65)
        let found = Ease.smooth(Ease.progress(t, 1.6, 1.8)) * (1 - Ease.smooth(Ease.progress(t, 3.3, 3.6)))
        let bump = CGFloat(Ease.pulse(Ease.progress(t, 1.6, 2.0)))
        // Etiket: fincanın üstünde yaylanarak çıkar, parıltısı bir kez göz kırpar.
        let tagIn = CGFloat(Ease.pop(Ease.progress(t, 1.75, 2.3)))
        let tagOut = Ease.smooth(Ease.progress(t, 3.3, 3.6))
        let tagShown = Ease.progress(t, 1.75, 1.95) * (1 - tagOut)
        let tagScale = (0.6 + 0.4 * tagIn) * (1 - 0.1 * CGFloat(tagOut))
        let twinkle = Ease.pulse(Ease.progress(t, 2.1, 2.9))

        ZStack(alignment: .topLeading) {
            // Kameranın gördüğü: kafe masası ve fincan.
            ZStack(alignment: .topLeading) {
                CafeBackdrop()
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: w * 0.34))
                    .foregroundStyle(DemoPalette.cup)
                    .shadow(color: Color.black.opacity(0.55), radius: 6, y: 4)
                    .position(cup)
            }
            .scaleEffect(1.04)
            .offset(sway)

            // Vizör köşeleri ve tarama çizgisi.
            ZStack {
                CornerBrackets()
                    .stroke(Color.white.opacity(0.9 * (1 - found)), style: DemoPalette.bracketStroke)
                CornerBrackets()
                    .stroke(Color.green.opacity(found), style: DemoPalette.bracketStroke)
                Capsule()
                    .fill(DemoPalette.scan)
                    .frame(width: frameWidth * 0.86, height: 2)
                    .shadow(color: Glow.pink, radius: 4)
                    .offset(y: frameHeight * (CGFloat(scan) - 0.5))
                    .opacity(Ease.pulse(scan))
            }
            .frame(width: frameWidth, height: frameHeight)
            .scaleEffect(1 + 0.06 * bump)
            .position(x: w / 2, y: frameY)

            // Bulunan kelime.
            WordTag(word: CoffeeWord.text(in: target), meaning: CoffeeWord.text(in: native),
                    unit: w, twinkle: twinkle)
                .scaleEffect(tagScale, anchor: .bottom)
                .opacity(tagShown)
                .position(x: w / 2, y: cup.y - w * 0.42)

            StatusBar(width: w)
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .clipped()
    }
}

/// Kafe masası: sıcak, bulanık ışıklar ve ahşap masa.
private struct CafeBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                LinearGradient(colors: [DemoPalette.cafeTop, DemoPalette.cafeBottom],
                               startPoint: .top, endPoint: .bottom)
                ForEach(0..<CafeBackdrop.lights.count, id: \.self) { i in
                    let light = CafeBackdrop.lights[i]
                    Circle()
                        .fill(RadialGradient(colors: [light.color.opacity(light.alpha), light.color.opacity(0)],
                                             center: .center, startRadius: 0, endRadius: light.r * w))
                        .frame(width: light.r * w * 2, height: light.r * w * 2)
                        .position(x: light.x * w, y: light.y * h)
                }
                LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .clear, location: 0.56),
                    .init(color: DemoPalette.tableTop, location: 0.56),
                    .init(color: DemoPalette.tableBottom, location: 1),
                ], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [.clear, Color.black.opacity(0.5)], center: .center,
                               startRadius: w * 0.3, endRadius: w)
            }
        }
    }

    private struct Light {
        let x: CGFloat
        let y: CGFloat
        let r: CGFloat
        let color: Color
        let alpha: Double
    }

    private static let lights: [Light] = [
        Light(x: 0.16, y: 0.20, r: 0.17, color: DemoPalette.amber, alpha: 0.55),
        Light(x: 0.80, y: 0.14, r: 0.13, color: DemoPalette.cream, alpha: 0.45),
        Light(x: 0.62, y: 0.33, r: 0.10, color: DemoPalette.amber, alpha: 0.40),
        Light(x: 0.30, y: 0.42, r: 0.08, color: DemoPalette.orange, alpha: 0.45),
        Light(x: 0.90, y: 0.45, r: 0.15, color: DemoPalette.orange, alpha: 0.35),
        Light(x: 0.06, y: 0.52, r: 0.10, color: DemoPalette.cream, alpha: 0.30),
    ]
}

/// Vizörün dört köşesi.
private struct CornerBrackets: Shape {
    func path(in rect: CGRect) -> Path {
        let l = min(rect.width, rect.height) * 0.24
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY + l))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + l, y: rect.minY))
        p.move(to: CGPoint(x: rect.maxX - l, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + l))
        p.move(to: CGPoint(x: rect.maxX, y: rect.maxY - l))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX - l, y: rect.maxY))
        p.move(to: CGPoint(x: rect.minX + l, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - l))
        return p
    }
}

/// Fincanın üstünde çıkan etiket: öğrenilen dilde kelime, altında ana dildeki anlamı.
private struct WordTag: View {
    let word: String
    let meaning: String
    /// Ekran genişliği; bütün ölçüler buna göre.
    let unit: CGFloat
    let twinkle: Double

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: unit * 0.005) {
                Text(verbatim: word)
                    .font(.system(size: unit * 0.12, weight: .heavy, design: .serif))
                Text(verbatim: meaning)
                    .font(.system(size: unit * 0.062, weight: .semibold))
                    .opacity(0.6)
            }
            .foregroundStyle(DemoPalette.tagInk)
            .lineLimit(1)
            .padding(.horizontal, unit * 0.075)
            .padding(.vertical, unit * 0.035)
            .background(Color.white, in: RoundedRectangle(cornerRadius: unit * 0.065, style: .continuous))
            .overlay(alignment: .topTrailing) {
                Sparkle()
                    .fill(Glow.gradient)
                    .frame(width: unit * 0.1, height: unit * 0.1)
                    .scaleEffect(0.6 + 0.6 * CGFloat(twinkle))
                    .rotationEffect(.degrees(40 * twinkle))
                    .offset(x: unit * 0.04, y: -unit * 0.04)
            }
            Pointer()
                .fill(Color.white)
                .frame(width: unit * 0.075, height: unit * 0.04)
        }
        .fixedSize()
        .shadow(color: Color.black.opacity(0.35), radius: 6, y: 3)
    }
}

/// Etiketin altındaki, fincanı gösteren küçük üçgen.
private struct Pointer: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// "Kahve" sekiz dilde: kamera tanıtımında fincanın üstünde çıkan kelime. Örnek kelime olduğu
/// için arayüz diline göre çevrilmez; öğrenilen ve ana dile göre seçilip Text(verbatim:) ile yazılır.
private enum CoffeeWord {
    static func text(in language: Language) -> String {
        switch language {
        case .en: return "coffee"  // l10n-ignore
        case .tr: return "kahve"  // l10n-ignore
        case .es: return "café"  // l10n-ignore
        case .de: return "Kaffee"  // l10n-ignore
        case .fr: return "café"  // l10n-ignore
        case .it: return "caffè"  // l10n-ignore
        case .ja: return "コーヒー"  // l10n-ignore
        case .ko: return "커피"  // l10n-ignore
        }
    }
}

private enum DemoPalette {
    static let bezel = Color(white: 0.08)
    static let cafeTop = Color(red: 0.22, green: 0.14, blue: 0.10)
    static let cafeBottom = Color(red: 0.10, green: 0.07, blue: 0.06)
    static let tableTop = Color(red: 0.36, green: 0.23, blue: 0.15)
    static let tableBottom = Color(red: 0.20, green: 0.12, blue: 0.08)
    static let amber = Color(red: 1.0, green: 0.72, blue: 0.38)
    static let cream = Color(red: 1.0, green: 0.92, blue: 0.78)
    static let orange = Color(red: 1.0, green: 0.52, blue: 0.28)
    static let tagInk = Color(red: 0.12, green: 0.09, blue: 0.20)
    static let cup = LinearGradient(colors: [Color(red: 1.0, green: 0.98, blue: 0.94),
                                             Color(red: 0.86, green: 0.80, blue: 0.72)],
                                    startPoint: .top, endPoint: .bottom)
    static let scan = LinearGradient(colors: [Glow.pink.opacity(0), Glow.pink, Glow.gold, Glow.pink, Glow.pink.opacity(0)],
                                     startPoint: .leading, endPoint: .trailing)
    static let bracketStroke = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
}

#Preview {
    PaywallDemoView(word: .sample, target: .es, native: .tr)
        .padding(20)
        .background(NightBackground())
        .environment(\.colorScheme, .dark)
}
