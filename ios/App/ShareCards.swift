import SwiftUI
import CoreImage.CIFilterBuiltins

// Paylaşım kartları. Hepsi sabit boyutlu, düz değerlerle çizilir (ortam nesnesi kullanmaz) ki
// ImageRenderer ile görsele çevrilebilsin. ImageRenderer bulanık cam (Material) çizemez;
// kartlarda yarı saydam düz yüzeyler kullanılır.

/// Paylaşım kartının biçimi.
enum ShareFormat: String, CaseIterable, Identifiable {
    /// 9:16, Instagram hikayesi / WhatsApp durumu (1080×1920).
    case story
    /// 1:1, gönderi (1080×1080).
    case square

    var id: String { rawValue }

    var title: String {
        switch self {
        case .story: return String(localized: "Hikaye")
        case .square: return String(localized: "Kare")
        }
    }

    /// Kartın nokta cinsinden boyutu; görsele 3 katıyla çevrilir.
    var size: CGSize {
        switch self {
        case .story: return CGSize(width: 360, height: 640)
        case .square: return CGSize(width: 360, height: 360)
        }
    }

    var isCompact: Bool { self == .square }
}

// MARK: - Ortak parçalar

/// Kartın altı: Polyglow logosu, kısa bir çağrı, indirme bağlantısı ve sayfanın QR kodu.
struct ShareCardFooter: View {
    let line: String
    let ink: Color
    var compact = false

    var body: some View {
        HStack(alignment: .center, spacing: compact ? 9 : 12) {
            PolyglowMark(size: compact ? 30 : 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(Brand.name)
                    .font(.system(size: compact ? 15 : 19, weight: .heavy, design: .rounded))
                Text(line)
                    .font(.system(size: compact ? 10.5 : 12.5, weight: .medium))
                    .foregroundStyle(ink.opacity(0.8))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if let link = Brand.shareLinkText {
                    HStack(spacing: 4) {
                        Image(systemName: "link")
                        Text(verbatim: link)
                    }
                    .font(.system(size: compact ? 9.5 : 11, weight: .bold, design: .rounded))
                    .foregroundStyle(ink.opacity(0.95))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 1)
                }
            }
            Spacer(minLength: 6)
            if let url = Brand.shareURL {
                QRCodeView(text: url.absoluteString)
                    .frame(width: compact ? 50 : 66, height: compact ? 50 : 66)
            }
        }
        .foregroundStyle(ink)
    }
}

/// Kartın üstündeki küçük etiket.
struct ShareChip: View {
    let symbol: String
    let text: String
    let fill: Color
    var compact = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            Text(text)
                .tracking(0.6)
        }
        .font(.system(size: compact ? 11.5 : 13, weight: .bold))
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 6 : 7)
        .background(fill, in: Capsule())
    }
}

/// Beyaz zeminde siyah QR kod.
struct QRCodeView: View {
    let text: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white)
            if let image = QRCode.image(for: text) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .padding(5)
            }
        }
        .accessibilityLabel("Polyglow'u indirme sayfasının QR kodu")
    }
}

enum QRCode {
    private static let context = CIContext()

