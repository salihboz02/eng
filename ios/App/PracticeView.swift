import SwiftUI

/// Pratik sekmesi: selamlama ve kalan hak, aralıklı tekrar, "Günün oyunu" ve oyun ızgarası.
struct PracticeView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(CoachTour.self) private var tour: CoachTour?
    /// Bir kez oynanan oyunlar (virgülle ayrılmış ham değerler); "Yeni" rozeti oynanana dek görünür.
    @AppStorage(PracticePlayed.key) private var played = ""
    @State private var run: PracticeRun?
    @State private var showPaywall = false
    @State private var favoritesRun = false
    /// Erişilebilirlik yazı boylarında hak rozeti tek satıra zorlanmaz (ekrandan taşıyordu).
    @Environment(\.dynamicTypeSize) private var typeSize

    private var remaining: Int { model.remainingUses(.practice) }
    private var locked: Bool { !premium.isActive && remaining == 0 }
    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    /// Arka planın kategorisi ("Kategoriye göre" temada): Bugün ekranındaki kelimeninki, sekmeler aynı görünsün.
    /// Yalnız "Kategoriye göre" temada hesaplanır; diğer temalarda kategori arka planı değiştirmez.
    private var screenTopic: Topic {
        let s = model.settings
        guard s.activeTheme == .auto else { return .daily }
        return model.store.word(at: s.wordIndex(forSlot: s.slot()), settings: s)?.topic ?? .daily
    }

    var body: some View {
        let pick = dailyPick
        let games = PracticeMode.games
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header
                        ReviewBanner(due: model.journey.dueReviews().count, boxes: boxCounts) {
                            start(.review)
                        }
                        // Tur öne çıkan kartı ve ızgaranın ilk satırını gösterir (hepsi küçük ekrana sığmaz).
                        VStack(alignment: .leading, spacing: 12) {
                            FeaturedGameCard(mode: pick.mode, pathLabel: pick.pathLabel,
                                             detail: pick.task?.title ?? pick.mode.subtitle,
                                             best: model.bestScore(pick.mode.rawValue),
                                             locked: locked && pick.task == nil) {
                                startPick(pick)
                            }
                            Text("Oyunlar")
                                .font(.title3.weight(.bold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .screenGlass(Capsule())
                                .padding(.top, 6)
                            LazyVGrid(columns: columns, spacing: 12) {
                                ForEach(Array(games.prefix(2))) { mode in
                                    tile(mode)
                                }
                            }
                        }
                        .coachMark(.practiceGames)
                        .id(CoachMarkID.practiceGames)
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(Array(games.dropFirst(2))) { mode in
                                tile(mode)
                            }
                        }
                        FavoritesRow(count: model.favoriteCount) {
                            start(.quiz, favoritesOnly: true)
                        }
                        .padding(.top, 4)
                        Text(footnote)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .screenGlass(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .padding(.top, 2)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                // Uygulama turu ekran dışındaki yeri isterse ortaya kaydırılır.
                .onChange(of: tour?.scrollTarget, initial: true) { _, target in
                    guard target == .practiceGames else { return }
                    withAnimation(.easeInOut(duration: 0.35)) {
                        proxy.scrollTo(CoachMarkID.practiceGames, anchor: .center)
                    }
                }
            }
            // Seçili tema arka planda (Bugün ekranındaki gibi); kartlar cam zeminde.
            .themedScreen(model.settings.activeTheme, topic: screenTopic)
            .navigationTitle("Pratik")
            // Başlık ve durum çubuğu temanın cam görünümünde (açık fotoğrafta koyu, diğerlerinde beyaz).
            // Çubuk zemini sistemde kalır: en üstte saydam, kaydırınca iOS 17-18'de cam, iOS 26'da kenar bulanıklığı.
            .themedNavigationBar(model.settings.activeTheme)
        }
        .solidTabBarOverTheme()
        .fullScreenCover(item: $run) { run in
            PracticeSessionView(mode: run.mode, creditAs: run.creditAs)
                .environmentObject(model)
                .environmentObject(premium)
        }
        .fullScreenCover(isPresented: $favoritesRun) {
            PracticeSessionView(mode: .quiz, favoritesOnly: true)
                .environmentObject(model)
                .environmentObject(premium)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(highlight: String(localized: "Bugünkü \(DailyUsage.freeLimit) ücretsiz oyun turun bitti"))
                .environmentObject(premium)
                // Sıklık sayacına sayılır (PaywallSchedule): kısa süre içinde kendiliğinden bir daha açılmasın.
                .onAppear { PaywallSchedule.recordShown() }
        }
        #if DRIVER
        // Deneme derlemesi: komutla gezme (DebugDriver.swift). Oyun günlük hak düşmeden açılır.
        .onDriver { action in
            switch action {
            case .game(let mode):
                run = PracticeRun(mode: mode, creditAs: nil)
            case .close:
                run = nil
                favoritesRun = false
                showPaywall = false
            default:
                break
            }
        }
        #endif
    }

    // MARK: Üst bölüm

    /// Selamlama ve kalan hak. Hak rozeti hiç kesilmez (`fixedSize`): başlığın yanında en az ~120 pt
    /// yer kalıyorsa yan yana (başlık gerekirse iki satır), kalmıyorsa (dar ekran, uzun çeviri, büyük
    /// yazı) rozet başlığın altına iner. Erişilebilirlik boylarında rozet yatayda sabitlenmez, satır kaydırır.
    private var header: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                headerTitle
                    .frame(minWidth: 0, idealWidth: 120, maxWidth: .infinity, alignment: .leading)
                usesButton
            }
            VStack(alignment: .leading, spacing: 10) {
                headerTitle
                    .frame(maxWidth: .infinity, alignment: .leading)
                usesButton
            }
        }
        .padding(14)
        .screenGlass(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var headerTitle: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(greeting)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("Bugün ne oynayalım?")
                .font(.title2.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var usesButton: some View {
        Button {
            if !premium.isActive { showPaywall = true }
        } label: {
            usesChip
        }
        .buttonStyle(PressScaleStyle())
        .disabled(premium.isActive)
        .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
    }

    private var usesChip: some View {
        let count = remaining
        return Group {
            if premium.isActive {
                Label("Premium · sınırsız", systemImage: "crown.fill")
            } else {
                Label("Bugün \(count) tur kaldı", systemImage: count > 0 ? "bolt.fill" : "bolt.slash.fill")
            }
        }
        .font(.footnote.weight(.bold))
        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
        .multilineTextAlignment(.leading)
        .foregroundStyle(premium.isActive ? AnyShapeStyle(Glow.gradient) : AnyShapeStyle(Color.primary))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .practiceGlass(Capsule())
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return String(localized: "Günaydın")
        case 12..<18: return String(localized: "İyi günler")
        case 18..<23: return String(localized: "İyi akşamlar")
        default: return String(localized: "İyi geceler")
        }
    }

    private func tile(_ mode: PracticeMode) -> some View {
        GameTile(mode: mode, locked: locked,
                 isNew: mode.isNew && !PracticePlayed.contains(played, mode),
                 best: model.bestScore(mode.rawValue)) {
            start(mode)
        }
    }

    /// Kutulardaki kelime sayıları (1…5).
    private var boxCounts: [Int] {
        var counts = Array(repeating: 0, count: 5)
        for card in model.journey.review.values {
            counts[min(max(card.box, 1), 5) - 1] += 1
        }
        return counts
    }

    private var footnote: String {
        premium.isActive
            ? String(localized: "Premium: oyunlar sınırsız. Doğru ve yanlışların görevlere ve tekrar kutularına işlenir.")
            : String(localized: "Ücretsiz sürümde günde \(DailyUsage.freeLimit) oyun turu; bugün \(remaining) tur kaldı. Tekrar herkese sınırsız.")
    }

    // MARK: Günün oyunu

    /// Öne çıkan oyun: yol haritasının süren (ya da bugün başlayabilecek) gününde bitmemiş bir oyun
    /// görevi varsa o; yoksa tohum ve takvim gününe göre her gün başka bir oyun.
    private var dailyPick: DailyPick {
        let journey = model.journey
        var tasks: [PathTask] = []
        if journey.isPathDayActive {
            tasks = journey.pathTasks.indices
                .filter { !journey.isPathTaskDone($0) }
                .map { journey.pathTasks[$0] }
        } else if model.canStartPathDay {
            tasks = PathPlan.template(for: journey.pathDay)
        }
        if let task = tasks.first(where: { !$0.bonus && PathTaskKind.games.contains($0.kind) }),
           let mode = PracticeMode(rawValue: task.kind.rawValue) {
            let n = journey.pathDay
            return DailyPick(mode: mode, task: task, pathLabel: String(localized: "Yol görevi · \(n). gün"))
        }
        let games = PracticeMode.games
        let dayNumber = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        let offset = Int(model.settings.seed % 97)
        return DailyPick(mode: games[(dayNumber + offset) % games.count], task: nil, pathLabel: nil)
    }

    /// Günün oyununu başlatır. Yol görevi ise yol haritasındaki gibi hak düşmez; oyuna kelime
    /// yetmezse hızlı test açılır ve sonuç görevin oyunu sayılır.
    private func startPick(_ pick: DailyPick) {
        guard pick.task != nil else {
            start(pick.mode)
            return
        }
        let content = PracticeBuilder.make(pick.mode, settings: model.settings, journey: model.journey,
                                           store: model.store)
        if pick.mode != .quiz, case .empty = content {
            run = PracticeRun(mode: .quiz, creditAs: pick.mode)
        } else {
            run = PracticeRun(mode: pick.mode, creditAs: nil)
        }
    }

    /// Oyunu başlatır; günlük hak mod için normal şekilde düşer.
    private func start(_ mode: PracticeMode, favoritesOnly: Bool = false) {
        // Favori yetmiyorsa hak düşmeden açılır; oturum "en az 4 kelime" uyarısını gösterir.
        if favoritesOnly && model.favoriteCount < 4 {
            favoritesRun = true
            return
        }
        if mode.isFree || model.useFeature(.practice) {
            if favoritesOnly {
                favoritesRun = true
            } else {
                run = PracticeRun(mode: mode, creditAs: nil)
            }
        } else {
            showPaywall = true
        }
    }
}

