import SwiftUI
import LinkPresentation

/// Paylaşılacak şey.
enum ShareSubject {
    /// Günün kelimesi: kelime kartı ya da "bil bakalım" sorusu.
    case word(Word)
    /// Kişisel gökyüzü, seviye ve seri.
    case sky
    /// Kazanılan rozet.
    case badge(Badge)
    /// Kamerayla yakalanan nesne ve fotoğrafı.
    case hunt(Word, UIImage)
}

/// Paylaşım stüdyosunu açma isteği (`sheet(item:)` için kimlikli).
struct ShareRequest: Identifiable {
    let id = UUID()
    let subject: ShareSubject
}

/// Stüdyodaki kart türü.
enum ShareCardKind: String, Identifiable {
    case word
    case quiz
    case sky
    case badge
    case hunt

    var id: String { rawValue }

    var title: String {
        switch self {
        case .word: return String(localized: "Kelime")
        case .quiz: return String(localized: "Bil bakalım")
        case .sky: return String(localized: "Gökyüzü")
        case .badge: return String(localized: "Rozet")
        case .hunt: return String(localized: "Av")
        }
    }

    /// Tema ve gündüz/gece seçilebilir mi? (Gökyüzü ve rozet hep gece, av kartı fotoğraf.)
    var usesTheme: Bool { self == .word || self == .quiz }
}

/// Paylaşım stüdyosu: kart türünü, biçimi (hikaye/kare), temayı ve gündüz/gece görünümünü seç,
/// önizle ve paylaş. Görsel paylaşılınca (iptal edilmezse) "kart paylaş" görevi işlenir.
struct ShareStudioView: View {
    let request: ShareRequest

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var systemScheme

    @State private var kind: ShareCardKind?
    @State private var format: ShareFormat = .story
    @State private var theme: WordTheme?
    @State private var night: Bool?
    @State private var quiz: [String]?
    @State private var showPaywall = false
    @State private var sharedTick = 0
    @State private var failed = false
    @State private var linkCopied = false

    init(request: ShareRequest) {
        self.request = request
    }

    private var kinds: [ShareCardKind] {
        switch request.subject {
        case .word: return quiz == nil ? [.word] : [.word, .quiz]
        case .sky: return [.sky]
        case .badge: return [.badge]
        case .hunt: return [.hunt]
        }
    }

    private var currentKind: ShareCardKind {
        if let kind, kinds.contains(kind) { return kind }
        return kinds[0]
    }

