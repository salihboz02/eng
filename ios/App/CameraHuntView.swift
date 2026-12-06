import SwiftUI
import AVFoundation
import Vision
import Translation

/// Kamerayı açar, görüntüdeki nesneleri telefonun içinde (Vision) tanır.
final class CameraModel: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    struct Guess: Identifiable, Equatable {
        let label: String
        let confidence: Float
        var id: String { label }
    }

    @Published private(set) var guesses: [Guess] = []
    @Published private(set) var denied = false

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "eng.camera")
    private var configured = false
    private var paused = false
    private var lastRun = Date.distantPast

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            queue.async { self.run() }
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    self.queue.async { self.run() }
                } else {
                    DispatchQueue.main.async { self.denied = true }
                }
            }
        default:
            denied = true
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func setPaused(_ value: Bool) {
        queue.async { self.paused = value }
    }

    private func run() {
        if !configured {
            session.beginConfiguration()
            session.sessionPreset = .high
            if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
               let input = try? AVCaptureDeviceInput(device: device),
               session.canAddInput(input) {
                session.addInput(input)
            }
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()
            configured = true
        }
        if !session.isRunning { session.startRunning() }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard !paused, Date().timeIntervalSince(lastRun) > 0.7,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastRun = Date()

        let request = VNClassifyImageRequest()
        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .right)
        try? handler.perform([request])
        let observations: [VNClassificationObservation] = request.results ?? []
        let found = observations
            .filter { $0.confidence > 0.12 && !Self.generic.contains($0.identifier) }
            .prefix(3)
            .map { Guess(label: $0.identifier.replacingOccurrences(of: "_", with: " "),
                         confidence: $0.confidence) }
        DispatchQueue.main.async {
            if !self.paused { self.guesses = Array(found) }
        }
    }

    /// Çok genel, öğretici olmayan etiketler.
    private static let generic: Set<String> = [
        "structure", "material", "textile", "indoor", "outdoor", "people", "adult",
        "interior_room", "consumer_electronics", "housewares", "container", "wood_processed",
        "liquid", "machine", "conveyance", "land", "vegetation", "art", "document",
    ]
}

/// Kamera görüntüsü.
private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

