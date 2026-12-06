import SwiftUI
import AVFoundation
import CoreImage
import Vision
import Translation

/// Kamerayı açar, görüntüdeki nesneleri telefonun içinde (Vision) tanır. Daha iyi tarama için:
/// - Görüntüdeki asıl nesne (saliency) bulunur, o bölge ayrıca sınıflandırılır; vizörün çevresi ve
///   tüm kare de taranır: biri kaçırırsa öbürü yakalar.
/// - Etiketler Apple'ın kesinlik eğrisine göre ağırlıklanır; emin olunmayan tahmin geride kalır.
/// - Sözlükte karşılığı olan etiketler (çevirisi hazır) biraz öne alınır.
/// - Sonuçlar kareler arasında yumuşatılır; aynı nesne birkaç tarama üst üste en öndeyse "buldum".
/// - Destekleyen iPhone'larda çok yakındaki nesne için makro lense kendiliğinden geçilir; odak ve
///   pozlama ortaya ya da dokunulan yere ayarlanır, karanlıkta fener açılabilir.
final class CameraModel: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    struct Guess: Identifiable, Equatable {
        let label: String
        let confidence: Float
        var id: String { label }
    }

    @Published private(set) var guesses: [Guess] = []
    @Published private(set) var denied = false
    /// Birkaç saniyedir hiçbir şey bulunamadı: ipuçlarını göster.
    @Published private(set) var struggling = false
    @Published private(set) var hasTorch = false
    @Published private(set) var torchOn = false
    /// Birkaç tarama üst üste en önde kalan etiket: "buldum".
    @Published private(set) var steady: String?

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "polyglow.camera")
    /// Son kare (paylaşım kartındaki av fotoğrafı için). Duraklatılınca seçilen andaki kare kalır.
    /// Yalnızca bir kare tutulur; kameranın kare havuzu tükenmesin.
    private var latestFrame: CVPixelBuffer?
    private lazy var imageContext = CIContext()
    private var device: AVCaptureDevice?
    private var configured = false
    private var paused = false
    private var torchActive = false
    private var lastRun = Date.distantPast
    private var lastFound = Date()
    /// Etiket → kareler arası yumuşatılmış güven.
    private var scores: [String: Float] = [:]
    /// En öndeki etiket ve kaç taramadır önde.
    private var leader: String?
    private var leaderRuns = 0
    /// Etiketin sözlükte karşılığı var mı; kamera kuyruğunda önbelleklenir.
    private var matcher: ((String) -> Bool)?
    private var known: [String: Bool] = [:]

    // Vision istekleri bir kez kurulur, her karede yeniden kullanılır.
    private lazy var saliency = VNGenerateObjectnessBasedSaliencyImageRequest()
    private lazy var focused = VNClassifyImageRequest()
    private lazy var center: VNClassifyImageRequest = {
        let request = VNClassifyImageRequest()
        request.regionOfInterest = CGRect(x: 0.18, y: 0.18, width: 0.64, height: 0.64)
        return request
    }()
    private lazy var whole = VNClassifyImageRequest()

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
            if self.torchActive { self.setTorch(false) }
            if self.session.isRunning { self.session.stopRunning() }
            self.latestFrame = nil
        }
    }

    /// Sözlükte karşılığı olan etiketler öne alınır. Kamera kuyruğunda çağrılır (WordStore kilitli).
    func setMatcher(_ matcher: @escaping (String) -> Bool) {
        queue.async {
            self.matcher = matcher
            self.known.removeAll()
        }
    }

    /// Son karenin dik (portre) fotoğrafı; paylaşım kartı için. Telefonda kalır, kaydedilmez.
    func snapshot(_ completion: @escaping (UIImage?) -> Void) {
        queue.async {
            var image: UIImage?
            if let frame = self.latestFrame {
                let oriented = CIImage(cvPixelBuffer: frame).oriented(.right)
                if let cgImage = self.imageContext.createCGImage(oriented, from: oriented.extent) {
                    image = UIImage(cgImage: cgImage)
                }
            }
            DispatchQueue.main.async { completion(image) }
        }
    }

    func setPaused(_ value: Bool) {
        queue.async {
            self.paused = value
            if !value { self.forget() }
        }
    }

    /// "Yeniden tara": eski tahminleri unut, baştan bak.
    func rescan() {
        queue.async { self.forget() }
    }

    func toggleTorch() {
        queue.async { self.setTorch(!self.torchActive) }
    }

    /// Ekranda dokunulan yere odaklan ve pozlamayı oraya göre ayarla.
    /// `point` kameranın kendi koordinatlarında (0…1), önizleme katmanından çevrilmiş.
    func focus(at point: CGPoint) {
        queue.async {
            guard let device = self.device else { return }
            do { try device.lockForConfiguration() } catch { return }
            if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = point }
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = point }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            device.unlockForConfiguration()
            self.forget()
        }
    }

    private func forget() {
        scores.removeAll()
        leader = nil
        leaderRuns = 0
        lastFound = Date()
        DispatchQueue.main.async {
            self.guesses = []
            self.struggling = false
            self.steady = nil
        }
    }

    private func setTorch(_ on: Bool) {
        guard let device = device, device.hasTorch, device.isTorchAvailable else { return }
        do { try device.lockForConfiguration() } catch { return }
        device.torchMode = on ? .on : .off
        device.unlockForConfiguration()
        torchActive = on
        DispatchQueue.main.async { self.torchOn = on }
    }

    private func run() {
        if !configured {
            session.beginConfiguration()
            session.sessionPreset = .high
            // Üçlü ya da çift geniş açılı sanal kamera: nesne çok yakınsa iPhone makroya geçebilir.
            let camera = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            if let camera,
               let input = try? AVCaptureDeviceInput(device: camera),
               session.canAddInput(input) {
                session.addInput(input)
                self.device = camera
            }
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()
            // Biçim oturumla belirlendikten sonra: yakınlaştırma ve odak ayarları kalıcı olsun.
            if let device { configure(device) }
            configured = true
            let torch = device?.hasTorch ?? false
            DispatchQueue.main.async { self.hasTorch = torch }
        }
        if !session.isRunning { session.startRunning() }
        lastFound = Date()
    }

    /// Yakındaki nesneler net çıksın: sürekli odak ve pozlama ortada, hızlı (yumuşatılmamış)
    /// odak, destekleniyorsa düşük ışıkta otomatik güçlendirme. Sanal kamerada 1.0 ultra geniş
    /// açıdır: normal görüş için geniş açılı lensin başladığı yakınlaştırmaya geçilir.
    private func configure(_ device: AVCaptureDevice) {
        do { try device.lockForConfiguration() } catch { return }
        if let wide = device.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue, wide > 1 {
            device.videoZoomFactor = min(CGFloat(wide), device.activeFormat.videoMaxZoomFactor)
        }
        let center = CGPoint(x: 0.5, y: 0.5)
        if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = center }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        if device.isSmoothAutoFocusSupported { device.isSmoothAutoFocusEnabled = false }
        if device.isExposurePointOfInterestSupported { device.exposurePointOfInterest = center }
        if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
        if device.isLowLightBoostSupported { device.automaticallyEnablesLowLightBoostWhenAvailable = true }
        device.unlockForConfiguration()
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard !paused, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        latestFrame = buffer
        guard Date().timeIntervalSince(lastRun) > 0.3 else { return }
        lastRun = Date()

        let handler = VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .right)
        // 1) Asıl nesne nerede? Bulunursa o bölge ayrıca ve en yüksek ağırlıkla taranır.
        var passes: [(request: VNClassifyImageRequest, weight: Float)] = [
            (request: center, weight: 1), (request: whole, weight: 0.7),
        ]
        try? handler.perform([saliency])
        if let box = Self.mainObject(in: saliency.results?.first) {
            focused.regionOfInterest = box
            passes.insert((request: focused, weight: 1.15), at: 0)
        }
        // 2) Sınıflandır.
        try? handler.perform(passes.map(\.request))

        var frame: [String: Float] = [:]
        for pass in passes {
            let observations: [VNClassificationObservation] = pass.request.results ?? []
            for o in observations where o.confidence > 0.02 && !Self.generic.contains(o.identifier) {
                let value = o.confidence * pass.weight * Self.quality(o)
                frame[o.identifier] = max(frame[o.identifier] ?? 0, value)
            }
        }
        // Sözlükte karşılığı olan etiket (çevirisi hazır) biraz öne.
        if let matcher {
            for key in Array(frame.keys) {
                let hit: Bool
                if let cached = known[key] {
                    hit = cached
                } else {
                    hit = matcher(key.replacingOccurrences(of: "_", with: " "))
                    known[key] = hit
                }
                if hit, let value = frame[key] { frame[key] = value * 1.15 }
            }
        }
        // Üstel ortalama: yeni kare %45, geçmiş %55. Artık görünmeyen etiket yavaşça söner.
        for key in Set(scores.keys).union(frame.keys) {
            let value = (scores[key] ?? 0) * 0.55 + (frame[key] ?? 0) * 0.45
            scores[key] = value > 0.015 ? value : nil
        }
        let ranked = scores
            .filter { $0.value > 0.07 }
            .sorted { $0.value > $1.value }
        let found = ranked
            .prefix(3)
            .map { Guess(label: $0.key.replacingOccurrences(of: "_", with: " "), confidence: $0.value) }
        // Aynı etiket üç tarama (~1 sn) üst üste en önde ve yeterince güçlüyse: buldum.
        let top = ranked.first
        if let top, top.key == leader {
            leaderRuns += 1
        } else {
            leader = top?.key
            leaderRuns = top == nil ? 0 : 1
        }
        var steadyLabel: String?
        if let top, leaderRuns >= 3, top.value >= 0.2 {
            steadyLabel = top.key.replacingOccurrences(of: "_", with: " ")
        }
        if !found.isEmpty { lastFound = Date() }
        let struggling = found.isEmpty && Date().timeIntervalSince(lastFound) > 4
        DispatchQueue.main.async {
            guard !self.paused else { return }
            self.guesses = Array(found)
            self.struggling = struggling
            if self.steady != steadyLabel { self.steady = steadyLabel }
        }
    }

    /// En belirgin nesnenin kutusu (Vision koordinatları, 0…1), kenarlarından biraz genişletilmiş.
    /// Çok küçük ya da neredeyse bütün kareyi kaplayan kutu işe yaramaz.
    private static func mainObject(in observation: VNSaliencyImageObservation?) -> CGRect? {
        guard let objects = observation?.salientObjects,
              let best = objects.max(by: { $0.confidence < $1.confidence })
        else { return nil }
        let box = best.boundingBox
        let area = box.width * box.height
        guard area > 0.02, area < 0.85 else { return nil }
        let grown = box.insetBy(dx: -box.width * 0.12, dy: -box.height * 0.12)
        let clipped = grown.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        return clipped.isNull || clipped.isEmpty ? nil : clipped
    }

    /// Apple'ın kesinlik–duyarlılık eğrisine göre ağırlık: çok emin 1.2, makul 1, zayıf 0.5.
    private static func quality(_ o: VNClassificationObservation) -> Float {
        guard o.hasPrecisionRecallCurve else { return 1 }
        if o.hasMinimumRecall(0.01, forPrecision: 0.85) { return 1.2 }
        if o.hasMinimumRecall(0.01, forPrecision: 0.6) { return 1 }
        return 0.5
    }

    /// Çok genel, öğretici olmayan etiketler (sınıflandırma ağacının üst basamakları).
    private static let generic: Set<String> = [
        "structure", "material", "textile", "indoor", "outdoor", "people", "adult",
        "interior_room", "consumer_electronics", "housewares", "container", "wood_processed",
        "liquid", "machine", "conveyance", "land", "vegetation", "art", "document",
        "mammal", "canine", "feline", "carnivore", "ungulate", "rodent", "primate",
        "invertebrate", "arthropod", "raw_glass", "wood_natural",
    ]
}

