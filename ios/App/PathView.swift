import SwiftUI

// MARK: - Yol haritası

/// İlerleme sekmesinin en üstündeki gün gün yol haritası: dikey zikzak düğümler (son biten günler,
/// nabız atan bugünkü gün ve "Başla" balonu, kilitli günler, her 7. günde sandık). Düğüme dokununca
/// günün görevleri (PathDaySheet) açılır; gün bitince kutlama ekranı (PathCelebrationView) gelir.
/// Kurallar ve veri: Shared/JourneyPath.swift.
struct PathView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var openDay: PathDayItem?
    @State private var celebration: PathCelebration?
    /// Açık ödeme ekranı ve üstündeki not (neden açıldı).
    @State private var paywall: PathPaywallRequest?
    /// "Bütün yolu gör" listesi.
    @State private var showOverview = false
    /// Listede seçilen gün: liste kapanınca o günün penceresi açılır.
    @State private var openAfterOverview: Int?
    /// Kutlamada "Hemen devam et" denince kutlama kapanınca sıradaki günün görevleri açılır.
    @State private var openNextAfterCelebration = false

    private var journey: Journey { model.journey }

    /// Premium durumu. Yol motoru (AppModel.canStartPathDay/startPathDay) ayarlardaki bayrağı kullanır
    /// (PremiumStore.isActive oraya yazılır); kilit görünümü de aynısını okur ki hep tutarlı olsun.
    private var isPremium: Bool { model.isPremium }

    /// Ödeme ekranı notları.
    static var waitNote: String { String(localized: "Premium'la yol haritasında beklemeden sonraki güne geç") }
    static var premiumDaysNote: String {
        let value = PathPlan.freeDays + 1
        let total = PathPlan.totalDays
        return String(localized: "Yol haritasının \(value)–\(total). günleri Premium'a özel")
    }

    private func premiumLocked(_ day: Int) -> Bool {
        journey.isPathDayPremiumLocked(day, premium: isPremium)
    }

    /// Düğümler arası dikey mesafe ve zikzağın yatay genliği.
    private static let rowHeight: CGFloat = 96
    private static let amplitude: CGFloat = 74

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Tur: başlık, nabız atan bugünkü düğüm ve "Başla" balonu birlikte vurgulanır (parçalar 0-2).
            header
                .coachMark(.journeyPath)
            trail
                // Bugünkü gün en üstteyse "Başla" balonu düğümün üstüne taşar: ona yer bırak.
                .padding(.top, nodes.first?.kind == .current && balloonText != nil ? 56 : 18)
            Button {
                Haptics.play(.select)
                showOverview = true
            } label: {
                Label("Bütün yolu gör", systemImage: "list.bullet")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PathGlowButtonStyle(subtle: true))
            .padding(.top, 6)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                Color.white.opacity(0.08)
                RadialGradient(colors: [Glow.pink.opacity(0.22), .clear], center: .top,
                               startRadius: 10, endRadius: 320)
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Glow.gradient.opacity(0.55), lineWidth: 1)
        }
        .sheet(item: $openDay, onDismiss: presentCelebrationIfNeeded) { item in
            PathDaySheet(planDay: item.day)
                .environmentObject(model)
                .environmentObject(premium)
        }
        .fullScreenCover(item: $celebration, onDismiss: {
            if openNextAfterCelebration {
                openNextAfterCelebration = false
                open(journey.pathDay)
            }
        }) { item in
            PathCelebrationView(celebration: item) {
                openNextAfterCelebration = true
            }
            .environmentObject(model)
            .environmentObject(premium)
        }
        .sheet(item: $paywall, onDismiss: presentCelebrationIfNeeded) { request in
            // .sheet ortamı (accountStore dahil) miras alır; ortam nesneleri yine de açıkça verilir.
            PaywallView(highlight: request.note)
                .environmentObject(premium)
                .environmentObject(model)
        }
        .sheet(isPresented: $showOverview, onDismiss: {
            if let day = openAfterOverview {
                openAfterOverview = nil
                open(day)
            } else {
                presentCelebrationIfNeeded()
            }
        }) {
            PathOverviewSheet { day in
                openAfterOverview = day
                showOverview = false
            }
            .environmentObject(model)
            .environmentObject(premium)
        }
        .onAppear(perform: presentCelebrationIfNeeded)
        .onChange(of: model.pathCelebration?.id) { presentCelebrationIfNeeded() }
        .onChange(of: model.tab) { presentCelebrationIfNeeded() }
    }

    // MARK: Başlık

    /// Bugünkü günün durumu.
    private enum Status {
        /// Gün sürüyor.
        case running
        /// Gün başlayabilir (dokununca başlar).
        case ready
        /// Bugünkü gün bitti; sıradaki yarın (Premium'da "Hemen devam et").
        case waiting
        /// Ücretsiz sürümde ilk günler bitti; sıradaki gün Premium'a özel.
        case premiumLocked
        /// Yolun bütün günleri bitti.
        case finished
    }

    private var status: Status {
        if journey.isPathDayActive { return .running }
        if journey.pathFinished { return .finished }
        if journey.pathLockedByPremium(premium: isPremium) { return .premiumLocked }
        return model.canStartPathDay ? .ready : .waiting
    }

    private var header: some View {
        let day = journey.pathDay
        let n = journey.pathStarsTotal
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                // Büyük yazıda harf harf bölünmesin ("Yol / harit / an"): tek satır, gerekirse küçülür.
                Label("Yol haritan", systemImage: "map.fill")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    Image(systemName: "star.fill")
                        .foregroundStyle(Glow.gold)
                    Text(verbatim: "\(journey.pathStarsTotal)")
                        .monospacedDigit()
                }
                .font(.subheadline.weight(.bold))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Yolda \(n) yıldız"))
            }
            Text(statusLine)
                .font(.title3.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
            if status == .running {
                let total = max(journey.pathTasks.filter { !$0.bonus }.count, 1)
                let done = journey.pathTasks.indices.filter { !journey.pathTasks[$0].bonus && journey.isPathTaskDone($0) }.count
                PathProgressBar(value: Double(done) / Double(total))
            }
            ctaButton(day: day)
        }
    }

    private var statusLine: String {
        let n = journey.pathDay
        switch status {
        case .running:
            let required = journey.pathTasks.indices.filter { !journey.pathTasks[$0].bonus }
            let done = required.filter { journey.isPathTaskDone($0) }.count
            return String(localized: "\(n). gün · \(done)/\(required.count) görev")
        case .ready:
            return String(localized: "\(n). gün seni bekliyor")
        case .waiting:
            return isPremium
                ? String(localized: "Bugünü bitirdin. İstersen hemen \(n). güne geç.")
                : String(localized: "Bugünü bitirdin. Yarın \(n). gün açılır.")
        case .premiumLocked:
            let count = PathPlan.freeDays
            let value = PathPlan.totalDays - PathPlan.freeDays
            return String(localized: "İlk \(count) günü bitirdin! Kalan \(value) gün Premium'la")
        case .finished:
            let total = PathPlan.totalDays
            return String(localized: "\(total) günün hepsi tamam")
        }
    }

    @ViewBuilder
    private func ctaButton(day n: Int) -> some View {
        switch status {
        case .running:
            Button { open(n) } label: {
                Label("Devam et", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PathGlowButtonStyle())
        case .ready:
            Button { open(n) } label: {
                Label(String(localized: "\(n). günü başlat"), systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PathGlowButtonStyle())
        case .waiting:
            Button {
                continueNow()
            } label: {
                HStack(spacing: 8) {
                    Text("Hemen devam et")
                    if !isPremium { PremiumBadge() }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PathGlowButtonStyle(subtle: !isPremium))
        case .premiumLocked:
            Button {
                openPaywall(Self.premiumDaysNote)
            } label: {
                Label("Premium'la devam et", systemImage: "crown.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PathGlowButtonStyle())
        case .finished:
            Label("Yolun sonu", systemImage: "trophy.fill")
                .font(.headline)
                .foregroundStyle(Glow.gold)
        }
    }

    // MARK: Yol

    private enum NodeKind: Equatable {
        case done(stars: Int)
        case current
        case locked
    }

    private struct Node: Identifiable {
        let day: Int
        let kind: NodeKind
        var id: Int { day }
    }

    /// Son biten günler, bugünkü gün ve kilitli günler (yukarıdan aşağı); 1…totalDays içinde.
    /// Yol bittiyse son günler (sonuncusu kupa) biten olarak görünür.
    private var nodes: [Node] {
        let total = PathPlan.totalDays
        if journey.pathFinished {
            let first = max(1, total - PathPlan.shownDone)
            return (first...total).map { day in
                Node(day: day, kind: .done(stars: journey.pathRecord(for: day)?.stars ?? 1))
            }
        }
        let current = min(max(journey.pathDay, 1), total)
        let first = max(1, current - PathPlan.shownDone)
        var list = (first..<current).map { day in
            Node(day: day, kind: .done(stars: journey.pathRecord(for: day)?.stars ?? 1))
        }
        list.append(Node(day: current, kind: .current))
        let last = min(current + PathPlan.shownLocked, total)
        if last > current {
            list += (current + 1...last).map { Node(day: $0, kind: .locked) }
        }
        return list
    }

    /// Zikzak: günün yatay konumu (-1…1).
    private static func wave(_ day: Int) -> CGFloat {
        let pattern: [CGFloat] = [0, 0.6, 1, 0.6, 0, -0.6, -1, -0.6]
        return pattern[(max(day, 1) - 1) % pattern.count]
    }

    private var trail: some View {
        let list = nodes
        // Yol bittiyse bütün yol yürünmüş sayılır.
        let currentIndex = list.firstIndex { $0.kind == .current } ?? max(list.count - 1, 0)
        let firstDay = list.first?.day ?? 1
        return VStack(spacing: 0) {
            ForEach(list) { node in
                row(node)
                    .frame(height: Self.rowHeight)
                    .frame(maxWidth: .infinity)
                    // Ücretsiz sürümde son ücretsiz günle ilk Premium gün arasında ayıraç.
                    .overlay(alignment: .top) {
                        if !isPremium && node.day == PathPlan.freeDays + 1 && node.day > firstDay {
                            PremiumZoneDivider()
                                .alignmentGuide(.top) { d in d[VerticalAlignment.center] }
                                .allowsHitTesting(false)
                        }
                    }
                    .zIndex(node.kind == .current ? 1 : 0)
            }
        }
        .background {
            Canvas { context, size in
                let points = list.enumerated().map { i, node in
                    CGPoint(x: size.width / 2 + Self.amplitude * Self.wave(node.day),
                            y: Self.rowHeight * (CGFloat(i) + 0.5))
                }
                guard points.count > 1 else { return }
                let walked = Self.curve(Array(points[0...currentIndex]))
                let ahead = Self.curve(Array(points[currentIndex...]))
                context.stroke(ahead, with: .color(Color.white.opacity(0.22)),
                               style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: [0.5, 14]))
                context.stroke(walked,
                               with: .linearGradient(Gradient(colors: [Glow.gold, Glow.pink, Glow.violet]),
                                                     startPoint: .zero,
                                                     endPoint: CGPoint(x: size.width, y: size.height)),
                               style: StrokeStyle(lineWidth: 8, lineCap: .round))
            }
            .accessibilityHidden(true)
        }
    }

    /// Noktalardan geçen yumuşak eğri.
    private static func curve(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        var previous = first
        for point in points.dropFirst() {
            let midY = (previous.y + point.y) / 2
            path.addCurve(to: point, control1: CGPoint(x: previous.x, y: midY),
                          control2: CGPoint(x: point.x, y: midY))
            previous = point
        }
        return path
    }

    /// Düğümün çapı (etiket ve balon yerleşimi için; nodeView'daki çerçevelerle aynı).
    private static func nodeSide(_ node: Node) -> CGFloat {
        let big = PathPlan.isChest(node.day) || PathPlan.isFinale(node.day)
        switch node.kind {
        case .done: return big ? 68 : 60
        case .current: return 84
        case .locked: return big ? 68 : 56
        }
    }

    /// Bir gün satırı: düğüm zikzaktaki yerinde, etiketi yanındaki boşlukta (düğüm sağdaysa solunda,
    /// soldaysa sağında). Yerleşim elle hesaplanır (GeometryReader + position): eski alignmentGuide'lı
    /// overlay düzeninde cihazda etiket ve "Başla" balonu düğümün üstüne biniyordu.
    private func row(_ node: Node) -> some View {
        let offset = Self.amplitude * Self.wave(node.day)
        let labelOnLeft = offset >= 0
        let half = Self.nodeSide(node) / 2
        let gap: CGFloat = 12
        let n = node.day
        return GeometryReader { geo in
            let center = geo.size.width / 2 + offset
            let midY = geo.size.height / 2
            let leftWidth = max(center - half - gap, 0)
            let rightStart = center + half + gap
            let rightWidth = max(geo.size.width - rightStart, 0)
            ZStack(alignment: .topLeading) {
                caption(node, alignment: labelOnLeft ? .trailing : .leading)
                    .frame(width: labelOnLeft ? leftWidth : rightWidth,
                           alignment: labelOnLeft ? .trailing : .leading)
                    .position(x: labelOnLeft ? leftWidth / 2 : rightStart + rightWidth / 2, y: midY)
                    .allowsHitTesting(false)
                Button {
                    open(node.day)
                } label: {
                    nodeView(node)
                }
                .buttonStyle(PathNodeButtonStyle())
                // "Başla" balonu düğümün üstünde, ona değmeden: sıfır yükseklikli, alta hizalı çerçeve
                // düğümün üst kenarına oturur; balonun alt ucu orada biter.
                .overlay(alignment: .top) {
                    if node.kind == .current, let text = balloonText {
                        StartBalloon(text: text, reduceMotion: reduceMotion)
                            .fixedSize()
                            .coachMark(.journeyPath, part: 2)
                            .frame(height: 0, alignment: .bottom)
                            .offset(y: -6)
                            .allowsHitTesting(false)
                    }
                }
                .coachMark(.journeyPath, part: 1, enabled: node.kind == .current)
                .position(x: center, y: midY)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(n). gün"))
        .accessibilityValue(nodeValue(node))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open(node.day) }
    }

    @ViewBuilder
    private func nodeView(_ node: Node) -> some View {
        let chest = PathPlan.isChest(node.day)
        let finale = PathPlan.isFinale(node.day)
        let big = chest || finale
        switch node.kind {
        case .done:
            Image(systemName: finale ? "trophy.fill" : (chest ? "gift.fill" : "checkmark"))
                .font(.system(size: big ? 26 : 22, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: big ? 68 : 60, height: big ? 68 : 60)
                .background(Glow.gradient.opacity(0.9), in: Circle())
                .overlay { Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 2) }
        case .current:
            CurrentNode(progress: currentProgress, waiting: status == .waiting,
                        premiumLocked: status == .premiumLocked, chest: chest, finale: finale,
                        reduceMotion: reduceMotion)
        case .locked:
            let crown = premiumLocked(node.day)
            ZStack {
                Circle().fill(Color.white.opacity(0.07))
                Circle().strokeBorder(Color.white.opacity(big ? 0.35 : 0.16), lineWidth: big ? 2 : 1.5)
                if finale {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Glow.gold.opacity(0.8))
                } else if chest {
                    Image(systemName: "gift.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(Glow.gold.opacity(0.75))
                } else {
                    Text(verbatim: "\(node.day)")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
            }
            .frame(width: big ? 68 : 56, height: big ? 68 : 56)
            .overlay(alignment: .bottomTrailing) {
                // Ücretsiz sürümde Premium günleri taç, diğerleri kilit.
                Image(systemName: crown ? "crown.fill" : "lock.fill")
                    .font(.system(size: crown ? 10 : 9, weight: .bold))
                    .foregroundStyle(crown ? Glow.gold : Color.white.opacity(0.8))
                    .padding(5)
                    .background(Color.black.opacity(0.55), in: Circle())
            }
        }
    }

    private func caption(_ node: Node, alignment: HorizontalAlignment) -> some View {
        let n = node.day
        return VStack(alignment: alignment, spacing: 4) {
            Text("\(n). gün")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.white.opacity(node.kind == .locked ? 0.55 : 1))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            switch node.kind {
            case .done(let stars):
                StarsRow(stars: stars, size: 11)
            case .current:
                Text(currentCaption)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Glow.gold)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
            case .locked:
                if PathPlan.isFinale(node.day) {
                    Text("Yolun sonu")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Glow.gold.opacity(0.8))
                } else if PathPlan.isChest(node.day) {
                    Text("Sandık")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Glow.gold.opacity(0.8))
                } else {
                    HStack(spacing: 5) {
                        ForEach(Array(PathPlan.template(for: node.day).enumerated()), id: \.offset) { _, task in
                            Image(systemName: task.kind.symbol)
                                .font(.system(size: 10, weight: .semibold))
                        }
                    }
                    .foregroundStyle(Color.white.opacity(0.4))
                }
            }
        }
    }

    private var currentProgress: Double {
        guard status == .running, !journey.pathTasks.isEmpty else { return 0 }
        let required = journey.pathTasks.indices.filter { !journey.pathTasks[$0].bonus }
        let done = required.filter { journey.isPathTaskDone($0) }.count
        return Double(done) / Double(max(required.count, 1))
    }

    private var currentCaption: String {
        switch status {
        case .running:
            let required = journey.pathTasks.indices.filter { !journey.pathTasks[$0].bonus }
            let done = required.filter { journey.isPathTaskDone($0) }.count
            return String(localized: "\(done)/\(required.count) görev")
        case .ready:
            return String(localized: "Bugün")
        case .waiting:
            return String(localized: "Yarın")
        case .premiumLocked:
            return String(localized: "Premium'a özel")
        case .finished:
            return String(localized: "Yolun sonu")
        }
    }

    private var balloonText: String? {
        switch status {
        case .running:
            return journey.pathTasksDone == 0 ? String(localized: "Başla") : String(localized: "Devam et")
        case .ready:
            return String(localized: "Başla")
        case .waiting:
            return isPremium ? String(localized: "Hemen devam et") : nil
        case .premiumLocked, .finished:
            return nil
        }
    }

    private func nodeValue(_ node: Node) -> Text {
        switch node.kind {
        case .done(let n):
            return Text("Bitti, \(n) yıldız")
        case .current:
            return Text(currentCaption)
        case .locked:
            return premiumLocked(node.day) ? Text("Premium'a özel") : Text("Kilitli")
        }
    }

    // MARK: Eylemler

    /// Günün penceresini açar; bugünkü gün başlayabiliyorsa başlatır.
    /// Ücretsiz sürümde Premium günü (11–50) seçilirse ödeme ekranı açılır.
    private func open(_ day: Int) {
        guard day >= 1, day <= PathPlan.totalDays else { return }
        if premiumLocked(day) {
            openPaywall(Self.premiumDaysNote)
            return
        }
        if day == journey.pathDay && model.canStartPathDay {
            model.startPathDay()
        }
        Haptics.play(day == journey.pathDay && journey.isPathDayActive ? .reward : .select)
        openDay = PathDayItem(day: day)
    }

    /// "Hemen devam et": Premium'da sıradaki gün başlar; ücretsizde ödeme ekranı.
    private func continueNow() {
        guard isPremium else {
            openPaywall(Self.waitNote)
            return
        }
        model.startPathDay(skipWait: true)
        open(journey.pathDay)
    }

    private func openPaywall(_ note: String) {
        Haptics.play(.select)
        paywall = PathPaywallRequest(note: note)
    }

    /// Biten günün kutlaması bekliyorsa (ve İlerleme açık, başka pencere yokken) gösterir.
    private func presentCelebrationIfNeeded() {
        guard model.tab == .journey, openDay == nil, celebration == nil, paywall == nil, !showOverview,
              let pending = model.pathCelebration else { return }
        model.pathCelebration = nil
        celebration = pending
    }
}

/// Açılan günün penceresi için.
struct PathDayItem: Identifiable {
    let day: Int
    var id: Int { day }
}

/// Yol haritasından açılan ödeme ekranı ve notu.
private struct PathPaywallRequest: Identifiable {
    let id = UUID()
    let note: String
}

fileprivate extension Journey {
    /// Ücretsiz sürümde açılamayan (Premium'a özel) plan günü mü? Süren ve biten günler açık kalır.
    func isPathDayPremiumLocked(_ day: Int, premium: Bool) -> Bool {
        guard !premium, PathPlan.isPremiumDay(day), pathRecord(for: day) == nil else { return false }
        return !(day == pathDay && isPathDayActive)
    }
}

// MARK: - Bütün yol

/// "Bütün yolu gör": yolun bütün günleri; açılınca bugünkü güne kayar. Güne dokununca `onSelect`
/// (PathView pencereyi kapatıp günü açar; ücretsiz sürümde Premium günleri ödeme ekranını açar).
struct PathOverviewSheet: View {
    let onSelect: (Int) -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    init(onSelect: @escaping (Int) -> Void) {
        self.onSelect = onSelect
    }

    private var journey: Journey { model.journey }
    private var isPremium: Bool { model.isPremium }
    /// Sıradaki (ya da süren) gün; yol bittiyse yok.
    private var current: Int? { journey.pathFinished ? nil : min(max(journey.pathDay, 1), PathPlan.totalDays) }

    var body: some View {
        let done = min(max(journey.pathDay - 1, 0), PathPlan.totalDays)
        let total = PathPlan.totalDays
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("\(done)/\(total) gün tamam")
                            .font(.headline)
                            .foregroundStyle(Color.white.opacity(0.8))
                            .padding(.bottom, 4)
                        ForEach(1...PathPlan.totalDays, id: \.self) { day in
                            dayRow(day)
                                .id(day)
                            if day == PathPlan.freeDays && !isPremium {
                                PremiumZoneDivider()
                                    .padding(.vertical, 8)
                            }
                        }
                    }
                    .padding(20)
                }
                .scrollIndicators(.hidden)
                .onAppear {
                    proxy.scrollTo(current ?? PathPlan.totalDays, anchor: .center)
                }
            }
            .foregroundStyle(.white)
            .background { NightBackground(dust: 40).ignoresSafeArea() }
            .navigationTitle(Text("Yol haritan"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Kapat")
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .presentationDragIndicator(.visible)
    }

    private func dayRow(_ day: Int) -> some View {
        let n = day
        let record = journey.pathRecord(for: day)
        let isCurrent = day == current
        let crown = journey.isPathDayPremiumLocked(day, premium: isPremium)
        let finale = PathPlan.isFinale(day)
        let chest = PathPlan.isChest(day)
        let reached = record != nil || isCurrent
        let symbol: String = {
            if finale { return "trophy.fill" }
            if chest { return "gift.fill" }
            if record != nil { return "checkmark" }
            if isCurrent { return "play.fill" }
            return crown ? "crown.fill" : "lock.fill"
        }()
        return Button {
            onSelect(day)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(reached ? AnyShapeStyle(Glow.gradient) : AnyShapeStyle(Color.white.opacity(0.08)))
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .heavy))
                        .foregroundStyle(reached ? Color.white
                                                 : (finale || chest || crown ? Glow.gold.opacity(0.8) : Color.white.opacity(0.45)))
                }
                .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(n). gün")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.white.opacity(reached ? 1 : 0.7))
                    HStack(spacing: 6) {
                        ForEach(Array(PathPlan.template(for: day).enumerated()), id: \.offset) { _, task in
                            Image(systemName: task.kind.symbol)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(task.bonus ? Glow.gold.opacity(0.7) : Color.white.opacity(0.5))
                        }
                    }
                    .accessibilityHidden(true)
                }
                Spacer(minLength: 4)
                if let record {
                    StarsRow(stars: record.stars, size: 11)
                } else if crown {
                    PremiumBadge()
                } else if isCurrent {
                    Text(journey.isPathDayActive || model.canStartPathDay ? String(localized: "Bugün")
                                                                          : String(localized: "Yarın"))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Glow.gold)
                }
            }
            .padding(12)
            .background(isCurrent ? AnyShapeStyle(Glow.pink.opacity(0.18)) : AnyShapeStyle(Color.white.opacity(0.07)),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                if isCurrent {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Glow.gradient.opacity(0.7), lineWidth: 1.5)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(crown ? Text("Premium'a özel") : Text(verbatim: ""))
    }
}

