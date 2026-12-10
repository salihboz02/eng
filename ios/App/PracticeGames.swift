import AVFoundation
import SwiftUI
import UIKit

// Pratik sekmesinin yeni oyunları: Doğru mu yanlış mı, Dikte, Kelime yağmuru, Hafıza kartları.
// Sorular `PracticeBuilder` (Practice.swift) ile hazırlanır; oturum `PracticeSessionView` (PracticeView.swift).

// MARK: - Ortak parçalar

extension View {
    /// iOS 26'da Liquid Glass, öncesinde ince malzeme (çip, rozet gibi küçük yüzeyler için).
    @ViewBuilder
    func practiceGlass<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        if #available(iOS 26, *) {
            self.glassEffect(interactive ? Glass.regular.interactive() : Glass.regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }
}

/// Art arda doğru sayısı (3 ve üstünde görünür).
struct ComboChip: View {
    let combo: Int

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "flame.fill")
            Text(verbatim: "×\(combo)")
                .monospacedDigit()
        }
        .font(.subheadline.weight(.heavy))
        .foregroundStyle(Glow.flame)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .practiceGlass(Capsule())
        .opacity(combo >= 3 ? 1 : 0)
        .scaleEffect(combo >= 3 ? 1 : 0.6)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: combo)
        .accessibilityHidden(combo < 3)
    }
}

// MARK: - Doğru mu, yanlış mı?

/// Süreli oyun: kelime ve bir anlam; anlam doğru mu? Sağa kaydır ya da ✓ doğru, sola ya da ✗ yanlış.
/// Süre (`limit`) bitince ya da kartlar tükenince tur biter; toplam, cevaplanan kart sayısıdır.
struct TrueFalseGame: View {
    let items: [TrueFalseItem]
    let limit: Int
    let onFinish: (PracticeOutcome) -> Void
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var index = 0
    @State private var correct = 0
    @State private var answered = 0
    @State private var combo = 0
    @State private var missed: [Word] = []
    @State private var startedAt = Date()
    @State private var endsAt = Date().addingTimeInterval(60)
    @State private var finished = false
    @State private var drag: CGSize = .zero
    /// Son cevabın rengi kısa süre kartın çevresinde görünür.
    @State private var flash: Bool?
    /// Son yanlış cevaplanan kart: doğru anlamı kartın altında gösterilir.
    @State private var lastWrong: TrueFalseItem?
    @State private var tick = 0
    @State private var lastRight = false

    private var item: TrueFalseItem { items[min(index, items.count - 1)] }
    /// Oyunun süresi (saniye): VoiceOver açıkken kartı dinleyip karar vermek uzun sürer, 2 katı.
    private var duration: Int { voiceOver ? limit * 2 : limit }
    private let green = Color(red: 0.18, green: 0.72, blue: 0.42)
    private let red = Color(red: 0.92, green: 0.30, blue: 0.32)