/// Açılan oyun turu (Pratik sekmesi). `creditAs`: kelime yetmeyince açılan hızlı testin sayılacağı oyun.
private struct PracticeRun: Identifiable {
    let id = UUID()
    let mode: PracticeMode
    let creditAs: PracticeMode?
}

/// Günün oyunu: oyun, varsa yol görevi ve rozet metni.
private struct DailyPick {
    let mode: PracticeMode
    let task: PathTask?
    let pathLabel: String?
}

/// Bir kez oynanan oyunların listesi (UserDefaults.standard, "practice.played"): "Yeni" rozeti için.
enum PracticePlayed {
    static let key = "practice.played"

    static func contains(_ stored: String, _ mode: PracticeMode) -> Bool {
        stored.split(separator: ",").contains { $0 == Substring(mode.rawValue) }
    }

    static func adding(_ mode: PracticeMode, to stored: String) -> String {
        contains(stored, mode) ? stored : (stored.isEmpty ? mode.rawValue : stored + "," + mode.rawValue)
    }
}

/// Öne çıkan "Günün oyunu" kartı: büyük gradyan, simge, açıklama, Oyna düğmesi; yol görevi rozeti.
private struct FeaturedGameCard: View {
    let mode: PracticeMode
    let pathLabel: String?
    let detail: String
    let best: Int?
    let locked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Label("Günün oyunu", systemImage: "sparkles")
                        .font(.caption.weight(.heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.22), in: Capsule())
                    if let pathLabel {
                        Label(pathLabel, systemImage: "map.fill")
                            .font(.caption.weight(.heavy))
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.22), in: Capsule())
                    }
                    Spacer(minLength: 0)
                    if locked {
                        PremiumBadge()
                    }
                }
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(mode.title)
                            .font(.title2.weight(.heavy))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(Color.white.opacity(0.9))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: mode.symbol)
                        .font(.system(size: 34, weight: .bold))
                        .frame(width: 72, height: 72)
                        .background(Color.white.opacity(0.2), in: Circle())
                        .overlay { Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1) }
                        .accessibilityHidden(true)
                }
                HStack(spacing: 10) {
                    Label("Oyna", systemImage: "play.fill")
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(Color.black.opacity(0.85))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(Color.white, in: Capsule())
                    if let value = best {
                        Label("En iyi: \(value)", systemImage: "trophy.fill")
                            .font(.subheadline.weight(.bold))
                    }
                    if let count = mode.timeLimit {
                        Label("\(count) sn", systemImage: "timer")
                            .font(.subheadline.weight(.bold))
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack(alignment: .bottomTrailing) {
                    mode.gradient
                    LinearGradient(colors: [.clear, .black.opacity(0.18)], startPoint: .top, endPoint: .bottom)
                    Circle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: 220, height: 220)
                        .offset(x: 70, y: 90)
                    Image(systemName: mode.symbol)
                        .font(.system(size: 120, weight: .black))
                        .foregroundStyle(Color.white.opacity(0.08))
                        .rotationEffect(.degrees(-14))
                        .offset(x: 24, y: 30)
                }
                .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: .black.opacity(0.16), radius: 18, y: 10)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Oyun ızgarasındaki kart: gradyan, büyük simge, açıklama; "Yeni", en iyi skor ve Premium rozetleri.
