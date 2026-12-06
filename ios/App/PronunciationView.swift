import SwiftUI
import Speech
import AVFoundation

/// Kelimeyi dinler, telefonda (internetsiz) yazıya çevirir ve hedef kelimeye benzerliğini puanlar.
final class SpeechCoach: ObservableObject {
    enum Phase: Equatable {
        case idle
        case listening
        case result(heard: String, score: Int)
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var live = ""

    private let language: Language
    private let recognizer: SFSpeechRecognizer?
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var timer: DispatchWorkItem?
    /// Kabul edilen söyleyişler: kelimenin kendisi, artikelsiz hali, Japoncada kana okunuşu.
    private var targets: [String] = []
    private var bestScore = 0
    private var bestHeard = ""

    init(language: Language = .en) {
        self.language = language
        recognizer = SFSpeechRecognizer(locale: language.locale)
    }

    var isListening: Bool { phase == .listening }

    func start(word: Word) {
        targets = Self.accepted(for: word)
        SFSpeechRecognizer.requestAuthorization { status in
            guard status == .authorized else {
                DispatchQueue.main.async { self.phase = .failed(Self.permissionMessage) }
                return
            }
            AVAudioApplication.requestRecordPermission { granted in
                DispatchQueue.main.async {
                    guard granted else {
                        self.phase = .failed(Self.permissionMessage)
                        return
                    }
                    self.begin()
                }
            }
        }
    }

    /// Dinlemeyi bitir ve sonucu göster.
    func finish() {
        guard phase == .listening else { return }
        stopAudio()
        if bestHeard.isEmpty {
            phase = .failed(String(localized: "Bir şey duyamadım. Telefonu biraz yaklaştırıp tekrar dene."))
        } else {
            phase = .result(heard: bestHeard, score: bestScore)
        }
    }

    /// Sonucu göstermeden durdur.
    func cancel() {
        stopAudio()
        phase = .idle
    }

    private static let permissionMessage =
        String(localized: "Mikrofon ve konuşma tanıma izni gerekli. Ayarlar → Polyglow'dan açabilirsin.")

    private func begin() {
        guard let recognizer, recognizer.isAvailable else {
            phase = .failed(String(localized: "Konuşma tanıma şu an kullanılamıyor."))
            return
        }
        stopAudio()
        bestScore = 0
        bestHeard = ""
        live = ""

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement,
                                    options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            request.contextualStrings = targets
            if recognizer.supportsOnDeviceRecognition {
                request.requiresOnDeviceRecognition = true
            }
            self.request = request

            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            engine.prepare()
            try engine.start()

            phase = .listening
            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let texts = result?.transcriptions.map { $0.formattedString } ?? []
                let isFinal = result?.isFinal ?? false
                let failed = error != nil
                DispatchQueue.main.async {
                    self?.handle(texts: texts, isFinal: isFinal, failed: failed)
                }
            }

            let item = DispatchWorkItem { [weak self] in self?.finish() }
            timer = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: item)
        } catch {
            stopAudio()
            phase = .failed(String(localized: "Mikrofon başlatılamadı."))
        }
    }

    private func handle(texts: [String], isFinal: Bool, failed: Bool) {
        guard phase == .listening else { return }
        if let first = texts.first { live = first }
        for text in texts {
            let score = targets.map { Self.score(heard: text, target: $0, substring: language == .ja) }.max() ?? 0
            if score > bestScore {
                bestScore = score
                bestHeard = text
            }
        }
        if bestScore >= 100 || isFinal || failed { finish() }
    }

    private func stopAudio() {
        timer?.cancel()
        timer = nil
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Puanlama

    /// Bir kelimenin kabul edilen söyleyişleri.
    static func accepted(for word: Word) -> [String] {
        var list = [word.text]
        let lowered = word.text.lowercased()
        for article in word.language.articles where lowered.hasPrefix(article) {
            list.append(String(word.text.dropFirst(article.count)))
        }
        if word.language == .ja, let kana = word.reading.components(separatedBy: "·").first {
            let trimmed = kana.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { list.append(trimmed) }
        }
        return list
    }

    /// 0–100: duyulan metnin hedef kelimeye (ya da kalıba) ne kadar benzediği.
    /// substring: boşluksuz yazılan dillerde (Japonca) cümlenin içinde geçmesi yeter.
    static func score(heard: String, target: String, substring: Bool = false) -> Int {
        let h = normalize(heard)
        let t = normalize(target)
        guard !h.isEmpty, !t.isEmpty else { return 0 }
        let words = h.split(separator: " ").map(String.init)
        if h == t || words.contains(t) || (t.contains(" ") && h.contains(t)) { return 100 }
        if substring && h.replacingOccurrences(of: " ", with: "").contains(t) { return 100 }

        // Duyulanın içinde hedef kadar kelimelik en benzer parçayı bul.
        let n = max(t.split(separator: " ").count, 1)
        var best = similarity(h, t)
        if words.count >= n {
            for i in 0...(words.count - n) {
                best = max(best, similarity(words[i..<(i + n)].joined(separator: " "), t))
            }
        }
        return Int((best * 100).rounded())
    }

    static func normalize(_ text: String) -> String {
        let lowered = text.lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
        let chars = lowered.unicodeScalars.map { scalar -> Character in
            CharacterSet.letters.contains(scalar) ? Character(scalar) : " "
        }
        return String(chars).split(separator: " ").joined(separator: " ")
    }

    /// Levenshtein uzaklığına dayalı benzerlik (0…1).
    static func similarity(_ a: String, _ b: String) -> Double {
        let x = Array(a), y = Array(b)
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        var previous = Array(0...y.count)
        for i in 1...x.count {
            var current = [i] + Array(repeating: 0, count: y.count)
            for j in 1...y.count {
                let cost = x[i - 1] == y[j - 1] ? 0 : 1
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
            }
            previous = current
        }
        return 1 - Double(previous[y.count]) / Double(max(x.count, y.count))
    }
}

