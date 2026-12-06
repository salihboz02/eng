import SwiftUI

/// Instagram hikayesi / WhatsApp durumu boyutunda (1080×1920) kelime kartı.
struct StoryCard: View {
    let word: Word
    let theme: WordTheme
    /// Gündüz ya da gece görseli; ImageRenderer telefonun ayarını bilmediği için açıkça verilir.
    var scheme: ColorScheme = .light

    var body: some View {
        let ink = theme.ink(for: scheme)
        let dark = theme.usesDarkInk(for: scheme)
        ZStack {
            ThemedBackground(theme: theme, topic: word.topic, symbolSize: 300, tall: true, scrim: 0.6)
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 6) {
                    Image(systemName: word.topic.symbol)
                    Text(word.topic.title.uppercased())
                        .tracking(1.2)
                }
                .font(.system(size: 13, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(theme.chip(for: scheme), in: Capsule())

                Spacer(minLength: 0)

                // ImageRenderer bulanık cam (Material) çizemez; yarı saydam düz bir panel kullanılır.
                VStack(alignment: .leading, spacing: 16) {
                    Text("\(word.language.flag) Bugünün \(word.language.title) kelimesi")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(ink.opacity(0.75))
                    Text(word.text)
                        .font(.system(size: 60, weight: .heavy, design: .serif))
                        .lineLimit(2)
                        .minimumScaleFactor(0.4)
                    if let reading = word.readingLine {
                        Text(reading)
                            .font(.system(size: 22, weight: .medium))
                            .foregroundStyle(ink.opacity(0.85))
                    }
                    Text("\(word.posLabel) · \(word.level.cefr)")
                        .font(.system(size: 17).italic())
                        .foregroundStyle(ink.opacity(0.75))
                    Capsule()
                        .fill(ink.opacity(0.4))
                        .frame(width: 56, height: 4)
                    Text(word.meaning)
                        .font(.system(size: 28, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    if !word.example.isEmpty {
                        Text("“\(word.example)”")
                            .font(.system(size: 20, design: .serif))
                            .italic()
                            .foregroundStyle(ink.opacity(0.88))
                            .fixedSize(horizontal: false, vertical: true)
                        if !word.exampleMeaning.isEmpty {
                            Text(word.exampleMeaning)
                                .font(.system(size: 16))
                                .foregroundStyle(ink.opacity(0.7))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background((dark ? Color.white : Color.black).opacity(dark ? 0.6 : 0.38),
                            in: RoundedRectangle(cornerRadius: 26, style: .continuous))

                Spacer(minLength: 0)

                HStack(spacing: 10) {
                    Text("Aa")
                        .font(.system(size: 17, weight: .bold, design: .serif))
                        .frame(width: 34, height: 34)
                        .background(theme.chip(for: scheme),
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    Text("eng · her gün yeni bir kelime")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(ink.opacity(0.85))
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 30)
            .padding(.vertical, 60)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(width: 360, height: 640)
        .clipped()
        .environment(\.colorScheme, scheme)
    }

    /// Kartı paylaşılabilir görsele çevirir (3x → 1080×1920).
    @MainActor
    static func render(word: Word, theme: WordTheme, scheme: ColorScheme) -> Image? {
        let renderer = ImageRenderer(content: StoryCard(word: word, theme: theme, scheme: scheme))
        renderer.scale = 3
        guard let image = renderer.uiImage else { return nil }
        return Image(uiImage: image)
    }
}