private struct GameTile: View {
    let mode: PracticeMode
    let locked: Bool
    let isNew: Bool
    let best: Int?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: mode.symbol)
                        .font(.system(size: 22, weight: .bold))
                        .frame(width: 46, height: 46)
                        .background(Color.white.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    if locked {
                        PremiumBadge()
                    } else if isNew {
                        Text("Yeni")
                            .font(.system(size: 11, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(Color.black.opacity(0.8))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.white, in: Capsule())
                    }
                }
                Spacer(minLength: 4)
                Text(mode.title)
                    .font(.headline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                Text(mode.subtitle)
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.88))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if let value = best {
                    Label("En iyi: \(value)", systemImage: "trophy.fill")
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.22), in: Capsule())
                }
            }
            .foregroundStyle(.white)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 182, alignment: .topLeading)
            .background {
                ZStack(alignment: .bottomTrailing) {
                    mode.gradient
                    LinearGradient(colors: [.clear, .black.opacity(0.22)], startPoint: .top, endPoint: .bottom)
                    Image(systemName: mode.symbol)
                        .font(.system(size: 76, weight: .black))
                        .foregroundStyle(Color.white.opacity(0.10))
                        .rotationEffect(.degrees(-14))
                        .offset(x: 18, y: 18)
                }
                .accessibilityHidden(true)
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.10), radius: 10, y: 5)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// Favori kelimelerle test satırı: kelime sayısı ve kısa açıklama.
private struct FavoritesRow: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(Glow.gradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Favorilerim")
                        .font(.headline)
                    Text("Yalnızca favori kelimelerinle test")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Favorilerinde \(count) kelime var")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(14)
            .screenGlass(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Tekrar kartı: zamanı gelen kelime sayısı ve 5 kutunun doluluğu.
private struct ReviewBanner: View {
    let due: Int
    let boxes: [Int]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Image(systemName: PracticeMode.review.symbol)
                        .font(.system(size: 22, weight: .bold))
                        .frame(width: 52, height: 52)
                        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Tekrar")
                            .font(.title3.weight(.bold))
                        Text(due > 0 ? "\(due) kelimenin tekrar zamanı geldi" : "Bugün tekrar zamanı gelen kelime yok")
                            .font(.subheadline)
                            .foregroundStyle(Color.white.opacity(0.85))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "play.fill")
                        .font(.system(size: 16, weight: .bold))
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.22), in: Circle())
                        .accessibilityHidden(true)
                }
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(0..<5, id: \.self) { i in
                        VStack(spacing: 4) {
                            Text("\(boxes[i])")
                                .font(.caption.weight(.bold))
                                .monospacedDigit()
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.white.opacity(0.3 + 0.12 * Double(i)))
                                .frame(height: barHeight(i))
                            Text("\(i + 1). kutu")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color.white.opacity(0.75))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Kutular: \(boxes.map(String.init).joined(separator: ", "))")
                Text("Doğru bildiğin kelime bir üst kutuya geçer ve daha seyrek sorulur: 1, 2, 4, 8, 16 gün.")
                    .font(.caption)
                    .foregroundStyle(Color.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white)
            .padding(18)
            .background(PracticeMode.review.gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func barHeight(_ i: Int) -> CGFloat {
        let most = max(boxes.max() ?? 0, 1)
        return 6 + 40 * CGFloat(boxes[i]) / CGFloat(most)
    }
}