    private var currentTheme: WordTheme { theme ?? model.settings.activeTheme }
    private var scheme: ColorScheme { (night ?? (systemScheme == .dark)) ? .dark : .light }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                preview
                controls
                shareButton
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 12)
            .foregroundStyle(.white)
            .background { NightBackground(dust: 40).ignoresSafeArea() }
            .navigationTitle("Paylaş")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                }
            }
        }
        .environment(\.colorScheme, .dark)
        // Paylaş düğmesi seçili kart temasının renginde.
        .themeAccent(currentKind.usesTheme ? currentTheme : model.settings.activeTheme)
        .overlay(alignment: .top) { ToastOverlay(allowsShare: false) }
        .sheet(isPresented: $showPaywall) {
            PaywallView()
                .environmentObject(premium)
        }
        .alert("Görsel hazırlanamadı", isPresented: $failed) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text("Bir daha dene.")
        }
        .haptic(.success, trigger: sharedTick)
        .haptic(.success, trigger: linkCopied) { _, copied in copied }
        .onAppear(perform: prepare)
    }

    // MARK: - Önizleme

    private var preview: some View {
        GeometryReader { geo in
            let size = format.size
            let scale = min(geo.size.width / size.width, geo.size.height / size.height)
            card
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
                .shadow(color: Color.black.opacity(0.45), radius: 18, y: 8)
        }
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("Kartın önizlemesi")
    }

    /// Seçili kart; hem önizlemede hem görsele çevirirken aynı görünüm kullanılır.
    @ViewBuilder
    private var card: some View {
        switch request.subject {
        case .word(let word):
            if currentKind == .quiz, let quiz {
                QuizShareCard(word: word, options: quiz, theme: currentTheme, scheme: scheme, format: format)
            } else {
                WordShareCard(word: word, theme: currentTheme, scheme: scheme, format: format)
            }
        case .sky:
            SkyShareCard(stars: model.journey.stars, seed: model.settings.seed,
                         level: model.journey.level, streak: model.journey.currentStreak(), format: format)
        case .badge(let badge):
            BadgeShareCard(badge: badge,
                           earnedAt: model.journey.badges[badge.rawValue].map { Date(timeIntervalSince1970: $0) },
                           level: model.journey.level, streak: model.journey.currentStreak(), format: format)
        case .hunt(let word, let photo):
            HuntShareCard(word: word, photo: photo, format: format)
        }
    }

    // MARK: - Seçenekler

    private var controls: some View {
        VStack(spacing: 12) {
            if kinds.count > 1 {
                Picker("Kart", selection: kindBinding) {
                    ForEach(kinds) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
            }
            HStack(spacing: 10) {
                Picker("Biçim", selection: $format) {
                    ForEach(ShareFormat.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                if currentKind.usesTheme {
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) { night = scheme != .dark }
                    } label: {
                        Image(systemName: scheme == .dark ? "moon.stars.fill" : "sun.max.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(scheme == .dark ? Glow.violet : Glow.gold)
                            .frame(width: 52, height: 32)
                            .background(Color.white.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(scheme == .dark ? "Gece görünümü" : "Gündüz görünümü")
                    .accessibilityHint("Gündüz ve gece görünümü arasında geçer")
                }
            }
            if currentKind.usesTheme {
                themeStrip
            }
        }
    }

    private var kindBinding: Binding<ShareCardKind> {
        Binding(get: { currentKind }, set: { kind = $0 })
    }

    private var themeStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tema: \(currentTheme.title)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.white.opacity(0.75))
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(stripThemes) { item in
                            StudioThemeChip(theme: item,
                                            selected: item == currentTheme,
                                            locked: !model.isPremium && !item.isFree,
                                            scheme: scheme) {
                                pick(item)
                            }
                            .id(item)
                        }
                    }
                    .padding(.vertical, 3)
                    .padding(.horizontal, 2)
                }
                .scrollIndicators(.hidden)
                .onAppear { proxy.scrollTo(currentTheme, anchor: .center) }
            }
        }
    }

    /// Şeritteki temalar: Premium kullanıcıda kategori sırası; ücretsiz kullanıcıda önce ücretsiz
    /// temalar, sonra kilitli olanlar (ikisi de kategori sırasıyla).
    private var stripThemes: [WordTheme] {
        let all = WordTheme.allCases
        if model.isPremium { return all }
        return all.filter(\.isFree) + all.filter { !$0.isFree }
    }

    private func pick(_ item: WordTheme) {
        if !model.isPremium && !item.isFree {
            showPaywall = true
        } else {
            withAnimation(.easeInOut(duration: 0.2)) { theme = item }
        }
    }

    private var shareButton: some View {
        HStack(spacing: 10) {
            StudioShareButton(action: share)
            if Brand.shareURL != nil {
                Button(action: copyLink) {
                    Image(systemName: linkCopied ? "checkmark" : "link")
                        .font(.headline)
                        .frame(width: 54, height: 54)
                        .background(Color.white.opacity(0.14),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Bağlantıyı kopyala")
                .accessibilityHint("Instagram hikayesindeki bağlantı çıkartmasına yapıştırabilirsin")
            }
        }
        .task(id: linkCopied) {
            guard linkCopied else { return }
            try? await Task.sleep(for: .seconds(2))
            linkCopied = false
        }
    }

    /// İndirme sayfasının bağlantısı panoya: hikayenin "Bağlantı" çıkartmasına yapıştırılır.
    private func copyLink() {
        guard let url = Brand.shareURL else { return }
        UIPasteboard.general.url = url
        withAnimation { linkCopied = true }
    }

    // MARK: - İşler

    private func prepare() {
        guard quiz == nil, case .word(let word) = request.subject else { return }
        quiz = ShareQuiz.options(for: word, store: model.store, native: model.settings.nativeLanguage)
    }

    @MainActor
    private func share() {
        let size = format.size
        let renderer = ImageRenderer(content: card.frame(width: size.width, height: size.height))
        renderer.scale = 3
        renderer.isOpaque = true
        guard let image = renderer.uiImage else {
            failed = true
            return
        }
        SharePresenter.present(image: image, title: shareTitle) { completed in
            guard completed else { return }
            sharedTick += 1
            model.record(.share)
        }
    }

    /// Paylaşım penceresinin başlığında görünen ad.
    private var shareTitle: String {
        switch request.subject {
        case .word(let word):
            return currentKind == .quiz ? String(localized: "Bil bakalım: \(word.text)") : "\(Brand.name) · \(word.text)"
        case .sky:
            return String(localized: "Gökyüzüm · \(model.journey.stars.count) yıldız")
        case .badge(let badge):
            return String(localized: "Rozet: \(badge.title)")
        case .hunt(let word, _):
            return String(localized: "Kelime avı: \(word.text)")
        }
    }
}

/// Stüdyodaki küçük tema önizlemesi.
private struct StudioThemeChip: View {
    let theme: WordTheme
    let selected: Bool
    let locked: Bool
    let scheme: ColorScheme
    let action: () -> Void

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 14, style: .continuous) }

    var body: some View {
        Button(action: action) {
            preview
                .frame(width: 54, height: 54)
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(selected ? Color.white : Color.white.opacity(0.15),
                                       lineWidth: selected ? 3 : 1)
                }
                .overlay(alignment: .topTrailing) {
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(4)
                            .background(Color.black.opacity(0.55), in: Circle())
                            .padding(4)
                    }
                }
                // Küçük resim seçili görünümün (gündüz/gece) haliyle gösterilir.
                .environment(\.colorScheme, scheme)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(theme.title)
        .accessibilityValue(selected ? String(localized: "Seçili") : (locked ? String(localized: "Premium") : ""))
    }

    @ViewBuilder
    private var preview: some View {
        if let thumb = theme.thumbName {
            Image(thumb)
                .resizable()
                .scaledToFill()
        } else {
            Rectangle()
                .fill(theme.swatch)
                .overlay {
                    if theme == .auto {
                        Image(systemName: "sparkles")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
        }
    }
}

/// "Bil bakalım" kartının şıkları.
enum ShareQuiz {
    /// Doğru anlam ve tercihen aynı türden iki yanlış şık; aynı kelimede hep aynı sırada.
    static func options(for word: Word, store: WordStore, native: Language) -> [String]? {
        let correct = word.shortMeaning
        guard !correct.isEmpty else { return nil }
        var rng = SplitMix64(seed: Journey.stableHash(word.id))
        let others = store.siblings(of: word, native: native).filter { $0.id != word.id }
        let same = others.filter { $0.pos == word.pos }.shuffled(using: &rng)
        let rest = others.filter { $0.pos != word.pos }.shuffled(using: &rng)
        var options = [correct]
        for candidate in same + rest {
            let option = candidate.shortMeaning
            if option.isEmpty { continue }
            let duplicate = options.contains {
                $0.compare(option, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }
            if duplicate { continue }
            options.append(option)
            if options.count == 3 { break }
        }
        guard options.count == 3 else { return nil }
        return options.shuffled(using: &rng)
    }
}

// MARK: - Paylaşım penceresi

/// Sistem paylaşım penceresini en üstteki ekranın üzerinde açar; paylaşıldı mı, iptal mi bildirir.
enum SharePresenter {
    @MainActor
    static func present(image: UIImage, title: String, completion: @escaping (Bool) -> Void) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        guard let root = (windows.first { $0.isKeyWindow } ?? windows.first)?.rootViewController else {
            completion(false)
            return
        }
        var top = root
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        let controller = UIActivityViewController(activityItems: [ShareImageItem(image: image, title: title)],
                                                  applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in
            completion(completed)
        }
        if let popover = controller.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 60, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        top.present(controller, animated: true)
    }
}

/// Paylaşılan görsel; paylaşım penceresinin başlığında kartın küçük resmi ve adı görünür.
/// Yalnızca görsel paylaşılır (metin eklenince bazı uygulamalar, ör. Instagram, listeden düşebiliyor);
/// bağlantı kartın üstündeki QR kodda.
final class ShareImageItem: NSObject, UIActivityItemSource {
    let image: UIImage
    let title: String

    init(image: UIImage, title: String) {
        self.image = image
        self.title = title
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        image
    }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        image
    }

    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata? {
        let metadata = LPLinkMetadata()
        metadata.title = title
        let provider = NSItemProvider(object: image)
        metadata.imageProvider = provider
        metadata.iconProvider = provider
        return metadata
    }
}

/// Stüdyonun Paylaş düğmesi: seçili kart temasının renginde (`themeAccent` stüdyoda ayarlanır).
private struct StudioShareButton: View {
    let action: () -> Void
    @Environment(\.accentInk) private var accentInk

    var body: some View {
        Button(action: action) {
            Label("Paylaş", systemImage: "square.and.arrow.up")
                .font(.headline)
                .foregroundStyle(accentInk)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(.tint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Kartı görsel olarak paylaşır ya da fotoğraflarına kaydeder")
    }
}
