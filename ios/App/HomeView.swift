import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.colorScheme) private var scheme
    @State private var showCoach = false
    @State private var showHunt = false
    @State private var knownTick = 0
    @State private var shareRequest: ShareRequest?
    @Environment(\.scenePhase) private var scenePhase
    /// "Widget ekle" hatırlatması kapatıldı mı?
    @AppStorage("widgetTipHidden") private var widgetTipHidden = false
    /// Ana ekranda LIDA widget'ı var mı (öğrenilene kadar var sayılır; hatırlatma yanıp sönmez).
    @State private var widgetOnHome = true
    @State private var showWidgetGuide = false
    @State private var showSearch = false
    @State private var showFavoritePaywall = false
    /// Favori eklenince artar; hafif titreşim bu değere bağlı.
    @State private var favoriteTick = 0
    /// "Sonraki"ye her basışta artar; dokunma titreşimi bu değere bağlı.
    @State private var nextTick = 0
    /// Erişilebilirlik yazı boylarında Biliyorum/Sonraki alt alta dizilir.
    @Environment(\.dynamicTypeSize) private var typeSize

    private var slot: Int { model.settings.slot() }
    private var word: Word? {
        model.store.word(at: model.settings.wordIndex(forSlot: slot), settings: model.settings)
    }
    private var poolCount: Int { model.store.pool(for: model.settings).count }
    private var theme: WordTheme { model.settings.activeTheme }
    /// Manzaranın üstündeki cam yüzeylerin görünümü (koyu cam + beyaz yazı ya da tersi).
    private var glass: ColorScheme { theme.glassScheme(for: scheme) }
    /// Gündüz görünümünde koyu cam (beyaz yazı) ince materyalde açık griye dönüyor, yazı zayıf kalıyordu:
    /// o durumda cam koyulaşır. Gece görünümü değişmez.
    private var strongGlass: Bool { scheme == .light && glass == .dark }

    var body: some View {
        // İçerik ekrana sığmazsa (büyük yazı boyu) kaydırılır; sığarsa ekranı doldurur, alttaki satırlar
        // dipte kalır ve kaydırma sekmez. Üst düğme satırı her boyda güvenli alanın altında kalır.
        GeometryReader { geo in
            ScrollView {
                content
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        // En büyük erişilebilirlik boylarında ekran dağılmasın: AX2'de durur.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        // "Kategoriye göre" temada düğmeler de kelimenin kategorisinin renginde.
        .themeAccent(theme, topic: word?.topic ?? .daily)
        .background {
            // Tam ekran manzara; yazıların hepsi cam yüzeylerde olduğu için karartma gerekmiyor.
            // Dersler ve Pratik de aynı arka planı kullanır (`themedScreen`).
            ThemedScreenBackdrop(theme: theme, topic: word?.topic ?? .daily)
        }
        .sheet(item: $shareRequest) { request in
            ShareStudioView(request: request)
                .environmentObject(model)
                .environmentObject(premium)
        }
        .sheet(isPresented: $showCoach) {
            if let word {
                PronunciationView(word: word)
                    .environmentObject(model)
                    .environmentObject(premium)
            }
        }
        .fullScreenCover(isPresented: $showHunt) {
            CameraHuntView()
                .environmentObject(model)
                .environmentObject(premium)
        }
        .sheet(isPresented: $showWidgetGuide) {
            WidgetGuideView()
                .environmentObject(model)
        }
        .sheet(isPresented: $showSearch) {
            SearchView()
                .environmentObject(model)
                .environmentObject(premium)
        }
        .sheet(isPresented: $showFavoritePaywall) {
            PaywallView(highlight: favoriteLimitNote)
                .environmentObject(premium)
        }
        .haptic(.success, trigger: favoriteTick)
        // Uygulamaya her dönüşte ve Premium değişince: widget ana ekrana eklendiyse hatırlatma
        // kalkar (ücretsizde kilitli orta/büyük ya da Seri widget'ı sayılmaz).
        .task(id: "\(scenePhase)-\(model.isPremium)") {
            guard scenePhase == .active else { return }
            widgetOnHome = await WidgetPresence.current(premium: model.isPremium).home
        }
        #if DRIVER
        // Deneme derlemesi: komutla gezme (DebugDriver.swift): `sheet close` bu ekranın sayfalarını kapatır.
        .onDriver { action in
            if case .close = action {
                shareRequest = nil
                showCoach = false
                showHunt = false
                showWidgetGuide = false
                showSearch = false
                showFavoritePaywall = false
            }
        }
        #endif
    }

    /// Biliyorum/Sonraki düğmelerinin dizilişi: normalde yan yana, erişilebilirlik boylarında alt alta.
    private var actionLayout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
    }

    /// Ekranın içeriği: üst çubuk, kelime kartı, düğmeler, hatırlatma ya da Premium daveti, sayaç.
    private var content: some View {
        VStack(spacing: 20) {
            topBar

            // Kart değişince (.id) eski ve yeni kart bir an birlikte durur; tur işareti ikisini
            // saran kutuda, çerçevesi kaybolmasın. Üste hizalı: boyları farklı iki kart bir arada
            // dururken de kartın (ve mikrofon düğmesinin) üst kenarı yerinden oynamaz.
            ZStack(alignment: .top) {
                if let word {
                    WordCard(word: word,
                             theme: theme,
                             onSpeak: { model.speak(word.text, language: word.language) },
                             onPractice: { showCoach = true },
                             isFavorite: model.isFavorite(word),
                             onFavorite: { toggleFavorite(word) },
                             marksCoach: true)
                        .id(word.id)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .move(edge: .leading).combined(with: .opacity)))
                } else {
                    ContentUnavailableView("Kelime bulunamadı",
                                           systemImage: "text.book.closed",
                                           description: Text("Kişiselleştir'den başka bir kategori ya da Ayarlar'dan başka bir seviye seç."))
                        .padding(.vertical, 24)
                        .background(Material.ultraThinMaterial,
                                    in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .environment(\.colorScheme, glass)
                }
            }
            .coachMark(.wordCard)

            // Erişilebilirlik boylarında yan yana sığmaz ("Bil…"): alt alta. AnyLayout: kimlik değişmez.
            actionLayout {
                ActionButton(title: String(localized: "Biliyorum"), symbol: "checkmark", filled: false,
                             strongGlass: strongGlass) {
                    guard let word else { return }
                    knownTick += 1
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) {
                        model.markKnown(word)
                    }
                }
                ActionButton(title: String(localized: "Sonraki"), symbol: "arrow.right", filled: true) {
                    nextTick += 1
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { model.next() }
                }
                .coachMark(.nextButton)
            }
            .environment(\.colorScheme, glass)
            .disabled(word == nil)
            .haptic(.success, trigger: knownTick)
            .haptic(.tap, trigger: nextTick)

            Spacer(minLength: 0)

            if !widgetTipHidden && !widgetOnHome {
                WidgetTip(onOpen: { showWidgetGuide = true },
                          onClose: { withAnimation { widgetTipHidden = true } },
                          strongGlass: strongGlass)
                    .environment(\.colorScheme, glass)
            } else if !premium.isActive {
                PremiumNudge { model.paywallRequested = true }
            }

            Text("\(model.settings.known.count) kelime biliyorsun · \(poolCount) kelime sırada")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(Material.ultraThinMaterial, in: Capsule())
                .environment(\.colorScheme, glass)
        }
    }

    /// Ücretsiz favori sınırı için ödeme ekranındaki not.
    private var favoriteLimitNote: String {
        let n: Int = AppSettings.freeFavoriteLimit
        return String(localized: "Ücretsiz sürümde en fazla \(n) favori")
    }

    /// Favori aç/kapa. Ücretsiz sınır dolunca ödeme ekranı açılır.
    private func toggleFavorite(_ word: Word) {
        switch model.toggleFavorite(word) {
        case .added:
            favoriteTick += 1
        case .removed:
            break
        case .limitReached:
            showFavoritePaywall = true
        }
    }

    /// Üst çubuk: kamera, arama, seri ve görevler, paylaş; hepsi manzaranın üstünde cam görünümlü.
    private var topBar: some View {
        HStack(spacing: 10) {
            Button { showHunt = true } label: {
                GlassIcon(symbol: "camera.viewfinder")
            }
            .buttonStyle(.plain)
            .coachMark(.cameraButton)
            .accessibilityLabel("Kamerayla kelime avı")

            Button { showSearch = true } label: {
                GlassIcon(symbol: "magnifyingglass")
            }
            .buttonStyle(.plain)
            .coachMark(.searchButton)
            .accessibilityLabel("Kelime ara")

            Spacer(minLength: 0)

            StreakPill(streak: model.journey.currentStreak(),
                       done: model.journey.doneCount(seed: model.settings.seed)) {
                model.tab = .journey
            }

            Spacer(minLength: 0)

            Button {
                if let word { shareRequest = ShareRequest(subject: .word(word)) }
            } label: {
                GlassIcon(symbol: "square.and.arrow.up")
            }
            .buttonStyle(.plain)
            .disabled(word == nil)
            .accessibilityLabel("Kelime kartını paylaş")
            .accessibilityHint("Hikaye ya da bil bakalım kartı hazırlar")
        }
        .environment(\.colorScheme, glass)
    }
}