    var body: some View {
        VStack(spacing: 18) {
            header
            Spacer(minLength: 0)
            card
                .id(index)
                .transition(reduceMotion
                            ? AnyTransition.opacity
                            : AnyTransition.asymmetric(insertion: .scale(scale: 0.92).combined(with: .opacity),
                                                       removal: .opacity))
            correction
            Spacer(minLength: 0)
            buttons
        }
        .padding(20)
        .haptic(trigger: tick) { _, _ in lastRight ? HapticEvent.success : HapticEvent.error }
        .onAppear {
            guard answered == 0 else { return }
            startedAt = Date()
            endsAt = startedAt.addingTimeInterval(TimeInterval(duration))
        }
        .task {
            try? await Task.sleep(nanoseconds: UInt64(duration) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Label {
                    Text(timerInterval: startedAt...endsAt, countsDown: true)
                        .monospacedDigit()
                } icon: {
                    Image(systemName: "timer")
                }
                .font(.headline)
                Spacer(minLength: 0)
                ComboChip(combo: combo)
                Label("\(correct)", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(green)
                    .accessibilityLabel("\(correct) doğru")
            }
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let left = max(0, endsAt.timeIntervalSince(context.date))
                let fraction = left / Double(max(duration, 1))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(left < 10 ? AnyShapeStyle(red) : AnyShapeStyle(PracticeMode.trueFalse.gradient))
                            .frame(width: geo.size.width * fraction)
                            .animation(.linear(duration: 0.25), value: fraction)
                    }
                }
                .frame(height: 8)
            }
            .accessibilityHidden(true)
        }
    }

    private var card: some View {
        let swipe = Double(drag.width)
        return VStack(spacing: 14) {
            Text(item.word.text)
                .font(.system(size: 38, weight: .bold, design: .serif))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
            if let reading = item.word.readingLine {
                Text(reading)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            Image(systemName: "equal")
                .font(.title2.weight(.heavy))
                .foregroundStyle(.tertiary)
            Text(item.shown)
                .font(.system(size: 26, weight: .semibold))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
        }
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: 250)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            // Kaydırırken yönün rengi, cevaptan sonra sonucun rengi.
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(borderColor(swipe: swipe), lineWidth: 3)
        }
        .overlay(alignment: .topLeading) {
            stamp("checkmark", color: green).opacity(min(1, max(0, swipe / 90)))
        }
        .overlay(alignment: .topTrailing) {
            stamp("xmark", color: red).opacity(min(1, max(0, -swipe / 90)))
        }
        .shadow(color: .black.opacity(0.10), radius: 18, y: 10)
        .offset(x: drag.width, y: 0)
        .rotationEffect(.degrees(reduceMotion ? 0 : swipe / 22))
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in drag = value.translation }
                .onEnded { value in
                    if value.translation.width > 100 {
                        answer(true)
                    } else if value.translation.width < -100 {
                        answer(false)
                    } else {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { drag = .zero }
                    }
                }
        )
        .accessibilityElement(children: .combine)
        .accessibilityHint("Anlam doğruysa sağa, yanlışsa sola kaydır")
        .accessibilityAction(named: "Evet, doğru") { answer(true) }
        .accessibilityAction(named: "Hayır, yanlış") { answer(false) }
    }

    private func stamp(_ symbol: String, color: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 22, weight: .heavy))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(color, in: Circle())
            .padding(14)
            .accessibilityHidden(true)
    }

    private func borderColor(swipe: Double) -> Color {
        if let flash { return flash ? green : red }
        if swipe > 20 { return green.opacity(min(1, swipe / 120)) }
        if swipe < -20 { return red.opacity(min(1, -swipe / 120)) }
        return Color.primary.opacity(0.06)
    }

    /// Yanlış cevaptan sonra kelimenin gerçek anlamı (yer hep ayrılır, düzen zıplamasın).
    private var correction: some View {
        Group {
            if let lastWrong {
                Text(verbatim: "\(lastWrong.word.text) = \(lastWrong.word.shortMeaning)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(red)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            } else {
                Text(verbatim: " ")
                    .font(.subheadline)
            }
        }
        .frame(minHeight: 40)
    }

    private var buttons: some View {
        HStack(spacing: 14) {
            answerButton(false)
            answerButton(true)
        }
    }

    private func answerButton(_ value: Bool) -> some View {
        Button { answer(value) } label: {
            VStack(spacing: 4) {
                Image(systemName: value ? "checkmark" : "xmark")
                    .font(.system(size: 26, weight: .heavy))
                Text(value ? "Evet, doğru" : "Hayır, yanlış")
                    .font(.subheadline.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 76)
            .background(value ? green : red, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: (value ? green : red).opacity(0.35), radius: 10, y: 5)
        }
        .buttonStyle(PressScaleStyle())
        .disabled(finished)
    }

    private func answer(_ saysTrue: Bool) {
        guard !finished, Date() < endsAt, index < items.count else { return }
        let current = item
        let right = saysTrue == current.isTrue
        answered += 1
        lastRight = right
        tick += 1
        if right {
            correct += 1
            combo += 1
            lastWrong = nil
        } else {
            combo = 0
            lastWrong = current
            if !missed.contains(where: { $0.id == current.word.id }) {
                missed.append(current.word)
                model.missed(current.word)
            }
        }
        flash = right
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .snappy(duration: 0.25)) {
            drag = .zero
            index += 1
        }
        if index >= items.count {
            finish()
            return
        }
        let stamp = answered
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            if answered == stamp { flash = nil }
        }
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        let seconds = min(duration, max(0, Int(Date().timeIntervalSince(startedAt).rounded())))
        onFinish(PracticeOutcome(correct: correct, total: answered, missed: missed, seconds: seconds))
    }
}

