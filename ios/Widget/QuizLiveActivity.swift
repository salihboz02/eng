import ActivityKit
import WidgetKit
import SwiftUI
import AppIntents

/// "Günün sorusu" Live Activity'si: kilit ekranında ve Dinamik Ada'da iki şıklı kelime testi.
/// Şıklar AnswerQuizIntent düğmeleri (uygulama açılmadan cevaplanır). Cevaplanınca doğru şık
/// yeşil ✓, yanlış seçildiyse seçilen kırmızı ✗; düğmeler pasifleşir. Başlatan: App/LiveQuiz.swift.
struct QuizLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: QuizActivityAttributes.self) { context in
            QuizLockScreenView(context: context)
                .activityBackgroundTint(Brand.plateDeep.opacity(0.92))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text(verbatim: context.attributes.sticker)
                        .font(.title2)
                        .padding(.leading, 4)
                        .accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LidaMark(size: 20, color: Glow.gold)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    QuizPromptView(state: context.state, compact: true)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    QuizOptionButtons(state: context.state, activityID: context.activityID)
                        .padding(.top, 4)
                }
            } compactLeading: {
                Text(verbatim: context.attributes.sticker)
                    .accessibilityHidden(true)
            } compactTrailing: {
                if let answered = context.state.answered {
                    QuizMark(correct: answered == context.state.correctIndex)
                } else {
                    Text(context.state.prompt)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .frame(maxWidth: 64)
                        .foregroundStyle(Glow.gold)
                }
            } minimal: {
                if let answered = context.state.answered {
                    QuizMark(correct: answered == context.state.correctIndex)
                } else {
                    Text(verbatim: "?")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Glow.gold)
                }
            }
            .keylineTint(Glow.pink)
        }
    }
}

// MARK: - Görünümler

/// Kilit ekranı (Ada'sız iPhone'da afiş olarak da görünür): başlık, kelime, okunuş ve iki şık.
private struct QuizLockScreenView: View {
    let context: ActivityViewContext<QuizActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(verbatim: context.attributes.sticker)
                    .accessibilityHidden(true)
                Text("Günün sorusu")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Glow.gold)
                Spacer(minLength: 0)
                LidaMark(size: 16, color: .white.opacity(0.7))
            }
            QuizPromptView(state: context.state, compact: false)
            QuizOptionButtons(state: context.state, activityID: context.activityID)
        }
        .padding(16)
        .foregroundStyle(.white)
    }
}

/// Kelime, okunuş ve "ne demek?" ya da cevaptan sonra sonuç.
private struct QuizPromptView: View {
    let state: QuizActivityAttributes.ContentState
    let compact: Bool

    var body: some View {
        VStack(alignment: compact ? .center : .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(state.prompt)
                    .font(compact ? .headline : .title2.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let reading = state.reading {
                    Text(reading)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
            }
            Group {
                if state.answered == nil {
                    Text("ne demek?")
                } else if state.isCorrect {
                    Text("Doğru!")
                } else {
                    Text("Olmadı, doğrusu yeşil olan")
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(state.answered == nil ? Color.white.opacity(0.7)
                             : (state.isCorrect ? Color.green : Color.orange))
            .lineLimit(1)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: compact ? .center : .leading)
    }
}

/// İki şık düğmesi. Cevaptan sonra pasif; doğru yeşil ✓, seçilen yanlış kırmızı ✗.
private struct QuizOptionButtons: View {
    let state: QuizActivityAttributes.ContentState
    let activityID: String

    var body: some View {
        HStack(spacing: 8) {
            ForEach(state.options.indices, id: \.self) { index in
                Button(intent: AnswerQuizIntent(choice: index, activityID: activityID)) {
                    label(index)
                }
                .buttonStyle(.plain)
                .disabled(state.answered != nil)
            }
        }
    }

    private func label(_ index: Int) -> some View {
        let answered = state.answered != nil
        let isCorrect = index == state.correctIndex
        let isChosen = index == state.answered
        let fill: Color = !answered ? Color.white.opacity(0.16)
            : isCorrect ? Color.green.opacity(0.85)
            : isChosen ? Color.red.opacity(0.8)
            : Color.white.opacity(0.08)
        return HStack(spacing: 4) {
            if answered && isCorrect {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.heavy))
            } else if isChosen {
                Image(systemName: "xmark")
                    .font(.caption.weight(.heavy))
            }
            Text(state.options[index])
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white.opacity(answered && !isCorrect && !isChosen ? 0.55 : 1))
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            if !answered {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Glow.gradient.opacity(0.7), lineWidth: 1)
            }
        }
    }
}

/// Küçük Ada görünümünde sonuç işareti.
private struct QuizMark: View {
    let correct: Bool

    var body: some View {
        Image(systemName: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
            .foregroundStyle(correct ? Color.green : Color.red)
    }
}