/// Manzaranın üstünde cam görünümlü kelime kartı.
struct WordCard: View {
    let word: Word
    let theme: WordTheme
    let onSpeak: () -> Void
    let onPractice: () -> Void
    let isFavorite: Bool
    let onFavorite: () -> Void
    /// Mikrofon düğmesi uygulama turunda gösterilsin mi? (Yalnız Bugün ekranındaki kart.)
    var marksCoach: Bool = false
    @Environment(\.colorScheme) private var scheme
    /// Kelimenin boyu yazı boyuyla biraz büyür (üst sınırlı); kartın en baskın öğesi kalır.
    @ScaledMetric(relativeTo: .largeTitle) private var wordSize: CGFloat = 44

    var body: some View {
        let ink = theme.ink(for: scheme)
        VStack(alignment: .leading, spacing: 18) {
            // Kapsül, seviye ve düğmeler tek satıra sığmazsa (büyük yazı boyu) düğmeler alta iner.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    tags(ink: ink)
                    Spacer(minLength: 0)
                    buttons
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        tags(ink: ink)
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        buttons
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(word.text)
                    .font(.system(size: min(wordSize, 60), weight: .heavy, design: .serif))
                    .minimumScaleFactor(0.5)
                    .lineLimit(2)
                    .layoutPriority(1)
                if let reading = word.readingLine {
                    Text(reading)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(ink.opacity(0.8))
                }
                Text(word.posLabel)
                    .font(.subheadline.italic())
                    .foregroundStyle(ink.opacity(0.7))
            }

            Capsule()
                .fill(ink.opacity(0.35))
                .frame(width: 44, height: 3)

            Text(word.meaning)
                .font(.title2.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)

            if !word.example.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("“\(word.example)”")
                        .font(.system(.body, design: .serif))
                        .italic()
                        .foregroundStyle(ink.opacity(0.85))
                    if !word.exampleMeaning.isEmpty {
                        Text(word.exampleMeaning)
                            .font(.callout)
                            .foregroundStyle(ink.opacity(0.65))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(ink)
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Material.ultraThinMaterial)
                .environment(\.colorScheme, theme.glassScheme(for: scheme))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
    }