// MARK: - Oyun oturumu

/// Tam ekran oyun: soruları hazırlar, oyunu oynatır, sonucu gösterir.
struct PracticeSessionView: View {
    let mode: PracticeMode
    /// Yalnızca favori kelimelerle oyna (Pratik → Favorilerim).
    var favoritesOnly = false
    /// Sonuç bu oyun sayılsın (yol haritası: istenen oyuna kelime yetmeyince hızlı test açılır).
    var creditAs: PracticeMode? = nil
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @State private var content: PracticeContent?
    @State private var outcome: PracticeOutcome?
    @State private var gainedXP = 0
    @State private var startXP = 0
    @State private var round = 0
    @State private var showPaywall = false
    /// Bu turda en iyi skor geçildi mi (Doğru mu yanlış mı, Kelime yağmuru) ve güncel en iyi skor.
    @State private var newRecord = false
    @State private var best: Int?
    /// En az bir tur bitti: ekran kapanınca ödeme ekranı için uygun an (PaywallGate .milestone).
    @State private var finishedRound = false
    /// Oturumda (günlük hak bitince) ödeme ekranı gösterildi: kapanınca bir daha denenmez.
    @State private var paywallShown = false
    @AppStorage(PracticePlayed.key) private var played = ""

    init(mode: PracticeMode, favoritesOnly: Bool = false, creditAs: PracticeMode? = nil) {
        self.mode = mode
        self.favoritesOnly = favoritesOnly
        self.creditAs = creditAs
    }

