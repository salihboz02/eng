import SwiftUI
import UIKit

/// Uygulama turu: ekranı karartır, gerçek yeri (`.coachMark(_:)` ile işaretli görünüm) yuvarlak bir
/// ışıkla açar ve yanına oklu bir balon koyar. Işık adımdan adıma yaylanarak (spring) kayar; Hareketi
/// Azalt açıksa hiçbir şey kaymaz, yalnızca solar.
///
/// - Konum: işaretlerin ve kaplamanın çerçevesi UIKit'ten pencere koordinatlarında okunur
///   (`CoachTour.windowFrame(of:)`, `CoachSpaceProbe`); ikisi aynı uzayda olduğundan ışık cihaz modeli,
///   güvenli alan, kaydırma ve yazı boyundan bağımsız olarak yerin üstüne oturur. Adım görünürken çerçeve
///   saniyede ~30 kez yeniden okunur; yer kayarsa (kaydırma, başlık, sekme çubuğu) ışık ve balon izler.
/// - Adım başka sekmedeyse önce `model.tab` değişir (eski ışık küçülerek kaybolur). Yer tam görünmüyorsa
///   kaydırma alanından ortaya getirilmesi istenir (`CoachTour.scrollTarget`). Yer art arda üç ölçümde
///   (~0,1 sn) yerinden oynamayınca gösterilir (sabit bekleme yok; en çok ~1,2 sn, kaydırmadan sonra
///   ~1,2 sn daha). Bulunamayan adım listeden çıkar; noktalar ve "Adım n / toplam" kalan adımlara göre.
/// - Balon ölçülen boyuyla güvenli alana (Dinamik Ada / çentik, ana ekran çubuğu) sığdırılır: yerin
///   altına sığarsa altta, değilse üstte; ikisine de sığmazsa oksuz, güvenli alanın içinde.
/// - Boş bir yere dokununca sonraki adım; balondaki "Atla" turu kapatır. Son adım Kişiselleştir
///   sekmesi (düğmesi "Tamam"). Kişiselleştir adımı bulunamazsa son adım yol haritası olur; düğmesi
///   "N. günü başlat" (gün başlatılabiliyorsa, tekrar izlemede değil) ya da "Yol haritama git".
/// - VoiceOver: kaplama tek öğe; adımın başlığı ve açıklaması okunur ve her adımda duyurulur, Devam ve
///   Atla eylemleri var.
/// - Tur bitince ya da atlanınca `coachTourDone` yazılır ve `onFinish(replay)` çağrılır. Ödeme ekranı
///   turdan sonra açılmaz: açılış soruları bitince turdan önce gelir (MainTabView).
struct CoachTourView: View {
    /// Tur bir kez izlendi mi? (`UserDefaults.standard`)
    static let doneKey = "coachTourDone"  // l10n-ignore

    let tour: CoachTour
    /// Tur kapandı; parametre: Ayarlar'dan tekrar izleme miydi?
    let onFinish: (_ replay: Bool) -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var steps: [CoachStep] = []
    /// Kaplamanın boyu (yerel).
    @State private var size: CGSize = .zero
    /// Kaplamanın pencere koordinatlarındaki başlangıcı (işaretlerin pencere çerçeveleri buna göre yerelleşir).
    @State private var origin: CGPoint = .zero
    /// Kaplamanın üstünde ve altında güvenli olmayan alan (Dinamik Ada / çentik, ana ekran çubuğu).
    @State private var safeTop: CGFloat = 0
    @State private var safeBottom: CGFloat = 0
    /// Kaplamanın UIKit ölçeri.
    @State private var space = CoachSpaceRef()
    /// Balonun ölçülen yüksekliği (oku hariç); 0: henüz ölçülmedi.
    @State private var bubbleHeight: CGFloat = 0
    /// Işığın yerel çerçevesi; boyutu sıfırsa ekranın tamamı karanlık.
    @State private var hole: CGRect = .zero
    /// Balonu görünen adım; yer aranırken nil.
    @State private var shown: Int?
    /// Balona dokununca başlık hemen tamamlanır.
    @State private var titleSkip = 0
    @State private var confettiStart: Date?
    /// Bitiş bir kez çalışsın.
    @State private var leaving = false