// MARK: - Düğüm parçaları

/// Bugünkü gün: ışıltılı, nabız atan halkalar ve görev ilerlemesi halkası.
private struct CurrentNode: View {
    let progress: Double
    let waiting: Bool
    /// Sıradaki gün Premium'a özel (ücretsiz sürüm): soluk, taçlı, nabızsız.
    let premiumLocked: Bool
    let chest: Bool
    let finale: Bool
    let reduceMotion: Bool

    private var symbol: String {
        if premiumLocked { return "crown.fill" }
        if waiting { return "moon.zzz.fill" }
        if finale { return "trophy.fill" }
        return chest ? "gift.fill" : "play.fill"
    }

    var body: some View {
        let dim = waiting || premiumLocked
        ZStack {
            if !reduceMotion && !dim {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let first = t.truncatingRemainder(dividingBy: 1.8) / 1.8
                    let second = (t + 0.9).truncatingRemainder(dividingBy: 1.8) / 1.8
                    ZStack {
                        Circle()
                            .stroke(Glow.pink.opacity(0.75 * (1 - first)), lineWidth: 3)
                            .scaleEffect(1 + 0.5 * first)
                        Circle()
                            .stroke(Glow.gold.opacity(0.6 * (1 - second)), lineWidth: 2)
                            .scaleEffect(1 + 0.5 * second)
                    }
                }
            }
            Circle()
                .fill(Glow.gradient)
                .opacity(dim ? 0.5 : 1)
                .shadow(color: Glow.pink.opacity(dim ? 0 : 0.65), radius: 16)
            Circle()
                .stroke(Color.white.opacity(0.25), lineWidth: 5)
                .padding(6)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(Color.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(6)
                .opacity(progress > 0 ? 1 : 0)
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .heavy))
                .foregroundStyle(.white)
                .offset(x: symbol == "play.fill" ? 2 : 0)
        }
        .frame(width: 84, height: 84)
    }
}