/// Kamerayla kelime avı ekranı.
struct CameraHuntView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = CameraModel()
    @State private var selected: String?
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                if camera.denied {
                    ContentUnavailableView("Kamera izni yok",
                                           systemImage: "camera.fill",
                                           description: Text("Ayarlar → eng → Kamera'yı aç."))
                } else {
                    CameraPreview(session: camera.session)
                        .ignoresSafeArea()
                    Viewfinder()
                        .frame(width: 240, height: 240)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                    panel
                        .padding(16)
                }
            }
            .navigationTitle("Kelime avı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink {
                        HuntCollectionView()
                    } label: {
                        Label("Koleksiyon (\(model.settings.hunted.count))", systemImage: "square.stack.fill")
                    }
                }
            }
            .overlay(alignment: .top) { ToastOverlay() }
            .onAppear { camera.start() }
            .onDisappear { camera.stop() }
            .sheet(isPresented: $showPaywall) {
                PaywallView(highlight: "Bugünkü \(DailyUsage.freeLimit) ücretsiz kelime avı hakkın doldu")
                    .environmentObject(premium)
            }
        }
    }

    private var huntPair: LanguagePair { model.store.effectivePair(model.settings) }

    private var panelTitle: String {
        let base = camera.guesses.isEmpty ? "Kamerayı bir nesneye tut" : "Ne görüyorum? Birine dokun"
        if premium.isActive { return base }
        let left = model.remainingUses(.hunt)
        return left > 0
            ? "\(base) · bugün \(left) ücretsiz av"
            : "Bugünkü ücretsiz avlar bitti · Premium'la sınırsız"
    }

    @ViewBuilder
    private var panel: some View {
        if let selected {
            HuntResultCard(label: selected) {
                self.selected = nil
                camera.setPaused(false)
            }
        } else {
            VStack(spacing: 10) {
                Text(panelTitle)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .shadow(radius: 4)
                ForEach(camera.guesses) { guess in
                    Button {
                        // Ücretsiz sürümde günde 3 av; sonra ödeme ekranı.
                        if model.useFeature(.hunt) {
                            selected = guess.label
                            camera.setPaused(true)
                            model.record(.hunt)
                        } else {
                            showPaywall = true
                        }
                    } label: {
                        let found = model.store.hunt(guess.label, pair: huntPair)
                        HStack {
                            Text(found?.text ?? guess.label)
                                .font(.system(.title3, design: .serif).weight(.bold))
                            Spacer()
                            if let word = found {
                                Text(word.meaning)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Text(verbatim: "%\(Int(guess.confidence * 100))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: camera.guesses)
        }
    }
}

/// Seçilen nesnenin öğrenilen dildeki adı, ana dildeki anlamı ve koleksiyona ekleme.
/// Vision etiketleri İngilizcedir: önce sözlükte aranır, yoksa iOS 18'in çeviri motoruna sorulur.
private struct HuntResultCard: View {
    @EnvironmentObject private var model: AppModel
    let label: String
    let onContinue: () -> Void
    @State private var translated: String?
    @State private var translatedWord: String?
    @State private var added = false

    init(label: String, onContinue: @escaping () -> Void) {
        self.label = label
        self.onContinue = onContinue
    }

    private var pair: LanguagePair { model.store.effectivePair(model.settings) }
    private var known: Word? { model.store.hunt(label, pair: pair) }
    /// Öğrenilen dildeki ad: sözlükten, çeviriden ya da (İngilizce öğreniliyorsa) etiketin kendisi.
    private var word: String {
        if let known { return known.text }
        if pair.target == .en { return label }
        return translatedWord ?? label
    }
    private var meaning: String? {
        if let known { return known.meaning }
        if pair.native == .en { return label }
        return translated
    }
    private var wordLanguage: Language {
        known != nil || pair.target == .en || translatedWord != nil ? pair.target : .en
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(word)
                    .font(.system(size: 34, weight: .bold, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Spacer()
                Button { model.speak(word, language: wordLanguage) } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .frame(width: 40, height: 40)
                        .background(Theme.accentSoft, in: Circle())
                }
            }

            Group {
                if let known {
                    if let reading = known.readingLine {
                        Text(reading).foregroundStyle(.secondary)
                    }
                    Text(known.meaning).font(.title3.weight(.semibold))
                    if !known.example.isEmpty {
                        Text("“\(known.example)”")
                            .italic()
                            .foregroundStyle(.secondary)
                    }
                } else if #available(iOS 18.0, *) {
                    VStack(alignment: .leading, spacing: 6) {
                        if pair.target != .en {
                            TranslatedText(text: label, target: pair.target, result: $translatedWord, showsText: false)
                        }
                        if pair.native == .en {
                            Text(label).font(.title3.weight(.semibold))
                        } else {
                            TranslatedText(text: label, target: pair.native, result: $translated, showsText: true)
                        }
                    }
                } else {
                    Text("Bu kelime sözlükte yok.")
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 12) {
                Button(action: onContinue) {
                    Label("Devam et", systemImage: "camera.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    model.addHunted(word: word, meaning: meaning ?? "")
                    added = true
                } label: {
                    Label(added ? "Eklendi" : "Koleksiyona ekle",
                          systemImage: added ? "checkmark" : "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(added)
            }
            .controlSize(.large)
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .sensoryFeedback(.success, trigger: added)
    }
}

/// iOS 18+: sözlükte olmayan İngilizce etiketi Apple'ın çeviri motoruyla verilen dile çevirir.
/// showsText false ise sadece sonucu bağlar (kelimenin kendisi başlıkta gösterilir).
@available(iOS 18.0, *)
private struct TranslatedText: View {
    let text: String
    let target: Language
    @Binding var result: String?
    let showsText: Bool
    @State private var configuration: TranslationSession.Configuration?
    @State private var failed = false

    init(text: String, target: Language, result: Binding<String?>, showsText: Bool) {
        self.text = text
        self.target = target
        self._result = result
        self.showsText = showsText
    }

    var body: some View {
        content
        .onAppear {
            configuration = TranslationSession.Configuration(
                source: Locale.Language(identifier: "en"),
                target: Locale.Language(identifier: target.rawValue))
        }
        .translationTask(configuration) { session in
            do {
                let response = try await session.translate(text)
                result = response.targetText
            } catch {
                failed = true
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if !showsText {
            Color.clear.frame(width: 1, height: 1)
        } else if let result {
            Text(result).font(.title3.weight(.semibold))
        } else if failed {
            Text("Çeviri yapılamadı.").foregroundStyle(.secondary)
        } else {
            HStack(spacing: 8) {
                ProgressView()
                Text("Çevriliyor…").foregroundStyle(.secondary)
            }
        }
    }
}

/// Vizör köşeleri.
private struct Viewfinder: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height, l: CGFloat = 34
            Path { p in
                p.move(to: CGPoint(x: 0, y: l)); p.addLine(to: .zero); p.addLine(to: CGPoint(x: l, y: 0))
                p.move(to: CGPoint(x: w - l, y: 0)); p.addLine(to: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: w, y: l))
                p.move(to: CGPoint(x: w, y: h - l)); p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: w - l, y: h))
                p.move(to: CGPoint(x: l, y: h)); p.addLine(to: CGPoint(x: 0, y: h)); p.addLine(to: CGPoint(x: 0, y: h - l))
            }
            .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        }
    }
}

/// Avlanan kelimeler.
struct HuntCollectionView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            if model.settings.hunted.isEmpty {
                ContentUnavailableView("Henüz kelime avlamadın",
                                       systemImage: "camera.viewfinder",
                                       description: Text("Kamerayı bir nesneye tut, çıkan kelimeyi koleksiyona ekle."))
            }
            ForEach(model.settings.hunted, id: \.self) { item in
                let parts = item.split(separator: "|", maxSplits: 1).map(String.init)
                Button {
                    model.speak(parts.first ?? item)
                } label: {
                    HStack {
                        Text(parts.first ?? item)
                            .font(.system(.body, design: .serif).weight(.semibold))
                        Spacer()
                        Text(parts.count > 1 ? parts[1] : "")
                            .foregroundStyle(.secondary)
                    }
                }
                .foregroundStyle(.primary)
            }
            .onDelete { offsets in
                model.settings.hunted.remove(atOffsets: offsets)
            }
        }
        .navigationTitle("Koleksiyon")
    }
}