    /// Kategori kapsülü, seviye ve duygusal kelime işareti.
    private func tags(ink: Color) -> some View {
        HStack(spacing: 8) {
            // Etiket hiçbir zaman harf harf bölünmesin: tek satır, gerekirse biraz küçülür.
            Label(word.topic.shortTitle, systemImage: word.topic.symbol)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(theme.chip(for: scheme), in: Capsule())
                .layoutPriority(2)
            Text(word.level.cefr)
                .font(.caption.weight(.medium))
                .foregroundStyle(ink.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .layoutPriority(1)
            if word.feel {
                Text(verbatim: "💖")
                    .font(.caption)
                    .accessibilityLabel("Duygusal kelime")
            }
        }
    }

    /// Telaffuz koçu, favori ve okunuş düğmeleri.
    private var buttons: some View {
        HStack(spacing: 8) {
            // Tur işareti doğrudan düğmede; `enabled` ile (if/else değil) görünümün kimliği değişmez.
            CircleButton(symbol: "mic.fill", label: String(localized: "Telaffuzunu dene"), action: onPractice)
                .coachMark(.coachButton, enabled: marksCoach)
            CircleButton(symbol: isFavorite ? "heart.fill" : "heart",
                         label: isFavorite ? String(localized: "Favorilerden çıkar") : String(localized: "Favorilere ekle"),
                         action: onFavorite)
            CircleButton(symbol: "speaker.wave.2.fill", label: String(localized: "Okunuşu dinle"), action: onSpeak)
        }
    }
}

/// Seri ve bugünün görevleri; dokununca İlerleme sekmesi açılır.
private struct StreakPill: View {
    let streak: Int
    let done: Int
    let action: () -> Void
    /// Erişilebilirlik boylarında "görev" sığmıyordu ("g…"): kelime gizlenir, noktalar kalır.
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .foregroundStyle(streak > 0 ? AnyShapeStyle(Glow.flame) : AnyShapeStyle(Color.secondary))
                    Text("\(streak)")
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Capsule()
                    .fill(Color.primary.opacity(0.2))
                    .frame(width: 1, height: 16)
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle()
                            .fill(i < done ? AnyShapeStyle(Glow.gradient) : AnyShapeStyle(Color.primary.opacity(0.2)))
                            .frame(width: 8, height: 8)
                    }
                    if !typeSize.isAccessibilitySize {
                        Text("görev")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(Material.ultraThinMaterial, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(streak) günlük seri, bugün \(done)/3 görev")
        .accessibilityHint("İlerleme sekmesini açar")
    }
}

/// Manzaranın üstündeki yuvarlak cam simge.
private struct GlassIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.tint)
            .frame(width: 40, height: 40)
            .background(Material.ultraThinMaterial, in: Circle())
    }
}