/// Basınca hafifçe küçülen düğme (oyun düğmeleri ve kartlar).
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Dikte

/// Yavaş seslendirme (Dikte → "Yavaş"). AppModel.speak sabit hızda okur; burada yarı hızda.
final class SlowVoice {
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ text: String, language: Language) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language.voiceCode)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.55
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }
}

/// Kelime seslendirilir, kullanıcı yazar. İki deneme; ipucu ilk harfi ve uzunluğu gösterir; "Göster"
/// cevabı açar (bilinmedi sayılır). Aksan farkı doğru sayılır, doğru yazılış gösterilir.
struct DictationGame: View {
    let words: [Word]
    let onFinish: (PracticeOutcome) -> Void
    @EnvironmentObject private var model: AppModel
    @FocusState private var focused: Bool
    @State private var index = 0
    @State private var input = ""
    @State private var tries = 0
    @State private var phase = Phase.playing
    @State private var hint = false
    @State private var correct = 0
    @State private var missed: [Word] = []
    @State private var tick = 0
    @State private var lastRight = false
    @State private var shake: CGFloat = 0
    @State private var voice = SlowVoice()
    @State private var keyboardMissing = false
    @State private var gone = false

    private enum Phase: Equatable {
        case playing
        case solved(accents: Bool)
        case revealed
    }

