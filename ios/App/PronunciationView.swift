import SwiftUI
import Speech
import AVFoundation

/// Kelimeyi dinler, Apple'ın konuşma tanımasıyla yazıya çevirir ve hedef kelimeye benzerliğini puanlar.
/// O dilin modeli telefondaysa tanıma telefonda (internetsiz) yapılır; model yoksa ya da çalışmazsa
/// Apple'ın konuşma tanıma hizmetine düşülür (docs/GIZLILIK.md).
final class SpeechCoach: ObservableObject {
    enum Phase: Equatable {
        case idle
        /// İzinler soruluyor, mikrofon açılıyor.
        case preparing
        case listening
        /// Kayıt bitti; tanımanın son sonucu bekleniyor.
        case processing
        case result(heard: String, score: Int)
        case failed(String)
        /// Mikrofon ya da konuşma tanıma izni yok.
        case denied
    }

    @Published private(set) var phase: Phase = .idle
    /// Dinlerken o ana kadar duyulan.
    @Published private(set) var live = ""

    /// Hiç konuşulmazsa dinleme en çok bu kadar sürer (saniye).
    private static let maxListen: TimeInterval = 7
    /// Duyulan metin bu kadar süre değişmezse konuşma bitmiş sayılır.
    private static let silenceAfterSpeech: TimeInterval = 1.2
    /// Kayıt bitince tanımanın son sonucu en çok bu kadar beklenir.
    private static let finalWait: TimeInterval = 2.5

    static let permissionMessage =
        String(localized: "Mikrofon ve konuşma tanıma izni gerekli. Ayarlar → LIDA'dan açabilirsin.")
    private static let notHeardMessage =
        String(localized: "Bir şey duyamadım. Telefonu biraz yaklaştırıp tekrar dene.")
    private static let unavailableMessage =
        String(localized: "Konuşma tanıma şu an kullanılamıyor. İnternet bağlantını kontrol edip tekrar dene.")

    private let language: Language
    private let recognizer: SFSpeechRecognizer?
    /// "Önce dinle" bu seslendiriciyle çalar: mikrofona geçerken susturulabilsin diye uygulamanınkinden ayrı.
    private let synthesizer = AVSpeechSynthesizer()
    /// Her denemede, ses oturumu kayda hazırlandıktan sonra yeniden kurulur. Seslendirmeden sonra
    /// (.playback iken) kurulan motorun girişi kayıtsız ayarda kalır; mikrofondan hiç ses gelmez.
    private var engine: AVAudioEngine?
    private let sink = AudioSink()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    /// Şu anki tanıma telefonda mı yapılıyor?
    private var onDevice = false
    /// Deneme ve tanıma görevi sayaçları: önceki deneme ya da görevden geç gelen geri çağrılar yok sayılır.
    private var attempt = 0
    private var taskID = 0
    /// Ses yolu değişince motorun yeniden başlatılma sayısı (sonsuz döngüye karşı).
    private var restarts = 0
    private var maxTimer: DispatchWorkItem?
    private var silenceTimer: DispatchWorkItem?
    private var finalTimer: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    /// Kayıttan önceki ses oturumu ayarı; kayıt bitince geri yüklenir.
    private var savedSession: (category: AVAudioSession.Category, mode: AVAudioSession.Mode,
                               options: AVAudioSession.CategoryOptions)?
    /// Kabul edilen söyleyişler: kelimenin kendisi, artikelsiz hali, Japoncada kana okunuşu.
    private var targets: [String] = []
    private var bestScore = 0
    private var bestHeard = ""
    private var lastText = ""

    init(language: Language = .en) {
        self.language = language
        recognizer = SFSpeechRecognizer(locale: language.locale)
    }

    deinit {
        teardown()
    }

    var isListening: Bool { phase == .listening }
    /// Hazırlanıyor, dinliyor ya da sonucu bekliyor.
    var isBusy: Bool { phase == .preparing || phase == .listening || phase == .processing }

    // MARK: - Seslendirme

    /// Kelimeyi seslendirir ("Önce dinle"); dinleme sürüyorsa durdurur.
    func speak(_ word: Word) {
        cancel()
        // AppModel.speak() ile aynı ayarlar.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        let utterance = AVSpeechUtterance(string: word.text)
        utterance.voice = AVSpeechSynthesisVoice(language: word.language.voiceCode)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        synthesizer.speak(utterance)
    }

    // MARK: - Dinleme