/// Kartın üstündeki yuvarlak düğme: temanın renginde.
private struct CircleButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @Environment(\.accentInk) private var accentInk

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(accentInk)
                .frame(width: 40, height: 40)
                .background(.tint, in: Circle())
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Ana ekrandaki büyük düğme. Dolu olan temanın renginde; diğeri manzaranın üstünde cam
/// görünümlü, simgesi temanın renginde (yazı rengi çevredeki renk düzenine uyar).
struct ActionButton: View {
    let title: String
    let symbol: String
    let filled: Bool
    /// Cam düğmede daha koyu zemin (gündüz görünümünde koyu cam + beyaz yazı okunsun).
    var strongGlass: Bool = false
    let action: () -> Void
    @Environment(\.accentInk) private var accentInk

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(filled ? AnyShapeStyle(accentInk) : AnyShapeStyle(.tint))
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .foregroundStyle(filled ? accentInk : Color.primary)
            .background {
                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                if filled {
                    shape.fill(.tint)
                } else if strongGlass {
                    ZStack {
                        shape.fill(Material.regularMaterial)
                        shape.fill(Color.black.opacity(0.22))
                    }
                } else {
                    shape.fill(Material.ultraThinMaterial)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sekmelerin tema arka planı

/// Sekmelerin ana ekranlarındaki (Bugün, Dersler, Pratik) tam ekran tema arka planı: fotoğraf ya da
/// çizim temasında dikey manzara (gündüz/gece görseli telefonun görünümünü izler), renk temasında
/// gradyan. Tema `AppSettings.activeTheme`'den gelir (Premium kuralı orada).
struct ThemedScreenBackdrop: View {
    let theme: WordTheme
    var topic: Topic = .daily
    /// Üstte başlığı ve durum çubuğunu okutan yumuşak gölge (karartma ya da açık temada aydınlatma).
    var titleShade = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ThemedBackground(theme: theme, topic: topic, symbolSize: 260, tall: true, scrim: 0)
            .overlay(alignment: .top) {
                if titleShade {
                    let tone: Color = theme.glassScheme(for: scheme) == .dark ? .black : .white
                    LinearGradient(colors: [tone.opacity(0.45), tone.opacity(0)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 240)
                        .allowsHitTesting(false)
                }
            }
            .ignoresSafeArea()
            // Arka plan süs: VoiceOver okumaz.
            .accessibilityHidden(true)
    }
}

/// Sekme ekranını temanın arka planına oturtur (Dersler, Pratik). İçerik temanın cam görünümünü
/// alır (`glassScheme`: açık fotoğrafta açık cam + koyu yazı, diğerlerinde koyu cam + beyaz yazı);
/// arka plan telefonun gerçek görünümüyle çizilir. Kartlar `screenGlass` ile cam zemine oturur.
struct ThemedScreen: ViewModifier {
    let theme: WordTheme
    let topic: Topic
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, theme.glassScheme(for: scheme))
            .background {
                ThemedScreenBackdrop(theme: theme, topic: topic, titleShade: true)
            }
    }
}

/// Gezinme çubuğunun (büyük başlık, durum çubuğu) görünümü temanın camına uyar. Zemin sistemde kalır.
struct ThemedNavigationBar: ViewModifier {
    let theme: WordTheme
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.toolbarColorScheme(theme.glassScheme(for: scheme), for: .navigationBar)
    }
}

extension View {
    /// Gezinme çubuğu temanın cam görünümünde (`themedScreen` ile birlikte, aynı kök görünüme).
    func themedNavigationBar(_ theme: WordTheme) -> some View {
        modifier(ThemedNavigationBar(theme: theme))
    }

    /// Tema arka planı ve cam görünümü (NavigationStack'in içindeki kök görünüme uygulanır).
    func themedScreen(_ theme: WordTheme, topic: Topic = .daily) -> some View {
        modifier(ThemedScreen(theme: theme, topic: topic))
    }

    /// Manzaranın üstündeki cam kart zemini: yazılar fotoğraf üstünde de okunur kalır.
    func screenGlass<S: InsettableShape>(_ shape: S) -> some View {
        background(.regularMaterial, in: shape)
            .overlay { shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 1) }
    }

    /// iOS 17-18: sekme çubuğunun zemini dolu, manzara üstünde simgeler okunsun (Bugün'deki gibi).
    /// iOS 26'da sistemin cam sekme çubuğu kendini ayarlar; dokunulmaz.
    @ViewBuilder
    func solidTabBarOverTheme() -> some View {
        if #available(iOS 26, *) {
            self
        } else {
            self.toolbarBackground(.visible, for: .tabBar)
        }
    }
}