    var body: some View {
        NavigationStack {
            Group {
                if let outcome {
                    PracticeResultView(mode: mode, outcome: outcome, xp: gainedXP,
                                       newRecord: newRecord, best: best,
                                       onAgain: again, onDone: { dismiss() })
                } else if let content {
                    game(content)
                        .id(round)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(favoritesOnly ? String(localized: "Favorilerim") : mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Kapat")
                }
            }
        }
        .overlay(alignment: .top) { ToastOverlay() }
        .task(id: round) { prepare() }
        .onDisappear {
            if finishedRound && !paywallShown { model.notePaywallMoment() }
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(highlight: String(localized: "Bugünkü \(DailyUsage.freeLimit) ücretsiz oyun turun bitti"))
                .environmentObject(premium)
                // Sıklık sayacına sayılır: kısa süre içinde kendiliğinden bir daha açılmasın.
                .onAppear {
                    paywallShown = true
                    PaywallSchedule.recordShown()
                }
        }
    }

    @ViewBuilder
    private func game(_ content: PracticeContent) -> some View {
        switch content {
        case .choices(let questions, let note):
            ChoiceGame(mode: mode, questions: questions, note: note, onFinish: finish)
        case .letters(let puzzles):
            LetterGame(puzzles: puzzles, onFinish: finish)
        case .match(let words):
            MatchGame(words: words, onFinish: finish)
        case .statements(let items):
            TrueFalseGame(items: items, limit: mode.timeLimit ?? 60, onFinish: finish)
        case .dictation(let words):
            DictationGame(words: words, onFinish: finish)
        case .rain(let questions):
            RainGame(questions: questions, onFinish: finish)
        case .memory(let words):
            MemoryGame(words: words, onFinish: finish)
        case .empty(let message):
            ContentUnavailableView("Kelime yetmedi", systemImage: "text.book.closed",
                                   description: Text(message))
        }
    }

    private func prepare() {
        startXP = model.journey.xp
        outcome = nil
        newRecord = false
        best = nil
        content = PracticeBuilder.make(mode, settings: model.settings, journey: model.journey, store: model.store,
                                       favoritesOnly: favoritesOnly)
    }

    private func finish(_ result: PracticeOutcome) {
        // Tekrarda her cevap ayrı işlenir; oyunlarda tur sonunda.
        if mode != .review {
            model.record(.practice(correct: result.correct, total: result.total, mode: (creditAs ?? mode).rawValue))
        }
        // Skorlu oyunlarda (Doğru mu yanlış mı, Kelime yağmuru) en iyi skor; favori turu sayılmaz.
        if (mode == .trueFalse || mode == .rain) && !favoritesOnly && creditAs == nil {
            newRecord = model.noteBest(mode.rawValue, score: result.correct)
            best = model.bestScore(mode.rawValue)
        }
        played = PracticePlayed.adding(mode, to: played)
        gainedXP = max(0, model.journey.xp - startXP)
        outcome = result
        finishedRound = true
    }

    private func again() {
        if mode.isFree || model.useFeature(.practice) {
            round += 1
        } else {
            showPaywall = true
        }
    }
}

// MARK: - Çoktan seçmeli oyunlar (hızlı test, dinle ve bul, boşluk doldur, tekrar)

private struct ChoiceGame: View {
    let mode: PracticeMode
    let questions: [ChoiceQuestion]
    let note: String?
    let onFinish: (PracticeOutcome) -> Void
    @EnvironmentObject private var model: AppModel
    @State private var index = 0
    @State private var picked: Int?
    @State private var correct = 0
    @State private var missed: [Word] = []
    @State private var tick = 0
    @State private var lastRight = false

    private var question: ChoiceQuestion { questions[min(index, questions.count - 1)] }

    var body: some View {
        VStack(spacing: 16) {
            RoundHeader(index: index, total: questions.count, correct: correct)
            if let note, index == 0, picked == nil {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
            prompt
                .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { i, option in
                    OptionButton(text: option, mark: mark(for: i)) { choose(i) }
                }
            }
            if let picked, picked != question.answer {
                Button(action: advance) {
                    Text(index + 1 < questions.count ? "Devam" : "Sonuçları gör")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.accent)
            }
        }
        .padding(20)
        .haptic(trigger: tick) { _, _ in lastRight ? HapticEvent.success : HapticEvent.error }
        .onAppear(perform: playIfNeeded)
        .onChange(of: index) { playIfNeeded() }
    }