/// Bugünkü düğümün üstündeki "Başla" balonu (hafifçe süzülür).
private struct StartBalloon: View {
    let text: String
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let bob = reduceMotion ? 0 : sin(timeline.date.timeIntervalSinceReferenceDate * 3) * 4
            VStack(spacing: 0) {
                Text(text)
                    .font(.subheadline.weight(.heavy))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(Glow.violet)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color.white, in: Capsule())
                BalloonTip()
                    .fill(Color.white)
                    .frame(width: 16, height: 8)
            }
            .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
            .offset(y: CGFloat(bob))
        }
    }
}

private struct BalloonTip: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// 1–3 yıldız.
private struct StarsRow: View {
    let stars: Int
    var size: CGFloat = 14

    var body: some View {
        let n = stars
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: i < stars ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(i < stars ? Glow.gold : Color.white.opacity(0.35))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(n) yıldız"))
    }
}

private struct PathProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.12))
                Capsule()
                    .fill(Glow.gradient)
                    .frame(width: geo.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// Son ücretsiz günle ilk Premium gün arasındaki "Premium bölge" ayıracı (ücretsiz sürümde).
private struct PremiumZoneDivider: View {
    var body: some View {
        HStack(spacing: 10) {
            line
            Label("Premium bölge", systemImage: "crown.fill")
                .font(.caption.weight(.heavy))
                .textCase(.uppercase)
                .foregroundStyle(Glow.gold)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.55), in: Capsule())
                .overlay { Capsule().strokeBorder(Glow.gold.opacity(0.5), lineWidth: 1) }
            line
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Premium bölge"))
    }

    private var line: some View {
        Capsule()
            .fill(Glow.gold.opacity(0.35))
            .frame(height: 1)
    }
}