    private var word: Word { words[min(index, words.count - 1)] }
    /// Yazılması beklenen biçim (Japoncada kana, artikelli dillerde artikelsiz).
    private var expected: String { PracticeBuilder.dictationAnswers(word).last ?? word.text }
    private let green = Color(red: 0.18, green: 0.68, blue: 0.40)

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                RoundHeader(index: index, total: words.count, correct: correct)
                listenPanel
                    .padding(.top, 8)
                VStack(spacing: 6) {
                    Text("Duyduğun kelimeyi yaz")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(word.meaning)
                        .font(.callout.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                }
                field
                status
                if keyboardMissing {
                    keyboardNote
                }
                controls
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.never)
        .haptic(trigger: tick) { _, _ in lastRight ? HapticEvent.success : HapticEvent.error }
        .onAppear {
            keyboardMissing = Self.needsKeyboard(for: words.first?.language ?? .en)
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard !gone else { return }
                play()
                focused = true
            }
        }
        .onDisappear {
            gone = true
            voice.stop()
        }
        .onChange(of: index) { play() }
    }

    private var listenPanel: some View {
        HStack(spacing: 18) {
            Button(action: play) {
                Image(systemName: "speaker.wave.3.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 104, height: 104)
                    .background(PracticeMode.dictation.gradient, in: Circle())
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityLabel("Tekrar dinle")
            Button {
                voice.speak(word.text, language: word.language)
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "tortoise.fill")
                        .font(.system(size: 20, weight: .semibold))
                    Text("Yavaş")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(.primary)
                .frame(width: 64, height: 64)
                .practiceGlass(Circle(), interactive: true)
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityLabel("Yavaş dinle")
        }
    }

    private var field: some View {
        TextField("Buraya yaz", text: $input)
            .font(.system(size: 28, weight: .bold, design: .rounded))
            .multilineTextAlignment(.center)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .submitLabel(.done)
            .focused($focused)
            .onSubmit {
                if phase == .playing { check() } else { advance() }
                focused = true
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 14)
            .foregroundStyle(phase == .playing ? Color.primary : Color.white)
            .background(fieldFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(focused && phase == .playing ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear),
                                  lineWidth: 2)
            }
            .modifier(Shake(amount: shake))
    }

    private var fieldFill: Color {
        switch phase {
        case .playing: return Color(.secondarySystemGroupedBackground)
        case .solved: return green
        case .revealed: return Color(red: 0.95, green: 0.55, blue: 0.20)
        }
    }

    @ViewBuilder
    private var status: some View {
        switch phase {
        case .playing:
            if hint {
                let detail = hintText
                Text("İpucu: \(detail)")
                    .font(.headline.monospaced())
                    .foregroundStyle(.secondary)
            } else if tries == 1 {
                Text("Tam değil, bir kez daha dene")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
            }
        case .solved(let accents):
            VStack(spacing: 4) {
                Label("Doğru", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .foregroundStyle(green)
                if accents {
                    Text("Aksanlara dikkat")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(expected)
                        .font(.system(.title3, design: .serif).weight(.bold))
                }
            }
        case .revealed:
            VStack(spacing: 4) {
                Text(expected)
                    .font(.system(.title2, design: .serif).weight(.bold))
                if expected != word.text {
                    Text(word.text)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text("Tekrar kutusuna eklendi")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// İlk harf ve kalan harfler için boşluklar ("c _ _ _").
    private var hintText: String {
        let letters = Array(expected)
        guard let first = letters.first else { return "" }
        return ([String(first)] + Array(repeating: "_", count: max(0, letters.count - 1))).joined(separator: " ")
    }

    private var keyboardNote: some View {
        let language = word.language
        return Label {
            Text("\(language.nameInSentence) yazmak için klavye gerekli: Ayarlar → Genel → Klavye → Klavyeler → Yeni Klavye Ekle")
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "keyboard")
        }
        .foregroundStyle(.secondary)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var controls: some View {
        HStack(spacing: 10) {
            if phase == .playing {
                Button {
                    hint = true
                } label: {
                    Label("İpucu", systemImage: "lightbulb")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(hint)
                Button(action: reveal) {
                    Label("Göster", systemImage: "eye")
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                Button(action: check) {
                    Text("Kontrol et")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.accent)
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty)
            } else {
                Button(action: advance) {
                    Text(index + 1 < words.count ? "Devam" : "Sonuçları gör")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.accent)
            }
        }
        .controlSize(.large)
    }

    private func play() {
        voice.stop()
        model.speak(word.text, language: word.language)
    }

    private func check() {
        let typed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard phase == .playing, !typed.isEmpty else { return }
        let verdict = PracticeBuilder.dictationMatch(typed, word)
        if verdict.isCorrect {
            phase = .solved(accents: verdict == .accentsOff)
            correct += 1
            lastRight = true
            tick += 1
            let current = index
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                if !gone && index == current && phase != .playing && phase != .revealed { advance() }
            }
        } else {
            tries += 1
            lastRight = false
            tick += 1
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
            if tries >= 2 {
                reveal()
            } else {
                input = ""
            }
        }
    }

    private func reveal() {
        guard phase == .playing else { return }
        phase = .revealed
        missed.append(word)
        model.missed(word)
        play()
    }

    private func advance() {
        guard phase != .playing else { return }
        if index + 1 < words.count {
            input = ""
            tries = 0
            hint = false
            phase = .playing
            index += 1
            focused = true
        } else {
            focused = false
            onFinish(PracticeOutcome(correct: correct, total: words.count, missed: missed))
        }
    }

    /// Japonca ve Korece kana/hangul klavyesi ister; ekli değilse yol gösterilir. Latin alfabeli
    /// dillerde aksan farkı doğru sayıldığı için her Latin klavye yeter.
    private static func needsKeyboard(for language: Language) -> Bool {
        guard language == .ja || language == .ko else { return false }
        let modes = UITextInputMode.activeInputModes.compactMap { $0.primaryLanguage }
        return !modes.contains { $0.hasPrefix(language.rawValue) }
    }
}

// MARK: - Kelime yağmuru

/// Kelime üstte; anlamlar şeritlerde düşer. Doğrusu yere düşmeden yakalanmalı; her soruda hız artar.
/// Hareketi Azalt ya da VoiceOver açıkken şıklar sabit durur, üstte geri sayım çubuğu (VoiceOver'da süre uzun).
struct RainGame: View {
    let questions: [ChoiceQuestion]
    let onFinish: (PracticeOutcome) -> Void
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var index = 0
    @State private var startedAt = Date()
    @State private var delays: [Double] = []
    @State private var result: Resolution?
    @State private var resolvedAt: Date?
    @State private var correct = 0
    @State private var combo = 0
    @State private var missed: [Word] = []
    @State private var tick = 0
    @State private var lastRight = false
    @State private var gone = false

    private enum Resolution: Equatable {
        case caught
        case wrong(Int)
        case dropped
    }

    private var question: ChoiceQuestion { questions[min(index, questions.count - 1)] }
    private var staticMode: Bool { reduceMotion || voiceOver }
    private let green = Color(red: 0.18, green: 0.70, blue: 0.42)
    private let red = Color(red: 0.92, green: 0.30, blue: 0.32)

    /// Bir şıkkın düşme süresi: 6,8 sn'den başlar, her soruda kısalır (en az 3,4 sn).
    private var fallDuration: Double {
        let base = max(3.4, 6.8 - 0.38 * Double(index))
        return voiceOver ? base * 2 + 4 : base
    }

    /// Sorunun süresi: doğru şık yere değdiği an (sabit görünümde geri sayımın sonu).
    private var deadline: Double { deadline(for: delays) }

    private func deadline(for delays: [Double]) -> Double {
        if staticMode { return fallDuration + 1.5 }
        let delay = delays.indices.contains(question.answer) ? delays[question.answer] : 0
        return delay + fallDuration
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                RoundHeader(index: index, total: questions.count, correct: correct)
                ComboChip(combo: combo)
            }
            prompt
            if staticMode {
                staticOptions
            } else {
                arena
            }
        }
        .padding(20)
        .haptic(trigger: tick) { _, _ in lastRight ? HapticEvent.success : HapticEvent.error }
        .task(id: index) {
            let wait = begin()
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard !Task.isCancelled, result == nil else { return }
            resolve(.dropped)
        }
        .onDisappear { gone = true }
    }

    private var prompt: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Anlamı yere düşmeden yakala")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(question.word.text)
                    .font(.system(size: 32, weight: .bold, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if let reading = question.word.readingLine {
                    Text(reading)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            SpeakButton(word: question.word)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    // Hareketli görünüm: şıklar şeritlerde düşer; TimelineView yalnızca çizer, süre `.task` ile tutulur.
    private var arena: some View {
        GeometryReader { geo in
            let size = geo.size
            TimelineView(.animation(minimumInterval: nil, paused: result != nil)) { context in
                let now = resolvedAt ?? context.date
                let t = now.timeIntervalSince(startedAt)
                ZStack {
                    sky
                    ground(size: size)
                    ForEach(Array(question.options.enumerated()), id: \.offset) { i, option in
                        drop(option, i: i, t: t, size: size)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .id(index)
    }

    private var sky: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.36, green: 0.78, blue: 0.98).opacity(0.28),
                                    Color(red: 0.20, green: 0.36, blue: 0.80).opacity(0.10)],
                           startPoint: .top, endPoint: .bottom)
            HStack(spacing: 40) {
                Image(systemName: "cloud.fill")
                Image(systemName: "cloud.fill").font(.system(size: 22))
                Image(systemName: "cloud.fill")
            }
            .font(.system(size: 30))
            .foregroundStyle(Color.white.opacity(0.7))
            .padding(.top, 6)
            .accessibilityHidden(true)
        }
    }

    private func ground(size: CGSize) -> some View {
        let lost = result == .dropped
        return Capsule()
            .fill(lost ? AnyShapeStyle(red.opacity(0.85)) : AnyShapeStyle(LinearGradient(
                colors: [Color(red: 0.30, green: 0.80, blue: 0.50), Color(red: 0.10, green: 0.55, blue: 0.45)],
                startPoint: .leading, endPoint: .trailing)))
            .frame(width: size.width - 16, height: 10)
            .position(x: size.width / 2, y: groundY(size) + 5)
            .accessibilityHidden(true)
    }

    private func groundY(_ size: CGSize) -> CGFloat { size.height - 18 }

    private func drop(_ option: String, i: Int, t: Double, size: CGSize) -> some View {
        let lanes = max(question.options.count, 1)
        let laneWidth = size.width / CGFloat(lanes)
        let width = laneWidth - 8
        let height: CGFloat = 70
        let delay = delays.indices.contains(i) ? delays[i] : 0
        let progress = min(1, max(0, (t - delay) / fallDuration))
        let y = -height / 2 + CGFloat(progress) * groundY(size)
        let x = laneWidth * (CGFloat(i) + 0.5)
        let state = dropState(i)
        return Button { tap(i) } label: {
            Text(option)
                .font(.subheadline.weight(.bold))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.6)
                .foregroundStyle(state == .idle || state == .dimmed ? Color.primary : Color.white)
                .padding(6)
                .frame(width: width, height: height)
                .background(dropFill(state), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(state == .idle ? 0.6 : 0), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                .scaleEffect(state == .right && result == .caught ? 1.12 : 1)
                .opacity(state == .dimmed ? 0.35 : 1)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(result == nil)
        .position(x: x, y: y)
        .accessibilityValue(state == .right ? Text("Doğru cevap")
                            : state == .wrong ? Text("Yanlış") : Text(verbatim: ""))
    }

    private func dropState(_ i: Int) -> OptionButton.Mark {
        guard let result else { return .idle }
        if i == question.answer { return .right }
        if case .wrong(let picked) = result, picked == i { return .wrong }
        return .dimmed
    }

    private func dropFill(_ state: OptionButton.Mark) -> AnyShapeStyle {
        switch state {
        case .right: return AnyShapeStyle(result == .dropped ? Color.orange : green)
        case .wrong: return AnyShapeStyle(red)
        default: return AnyShapeStyle(Color(.secondarySystemGroupedBackground))
        }
    }

    // Sabit görünüm (Hareketi Azalt / VoiceOver): şıklar alt alta, üstte geri sayım çubuğu.
    private var staticOptions: some View {
        VStack(spacing: 10) {
            countdown
            ForEach(Array(question.options.enumerated()), id: \.offset) { i, option in
                OptionButton(text: option, mark: dropState(i)) { tap(i) }
            }
            if result == .dropped {
                Text("Süre doldu")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var countdown: some View {
        if result == nil {
            TimelineView(.periodic(from: .now, by: 0.2)) { context in
                let fraction = max(0, 1 - context.date.timeIntervalSince(startedAt) / max(deadline, 0.1))
                bar(fraction)
            }
        } else {
            bar(0)
        }
    }

    private func bar(_ fraction: Double) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(PracticeMode.rain.gradient)
                    .frame(width: geo.size.width * fraction)
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }

    /// Soruyu başlatır; sorunun süresini (saniye) döner.
    private func begin() -> Double {
        startedAt = Date()
        result = nil
        resolvedAt = nil
        // Şıklar aynı anda değil, kademeli düşer; sıra her soruda karışır.
        let staggered = (0..<question.options.count).map { Double($0) * 0.45 }.shuffled()
        delays = staggered
        return deadline(for: staggered)
    }

    private func tap(_ i: Int) {
        guard result == nil else { return }
        resolve(i == question.answer ? .caught : .wrong(i))
    }

    private func resolve(_ resolution: Resolution) {
        guard result == nil else { return }
        resolvedAt = Date()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { result = resolution }
        let right = resolution == .caught
        lastRight = right
        tick += 1
        if right {
            correct += 1
            combo += 1
        } else {
            combo = 0
            missed.append(question.word)
            model.missed(question.word)
        }
        let current = index
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: right ? 700_000_000 : 1_600_000_000)
            guard !gone, index == current else { return }
            advance()
        }
    }

    private func advance() {
        if index + 1 < questions.count {
            index += 1
        } else {
            onFinish(PracticeOutcome(correct: correct, total: questions.count, missed: missed))
        }
    }
}

// MARK: - Hafıza kartları

/// Kapalı kartlarda kelime ve anlam çiftleri (3 sütun). Eşleşmeyen çift 0,8 sn sonra kapanır.
/// Daha önce görülmüş bir kartı iki kez yanlış eşleştirilen kelime tekrar kutusuna girer.
struct MemoryGame: View {
    let words: [Word]
    let onFinish: (PracticeOutcome) -> Void
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cards: [MemoryCard] = []
    @State private var previewing = true
    @State private var faceUp: [Int] = []
    @State private var matched: Set<String> = []
    @State private var seen: Set<Int> = []
    @State private var slips: [String: Int] = [:]
    @State private var moves = 0
    @State private var busy = false
    @State private var finished = false
    @State private var start = Date()
    @State private var tick = 0
    @State private var lastRight = false
    @State private var gone = false

    struct MemoryCard: Identifiable {
        let id: Int
        let wordID: String
        let text: String
        let isWord: Bool
    }

    private let columns = 3
    private let spacing: CGFloat = 10

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label {
                    Group {
                        if previewing {
                            Text(verbatim: "0:00")
                        } else {
                            Text(start, style: .timer)
                        }
                    }
                    .monospacedDigit()
                } icon: {
                    Image(systemName: "stopwatch")
                }
                Spacer()
                let count = moves
                Text("\(count) hamle")
                    .monospacedDigit()
                Text(verbatim: "·")
                    .foregroundStyle(.tertiary)
                Text("\(matched.count)/\(words.count) eşleşti")
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            Text("Bir kelime kartı, bir anlam kartı çevir")
                .font(.footnote)
                .foregroundStyle(.secondary)
            GeometryReader { geo in
                let rows = max(1, Int((Double(cards.count) / Double(columns)).rounded(.up)))
                let height = min(140, (geo.size.height - spacing * CGFloat(rows - 1)) / CGFloat(rows))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns),
                          spacing: spacing) {
                    ForEach(cards) { card in
                        cardButton(card, height: max(64, height))
                    }
                }
            }
        }
        .padding(20)
        .haptic(trigger: tick) { _, _ in lastRight ? HapticEvent.success : HapticEvent.error }
        .task {
            guard previewing else { return }
            if cards.isEmpty {
                let pairs = words.flatMap { word in
                    [(word.id, word.text, true), (word.id, word.shortMeaning, false)]
                }.shuffled()
                cards = pairs.enumerated().map { MemoryCard(id: $0.offset, wordID: $0.element.0,
                                                            text: $0.element.1, isWord: $0.element.2) }
            }
            do {
                try await Task.sleep(for: .seconds(3))
                try Task.checkCancellation()
            } catch {
                return
            }
            start = Date()
            withAnimation(flip) { previewing = false }
        }
        .onDisappear { gone = true }
    }

    private func isUp(_ card: MemoryCard) -> Bool {
        previewing || faceUp.contains(card.id) || matched.contains(card.wordID)
    }

    private func cardButton(_ card: MemoryCard, height: CGFloat) -> some View {
        let up = isUp(card)
        let done = matched.contains(card.wordID)
        return Button { tap(card) } label: {
            ZStack {
                cardBack
                    .modifier(FlipFace(angle: up ? -180 : 0, flat: reduceMotion))
                cardFront(card, done: done)
                    .modifier(FlipFace(angle: up ? 0 : 180, flat: reduceMotion))
            }
            .frame(height: height)
            .scaleEffect(done ? 0.95 : 1)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!(up || busy || finished))
        .accessibilityLabel(up ? card.text : String(localized: "Kapalı kart"))
        .accessibilityValue(done ? String(localized: "Eşleşti") : "")
    }

    private var cardBack: some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            .fill(PracticeMode.memory.gradient)
            .overlay {
                Image(systemName: "sparkles")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.85))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.35), lineWidth: 1.5)
                    .padding(5)
            }
            .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
    }

    private func cardFront(_ card: MemoryCard, done: Bool) -> some View {
        let green = Color(red: 0.18, green: 0.68, blue: 0.40)
        return Text(card.text)
            .font(card.isWord ? Font.system(.body, design: .serif).weight(.bold) : Font.footnote.weight(.semibold))
            .multilineTextAlignment(.center)
            .lineLimit(4)
            .minimumScaleFactor(0.6)
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(card.isWord ? Color(.secondarySystemGroupedBackground) : Color(.tertiarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(done ? AnyShapeStyle(green) : AnyShapeStyle(PracticeMode.memory.gradient),
                                  lineWidth: done ? 3 : 1.5)
            }
            .overlay(alignment: .topTrailing) {
                if done {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(green)
                        .padding(5)
                }
            }
            .shadow(color: .black.opacity(0.08), radius: 5, y: 2)
    }

    private var flip: Animation {
        reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.45, dampingFraction: 0.8)
    }

    private func tap(_ card: MemoryCard) {
        guard !busy, !finished, !isUp(card) else { return }
        withAnimation(flip) { faceUp.append(card.id) }
        guard faceUp.count == 2 else { return }
        moves += 1
        let pair = faceUp.compactMap { id in cards.first { $0.id == id } }
        guard pair.count == 2 else { return }
        if pair[0].wordID == pair[1].wordID {
            lastRight = true
            tick += 1
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                matched.insert(pair[0].wordID)
                faceUp = []
            }
            seen.formUnion(pair.map(\.id))
            if let word = words.first(where: { $0.id == pair[0].wordID }) {
                model.speak(word.text, language: word.language)
            }
            if matched.count == words.count { finish() }
        } else {
            lastRight = false
            tick += 1
            // Eşinin yeri daha önce görülmüşken yanlış eşleşen kelime için bir kayma sayılır
            // (eşi hiç görülmemişse kullanıcı yeri bilemezdi; ceza yok).
            for card in pair where cards.contains(where: {
                $0.wordID == card.wordID && $0.id != card.id && seen.contains($0.id)
            }) {
                slips[card.wordID, default: 0] += 1
            }
            seen.formUnion(pair.map(\.id))
            busy = true
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 800_000_000)
                withAnimation(flip) { faceUp = [] }
                busy = false
            }
        }
    }

    private func finish() {
        finished = true
        let seconds = Int(Date().timeIntervalSince(start))
        // Tekrar kutusuna yalnız iki kez kayan kelime girer (tek kayma çoğu zaman yer unutmaktır);
        // ama puanda kayması olan kelime doğru sayılmaz: tam puan (ve "Kusursuz" rozeti) yalnız
        // hiç kaymadan bitirilen turda.
        let missedWords = words.filter { (slips[$0.id] ?? 0) >= 2 }
        missedWords.forEach { model.missed($0) }
        let clean = words.filter { (slips[$0.id] ?? 0) == 0 }.count
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !gone else { return }
            onFinish(PracticeOutcome(correct: clean, total: words.count,
                                     missed: missedWords, seconds: seconds))
        }
    }
}

/// Kartın bir yüzü: açı 90°'yi geçince yüz gizlenir (öbür yüz görünür). `flat`: döndürme yok (Hareketi Azalt).
private struct FlipFace: ViewModifier, Animatable {
    var angle: Double
    let flat: Bool

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View {
        content
            .opacity(abs(angle) < 90 ? 1 : 0)
            .rotation3DEffect(.degrees(flat ? 0 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .accessibilityHidden(abs(angle) >= 90)
    }
}