    func start(word: Word) {
        guard !isBusy else { return }
        cancel()  // seslendirme sürüyorsa susar: mikrofon onu duymasın
        targets = Self.accepted(for: word)
        phase = .preparing
        if SFSpeechRecognizer.authorizationStatus() == .authorized,
           AVAudioApplication.shared.recordPermission == .granted {
            begin()
            return
        }
        let current = attempt
        Self.requestPermissions { [weak self] granted in
            guard let self, self.attempt == current, self.phase == .preparing else { return }
            if granted {
                self.begin()
            } else {
                self.phase = .denied
            }
        }
    }

    /// Dinlemeyi bitir: kayıt durur, tanımanın son sonucu kısa bir süre beklenir.
    func finish() {
        guard phase == .listening else { return }
        maxTimer?.cancel()
        silenceTimer?.cancel()
        stopEngine()
        sink.request = nil
        request?.endAudio()
        restoreSession()
        phase = .processing
        let item = DispatchWorkItem { [weak self] in self?.complete() }
        finalTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.finalWait, execute: item)
    }

    /// Sonucu göstermeden durdur (seslendirme de susar).
    func cancel() {
        synthesizer.stopSpeaking(at: .immediate)
        teardown()
        phase = .idle
    }

    /// Konuşma tanıma ve mikrofon izinlerini sorar; sonuç ana iş parçacığında gelir.
    private static func requestPermissions(_ done: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { status in
            guard status == .authorized else {
                DispatchQueue.main.async { done(false) }
                return
            }
            AVAudioApplication.requestRecordPermission { granted in
                DispatchQueue.main.async { done(granted) }
            }
        }
    }

    private func begin() {
        guard let recognizer, recognizer.isAvailable else {
            phase = .failed(Self.unavailableMessage)
            return
        }
        bestScore = 0
        bestHeard = ""
        lastText = ""
        live = ""
        restarts = 0
        do {
            try activateSession()
            // Motor, oturum kayda hazırlandıktan sonra kurulur: girişin biçimi ancak o zaman doğru.
            let engine = AVAudioEngine()
            self.engine = engine
            startRecognition(onDevice: recognizer.supportsOnDeviceRecognition)
            try startInput(engine)
            observe(engine)
        } catch {
            teardown()
            phase = .failed(String(localized: "Mikrofon başlatılamadı."))
            return
        }
        phase = .listening
        let item = DispatchWorkItem { [weak self] in self?.finish() }
        maxTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.maxListen, execute: item)
    }

    /// Ses oturumunu kayda hazırlar. Seslendirme oturumu yalnızca çalmaya (.playback) ayarlı bırakır;
    /// o haldeyken mikrofondan ses gelmez. Başka uygulamaların sesi kayıt boyunca susar (mikrofon
    /// müziği duymasın); kayıt bitince devam edebilir.
    private func activateSession() throws {
        let session = AVAudioSession.sharedInstance()
        if savedSession == nil {
            savedSession = (category: session.category, mode: session.mode, options: session.categoryOptions)
        }
        do {
            // Bluetooth kulaklık (A2DP) çalmaya devam eder; ses telefonun mikrofonundan alınır.
            try session.setCategory(.playAndRecord, mode: .measurement,
                                    options: [.defaultToSpeaker, .allowBluetoothA2DP])
        } catch {
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
        }
        try session.setActive(true)
    }

    /// Kayıttan önceki ses oturumu ayarını geri yükler.
    private func restoreSession() {
        guard let saved = savedSession else { return }
        savedSession = nil
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        try? session.setCategory(saved.category, mode: saved.mode, options: saved.options)
    }

    /// Yeni bir tanıma görevi başlatır: dinleme başlarken, telefondaki model çalışmayınca sunucuya
    /// geçerken ya da mikrofon girişi değişince. O ana kadar duyulanlar korunur.
    private func startRecognition(onDevice: Bool) {
        guard let recognizer else { return }
        taskID += 1
        let id = taskID
        task?.cancel()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .search
        // Tek kelime çok kısa: beklenen söyleyişleri tanımaya ipucu olarak ver.
        request.contextualStrings = targets
        request.requiresOnDeviceRecognition = onDevice
        self.request = request
        self.onDevice = onDevice
        sink.request = request
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let heard = Heard(result: result, error: error)
            DispatchQueue.main.async { self?.handle(heard, task: id) }
        }
    }

    /// Mikrofon girişini tanıma isteğine bağlar ve motoru başlatır.
    private func startInput(_ engine: AVAudioEngine) throws {
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        let format = input.outputFormat(forBus: 0)
        // Geçersiz biçimle dokunuş kurmak uygulamayı çökertir: mikrofon hazır değilse hata ver.
        guard format.sampleRate > 0, format.channelCount > 0 else { throw CoachError.noInput }
        let sink = self.sink
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            sink.append(buffer)
        }
        engine.prepare()
        try engine.start()
    }

    private func stopEngine() {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        guard let engine else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        self.engine = nil
    }

    /// Telefon araması, Siri ya da ses yolu değişikliği (kulaklık, Bluetooth) dinlemeyi bölerse.
    private func observe(_ engine: AVAudioEngine) {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                               queue: .main) { [weak self] note in
                let kind = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                if kind == AVAudioSession.InterruptionType.began.rawValue { self?.finish() }
            },
            // Ses yolu değişince motor kendiliğinden durur: yeni girişle yeniden başlat.
            center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                               queue: .main) { [weak self] _ in
                self?.restartInput()
            },
        ]
    }

    private func restartInput() {
        guard phase == .listening, let engine else { return }
        restarts += 1
        do {
            guard restarts <= 3 else { throw CoachError.noInput }
            // Girişin biçimi değişmiş olabilir: tanıma da yeni biçimle baştan başlar.
            startRecognition(onDevice: onDevice)
            try startInput(engine)
        } catch {
            finish()
        }
    }

    private func handle(_ heard: Heard, task id: Int) {
        guard id == taskID, phase == .listening || phase == .processing else { return }
        if phase == .listening, !heard.best.isEmpty {
            live = heard.best
            if heard.best != lastText {
                // Konuşma sürüyor: duyulan metin bir süre değişmezse dinleme biter.
                lastText = heard.best
                silenceTimer?.cancel()
                let item = DispatchWorkItem { [weak self] in self?.finish() }
                silenceTimer = item
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.silenceAfterSpeech, execute: item)
            }
        }
        // Bütün alternatifler denenir; en yakın olanı sayılır.
        for text in heard.candidates {
            let score = targets.map { Self.score(heard: text, target: $0, language: language) }.max() ?? 0
            if bestHeard.isEmpty || score > bestScore {
                bestScore = score
                bestHeard = text
            }
        }
        if bestScore >= 100 || heard.isFinal {
            complete()
        } else if let error = heard.error {
            recognitionFailed(error)
        }
    }

    private func recognitionFailed(_ error: NSError) {
        if !bestHeard.isEmpty {
            complete()
            return
        }
        let noSpeech = Self.isNoSpeech(error)
        if phase == .listening, onDevice, !noSpeech {
            // Bu dilin telefondaki modeli çalışmadı: dinlemeyi kesmeden Apple'ın hizmetine geç.
            startRecognition(onDevice: false)
            return
        }
        let message = noSpeech || phase == .processing ? Self.notHeardMessage : Self.unavailableMessage
        teardown()
        phase = .failed(message)
    }

    /// "Konuşma algılanmadı" türünden tanıma hataları.
    private static func isNoSpeech(_ error: NSError) -> Bool {
        error.domain == "kAFAssistantErrorDomain" && [203, 1110].contains(error.code)
    }

    /// Sonucu gösterir.
    private func complete() {
        guard phase == .listening || phase == .processing else { return }
        let heard = bestHeard, score = bestScore
        teardown()
        phase = heard.isEmpty ? .failed(Self.notHeardMessage) : .result(heard: heard, score: score)
    }

    /// Kaydı ve tanımayı tamamen durdurur, ses oturumunu eski haline getirir.
    private func teardown() {
        attempt += 1
        maxTimer?.cancel()
        silenceTimer?.cancel()
        finalTimer?.cancel()
        maxTimer = nil
        silenceTimer = nil
        finalTimer = nil
        stopEngine()
        sink.request = nil
        taskID += 1
        task?.cancel()
        task = nil
        request = nil
        restoreSession()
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
    static func score(heard: String, target: String, language: Language = .en) -> Int {
        let h = normalize(heard, language: language)
        let t = normalize(target, language: language)
        guard !h.isEmpty, !t.isEmpty else { return 0 }
        // Aynısı ya da cümlenin içinde ayrı kelime(ler) olarak geçiyor.
        if h == t || " \(h) ".contains(" \(t) ") { return 100 }
        // Bitişik/ayrı yazım farkı ("well-being" / "wellbeing"); boşluksuz yazılan Japoncada
        // cümlenin içinde geçmesi yeter.
        let joinedH = h.replacingOccurrences(of: " ", with: "")
        let joinedT = t.replacingOccurrences(of: " ", with: "")
        if joinedH == joinedT || (language == .ja && joinedH.contains(joinedT)) { return 100 }

        // Duyulanın içinde hedef kadar kelimelik en benzer parçayı bul.
        let words = h.split(separator: " ").map(String.init)
        let n = max(t.split(separator: " ").count, 1)
        var best = similarity(h, t)
        if words.count >= n {
            for i in 0...(words.count - n) {
                best = max(best, similarity(words[i..<(i + n)].joined(separator: " "), t))
            }
        }
        return Int((best * 100).rounded())
    }

    /// Karşılaştırma için sadeleştirir: dilin kurallarıyla küçük harf (Türkçede I → ı), yalnızca harfler.
    /// Latin alfabeli dillerde aksan farkı sayılmaz (é = e, ş = s). Japoncada katakana ile hiragana
    /// aynı sayılır; ses işaretleri (か/が) ayrı sesler olduğu için korunur.
    static func normalize(_ text: String, language: Language = .en) -> String {
        var lowered = text.lowercased(with: language.locale)
        switch language {
        case .ja:
            lowered = lowered.applyingTransform(.hiraganaToKatakana, reverse: true) ?? lowered
        case .ko:
            break
        default:
            lowered = lowered.folding(options: .diacriticInsensitive, locale: nil)
        }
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

private enum CoachError: Error {
    case noInput
}

/// Mikrofon dokunuşundan (ses iş parçacığı) o anki tanıma isteğine köprü; istek deneme sırasında
/// değişebilir (sunucuya geçiş, yeni giriş).
private final class AudioSink {
    private let lock = NSLock()
    private var current: SFSpeechAudioBufferRecognitionRequest?

    var request: SFSpeechAudioBufferRecognitionRequest? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return current
        }
        set {
            lock.lock()
            current = newValue
            lock.unlock()
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        request?.append(buffer)
    }
}

/// Tanıma geri çağrısından ana iş parçacığına taşınan özet.
private struct Heard {
    /// Tanımanın verdiği bütün alternatif yazıya çevirmeler, en olasıdan başlayarak.
    var candidates: [String] = []
    /// En olası yazıya çevirme.
    var best = ""
    var isFinal = false
    var error: NSError?

    init(result: SFSpeechRecognitionResult?, error: Error?) {
        self.error = error.map { $0 as NSError }
        guard let result else { return }
        best = result.bestTranscription.formattedString
        isFinal = result.isFinal
        var seen = Set<String>()
        for transcription in result.transcriptions {
            let text = transcription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, seen.insert(text).inserted { candidates.append(text) }
        }
    }
}

/// Telaffuz koçu ekranı.
struct PronunciationView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var coach: SpeechCoach
    @State private var showPaywall = false
    let word: Word

    init(word: Word) {
        self.word = word
        _coach = StateObject(wrappedValue: SpeechCoach(language: word.language))
    }

    private var theme: WordTheme { model.settings.activeTheme }
    private var remaining: Int { model.remainingUses(.coach) }
    private var locked: Bool { remaining == 0 && !coach.isBusy }
    /// İzin soruluyor ya da sonuç bekleniyor: mikrofon düğmesi bu sırada çalışmaz.
    private var waiting: Bool { coach.isBusy && !coach.isListening }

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
                        // Koçun kendi seslendiricisi: mikrofona dokununca susturulabilir.
                        coach.speak(word)
                        model.record(.listen)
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
            .onChange(of: scenePhase) { _, newPhase in
                // Arka planda mikrofon kapanır: yarım kalan denemeyi bırak (hak düşmez).
                if newPhase == .background, coach.isBusy { coach.cancel() }
            }
            .onChange(of: coach.phase) { _, phase in
                // Ücretsiz hak, sonuç alınınca düşer (duyulamayan denemeler sayılmaz).
                if case .result(_, let score) = phase {
                    model.useFeature(.coach)
                    model.record(.coach(score))
                }
                // Sonuç titreşimi: mükemmel telaffuz ödül gibi güçlü, yakın olan başarı, uzak olan uyarı.
                switch phase {
                case .result(_, let score):
                    Haptics.play(score >= 90 ? .reward : score >= 70 ? .success : .warning)
                case .failed:
                    Haptics.play(.warning)
                default:
                    break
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
        if coach.isBusy { return String(localized: "Bitince dokun ya da bekle") }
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
        case .preparing:
            ProgressView()
                .controlSize(.large)
        case .listening, .processing:
            VStack(spacing: 12) {
                Image(systemName: "waveform")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(theme.gradient(for: word.topic))
                    .symbolEffect(.variableColor.iterative, isActive: coach.isListening)
                if coach.isListening || !coach.live.isEmpty {
                    Text(coach.live.isEmpty ? String(localized: "Dinliyorum…") : coach.live)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                } else {
                    ProgressView()
                }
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
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.bubble")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        case .denied:
            VStack(spacing: 12) {
                Label(SpeechCoach.permissionMessage, systemImage: "mic.slash.fill")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Ayarları aç") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var micButton: some View {
        Button {
            Haptics.play(.tap)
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
                .opacity(waiting ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(waiting)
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