/// Düğmeye basınca hafifçe küçülür.
private struct PathNodeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Yol ekranlarının ışıltılı büyük düğmesi; `subtle` yarı saydam (ikincil) görünüm.
struct PathGlowButtonStyle: ButtonStyle {
    var subtle = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background {
                if subtle {
                    Capsule().fill(Color.white.opacity(0.14))
                } else {
                    Capsule().fill(Glow.gradient)
                        .shadow(color: Glow.pink.opacity(0.45), radius: 10, y: 4)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Günün görevleri

/// Bir plan gününün penceresi: görevler ve her biri için "Başla". Bugünkü gün değilse önizleme.
/// Yoldan açılan oyun günlük pratik hakkından düşmez.
struct PathDaySheet: View {
    let planDay: Int

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @State private var lessonRun: PathLessonRun?
    @State private var gameRun: PathGameRun?
    @State private var coachWord: Word?
    @State private var showHunt = false
    @State private var showPaywall = false

    init(planDay: Int) {
        self.planDay = planDay
    }

    private var journey: Journey { model.journey }

    private struct PathLessonRun: Identifiable {
        let id = UUID()
        let words: [Word]
    }

    private struct PathGameRun: Identifiable {
        let id = UUID()
        let mode: PracticeMode
        let creditAs: PracticeMode?
    }

    /// Pencerede gösterilen görev ve durumu.
    private struct Row: Identifiable {
        let id: Int
        let task: PathTask
        let progress: Int
        let done: Bool
        let startable: Bool
    }

    private var isCurrent: Bool { planDay == journey.pathDay }
    private var isRunning: Bool { isCurrent && journey.isPathDayActive }
    /// Bugün biten son gün: bonus görevi hâlâ yapılabilir.
    private var bonusOpen: Bool { planDay == journey.pathDay - 1 && journey.pathBonusOpen() }

    private var rows: [Row] {
        if isRunning || bonusOpen {
            return journey.pathTasks.enumerated().map { i, task -> Row in
                let done = journey.isPathTaskDone(i)
                return Row(id: i, task: task, progress: journey.pathTaskProgress(i), done: done,
                           startable: !done && (isRunning || task.bonus))
            }
        }
        let finished = planDay < journey.pathDay
        return PathPlan.template(for: planDay).enumerated().map { i, task in
            Row(id: i, task: task, progress: finished && !task.bonus ? task.target : 0,
                done: finished && !task.bonus, startable: false)
        }
    }

    var body: some View {
        let n = planDay
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    hero
                    VStack(spacing: 10) {
                        ForEach(rows) { row in
                            taskRow(row)
                        }
                    }
                    rewards
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .foregroundStyle(.white)
            .background { NightBackground(dust: 40).ignoresSafeArea() }
            .navigationTitle(Text("\(n). gün"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("Kapat")
                }
            }
        }
        .environment(\.colorScheme, .dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .fullScreenCover(item: $lessonRun, onDismiss: afterSession) { run in
            LessonSessionView(words: run.words)
                .environmentObject(model)
        }
        .fullScreenCover(item: $gameRun, onDismiss: afterSession) { run in
            PracticeSessionView(mode: run.mode, creditAs: run.creditAs)
                .environmentObject(model)
                .environmentObject(premium)
        }
        .sheet(item: $coachWord, onDismiss: afterSession) { word in
            PronunciationView(word: word)
                .environmentObject(model)
                .environmentObject(premium)
        }
        .fullScreenCover(isPresented: $showHunt, onDismiss: afterSession) {
            CameraHuntView()
                .environmentObject(model)
                .environmentObject(premium)
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(highlight: lockedByPremium ? PathView.premiumDaysNote : PathView.waitNote)
                .environmentObject(premium)
                .environmentObject(model)
        }
    }

    /// Premium durumu (yol motoruyla aynı kaynak; bkz. PathView.isPremium).
    private var isPremium: Bool { model.isPremium }
    /// Ücretsiz sürümde bu gün Premium'a özel mi?
    private var lockedByPremium: Bool { journey.isPathDayPremiumLocked(planDay, premium: isPremium) }

    // MARK: Üst bölüm

    private var hero: some View {
        VStack(alignment: .leading, spacing: 14) {
            heroSummary
            heroAction
        }
    }

    private var heroSummary: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(planDay > journey.pathDay ? AnyShapeStyle(Color.white.opacity(0.1)) : AnyShapeStyle(Glow.gradient))
                Image(systemName: heroSymbol)
                    .font(.system(size: 28, weight: .heavy))
                    .foregroundStyle(.white)
            }
            .frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 6) {
                Text(heroTitle)
                    .font(.title3.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                if let record = journey.pathRecord(for: planDay) {
                    StarsRow(stars: record.stars, size: 16)
                } else {
                    Text(heroDetail)
                        .font(.footnote)
                        .foregroundStyle(Color.white.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var heroSymbol: String {
        if PathPlan.isFinale(planDay) && journey.pathRecord(for: planDay) != nil { return "trophy.fill" }
        if journey.pathRecord(for: planDay) != nil { return PathPlan.isChest(planDay) ? "gift.fill" : "checkmark" }
        if lockedByPremium { return "crown.fill" }
        if PathPlan.isFinale(planDay) { return "trophy.fill" }
        if planDay > journey.pathDay { return PathPlan.isChest(planDay) ? "gift.fill" : "lock.fill" }
        if !isRunning && !model.canStartPathDay { return "moon.zzz.fill" }
        return PathPlan.isChest(planDay) ? "gift.fill" : "map.fill"
    }

    private var heroTitle: String {
        let n = planDay
        let current = journey.pathDay
        if journey.pathRecord(for: n) != nil { return String(localized: "Bu günü bitirdin") }
        if lockedByPremium { return PathView.premiumDaysNote }
        if n > current {
            let value = current
            return String(localized: "Önce \(value). günü bitir")
        }
        if isRunning { return String(localized: "Görevleri bitir, günü tamamla") }
        if model.canStartPathDay { return String(localized: "\(n). gün seni bekliyor") }
        return String(localized: "\(n). gün yarın açılır")
    }

    private var heroDetail: String {
        if lockedByPremium {
            let count = PathPlan.freeDays
            return String(localized: "İlk \(count) gün ücretsiz; Premium'la yolun sonuna kadar devam et.")
        }
        if planDay > journey.pathDay {
            return String(localized: "Günler sırayla açılır; kaçırdığın gün kaybettirmez.")
        }
        return String(localized: "Görevler 1 yıldız · %\(80) başarı +1 · bonus görev +1")
    }

    @ViewBuilder
    private var heroAction: some View {
        let n = planDay
        if lockedByPremium {
            Button {
                showPaywall = true
            } label: {
                Label("Premium'la devam et", systemImage: "crown.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PathGlowButtonStyle())
        } else if isCurrent && !isRunning {
            if model.canStartPathDay {
                Button {
                    if model.startPathDay() { Haptics.play(.reward) }
                } label: {
                    Label(String(localized: "\(n). günü başlat"), systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PathGlowButtonStyle())
            } else {
                Button {
                    if isPremium {
                        if model.startPathDay(skipWait: true) { Haptics.play(.reward) }
                    } else {
                        showPaywall = true
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text("Hemen devam et")
                        if !isPremium { PremiumBadge() }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PathGlowButtonStyle(subtle: !isPremium))
            }
        }
    }

    // MARK: Görevler

    private func taskRow(_ row: Row) -> some View {
        let xp = PathPlan.taskXP
        return HStack(spacing: 12) {
            Image(systemName: row.done ? "checkmark" : row.task.kind.symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(row.done || row.startable ? AnyShapeStyle(Glow.gradient)
                                                      : AnyShapeStyle(Color.white.opacity(0.1)),
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if row.task.bonus {
                        Text("Bonus")
                            .font(.caption2.weight(.heavy))
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Glow.gold.opacity(0.25), in: Capsule())
                            .foregroundStyle(Glow.gold)
                    }
                    Text(row.task.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(row.done ? 0.7 : 1))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if row.task.target > 1 {
                    Text(verbatim: "\(row.progress)/\(row.task.target)")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.7))
                }
            }
            Spacer(minLength: 4)
            if row.done {
                Text("+\(xp) XP")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Glow.gold)
            } else if row.startable {
                Button {
                    start(row.task)
                } label: {
                    Text("Başla")
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(Glow.gradient, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var rewards: some View {
        HStack(spacing: 10) {
            rewardChip("sparkles", dayReward)
            rewardChip("checklist", taskReward)
            if PathPlan.isChest(planDay) {
                rewardChip("gift.fill", chestReward)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dayReward: String {
        let xp = PathPlan.dayXP
        return String(localized: "Gün +\(xp) XP")
    }

    private var taskReward: String {
        let xp = PathPlan.taskXP
        return String(localized: "Görev başına +\(xp) XP")
    }

    private var chestReward: String {
        let xp = PathPlan.chestXP
        return String(localized: "Sandık +\(xp) XP")
    }

    private func rewardChip(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.white.opacity(0.1), in: Capsule())
    }

    // MARK: Eylemler

    /// Görevi başlatır. Oyunlar günlük pratik hakkından düşmez; istenen oyuna kelime yetmezse hızlı test
    /// açılır ve sonucu istenen oyuna sayılır.
    private func start(_ task: PathTask) {
        Haptics.play(.tap)
        switch task.kind {
        case .lesson:
            let words = LessonPlan.words(settings: model.settings, journey: model.journey, store: model.store)
            if words.isEmpty {
                gameRun = PathGameRun(mode: .quiz, creditAs: nil)
            } else {
                lessonRun = PathLessonRun(words: words)
            }
        case .review:
            gameRun = PathGameRun(mode: .review, creditAs: nil)
        case .coach:
            let settings = model.settings
            coachWord = model.store.word(at: settings.wordIndex(forSlot: settings.slot()), settings: settings)
        case .hunt:
            showHunt = true
        case .quiz, .listen, .blank, .letters, .match, .trueFalse, .dictation, .rain, .memory:
            guard let mode = PracticeMode(rawValue: task.kind.rawValue) else { return }
            let content = PracticeBuilder.make(mode, settings: model.settings, journey: model.journey,
                                               store: model.store)
            if mode != .quiz, case .empty = content {
                gameRun = PathGameRun(mode: .quiz, creditAs: mode)
            } else {
                gameRun = PathGameRun(mode: mode, creditAs: nil)
            }
        }
    }

    /// Oturum kapandı: gün bittiyse pencere kapanır, yol kutlamayı gösterir.
    private func afterSession() {
        if model.pathCelebration != nil { dismiss() }
    }
}

// MARK: - Gün bitti

/// Gün bitince tam ekran kutlama: konfeti, yıldızlar, XP sayacı, sandık (her 7. gün) ve sıradaki gün.
struct PathCelebrationView: View {
    let celebration: PathCelebration
    /// Premium "Hemen devam et": sıradaki gün başladı, kutlama kapanınca görevleri açılsın.
    let onContinue: () -> Void

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confettiStart: Date?
    @State private var shownStars = 0
    /// Sayaçta görünen XP.
    @State private var xp = 0
    @State private var chestOpen = false
    @State private var showPaywall = false
    @State private var appeared = false

    init(celebration: PathCelebration, onContinue: @escaping () -> Void) {
        self.celebration = celebration
        self.onContinue = onContinue
    }

    private var next: Int { celebration.day + 1 }
    /// Premium durumu (yol motoruyla aynı kaynak; bkz. PathView.isPremium).
    private var isPremium: Bool { model.isPremium }
    /// Ücretsiz sürümde sıradaki gün Premium'a özel mi? (Son ücretsiz gün bitti.)
    private var nextIsPremium: Bool {
        !isPremium && !celebration.finale && PathPlan.isPremiumDay(next) && next <= PathPlan.totalDays
    }
    /// Sandık açılmadan önce sayılan XP.
    private var baseXP: Int { celebration.xp - (celebration.chest ? PathPlan.chestXP : 0) }

    var body: some View {
        let n = celebration.day
        let value = celebration.stars
        let total = celebration.xp
        ZStack {
            NightBackground(dust: 90).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 22) {
                    ZStack {
                        Circle()
                            .fill(Glow.gradient)
                            .shadow(color: Glow.pink.opacity(0.6), radius: 24)
                        if celebration.finale {
                            // Yolun sonu: kupa.
                            Image(systemName: "trophy.fill")
                                .font(.system(size: 62, weight: .heavy))
                        } else {
                            VStack(spacing: -2) {
                                Text(verbatim: "\(celebration.day)")
                                    .font(.system(size: 54, weight: .heavy, design: .rounded))
                                Image(systemName: "checkmark")
                                    .font(.system(size: 18, weight: .heavy))
                            }
                        }
                    }
                    .frame(width: 140, height: 140)
                    .scaleEffect(appeared ? 1 : 0.6)
                    .opacity(appeared ? 1 : 0)
                    .padding(.top, 36)

                    Group {
                        if celebration.finale {
                            Text("Yolun sonu")
                        } else {
                            Text("\(n). gün tamam!")
                        }
                    }
                    .font(.largeTitle.weight(.heavy))
                    .multilineTextAlignment(.center)

                    HStack(spacing: 10) {
                        ForEach(0..<3, id: \.self) { i in
                            Image(systemName: i < shownStars ? "star.fill" : "star")
                                .font(.system(size: 38, weight: .bold))
                                .foregroundStyle(i < shownStars ? AnyShapeStyle(Glow.gold) : AnyShapeStyle(Color.white.opacity(0.3)))
                                .scaleEffect(i < shownStars ? 1 : 0.8)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("\(value) yıldız"))

                    Text("+\(xp) XP")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Glow.gradient)
                        .contentTransition(.numericText(value: Double(xp)))
                        .accessibilityLabel(Text("+\(total) XP"))

                    if celebration.chest {
                        chest
                    }

                    nextSection
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            if let start = confettiStart {
                ConfettiBurst(start: start)
                    .ignoresSafeArea()
                    .id(start)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .task { await play() }
        .sheet(isPresented: $showPaywall) {
            PaywallView(highlight: nextIsPremium ? PathView.premiumDaysNote : PathView.waitNote)
                .environmentObject(premium)
                .environmentObject(model)
        }
    }

    private var chest: some View {
        Button {
            openChest()
        } label: {
            VStack(spacing: 10) {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || chestOpen)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let wiggle = (reduceMotion || chestOpen || t.truncatingRemainder(dividingBy: 1.6) > 0.5)
                        ? 0 : sin(t * 30) * 9
                    ZStack {
                        Circle()
                            .fill(Glow.gold.opacity(chestOpen ? 0.4 : 0.16))
                            .frame(width: 124, height: 124)
                            .blur(radius: chestOpen ? 12 : 0)
                        Image(systemName: chestOpen ? "sparkles" : "gift.fill")
                            .font(.system(size: 58, weight: .bold))
                            .foregroundStyle(Glow.gradient)
                            .rotationEffect(.degrees(wiggle))
                            .scaleEffect(chestOpen ? 1.15 : 1)
                    }
                }
                Text(chestOpen ? String(localized: "Sandık açıldı!") : String(localized: "Sandığı aç"))
                    .font(.headline)
                if chestOpen {
                    let value = PathPlan.chestXP
                    Text("+\(value) XP")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Glow.gold)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(chestOpen)
    }

    @ViewBuilder
    private var nextSection: some View {
        let n = next
        VStack(spacing: 12) {
            if celebration.finale {
                Text("50 günün hepsini bitirdin!")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("Kelimelerini Pratik sekmesindeki oyunlarla taze tut.")
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                Button {
                    dismiss()
                } label: {
                    Text("Tamam")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PathGlowButtonStyle())
            } else if nextIsPremium {
                let count = PathPlan.freeDays
                let value = PathPlan.totalDays - PathPlan.freeDays
                Text("11. gün ve sonrası Premium'la açılır")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("İlk \(count) günü bitirdin! Kalan \(value) gün Premium'la")
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                Button {
                    showPaywall = true
                } label: {
                    Label("Premium'la devam et", systemImage: "crown.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PathGlowButtonStyle())
                Button {
                    dismiss()
                } label: {
                    Text("Sonra")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PathGlowButtonStyle(subtle: true))
            } else if isPremium {
                Text("\(n). gün hazır. İstersen hemen devam et.")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Button {
                    if model.startPathDay(skipWait: true) { onContinue() }
                    dismiss()
                } label: {
                    Label("Hemen devam et", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PathGlowButtonStyle())
                Button {
                    dismiss()
                } label: {
                    Text("Sonra")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PathGlowButtonStyle(subtle: true))
            } else {
                Text("Yarın \(n). gün açılır.")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                Text("Serini korumak için yarın da gel.")
                    .font(.subheadline)
                    .foregroundStyle(Color.white.opacity(0.75))
                    .multilineTextAlignment(.center)
                Button {
                    dismiss()
                } label: {
                    Text("Tamam")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PathGlowButtonStyle())
                Button {
                    showPaywall = true
                } label: {
                    HStack(spacing: 8) {
                        Text("Hemen devam et")
                        PremiumBadge()
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(PathGlowButtonStyle(subtle: true))
            }
        }
        .padding(.top, 6)
    }

    // MARK: Akış

    /// Kutlamanın sırası: büyük titreşim + konfeti, yıldızlar tek tek, XP sayacı.
    private func play() async {
        Haptics.play(.celebrate)
        if reduceMotion {
            appeared = true
            shownStars = celebration.stars
            xp = baseXP
            return
        }
        withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { appeared = true }
        confettiStart = Date()
        for i in 0..<max(1, min(celebration.stars, 3)) {
            guard await pause(milliseconds: 380) else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { shownStars = i + 1 }
            Haptics.play(.select)
        }
        let steps = 20
        for step in 1...steps {
            guard await pause(milliseconds: 35) else { return }
            withAnimation(.snappy) { xp = baseXP * step / steps }
        }
        guard await pause(milliseconds: Int(ConfettiBurst.duration * 1000)) else { return }
        confettiStart = nil
    }

    private func openChest() {
        guard !chestOpen else { return }
        Haptics.play(.reward)
        withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) {
            chestOpen = true
            shownStars = celebration.stars
        }
        withAnimation(.snappy(duration: 0.8)) { xp = celebration.xp }
        if !reduceMotion { confettiStart = Date() }
    }

    /// Bekler; görev iptal edildiyse (ekran kapandı) false.
    private func pause(milliseconds: Int) async -> Bool {
        do {
            try await Task.sleep(for: .milliseconds(milliseconds))
            return true
        } catch {
            return false
        }
    }
}