    @ViewBuilder
    private var prompt: some View {
        let word = question.word
        switch question.prompt {
        case .word:
            VStack(spacing: 8) {
                Text("Anlamı hangisi?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(word.text)
                    .font(.system(size: 40, weight: .bold, design: .serif))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                if let reading = word.readingLine {
                    Text(reading)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                SpeakButton(word: word)
            }
        case .meaning:
            VStack(spacing: 8) {
                Text("Hangi kelime?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(word.meaning)
                    .font(.system(size: 28, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                if picked != nil {
                    SpeakButton(word: word)
                }
            }
        case .audio:
            VStack(spacing: 14) {
                Text("Duyduğun kelime hangisi?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button { model.speak(word.text, language: word.language) } label: {
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 120, height: 120)
                        .background(mode.gradient, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tekrar dinle")
                if picked != nil {
                    Text("\(word.text) · \(word.shortMeaning)")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                }
            }
        case .sentence(let sentence):
            VStack(spacing: 10) {
                Text("Boşluğa hangi kelime gelir?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(picked == nil ? sentence : word.example)
                    .font(.system(size: 24, weight: .medium, design: .serif))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                Text(word.exampleMeaning.isEmpty ? String(localized: "İpucu: \(word.meaning)") : word.exampleMeaning)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        case .synonym:
            // Sınav paketleri: kelime gösterilir, şıklar İngilizce eş anlamlılar.
            VStack(spacing: 8) {
                Text("Eş anlamlısı hangisi?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(word.text)
                    .font(.system(size: 40, weight: .bold, design: .serif))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                if picked != nil {
                    Text(word.shortMeaning)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                SpeakButton(word: word)
            }
        }
    }

    private func mark(for i: Int) -> OptionButton.Mark {
        guard let picked else { return .idle }
        if i == question.answer { return .right }
        return i == picked ? .wrong : .dimmed
    }

    private func choose(_ i: Int) {
        guard picked == nil else { return }
        picked = i
        let right = i == question.answer
        lastRight = right
        tick += 1
        if right {
            correct += 1
        } else {
            missed.append(question.word)
        }
        if mode == .review {
            model.review(question.word, correct: right)
        } else if !right {
            model.missed(question.word)
        }
        // Doğruysa kendiliğinden geçer; yanlışsa doğru cevabı görsün diye "Devam" bekler.
        if right {
            let current = index
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 750_000_000)
                if index == current && picked != nil { advance() }
            }
        }
    }

    private func advance() {
        if index + 1 < questions.count {
            picked = nil
            index += 1
        } else {
            onFinish(PracticeOutcome(correct: correct, total: questions.count, missed: missed))
        }
    }

    private func playIfNeeded() {
        if case .audio = question.prompt {
            model.speak(question.word.text, language: question.word.language)
        }
    }
}

/// Şık düğmesi: cevaptan sonra doğrusu yeşil, seçilen yanlış kırmızı. Seviye testi de kullanır.
struct OptionButton: View {
    enum Mark {
        case idle, right, wrong, dimmed
    }

    let text: String
    let mark: Mark
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(text)
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if mark == .right {
                    Image(systemName: "checkmark.circle.fill")
                } else if mark == .wrong {
                    Image(systemName: "xmark.circle.fill")
                }
            }
            .foregroundStyle(mark == .right || mark == .wrong ? Color.white : Color.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.primary.opacity(mark == .idle ? 0.08 : 0), lineWidth: 1)
            }
            .opacity(mark == .dimmed ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(mark == .idle)
        .accessibilityValue(mark == .right ? "Doğru cevap" : mark == .wrong ? "Yanlış" : "")
    }

    private var fill: Color {
        switch mark {
        case .right: return Color(red: 0.18, green: 0.68, blue: 0.40)
        case .wrong: return Color(red: 0.90, green: 0.30, blue: 0.30)
        default: return Color(.secondarySystemGroupedBackground)
        }
    }
}

/// Tur ilerlemesi ve doğru sayısı.
struct RoundHeader: View {
    let index: Int
    let total: Int
    let correct: Int

    var body: some View {
        HStack(spacing: 12) {
            ProgressView(value: Double(index), total: Double(max(total, 1)))
            Text("\(min(index + 1, total))/\(total)")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            Label("\(correct)", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.green)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Soru \(min(index + 1, total)) / \(total), \(correct) doğru")
    }
}

struct SpeakButton: View {
    let word: Word
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Button { model.speak(word.text, language: word.language) } label: {
            Image(systemName: "speaker.wave.2.fill")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(.tint.opacity(0.12), in: Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .accessibilityLabel("Okunuşu dinle")
    }
}

// MARK: - Harfleri diz

private struct LetterGame: View {
    let puzzles: [LetterPuzzle]
    let onFinish: (PracticeOutcome) -> Void
    @EnvironmentObject private var model: AppModel
    @State private var index = 0
    @State private var chosen: [LetterPuzzle.Tile] = []
    @State private var tries = 0
    @State private var phase = Phase.playing
    @State private var correct = 0
    @State private var missed: [Word] = []
    @State private var tick = 0
    @State private var shake: CGFloat = 0

    private enum Phase {
        case playing, solved, revealed
    }

    private var puzzle: LetterPuzzle { puzzles[min(index, puzzles.count - 1)] }
    private var answerLetters: [String] { puzzle.answer.map { String($0) } }

    var body: some View {
        VStack(spacing: 18) {
            RoundHeader(index: index, total: puzzles.count, correct: correct)
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                Text("Bu anlama gelen kelimeyi kur")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(puzzle.word.meaning)
                    .font(.system(size: 26, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                Text(puzzle.word.posLabel)
                    .font(.subheadline.italic())
                    .foregroundStyle(.secondary)
            }
            slots
                .modifier(Shake(amount: shake))
            Spacer(minLength: 0)
            tiles
            controls
        }
        .padding(20)
        .haptic(trigger: tick) { _, _ in phase == .solved ? HapticEvent.success : HapticEvent.error }
    }

    private var slots: some View {
        HStack(spacing: 6) {
            ForEach(0..<answerLetters.count, id: \.self) { i in
                let letter = i < chosen.count ? chosen[i].letter : (phase == .revealed ? answerLetters[i] : "")
                Text(letter)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(phase == .playing ? Color.primary : Color.white)
                    .frame(maxWidth: 40)
                    .frame(height: 48)
                    .background(slotFill(i), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onTapGesture { removeFrom(i) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(chosen.isEmpty ? String(localized: "Boş") : chosen.map(\.letter).joined())
    }

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 50, maximum: 64), spacing: 10)], spacing: 10) {
            ForEach(puzzle.tiles) { tile in
                let used = chosen.contains(tile)
                Button { add(tile) } label: {
                    Text(tile.letter)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Color(.secondarySystemGroupedBackground),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .shadow(color: .black.opacity(0.08), radius: 2, y: 2)
                }
                .buttonStyle(.plain)
                .opacity(used ? 0.15 : 1)
                .allowsHitTesting(!used && phase == .playing)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            if phase == .playing {
                Button(action: removeLast) {
                    Label("Sil", systemImage: "delete.left")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(chosen.isEmpty)
                Button(action: reveal) {
                    Label("Göster", systemImage: "eye")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            } else {
                Button(action: advance) {
                    Text(index + 1 < puzzles.count ? "Devam" : "Sonuçları gör")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.accent)
            }
        }
        .controlSize(.large)
    }

    private func slotFill(_ i: Int) -> AnyShapeStyle {
        switch phase {
        case .solved: return AnyShapeStyle(Color(red: 0.18, green: 0.68, blue: 0.40))
        case .revealed: return AnyShapeStyle(Color(red: 0.95, green: 0.55, blue: 0.20))
        case .playing:
            return i < chosen.count ? AnyShapeStyle(.tint.opacity(0.18)) : AnyShapeStyle(Color(.tertiarySystemFill))
        }
    }

    private func add(_ tile: LetterPuzzle.Tile) {
        guard phase == .playing, !chosen.contains(tile) else { return }
        chosen.append(tile)
        if chosen.count == puzzle.tiles.count { check() }
    }

    private func removeLast() {
        guard phase == .playing, !chosen.isEmpty else { return }
        chosen.removeLast()
    }

    private func removeFrom(_ i: Int) {
        guard phase == .playing, i < chosen.count else { return }
        chosen.removeSubrange(i...)
    }

    private func check() {
        if chosen.map(\.letter).joined() == puzzle.answer {
            phase = .solved
            correct += 1
            tick += 1
            model.speak(puzzle.word.text, language: puzzle.word.language)
            let current = index
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_100_000_000)
                if index == current && phase == .solved { advance() }
            }
        } else {
            tries += 1
            tick += 1
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
            if tries >= 2 {
                reveal()
            } else {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    if phase == .playing { chosen = [] }
                }
            }
        }
    }

    private func reveal() {
        guard phase == .playing else { return }
        phase = .revealed
        chosen = []
        missed.append(puzzle.word)
        model.missed(puzzle.word)
        model.speak(puzzle.word.text, language: puzzle.word.language)
    }

    private func advance() {
        if index + 1 < puzzles.count {
            index += 1
            chosen = []
            tries = 0
            phase = .playing
        } else {
            onFinish(PracticeOutcome(correct: correct, total: puzzles.count, missed: missed))
        }
    }
}

/// Yanlış denemede yatay sallanma.
struct Shake: GeometryEffect {
    var amount: CGFloat

    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(amount * .pi * 4), y: 0))
    }
}

// MARK: - Eşleştir

private struct MatchGame: View {
    let words: [Word]
    let onFinish: (PracticeOutcome) -> Void
    @EnvironmentObject private var model: AppModel
    @State private var left: [Word] = []
    @State private var right: [Word] = []
    @State private var pickedLeft: String?
    @State private var pickedRight: String?
    @State private var matched: Set<String> = []
    @State private var flashing: Set<String> = []
    @State private var missed: Set<String> = []
    @State private var start = Date()
    @State private var tick = 0
    @State private var lastRight = false

    private enum Side {
        case left, right
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label {
                    Text(start, style: .timer)
                        .monospacedDigit()
                } icon: {
                    Image(systemName: "stopwatch")
                }
                Spacer()
                Text("\(matched.count)/\(words.count) eşleşti")
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.semibold))
            Text("Önce bir kelimeye, sonra anlamına dokun")
                .font(.footnote)
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 10) {
                    ForEach(left) { word in
                        tile(word.text, id: word.id, side: .left)
                    }
                }
                VStack(spacing: 10) {
                    ForEach(right) { word in
                        tile(word.shortMeaning, id: word.id, side: .right)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .onAppear {
            guard left.isEmpty else { return }
            left = words.shuffled()
            right = words.shuffled()
            start = Date()
        }
        // Doğru çift: .success; yanlış eşleşme: .error.
        .haptic(trigger: tick) { _, _ in lastRight ? HapticEvent.success : HapticEvent.error }
    }

    private func tile(_ text: String, id: String, side: Side) -> some View {
        let done = matched.contains(id)
        let picked = (side == .left ? pickedLeft : pickedRight) == id
        let wrong = flashing.contains(key(id, side))
        let font: Font = side == .left ? Font.system(.body, design: .serif).weight(.bold)
                                       : Font.subheadline.weight(.semibold)
        return Button { tap(id, side: side) } label: {
            Text(text)
                .font(font)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 60)
                .foregroundStyle(wrong ? Color.white : Color.primary)
                .background(fill(done: done, picked: picked, wrong: wrong),
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(picked ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear), lineWidth: 2)
                }
        }
        .buttonStyle(.plain)
        .opacity(done ? 0.35 : 1)
        .allowsHitTesting(!done)
    }

    private func key(_ id: String, _ side: Side) -> String { (side == .left ? "L|" : "R|") + id }

    private func fill(done: Bool, picked: Bool, wrong: Bool) -> AnyShapeStyle {
        if wrong { return AnyShapeStyle(Color(red: 0.90, green: 0.30, blue: 0.30)) }
        if done { return AnyShapeStyle(Color(red: 0.18, green: 0.68, blue: 0.40).opacity(0.45)) }
        if picked { return AnyShapeStyle(.tint.opacity(0.15)) }
        return AnyShapeStyle(Color(.secondarySystemGroupedBackground))
    }

    private func tap(_ id: String, side: Side) {
        if side == .left {
            pickedLeft = pickedLeft == id ? nil : id
        } else {
            pickedRight = pickedRight == id ? nil : id
        }
        guard let l = pickedLeft, let r = pickedRight else { return }
        pickedLeft = nil
        pickedRight = nil
        if l == r {
            matched.insert(l)
            lastRight = true
            tick += 1
        } else {
            lastRight = false
            tick += 1
            missed.insert(l)
            let flash: Set<String> = [key(l, .left), key(r, .right)]
            flashing.formUnion(flash)
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 450_000_000)
                flashing.subtract(flash)
            }
        }
        if matched.count == words.count {
            let seconds = Int(Date().timeIntervalSince(start))
            let missedWords = words.filter { missed.contains($0.id) }
            missedWords.forEach { model.missed($0) }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 500_000_000)
                onFinish(PracticeOutcome(correct: words.count - missedWords.count, total: words.count,
                                         missed: missedWords, seconds: seconds))
            }
        }
    }
}