/// Telaffuz koçu ekranı.
struct PronunciationView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var coach: SpeechCoach
    @State private var showPaywall = false
    let word: Word

    init(word: Word) {
        self.word = word
        _coach = StateObject(wrappedValue: SpeechCoach(language: word.language))
    }

    private var theme: WordTheme { model.settings.activeTheme }
    private var remaining: Int { model.remainingUses(.coach) }
    private var locked: Bool { remaining == 0 && !coach.isListening }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                VStack(spacing: 8) {
                    Text("Bu kelimeyi sesli söyle")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(word.text)
                        .font(.system(size: 44, weight: .bold, design: .serif))
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                        .multilineTextAlignment(.center)
                    if let reading = word.readingLine {
                        Text(reading)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    Text(word.meaning)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button {
                        coach.cancel()
                        model.speak(word.text, language: word.language)
                    } label: {
                        Label("Önce dinle", systemImage: "speaker.wave.2.fill")
                    }
                    .buttonStyle(.bordered)
                    .padding(.top, 6)
                }
                .padding(.top, 12)

                Spacer(minLength: 0)
                result
                Spacer(minLength: 0)

                micButton
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .navigationTitle("Telaffuz koçu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bitti") { dismiss() }
                }
            }
            .onDisappear { coach.cancel() }
            .onChange(of: coach.phase) { _, phase in
                // Ücretsiz hak, sonuç alınınca düşer (duyulamayan denemeler sayılmaz).
                if case .result(_, let score) = phase {
                    model.useFeature(.coach)
                    model.record(.coach(score))
                }
            }
            .overlay(alignment: .top) { ToastOverlay() }
            .sheet(isPresented: $showPaywall) {
                PaywallView(highlight: String(localized: "Bugünkü \(DailyUsage.freeLimit) ücretsiz deneme hakkın doldu"))
                    .environmentObject(premium)
            }
        }
    }

    private var hint: String {
        if coach.isListening { return String(localized: "Bitince dokun ya da bekle") }
        if premium.isActive { return String(localized: "Mikrofona dokun ve kelimeyi söyle") }
        if remaining == 0 { return String(localized: "Bugünkü ücretsiz denemeler bitti. Premium'la sınırsız.") }
        return String(localized: "Mikrofona dokun ve kelimeyi söyle · bugün \(remaining) ücretsiz deneme")
    }

    @ViewBuilder
    private var result: some View {
        switch coach.phase {
        case .idle:
            Image(systemName: "waveform")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(.secondary.opacity(0.4))
        case .listening:
            VStack(spacing: 12) {
                Image(systemName: "waveform")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(theme.gradient(for: word.topic))
                    .symbolEffect(.variableColor.iterative, isActive: true)
                Text(coach.live.isEmpty ? String(localized: "Dinliyorum…") : coach.live)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
        case .result(let heard, let score):
            VStack(spacing: 14) {
                ScoreRing(score: score, style: theme.gradient(for: word.topic))
                Text(verdict(score))
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                Text("Duyduğum: “\(heard)”")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .sensoryFeedback(score >= 90 ? .success : .warning, trigger: score)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.bubble")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var micButton: some View {
        Button {
            if coach.isListening {
                coach.finish()
            } else if locked {
                showPaywall = true
            } else {
                coach.start(word: word)
            }
        } label: {
            Image(systemName: coach.isListening ? "stop.fill" : locked ? "lock.fill" : "mic.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 92, height: 92)
                .background(theme.gradient(for: word.topic), in: Circle())
                .overlay(
                    Circle()
                        .stroke(.white.opacity(0.6), lineWidth: 2)
                        .padding(-6)
                        .opacity(coach.isListening ? 1 : 0)
                )
                .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(coach.isListening ? "Dinlemeyi bitir" : "Söylemeye başla")
    }

    private func verdict(_ score: Int) -> String {
        switch score {
        case 90...: return String(localized: "Mükemmel! 🎉")
        case 70..<90: return String(localized: "Çok yakın, bir kez daha!")
        default: return String(localized: "Tekrar dene. Önce dinlemek işe yarar.")
        }
    }
}

private struct ScoreRing: View {
    let score: Int
    let style: LinearGradient

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.secondary.opacity(0.15), lineWidth: 12)
            Circle()
                .trim(from: 0, to: CGFloat(score) / 100)
                .stroke(style, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)")
                .font(.system(size: 44, weight: .bold, design: .rounded))
        }
        .frame(width: 140, height: 140)
    }
}