    private static let bubbleFill = Color(red: 0.11, green: 0.10, blue: 0.20)

    var body: some View {
        ZStack {
            SpotlightShape(hole: hole)
                .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
                .contentShape(Rectangle())
                .onTapGesture { next() }

            if let index = shown, steps.indices.contains(index) {
                RoundedRectangle(cornerRadius: SpotlightShape.radius(for: hole), style: .continuous)
                    .strokeBorder(Color.white.opacity(0.9), lineWidth: 2)
                    .shadow(color: onboardingGlow.opacity(0.9), radius: 10)
                    .frame(width: max(hole.width, 0), height: max(hole.height, 0))
                    .position(x: hole.midX, y: hole.midY)
                    .allowsHitTesting(false)

                bubbleLayer(steps[index], index: index)
                    .id(index)
                    .transition(bubbleTransition(anchor: bubbleAnchor))
            }

            if let confettiStart {
                ConfettiBurst(start: confettiStart)
            }
        }
        .ignoresSafeArea()
        // Kaplamanın pencere çerçevesi ve güvenli alanı UIKit'ten (işaretlerle aynı yoldan) okunur.
        .background {
            CoachSpaceProbe(ref: space)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { newSize in
            size = newSize
            // İlk çizimde ışık bütün ekranı kaplar; ilk adımda yere doğru daralır.
            if hole == .zero && shown == nil && !reduceMotion {
                hole = CGRect(origin: .zero, size: newSize)
            }
        }
        .task(id: tour.step) {
            await resolve(tour.step)
        }
        // Yer kayarsa (kaydırma, büyük başlık, sekme çubuğu, yazı boyu) ışık ve balon onu izler.
        .task {
            await track()
        }
        .task(id: confettiStart) {
            guard confettiStart != nil else { return }
            try? await Task.sleep(for: .seconds(ConfettiBurst.duration))
            confettiStart = nil
        }
        .haptic(.select, trigger: shown, when: { _, new in new != nil })
        .environment(\.colorScheme, .dark)
        // VoiceOver: kaplama tek öğe; düğmeler yerine eylemler.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: accessibilityText))
        .accessibilityValue(stepValue)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.default) { next() }
        .accessibilityAction(named: Text("Devam")) { next() }
        .accessibilityAction(named: Text("Atla")) { skip() }
    }

    // MARK: - Balon

    private enum Placement { case below, above, inside }

    /// Ok ile ışık arasındaki boşluk ve okun boyu.
    private static let arrowGap: CGFloat = 4
    private static let arrowSize = CGSize(width: 22, height: 11)
    /// Sekme çubuğu için alttan bırakılan pay (yer bunun üstünde görünmeli).
    private static let tabBarAllowance: CGFloat = 49

    /// Balonun sığacağı alan: güvenli alanın 8 pt içi (yerel koordinatlar).
    private var bubbleArea: CGRect {
        let top = safeTop + 8
        let bottom = size.height - safeBottom - 8
        return CGRect(x: 0, y: top, width: size.width, height: max(0, bottom - top))
    }

    /// Balon ışığın altına mı üstüne mi, üst kenarı nerede? Ölçülen boyuyla karar verilir; ikisine de
    /// sığmazsa (yer çok büyük ya da yazı çok iri) balon güvenli alanın içinde, yerin üstünde durur (oksuz).
    private func bubbleLayout() -> (place: Placement, top: CGFloat) {
        let height = bubbleHeight > 0 ? bubbleHeight : 220
        let area = bubbleArea
        let gap = Self.arrowGap + Self.arrowSize.height
        let below = area.maxY - (hole.maxY + gap)
        let above = (hole.minY - gap) - area.minY
        let place: Placement
        if below >= height && (below >= above || above < height) {
            place = .below
        } else if above >= height {
            place = .above
        } else {
            place = .inside
        }
        var top: CGFloat
        switch place {
        case .below: top = hole.maxY + gap
        case .above: top = hole.minY - gap - height
        case .inside: top = below >= above ? area.maxY - height : area.minY
        }
        // Güvenli alana sığdır; balon alandan uzunsa üst kenarı (başlık) görünsün.
        top = min(top, area.maxY - height)
        top = max(top, area.minY)
        return (place, top)
    }