// MARK: - Sonuç

private struct PracticeResultView: View {
    let mode: PracticeMode
    let outcome: PracticeOutcome
    let xp: Int
    var newRecord = false
    var best: Int? = nil
    let onAgain: () -> Void
    let onDone: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confetti: Date?

    private var ratio: Double { Double(outcome.correct) / Double(max(outcome.total, 1)) }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(0.08), lineWidth: 14)
                    Circle()
                        .trim(from: 0, to: max(ratio, 0.001))
                        .stroke(mode.gradient, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(outcome.correct)/\(outcome.total)")
                            .font(.system(size: 40, weight: .heavy, design: .rounded))
                        Text("doğru")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 170, height: 170)
                .padding(.top, 24)
                .accessibilityElement(children: .combine)

                Text(headline)
                    .font(.title2.weight(.bold))

                if newRecord {
                    Label("Yeni rekor!", systemImage: "trophy.fill")
                        .font(.headline.weight(.heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Glow.gradient, in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                }

                HStack(spacing: 10) {
                    StatChip(symbol: "sparkles", text: "+\(xp) XP")
                    if let seconds = outcome.seconds {
                        StatChip(symbol: "stopwatch", text: String(format: "%d:%02d", seconds / 60, seconds % 60))
                    }
                    if let value = best {
                        StatChip(symbol: "trophy.fill", text: String(localized: "En iyi: \(value)"))
                    }
                }

                if !outcome.missed.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(mode == .review ? "Bunlar 1. kutuya döndü" : "Tekrar kutusuna eklendi")
                            .font(.headline)
                        ForEach(outcome.missed) { word in
                            MissedRow(word: word)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }

                VStack(spacing: 10) {
                    Button(action: onAgain) {
                        Text("Yeniden oyna")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.accent)
                    Button(action: onDone) {
                        Text("Bitti")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
            }
            .padding(20)
        }
        .overlay {
            if let confetti {
                ConfettiBurst(start: confetti)
                    .ignoresSafeArea()
            }
        }
        .task {
            // Yeni rekorda titreşim ve kısa konfeti (Hareketi Azalt açıksa konfeti yok).
            guard newRecord else { return }
            await MainActor.run { Haptics.play(.celebrate) }
            guard !reduceMotion else { return }
            confetti = Date()
            try? await Task.sleep(nanoseconds: UInt64(ConfettiBurst.duration * 1_000_000_000))
            confetti = nil
        }
    }

    private var headline: String {
        if ratio >= 1 { return String(localized: "Kusursuz!") }
        if ratio >= 0.8 { return String(localized: "Harika!") }
        if ratio >= 0.5 { return String(localized: "İyi gidiyorsun") }
        return String(localized: "Biraz daha pratik")
    }
}

private struct StatChip: View {
    let symbol: String
    let text: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.subheadline.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
    }
}

struct MissedRow: View {
    let word: Word
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(word.text)
                    .font(.system(.body, design: .serif).weight(.bold))
                Text(word.meaning)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button { model.speak(word.text, language: word.language) } label: {
                Image(systemName: "speaker.wave.2.fill")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(word.text) okunuşunu dinle")
        }
    }
}
