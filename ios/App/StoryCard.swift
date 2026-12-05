import SwiftUI

/// Instagram hikayesi / WhatsApp durumu boyutunda (1080×1920) kelime kartı.
struct StoryCard: View {
    let word: Word
    let theme: WordTheme

    var body: some View {
        ZStack {
            ThemedBackground(theme: theme, topic: word.topic, symbolSize: 300)
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 6) {
                    Image(systemName: word.topic.symbol)
                    Text(word.topic.title.uppercased())
                        .tracking(1.2)
                }
                .font(.system(size: 13, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.white.opacity(0.18), in: Capsule())

                Spacer(minLength: 0)

                Text("Bugünün kelimesi")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                Text(word.text)
                    .font(.system(size: 64, weight: .heavy, design: .serif))
                    .lineLimit(2)
                    .minimumScaleFactor(0.4)
                Text("\(word.posLabel) · \(word.level.cefr)")
                    .font(.system(size: 17).italic())
                    .foregroundStyle(.white.opacity(0.75))
                Capsule()
                    .fill(.white.opacity(0.4))
                    .frame(width: 56, height: 4)
                Text(word.meaning)
                    .font(.system(size: 30, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if !word.example.isEmpty {
                    Text("“\(word.example)”")
                        .font(.system(size: 21, design: .serif))
                        .italic()
                        .foregroundStyle(.white.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                HStack(spacing: 10) {
                    Text("Aa")
                        .font(.system(size: 17, weight: .bold, design: .serif))
                        .frame(width: 34, height: 34)
                        .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    Text("eng · her gün yeni bir kelime")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 36)
            .padding(.vertical, 64)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(width: 360, height: 640)
    }

    /// Kartı paylaşılabilir görsele çevirir (3x → 1080×1920).
    @MainActor
    static func render(word: Word, theme: WordTheme) -> Image? {
        let renderer = ImageRenderer(content: StoryCard(word: word, theme: theme))
        renderer.scale = 3
        guard let image = renderer.uiImage else { return nil }
        return Image(uiImage: image)
    }
}