    /// Metnin QR kodu. Küçültülünce bulanıklaşmasın diye her modül 10 piksel üretilir.
    static func image(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// Görselin üstündeki yazı panelinin zemini (açık görselde açık, koyu görselde koyu).
private func panelFill(dark: Bool) -> Color {
    dark ? Color.white.opacity(0.62) : Color.black.opacity(0.38)
}

// MARK: - Kelime kartı

/// Günün kelimesi: temanın manzarası üstünde kelime, okunuş, anlam ve örnek cümle.
struct WordShareCard: View {
    let word: Word
    let theme: WordTheme
    let scheme: ColorScheme
    let format: ShareFormat

    private var resolved: WordTheme { theme.resolved(for: word.topic) }
    private var ink: Color { resolved.ink(for: scheme) }
    private var compact: Bool { format.isCompact }

    var body: some View {
        ZStack {
            ThemedBackground(theme: resolved, topic: word.topic, symbolSize: compact ? 200 : 300,
                             tall: !compact, scrim: 0.6)
            VStack(alignment: .leading, spacing: 0) {
                ShareChip(symbol: word.topic.symbol,
                          text: compact ? "\(word.language.flag) \(word.language.title)" : word.topic.title,
                          fill: resolved.chip(for: scheme), compact: compact)
                Spacer(minLength: compact ? 10 : 16)
                panel
                Spacer(minLength: compact ? 10 : 16)
                ShareCardFooter(line: String(localized: "\(word.language.nameInSentence) öğreniyorum · sen de başla"),
                                ink: ink, compact: compact)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, compact ? 22 : 28)
            .padding(.vertical, compact ? 22 : 50)
        }
        .frame(width: format.size.width, height: format.size.height)
        .clipped()
        .environment(\.colorScheme, scheme)
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: compact ? 7 : 12) {
            if !compact {
                Text("\(word.language.flag) Bugünün \(word.language.nameInSentence) kelimesi")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(ink.opacity(0.75))
            }
            Text(word.text)
                .font(.system(size: compact ? 36 : 58, weight: .heavy, design: .serif))
                .lineLimit(2)
                .minimumScaleFactor(0.4)
            if let reading = word.readingLine {
                Text(reading)
                    .font(.system(size: compact ? 16 : 21, weight: .medium))
                    .foregroundStyle(ink.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Text("\(word.posLabel) · \(word.level.cefr)")
                .font(.system(size: compact ? 13 : 16).italic())
                .foregroundStyle(ink.opacity(0.75))
            Capsule()
                .fill(ink.opacity(0.4))
                .frame(width: 48, height: 3)
            Text(word.meaning)
                .font(.system(size: compact ? 18 : 26, weight: .semibold))
                .lineLimit(compact ? 2 : 4)
                .minimumScaleFactor(0.6)
            if !compact && !word.example.isEmpty {
                Text("“\(word.example)”")
                    .font(.system(size: 19, design: .serif))
                    .italic()
                    .foregroundStyle(ink.opacity(0.88))
                    .lineLimit(4)
                    .minimumScaleFactor(0.7)
                if !word.exampleMeaning.isEmpty {
                    Text(word.exampleMeaning)
                        .font(.system(size: 15))
                        .foregroundStyle(ink.opacity(0.7))
                        .lineLimit(3)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .padding(compact ? 16 : 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panelFill(dark: resolved.usesDarkInk(for: scheme)),
                    in: RoundedRectangle(cornerRadius: compact ? 20 : 26, style: .continuous))
    }
}

// MARK: - Bil bakalım

/// Soru kartı: kelime ve üç şık, cevap gizli. Arkadaşlar cevabı tahmin eder.
struct QuizShareCard: View {
    let word: Word
    let options: [String]
    let theme: WordTheme
    let scheme: ColorScheme
    let format: ShareFormat

    private static let letters = ["A", "B", "C", "D"]

    private var resolved: WordTheme { theme.resolved(for: word.topic) }
    private var ink: Color { resolved.ink(for: scheme) }
    private var compact: Bool { format.isCompact }

    var body: some View {
        ZStack {
            ThemedBackground(theme: resolved, topic: word.topic, symbolSize: compact ? 200 : 300,
                             tall: !compact, scrim: 0.75)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    ShareChip(symbol: "questionmark.bubble.fill", text: String(localized: "Bil bakalım"),
                              fill: resolved.chip(for: scheme), compact: compact)
                    Spacer(minLength: 8)
                    Text("\(word.language.flag) \(word.language.title)")
                        .font(.system(size: compact ? 12 : 14, weight: .semibold))
                        .foregroundStyle(ink.opacity(0.8))
                }
                Spacer(minLength: compact ? 8 : 16)
                VStack(alignment: .leading, spacing: compact ? 4 : 8) {
                    Text(word.text)
                        .font(.system(size: compact ? 36 : 60, weight: .heavy, design: .serif))
                        .lineLimit(2)
                        .minimumScaleFactor(0.4)
                    if let reading = word.readingLine {
                        Text(reading)
                            .font(.system(size: compact ? 15 : 20, weight: .medium))
                            .foregroundStyle(ink.opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    Text("Sence ne demek?")
                        .font(.system(size: compact ? 15 : 21, weight: .semibold))
                        .foregroundStyle(ink.opacity(0.85))
                }
                Spacer(minLength: compact ? 8 : 16)
                VStack(spacing: compact ? 6 : 12) {
                    ForEach(Array(options.prefix(Self.letters.count).enumerated()), id: \.offset) { index, option in
                        optionRow(letter: Self.letters[index], text: option)
                    }
                }
                if !compact {
                    Text("Cevabını yaz, sonra Polyglow'da öğren")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(ink.opacity(0.75))
                        .padding(.top, 14)
                }
                Spacer(minLength: compact ? 8 : 16)
                ShareCardFooter(line: String(localized: "Cevap Polyglow'da · kodu okut"), ink: ink, compact: compact)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, compact ? 22 : 28)
            .padding(.vertical, compact ? 20 : 50)
        }
        .frame(width: format.size.width, height: format.size.height)
        .clipped()
        .environment(\.colorScheme, scheme)
    }

    private func optionRow(letter: String, text: String) -> some View {
        HStack(spacing: 12) {
            Text(letter)
                .font(.system(size: compact ? 12 : 16, weight: .heavy, design: .rounded))
                .frame(width: compact ? 24 : 34, height: compact ? 24 : 34)
                .background(ink.opacity(0.16), in: Circle())
            Text(text)
                .font(.system(size: compact ? 14 : 20, weight: .semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, compact ? 10 : 14)
        .padding(.vertical, compact ? 6 : 12)
        .background(panelFill(dark: resolved.usesDarkInk(for: scheme)),
                    in: RoundedRectangle(cornerRadius: compact ? 14 : 18, style: .continuous))
    }
}

// MARK: - Gökyüzüm

/// İlerleme kartı: kişisel gökyüzü (her kelime bir yıldız) ve seviye, seri.
struct SkyShareCard: View {
    let stars: [String]
    let seed: UInt64
    let level: Int
    let streak: Int
    let format: ShareFormat

    private var compact: Bool { format.isCompact }
    private var constellations: Int { stars.count / SkyLayout.groupSize }

    private var headline: String {
        stars.isEmpty ? String(localized: "Gökyüzüm yeni doğuyor") : String(localized: "Gökyüzümde \(stars.count) yıldız var")
    }

    var body: some View {
        ZStack {
            NightBackground(dust: compact ? 40 : 70)
            VStack(alignment: .leading, spacing: 0) {
                ShareChip(symbol: "sparkles", text: String(localized: "Gökyüzüm"), fill: Color.white.opacity(0.14), compact: compact)
                Text(headline)
                    .font(.system(size: compact ? 21 : 30, weight: .heavy, design: .rounded))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .padding(.top, compact ? 8 : 18)
                Text("Öğrendiğim her kelime bir yıldız, her \(SkyLayout.groupSize) yıldız bir takımyıldız")
                    .font(.system(size: compact ? 11.5 : 14, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .lineLimit(compact ? 1 : 2)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 4)
                StarSkyView(stars: stars, seed: seed, showsGhosts: true, drawsBackground: false)
                    .frame(maxWidth: .infinity)
                    .frame(height: compact ? 110 : 220)
                    .padding(.vertical, compact ? 4 : 10)
                HStack(spacing: compact ? 6 : 8) {
                    stat(symbol: "star.fill", value: "\(stars.count)", label: String(localized: "\(stars.count) yıldız (birim)"))
                    stat(symbol: "sparkles", value: "\(constellations)", label: String(localized: "\(constellations) takımyıldız (birim)"))
                    stat(symbol: "flame.fill", value: "\(streak)", label: String(localized: "\(streak) gün seri (birim)"))
                    stat(symbol: "star.circle.fill", value: "\(level)", label: Journey.rankName(level))
                }
                Spacer(minLength: compact ? 8 : 16)
                ShareCardFooter(line: String(localized: "Her gün bir kelime · sen de başla"), ink: .white, compact: compact)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 22 : 28)
            .padding(.vertical, compact ? 20 : 50)
        }
        .frame(width: format.size.width, height: format.size.height)
        .clipped()
        .environment(\.colorScheme, .dark)
    }

    private func stat(symbol: String, value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: compact ? 10 : 13, weight: .bold))
                .foregroundStyle(Glow.gradient)
            Text(value)
                .font(.system(size: compact ? 15 : 20, weight: .heavy, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: compact ? 9 : 11, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 6 : 10)
        .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Rozet

/// Kazanılan rozet: parlayan madalya, adı ve nasıl kazanıldığı.
struct BadgeShareCard: View {
    let badge: Badge
    let earnedAt: Date?
    let level: Int
    let streak: Int
    let format: ShareFormat

    private var compact: Bool { format.isCompact }
    private var medal: CGFloat { compact ? 96 : 168 }

    private var statsLine: String {
        var parts = [String(localized: "Seviye \(level) · \(Journey.rankName(level))")]
        if streak > 0 { parts.append(String(localized: "\(streak) günlük seri")) }
        if let earnedAt { parts.append(earnedAt.formatted(.dateTime.day().month(.wide).year())) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ZStack {
            NightBackground(dust: compact ? 40 : 70)
            RadialGradient(colors: [Glow.pink.opacity(0.33), .clear],
                           center: .center, startRadius: 0, endRadius: medal * 1.7)
                .offset(y: compact ? -36 : -70)
            VStack(spacing: 0) {
                HStack {
                    ShareChip(symbol: "rosette", text: String(localized: "Yeni rozet"), fill: Color.white.opacity(0.14), compact: compact)
                    Spacer(minLength: 0)
                }
                Spacer(minLength: compact ? 6 : 16)
                medalView
                Spacer(minLength: compact ? 8 : 24)
                Text(badge.title)
                    .font(.system(size: compact ? 23 : 34, weight: .heavy, design: .rounded))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(badge.detail)
                    .font(.system(size: compact ? 13 : 17, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.82))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.top, compact ? 3 : 8)
                Text(statsLine)
                    .font(.system(size: compact ? 10.5 : 13, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.top, compact ? 4 : 14)
                Spacer(minLength: compact ? 8 : 16)
                ShareCardFooter(line: String(localized: "Polyglow'da kazandım · sen de başla"), ink: .white, compact: compact)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 22 : 28)
            .padding(.vertical, compact ? 20 : 50)
        }
        .frame(width: format.size.width, height: format.size.height)
        .clipped()
        .environment(\.colorScheme, .dark)
    }

    private var medalView: some View {
        ZStack {
            Circle()
                .strokeBorder(Glow.ring, lineWidth: medal * 0.05)
                .frame(width: medal * 1.2, height: medal * 1.2)
            Circle()
                .fill(Glow.gradient)
                .frame(width: medal, height: medal)
            Image(systemName: badge.symbol)
                .font(.system(size: medal * 0.42, weight: .bold))
                .foregroundStyle(.white)
            Sparkle()
                .fill(Glow.gold)
                .frame(width: medal * 0.2, height: medal * 0.2)
                .offset(x: medal * 0.62, y: -medal * 0.5)
            Sparkle()
                .fill(Color.white.opacity(0.85))
                .frame(width: medal * 0.12, height: medal * 0.12)
                .offset(x: -medal * 0.66, y: medal * 0.36)
        }
        .shadow(color: Glow.pink.opacity(0.55), radius: medal * 0.14)
    }
}

// MARK: - Kelime avı

/// Kamerayla yakalanan nesnenin fotoğrafı ve öğrenilen dildeki adı.
struct HuntShareCard: View {
    let word: Word
    let photo: UIImage
    let format: ShareFormat

    private var compact: Bool { format.isCompact }

    var body: some View {
        ZStack {
            Color.black
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
                .frame(width: format.size.width, height: format.size.height)
                .clipped()
            LinearGradient(stops: [
                .init(color: Color.black.opacity(0.5), location: 0),
                .init(color: Color.clear, location: 0.22),
                .init(color: Color.clear, location: 0.42),
                .init(color: Color.black.opacity(0.82), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                ShareChip(symbol: "camera.viewfinder", text: String(localized: "Kelime avı"),
                          fill: Color.white.opacity(0.2), compact: compact)
                Spacer(minLength: 8)
                Text("\(word.language.flag) Kamerayla yakaladım")
                    .font(.system(size: compact ? 12 : 15, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.82))
                Text(word.text)
                    .font(.system(size: compact ? 36 : 56, weight: .heavy, design: .serif))
                    .lineLimit(2)
                    .minimumScaleFactor(0.4)
                if let reading = word.readingLine {
                    Text(reading)
                        .font(.system(size: compact ? 15 : 20, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Text(word.meaning)
                    .font(.system(size: compact ? 16 : 24, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .padding(.top, compact ? 2 : 6)
                ShareCardFooter(line: String(localized: "\(word.language.nameInSentence) öğreniyorum · sen de başla"),
                                ink: .white, compact: compact)
                    .padding(.top, compact ? 10 : 22)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 22 : 28)
            .padding(.vertical, compact ? 20 : 50)
        }
        .frame(width: format.size.width, height: format.size.height)
        .clipped()
        .environment(\.colorScheme, .dark)
    }
}