/// Kamera görüntüsü. Dokununca o noktaya odaklanılır.
private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    /// (ekrandaki nokta, kameranın 0…1 koordinatlarındaki karşılığı)
    var onTap: (CGPoint, CGPoint) -> Void = { _, _ in }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.onTap = onTap
        view.addGestureRecognizer(UITapGestureRecognizer(target: view, action: #selector(PreviewView.handleTap(_:))))
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        uiView.onTap = onTap
    }

    final class PreviewView: UIView {
        var onTap: (CGPoint, CGPoint) -> Void = { _, _ in }
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            let point = gesture.location(in: self)
            onTap(point, previewLayer.captureDevicePointConverted(fromLayerPoint: point))
        }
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
    /// Seçilen andaki kare: av fotoğrafı kartı için.
    @State private var photo: UIImage?
    @State private var shareRequest: ShareRequest?
    /// Dokunarak odaklanınca kısa süre görünen kare.
    @State private var focusPoint: CGPoint?
    @State private var focusTick = 0

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                if camera.denied {
                    ContentUnavailableView("Kamera izni yok",
                                           systemImage: "camera.fill",
                                           description: Text("Ayarlar → Polyglow → Kamera'yı aç."))
                } else {
                    CameraPreview(session: camera.session) { viewPoint, devicePoint in
                        camera.focus(at: devicePoint)
                        focusPoint = viewPoint
                        focusTick += 1
                    }
                    .overlay {
                        if let focusPoint {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color.yellow, lineWidth: 2)
                                .frame(width: 74, height: 74)
                                .position(focusPoint)
                                .allowsHitTesting(false)
                                .transition(.opacity)
                        }
                    }
                    .ignoresSafeArea()
                    Viewfinder(found: camera.steady != nil)
                        .frame(width: 240, height: 240)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .allowsHitTesting(false)
                    if camera.hasTorch {
                        torchButton
                            .padding(16)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    }
                    panel
                        .padding(16)
                }
            }
            .task(id: focusTick) {
                guard focusTick > 0 else { return }
                try? await Task.sleep(for: .seconds(0.9))
                withAnimation { focusPoint = nil }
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
            .onAppear {
                // Sözlükte karşılığı olan etiketler öne alınsın (çevirisi hazır olanlar).
                let store = model.store, pair = huntPair
                camera.setMatcher { label in store.hunt(label, pair: pair) != nil }
                camera.start()
            }
            .onDisappear { camera.stop() }
            // Nesne kararlı biçimde tanınınca hafif bir titreşim: "buldum".
            .sensoryFeedback(.success, trigger: camera.steady) { _, found in found != nil }
            .sheet(isPresented: $showPaywall) {
                PaywallView(highlight: String(localized: "Bugünkü \(DailyUsage.freeLimit) ücretsiz kelime avı hakkın doldu"))
                    .environmentObject(premium)
            }
            .sheet(item: $shareRequest) { request in
                ShareStudioView(request: request)
                    .environmentObject(model)
                    .environmentObject(premium)
            }
        }
    }

    private var huntPair: LanguagePair { model.store.effectivePair(model.settings) }

    private var panelTitle: String {
        let base = camera.steady != nil ? String(localized: "Buldum! Kelimeye dokun")
            : camera.guesses.isEmpty ? String(localized: "Kamerayı bir nesneye tut") : String(localized: "Ne görüyorum? Birine dokun")
        if premium.isActive { return base }
        let left = model.remainingUses(.hunt)
        return left > 0
            ? String(localized: "\(base) · bugün \(left) ücretsiz av")
            : String(localized: "Bugünkü ücretsiz avlar bitti · Premium'la sınırsız")
    }

    @ViewBuilder
    private var panel: some View {
        if let selected {
            HuntResultCard(label: selected,
                           canShare: photo != nil,
                           onShare: { word in
                               if let photo { shareRequest = ShareRequest(subject: .hunt(word, photo)) }
                           },
                           onContinue: {
                               self.selected = nil
                               photo = nil
                               camera.setPaused(false)
                           })
        } else {
            VStack(spacing: 10) {
                Text(panelTitle)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .shadow(radius: 4)
                if camera.guesses.isEmpty && camera.struggling {
                    tips
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                ForEach(camera.guesses) { guess in
                    Button {
                        // Ücretsiz sürümde günde 3 av; sonra ödeme ekranı.
                        if model.useFeature(.hunt) {
                            selected = guess.label
                            camera.setPaused(true)
                            camera.snapshot { image in
                                // "Devam et"e çoktan basıldıysa eski kare gelmesin.
                                if self.selected != nil { photo = image }
                            }
                            model.record(.hunt)
                        } else {
                            showPaywall = true
                        }
                    } label: {
                        let found = model.store.hunt(guess.label, pair: huntPair)
                        let sure = guess.label == camera.steady
                        HStack {
                            if sure {
                                Image(systemName: "checkmark.seal.fill")
                                    .foregroundStyle(.green)
                                    .accessibilityLabel("Tanındı")
                            }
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
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color.green, lineWidth: sure ? 2 : 0)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: camera.guesses)
            .animation(.easeInOut(duration: 0.25), value: camera.struggling)
            .animation(.easeInOut(duration: 0.25), value: camera.steady)
        }
    }

    /// Karanlıkta tarama için fener.
    private var torchButton: some View {
        let label: String = camera.torchOn ? String(localized: "Feneri kapat") : String(localized: "Feneri aç")
        return Button { camera.toggleTorch() } label: {
            Image(systemName: camera.torchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                .font(.title3)
                .foregroundStyle(camera.torchOn ? Color.yellow : Color.white)
                .frame(width: 48, height: 48)
                .background(.ultraThinMaterial, in: Circle())
        }
        .accessibilityLabel(label)
    }

    /// Birkaç saniye hiçbir şey bulunamazsa ne yapılabileceğini söyler.
    private var tips: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Henüz bir şey göremedim", systemImage: "magnifyingglass")
                .font(.subheadline.weight(.semibold))
            VStack(alignment: .leading, spacing: 4) {
                Text("• Nesneyi vizörün ortasına al; tek bir nesne olsun.")
                Text("• Görüntü bulanıksa biraz uzaklaş ya da ekrana dokunup odakla.")
                Text("• Arka plan sade olsun; ışık azsa feneri aç.")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Button {
                camera.rescan()
            } label: {
                Label("Yeniden tara", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// Seçilen nesnenin öğrenilen dildeki adı, ana dildeki anlamı ve koleksiyona ekleme.
/// Vision etiketleri İngilizcedir: önce sözlükte aranır, yoksa iOS 18'in çeviri motoruna sorulur.
private struct HuntResultCard: View {
    @EnvironmentObject private var model: AppModel
    let label: String
    /// Av fotoğrafı hazır mı? (Paylaş düğmesi ancak o zaman çıkar.)
    let canShare: Bool
    let onShare: (Word) -> Void
    let onContinue: () -> Void
    @State private var translated: String?
    @State private var translatedWord: String?
    @State private var added = false

    init(label: String, canShare: Bool, onShare: @escaping (Word) -> Void, onContinue: @escaping () -> Void) {
        self.label = label
        self.canShare = canShare
        self.onShare = onShare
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
    /// Paylaşım kartı için kelime: sözlükteki kayıt ya da çevrilen ad ve anlamı.
    private var shareWord: Word {
        known ?? Word(text: word, level: .beginner, pos: "n", meaning: meaning ?? "", example: "",
                      topic: .daily, language: wordLanguage)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(word)
                    .font(.system(size: 34, weight: .bold, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Spacer()
                if canShare {
                    Button { onShare(shareWord) } label: {
                        Image(systemName: "square.and.arrow.up")
                            .frame(width: 40, height: 40)
                            .background(.tint.opacity(0.14), in: Circle())
                    }
                    .accessibilityLabel("Avı paylaş")
                    .accessibilityHint("Fotoğraf ve kelimeyle bir paylaşım kartı hazırlar")
                }
                Button { model.speak(word, language: wordLanguage) } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .frame(width: 40, height: 40)
                        .background(.tint.opacity(0.14), in: Circle())
                }
                .accessibilityLabel("Okunuşu dinle")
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
                .buttonStyle(.accent)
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
    /// Nesne kararlı biçimde tanındı: köşeler yeşile döner ve hafifçe büyür.
    var found = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height, l: CGFloat = 34
            Path { p in
                p.move(to: CGPoint(x: 0, y: l)); p.addLine(to: .zero); p.addLine(to: CGPoint(x: l, y: 0))
                p.move(to: CGPoint(x: w - l, y: 0)); p.addLine(to: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: w, y: l))
                p.move(to: CGPoint(x: w, y: h - l)); p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: w - l, y: h))
                p.move(to: CGPoint(x: l, y: h)); p.addLine(to: CGPoint(x: 0, y: h)); p.addLine(to: CGPoint(x: 0, y: h - l))
            }
            .stroke(found ? Color.green : Color.white.opacity(0.85),
                    style: StrokeStyle(lineWidth: found ? 5 : 4, lineCap: .round, lineJoin: .round))
        }
        .scaleEffect(found ? 1.04 : 1)
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: found)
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