    private var bubbleWidth: CGFloat {
        let available = size.width > 0 ? size.width - 32 : 340
        return max(240, min(available, 380))
    }

    @ViewBuilder
    private func bubbleLayer(_ step: CoachStep, index: Int) -> some View {
        let layout = bubbleLayout()
        let width = bubbleWidth
        let left = max(0, (size.width - width) / 2)
        ZStack(alignment: .topLeading) {
            bubble(step, index: index)
                .frame(width: width)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    bubbleHeight = height
                }
                .offset(x: left, y: layout.top)
            if layout.place != .inside {
                arrow(up: layout.place == .below, left: left, width: width)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // İlk ölçümden önce (tek kare) balon yanlış yerde görünmesin.
        .opacity(bubbleHeight > 0 ? 1 : 0)
    }

    /// Balonun ucu: ışığın ortasını gösterir (balonun kenarlarına taşmaz), ışığın kenarına yapışık.
    private func arrow(up: Bool, left: CGFloat, width: CGFloat) -> some View {
        let tip = Self.arrowSize
        let x = min(max(hole.midX, left + 28), left + width - 28) - tip.width / 2
        let y = up ? hole.maxY + Self.arrowGap : hole.minY - Self.arrowGap - tip.height
        return BubbleArrow(up: up)
            .fill(Self.bubbleFill)
            .frame(width: tip.width, height: tip.height)
            .offset(x: x, y: y)
            .accessibilityHidden(true)
    }

    private func bubble(_ step: CoachStep, index: Int) -> some View {
        let last = index == steps.count - 1
        let action = last ? finalAction(for: step) : String(localized: "Devam")
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ForEach(steps.indices, id: \.self) { i in
                    Capsule()
                        .fill(i == index ? Color.white : Color.white.opacity(0.28))
                        .frame(width: i == index ? 16 : 6, height: 6)
                }
                Spacer(minLength: 8)
                // Dokunma alanı en az 44 pt (yazı küçük kalır).
                Button(action: skip) {
                    Text("Atla")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white.opacity(0.7))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -8)
            }
            TypewriterText(step.title, startDelay: 0.15, completeTrigger: titleSkip)
                .font(.title3.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
            Text(step.detail)
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Button(action: next) {
                HStack(spacing: 6) {
                    Text(action)
                    Image(systemName: last ? "flag.checkered" : "arrow.right")
                }
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(onboardingGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: onboardingGlow.opacity(0.45), radius: 12, y: 4)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .foregroundStyle(.white)
        .padding(18)
        .background(Self.bubbleFill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(onboardingGlow.opacity(0.55), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        // Balonun boş yerine dokunmak adımı geçirmez; başlığı tamamlar.
        .onTapGesture { titleSkip += 1 }
        // Çok iri yazıda balon küçük ekranı aşmasın (Dynamic Type yine büyük ölçüde geçerli).
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// Balonun giriş/çıkışı: hafif büyüyerek belirir; ölçek balonun kendi ortasından (ekranın ortasından değil).
    private func bubbleTransition(anchor: UnitPoint) -> AnyTransition {
        reduceMotion ? AnyTransition.opacity
            : AnyTransition.opacity.combined(with: .scale(scale: 0.94, anchor: anchor))
    }

    /// Balonun ortası, tam ekran balon katmanında birim nokta olarak (ölçek geçişinin merkezi).
    private var bubbleAnchor: UnitPoint {
        guard size.width > 0, size.height > 0 else { return .center }
        let height = bubbleHeight > 0 ? bubbleHeight : 220
        let mid = bubbleLayout().top + height / 2
        return UnitPoint(x: 0.5, y: min(max(mid / size.height, 0), 1))
    }

    private var holeAnimation: Animation? {
        reduceMotion ? nil : Animation.spring(response: 0.55, dampingFraction: 0.82)
    }

    /// Yer kayınca ışığın onu izlemesi: kısa, yaylanmasız (kaydırmayla birlikte gider).
    private var trackAnimation: Animation? {
        reduceMotion ? nil : Animation.interactiveSpring(response: 0.25, dampingFraction: 0.95)
    }

    private var bubbleAnimation: Animation {
        reduceMotion ? Animation.easeInOut(duration: 0.25) : Animation.spring(response: 0.45, dampingFraction: 0.85)
    }

    // MARK: - Erişilebilirlik

    private var accessibilityText: String {
        guard let index = shown, steps.indices.contains(index) else { return "" }
        return steps[index].title + ". " + steps[index].detail  // l10n-ignore
    }

    private var stepValue: Text {
        let n = (shown ?? tour.step) + 1
        let total = max(steps.count, 1)
        return Text("Adım \(n) / \(total)")
    }

    /// Adım görününce VoiceOver duyurur: "Adım n / toplam. Başlık. Açıklama".
    private func announce(_ index: Int) {
        guard UIAccessibility.isVoiceOverRunning, steps.indices.contains(index) else { return }
        let n = index + 1
        let total = steps.count
        let position = String(localized: "Adım \(n) / \(total)")
        let text = position + ". " + steps[index].title + ". " + steps[index].detail  // l10n-ignore
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    // MARK: - Son adım

    /// Son adımın düğmesi bir yol günü başlatır mı? (İlk turda, yol haritası adımı son adımsa ve gün
    /// başlatılabiliyorsa. Normalde son adım Kişiselleştir'dir; yol haritası yalnız o adım
    /// bulunamazsa son kalır.)
    private func startsPathDay(_ step: CoachStep) -> Bool {
        !tour.isReplay && step.mark == .journeyPath && model.canStartPathDay
    }

    /// Son adımın düğme metni: Kişiselleştir adımında "Tamam"; yol haritası son kaldıysa
    /// "N. günü başlat" ya da "Yol haritama git".
    private func finalAction(for step: CoachStep) -> String {
        if startsPathDay(step) {
            let n = model.journey.pathDay
            return String(localized: "\(n). günü başlat")
        }
        return step.mark == .journeyPath ? String(localized: "Yol haritama git") : String(localized: "Tamam")
    }

    // MARK: - Akış

    /// Adımı hazırlar: gerekirse sekmeyi değiştirir, yerin çerçevesi oturana dek bekler (en çok ~1,2 sn;
    /// tam görünmüyorsa kaydırılmasını isteyip ~1,2 sn daha). Bulunamayan adım listeden çıkar ve aynı sıradaki
    /// (bir sonraki) adım denenir; adım kalmazsa tur biter.
    private func resolve(_ index: Int) async {
        if steps.isEmpty {
            steps = Self.makeSteps(classic: model.settings.pair.isClassic, hasExam: hasExamCard)
        }
        while true {
            guard tour.isActive, !leaving else { return }
            guard steps.indices.contains(index) else {
                complete()
                return
            }
            let step = steps[index]
            if let frame = await locate(step, index: index) {
                if Task.isCancelled { return }
                let target = localHole(frame)
                withAnimation(holeAnimation) { hole = target }
                withAnimation(bubbleAnimation) { shown = index }
                announce(index)
                if index == 0 && !reduceMotion && confettiStart == nil {
                    confettiStart = Date()
                }
                return
            }
            if Task.isCancelled { return }
            // Yer yok: adım listeden çıkar, noktalar ve "Adım n / toplam" kalanlara göre.
            steps.remove(at: index)
        }
    }

    /// Adımın yerini bulur: sekmeyi değiştirir, gerekirse kaydırma ister, çerçeve art arda üç ölçümde
    /// aynı kalana dek bekler. Dönen çerçeve pencere koordinatlarında. Bulunamazsa ya da görev iptal olursa nil.
    private func locate(_ step: CoachStep, index: Int) async -> CGRect? {
        if shown != nil {
            withAnimation(.easeOut(duration: 0.15)) { shown = nil }
        }
        // Yeni adımın balonu ölçülene dek saydam beklesin (eski boyla bir kare yanlış yerde görünmesin).
        bubbleHeight = 0
        tour.scrollTarget = nil
        if model.tab != step.tab {
            // Sekme değişiyor: eski ışık yerinde kalmasın; küçülerek kaybolur (Hareketi Azalt: tam karanlık).
            if reduceMotion {
                hole = .zero
            } else if hole.width > 0 {
                withAnimation(.easeIn(duration: 0.18)) {
                    hole = CGRect(x: hole.midX, y: hole.midY, width: 0, height: 0)
                }
            }
            model.tab = step.tab
        }
        if index == 0 {
            // İlk çizim bitsin (ışık bütün ekrandan daralarak gelsin).
            try? await Task.sleep(for: .milliseconds(150))
        }
        let clock = ContinuousClock()
        let begin = clock.now
        var deadline = begin.advanced(by: .milliseconds(1200))
        var scrolled = false
        var last: CGRect?
        var stable = 0
        while clock.now < deadline {
            if Task.isCancelled { return nil }
            sampleSpace()
            if let frame = tour.windowFrame(of: step.mark) {
                // Kaydırma yalnız çerçeve iki ölçümde aynı kaldıysa istenir (sekme geçişinin ortasında değil).
                let settled = last.map { Self.same(frame, $0) } ?? false
                if !scrolled && settled && !isFullyVisible(frame) {
                    // Yer ekran dışında ya da bir kısmı görünüyor: kaydırma alanı onu ortaya getirsin.
                    scrolled = true
                    tour.scrollTarget = step.mark
                    deadline = clock.now.advanced(by: .milliseconds(1200))
                    stable = 0
                } else if let previous = last, Self.same(frame, previous) {
                    stable += 1
                    // Art arda üç ölçüm (~0,1 sn) aynı: sekme geçişi, kaydırma ve başlık oturdu.
                    if stable >= 3 && isOnScreen(frame) { return frame }
                } else {
                    stable = 0
                }
                last = frame
            } else if !scrolled && clock.now >= begin.advanced(by: .milliseconds(300)) {
                // 0,3 sn'dir yer yok: tembel bir listede ekran dışında olabilir; kaydırma istenir.
                scrolled = true
                tour.scrollTarget = step.mark
                deadline = clock.now.advanced(by: .milliseconds(1200))
            }
            try? await Task.sleep(for: .milliseconds(33))
        }
        if Task.isCancelled { return nil }
        // Süre doldu ama yer görünüyor (ör. sürekli kıpırdıyor): son ölçüm; canlı izleme gerisini düzeltir.
        if let last, isOnScreen(last) { return last }
        return nil
    }

    /// Adım görünürken yerin çerçevesini ~30 kez/sn (durgunken ~10 kez/sn) yeniden okur; kaydıysa ışık (ve ona bağlı balon) izler.
    /// Değişmeyen çerçevede hiçbir durum yazılmaz (gereksiz çizim yok). Kaplama kalkınca görev biter.
    private func track() async {
        // Çerçeve ~10 ölçümdür kıpırdamıyorsa aralık 100 ms'ye çıkar; değişince yeniden 33 ms.
        var quiet = 0
        while !Task.isCancelled {
            sampleSpace()
            var moved = false
            if let index = shown, steps.indices.contains(index),
               let frame = tour.windowFrame(of: steps[index].mark) {
                let target = localHole(frame)
                if !Self.same(target, hole) {
                    moved = true
                    withAnimation(trackAnimation) { hole = target }
                }
            }
            quiet = moved ? 0 : min(quiet + 1, 10)
            try? await Task.sleep(for: .milliseconds(quiet >= 10 ? 100 : 33))
        }
    }

    /// Kaplamanın pencere başlangıcını ve güvenli alanını UIKit'ten okur (değiştiyse yazar).
    private func sampleSpace() {
        guard let view = space.view, let window = view.window else { return }
        let rect = view.convert(view.bounds, to: window)
        let insets = window.safeAreaInsets
        let top = max(0, insets.top - rect.minY)
        let bottom = max(0, rect.maxY - (window.bounds.height - insets.bottom))
        if abs(rect.minX - origin.x) > 0.25 || abs(rect.minY - origin.y) > 0.25 {
            origin = rect.origin
        }
        if abs(top - safeTop) > 0.25 { safeTop = top }
        if abs(bottom - safeBottom) > 0.25 { safeBottom = bottom }
    }

    /// Bugün sınav kartı görünür mü? (Dersler'de yalnız seçili ve yüklü sınav paketi varken.)
    private var hasExamCard: Bool {
        guard let exam = model.settings.activeExam else { return false }
        return model.store.hasExam(exam)
    }

    /// Boş yere dokunma ya da Devam: sonraki adım; son adımda tur biter.
    private func next() {
        guard !leaving, let index = shown else { return }
        if index >= steps.count - 1 {
            complete()
        } else {
            tour.step = index + 1
        }
    }

    /// Son adım bitti: kutlama titreşimi, tur kapanır.
    private func complete() {
        guard !leaving else { return }
        leaving = true
        Haptics.play(.celebrate)
        // "N. günü başlat": yol haritasında günü açar. Tekrar izlemede ve "Yol haritama git"te çağrılmaz.
        if let index = shown, steps.indices.contains(index), index == steps.count - 1,
           startsPathDay(steps[index]) {
            model.startPathDay()
        }
        end()
    }

    /// "Atla": tur kapanır, Bugün sekmesine dönülür.
    private func skip() {
        guard !leaving else { return }
        leaving = true
        model.tab = .today
        end()
    }

    private func end() {
        UserDefaults.standard.set(true, forKey: Self.doneKey)
        let replay = tour.isReplay
        tour.finish()
        onFinish(replay)
    }

    // MARK: - Geometri

    /// Pencere çerçevesini kaplamanın yerel koordinatlarına çevirir.
    private func localRect(_ frame: CGRect) -> CGRect {
        frame.offsetBy(dx: -origin.x, dy: -origin.y)
    }

    /// Pencere çerçevesini yerel ışık çerçevesine çevirir: biraz pay bırakılır, ekrana sığdırılır.
    private func localHole(_ frame: CGRect) -> CGRect {
        let local = localRect(frame).insetBy(dx: -8, dy: -8)
        guard size.width > 0 else { return local }
        let screen = CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 4)
        let clipped = local.intersection(screen)
        return clipped.isNull ? local : clipped
    }

    /// İki çerçeve yarım noktadan az farklıysa aynı sayılır.
    private static func same(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5
            && abs(a.width - b.width) < 0.5 && abs(a.height - b.height) < 0.5
    }

    /// Yerin görünebileceği alan (yerel): güvenli alan, altta sekme çubuğu payı.
    private var visibleArea: CGRect {
        let top = safeTop
        let bottom = size.height - safeBottom - Self.tabBarAllowance
        return CGRect(x: 0, y: top, width: size.width, height: max(0, bottom - top))
    }

    /// Yer görünür mü? Boyutu olmalı, ortası görünür alanda olmalı.
    private func isOnScreen(_ frame: CGRect) -> Bool {
        guard frame.width > 1, frame.height > 1 else { return false }
        guard size.width > 0 else { return true }
        let local = localRect(frame)
        return visibleArea.contains(CGPoint(x: local.midX, y: local.midY))
    }

    /// Yer bütünüyle görünür alanda mı? (Değilse bir kez kaydırma istenir; ekrandan uzun yer için
    /// kaydırmadan sonra ortasının görünmesi yeter.)
    private func isFullyVisible(_ frame: CGRect) -> Bool {
        guard size.width > 0 else { return true }
        let local = localRect(frame)
        let area = visibleArea
        return local.minY >= area.minY - 1 && local.maxY <= area.maxY + 1
            && local.minX >= -1 && local.maxX <= size.width + 1
    }

    // MARK: - Adımlar

    private static func makeSteps(classic: Bool, hasExam: Bool) -> [CoachStep] {
        let size = LessonPlan.size
        var list: [CoachStep] = [
            CoachStep(mark: .wordCard, tab: .today,
                      title: String(localized: "Günün kelimesi burada"),
                      detail: String(localized: "Kilit ekranındaki widget da bu kelimeyi gösterir. Okunuşunu dinle, kalbe dokunup favorilerine ekle.")),
            CoachStep(mark: .nextButton, tab: .today,
                      title: String(localized: "Sıradaki kelime"),
                      detail: String(localized: "Sonraki'ye dokununca yeni kelime gelir. Widget'taki ok düğmesi de aynısını yapar; uygulamayı açman bile gerekmez.")),
            CoachStep(mark: .coachButton, tab: .today,
                      title: String(localized: "Telaffuz koçu"),
                      detail: String(localized: "Mikrofona dokun, kelimeyi sesli söyle; telefonun dinleyip puanlasın.")),
            CoachStep(mark: .cameraButton, tab: .today,
                      title: String(localized: "Kamerayla kelime avı"),
                      detail: String(localized: "Kamerayı bir nesneye tut, öğrendiğin dildeki adını gör.")),
            CoachStep(mark: .searchButton, tab: .today,
                      title: String(localized: "Kelime ara"),
                      detail: String(localized: "Aklındaki kelimeyi bul; kalbe dokunup sakla, sonra onlarla pratik yap.")),
            CoachStep(mark: .lessonsToday, tab: .lessons,
                      title: String(localized: "Her gün bir ders"),
                      detail: String(localized: "\(size) yeni kelime, kartlar ve mini test; yaklaşık 3 dakikada biter.")),
        ]
        // Sınav paketleri yalnızca İngilizce–Türkçe çiftinde; adım yalnız seçili sınav kartı varken.
        if classic && hasExam {
            list.append(CoachStep(mark: .examCard, tab: .lessons,
                                  title: String(localized: "Sınav paketin"),
                                  detail: String(localized: "Sınavına özel kelimeler ünite ünite; bölüm testleriyle kendini dene.")))
        }
        list.append(CoachStep(mark: .practiceGames, tab: .practice,
                              title: String(localized: "Oyna, konuş, keşfet"),
                              detail: String(localized: "Kısa oyunlarla öğrendiklerini tekrar et; her tur birkaç dakika sürer.")))
        list.append(CoachStep(mark: .journeyPath, tab: .journey,
                              title: String(localized: "Gün gün yol haritan"),
                              detail: String(localized: "Her gün birkaç kısa görev seni bekliyor. Bitirdikçe yıldız ve XP kazanırsın.")))
        // Son adım: Kişiselleştir sekmesi (tema seçici).
        list.append(CoachStep(mark: .personalize, tab: .personalize,
                              title: String(localized: "Kendine göre yap"),
                              detail: String(localized: "Widget temasını, uygulama simgesini ve görünümü buradan değiştir.")))
        return list
    }
}

/// Turun bir adımı: hangi yer, hangi sekmede, balonda ne yazar.
private struct CoachStep {
    let mark: CoachMarkID
    let tab: AppTab
    let title: String
    let detail: String
}

/// Ekranı kaplayan karartma; ortasında yuvarlak köşeli bir delik (çift-tek dolgu ile).
/// Delik yaylanarak kayabilsin diye çerçevesi canlandırılabilir.
private struct SpotlightShape: Shape {
    var hole: CGRect

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get {
            AnimatablePair(AnimatablePair(hole.origin.x, hole.origin.y),
                           AnimatablePair(hole.size.width, hole.size.height))
        }
        set {
            hole = CGRect(x: newValue.first.first, y: newValue.first.second,
                          width: newValue.second.first, height: newValue.second.second)
        }
    }

    /// Küçük düğmede daire, büyük kartta yumuşak köşe.
    static func radius(for hole: CGRect) -> CGFloat {
        max(0, min(24, min(hole.width, hole.height) / 2))
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        if hole.width > 0.5, hole.height > 0.5 {
            let r = Self.radius(for: hole)
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: r, height: r), style: .continuous)
        }
        return path
    }
}

/// Balonun ucu (üçgen).
private struct BubbleArrow: Shape {
    let up: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if up {
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        } else {
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
        path.closeSubpath()
        return path
    }
}

/// Kaplamanın UIKit ölçerine başvuru (zayıf). Yalnız ana iş parçacığından okunur.
private final class CoachSpaceRef {
    weak var view: UIView?
}

/// Kaplamanın arkasındaki görünmez UIKit görünümü: kaplamanın pencere çerçevesi bununla okunur.
private struct CoachSpaceProbe: UIViewRepresentable {
    let ref: CoachSpaceRef

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        view.backgroundColor = .clear
        ref.view = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        ref.view = uiView
    }
}
