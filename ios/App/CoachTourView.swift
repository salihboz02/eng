import SwiftUI

/// Uygulama turu: ekranı karartır, gerçek yeri (`.coachMark(_:)` ile işaretli görünüm) yuvarlak bir
/// ışıkla açar ve yanına oklu bir balon koyar. Işık adımdan adıma yaylanarak (spring) kayar; Hareketi
/// Azalt açıksa hiçbir şey kaymaz, yalnızca solar.
///
/// - Adım başka sekmedeyse önce `model.tab` değişir (eski ışık küçülerek kaybolur); yerin çerçevesi en
///   çok 1 sn beklenir. Yer ekran dışındaysa kaydırma alanından ortaya getirilmesi istenir
///   (`CoachTour.scrollTarget`) ve 1 sn daha beklenir. Bulunamayan adım listeden çıkar; noktalar ve
///   "Adım n / toplam" kalan adımlara göre.
/// - Boş bir yere dokununca sonraki adım; balondaki "Atla" turu kapatır. Son adım Kişiselleştir
///   sekmesi (düğmesi "Tamam"). Kişiselleştir adımı bulunamazsa son adım yol haritası olur; düğmesi
///   "N. günü başlat" (gün başlatılabiliyorsa, tekrar izlemede değil) ya da "Yol haritama git".
/// - VoiceOver: kaplama tek öğe; adımın başlığı ve açıklaması okunur ve her adımda duyurulur, Devam ve
///   Atla eylemleri var.
/// - Tur bitince ya da atlanınca `coachTourDone` yazılır ve `onFinish(replay)` çağrılır (MainTabView
///   tekrar izleme değilse ödeme ekranını hemen açar).
struct CoachTourView: View {
    /// Tur bir kez izlendi mi? (`UserDefaults.standard`)
    static let doneKey = "coachTourDone"  // l10n-ignore

    let tour: CoachTour
    /// Tur kapandı; parametre: Ayarlar'dan tekrar izleme miydi?
    let onFinish: (_ replay: Bool) -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var steps: [CoachStep] = []
    /// Kaplamanın global çerçevesi (işaretlerin global çerçeveleri buna göre yerelleşir).
    @State private var bounds: CGRect = .zero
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
                    .transition(bubbleTransition)
            }

            if let confettiStart {
                ConfettiBurst(start: confettiStart)
            }
        }
        .ignoresSafeArea()
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { rect in
            bounds = rect
            // İlk çizimde ışık bütün ekranı kaplar; ilk adımda yere doğru daralır.
            if hole == .zero && shown == nil && !reduceMotion {
                hole = CGRect(origin: .zero, size: rect.size)
            }
        }
        .task(id: tour.step) {
            await resolve(tour.step)
        }
        .onChange(of: liveFrame) { _, frame in
            // Yer kayarsa (düzen değişti, kaydırıldı) ışık da onu izler.
            guard let frame, shown != nil else { return }
            withAnimation(holeAnimation) { hole = localHole(frame) }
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

    /// Balon ışığın altına mı üstüne mi? İkisinde de yer yoksa (çok büyük yer) ekranın altına.
    private var placement: Placement {
        let below = bounds.height - hole.maxY
        let above = hole.minY
        if below >= 230 && below >= above { return .below }
        if above >= 230 { return .above }
        return below >= above ? (below >= 180 ? .below : .inside) : (above >= 180 ? .above : .inside)
    }

    private var bubbleWidth: CGFloat {
        let available = bounds.width > 0 ? bounds.width - 32 : 340
        return max(240, min(available, 380))
    }

    @ViewBuilder
    private func bubbleLayer(_ step: CoachStep, index: Int) -> some View {
        let place = placement
        VStack(spacing: 0) {
            if place == .below {
                arrow(up: true)
            }
            bubble(step, index: index)
            if place == .above {
                arrow(up: false)
            }
        }
        .frame(width: bubbleWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place == .below ? .top : .bottom)
        .padding(.top, place == .below ? hole.maxY + 4 : 0)
        .padding(.bottom, bottomPadding(place))
    }

    private func bottomPadding(_ place: Placement) -> CGFloat {
        switch place {
        case .below: return 0
        case .above: return max(0, bounds.height - hole.minY + 4)
        case .inside: return 110
        }
    }

    /// Balonun ucu: ışığın ortasını gösterir (balonun kenarlarına taşmaz).
    private func arrow(up: Bool) -> some View {
        let width = bubbleWidth
        let left = (bounds.width - width) / 2
        let x = min(max(hole.midX - left, 28), width - 28)
        return BubbleArrow(up: up)
            .fill(Self.bubbleFill)
            .frame(width: 22, height: 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, max(0, x - 11))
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
    }

    private var bubbleTransition: AnyTransition {
        reduceMotion ? AnyTransition.opacity : AnyTransition.opacity.combined(with: .scale(scale: 0.94))
    }

    private var holeAnimation: Animation? {
        reduceMotion ? nil : Animation.spring(response: 0.55, dampingFraction: 0.82)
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
        !tour.isReplay && step.mark == .journeyPath && model.journey.canStartPathDay()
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

    /// Şu anki adımın yerinin canlı çerçevesi (global).
    private var liveFrame: CGRect? {
        guard let index = shown, steps.indices.contains(index) else { return nil }
        return tour.frames[steps[index].mark]
    }

    /// Adımı hazırlar: gerekirse sekmeyi değiştirir, yerin çerçevesini en çok 1 sn bekler (ekran
    /// dışındaysa kaydırılmasını isteyip 1 sn daha). Bulunamayan adım listeden çıkar ve aynı sıradaki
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

    /// Adımın yerini bulur: sekmeyi değiştirir, çerçeveyi bekler, gerekirse kaydırma ister.
    /// Bulunamazsa ya da görev iptal olursa nil.
    private func locate(_ step: CoachStep, index: Int) async -> CGRect? {
        if shown != nil {
            withAnimation(.easeOut(duration: 0.15)) { shown = nil }
        }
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
        var deadline = begin.advanced(by: .seconds(1))
        var scrolled = false
        var found: CGRect?
        while clock.now < deadline {
            if Task.isCancelled { return nil }
            let frame = tour.frames[step.mark]
            if let frame, isOnScreen(frame) {
                found = frame
                break
            }
            // Yer var ama ekran dışında (ya da 0,3 sn'dir gelmedi): kaydırma alanı onu ortaya getirsin.
            if !scrolled && (frame != nil || clock.now >= begin.advanced(by: .milliseconds(300))) {
                scrolled = true
                tour.scrollTarget = step.mark
                deadline = clock.now.advanced(by: .seconds(1))
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        if Task.isCancelled || found == nil { return nil }
        // Sekme yeni açıldıysa ya da kaydırıldıysa düzen otursun.
        try? await Task.sleep(for: .milliseconds(scrolled ? 350 : 120))
        if Task.isCancelled { return nil }
        // Işık eski bir çerçeveye gitmesin: işaretler o anki düzenden yeniden ölçer (geçişle yeniden
        // yaratılan görünüm, ör. `.id` ile değişen kelime kartındaki mikrofon düğmesi, değişmeyen
        // bir çerçeveyi bir daha yazmayabilir). Çerçeve iki okumada aynı kalana dek (en çok ~0,5 sn)
        // beklenir.
        tour.measureTick &+= 1
        var last = tour.frames[step.mark] ?? found
        for _ in 0..<8 {
            try? await Task.sleep(for: .milliseconds(60))
            if Task.isCancelled { return nil }
            let now = tour.frames[step.mark]
            if let now, let previous = last, Self.same(now, previous) {
                last = now
                break
            }
            last = now ?? last
        }
        guard let frame = last, isOnScreen(frame) else { return nil }
        return frame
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

    /// Global çerçeveyi yerel ışık çerçevesine çevirir: biraz pay bırakılır, ekrana sığdırılır.
    private func localHole(_ frame: CGRect) -> CGRect {
        let local = frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY).insetBy(dx: -8, dy: -8)
        guard bounds.width > 0 else { return local }
        let screen = CGRect(origin: .zero, size: bounds.size).insetBy(dx: 4, dy: 4)
        let clipped = local.intersection(screen)
        return clipped.isNull ? local : clipped
    }

    /// İki çerçeve yarım noktadan az farklıysa aynı sayılır.
    private static func same(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5
            && abs(a.width - b.width) < 0.5 && abs(a.height - b.height) < 0.5
    }

    /// Yer görünür mü? Boyutu olmalı, ortası ekranda ve sekme çubuğunun üstünde olmalı.
    private func isOnScreen(_ frame: CGRect) -> Bool {
        guard frame.width > 1, frame.height > 1 else { return false }
        guard bounds.width > 0 else { return true }
        let local = frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        return local.midX > 0 && local.midX < bounds.width
            && local.midY > 40 && local.midY < bounds.height - 70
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
        // Son adım: Kişiselleştir sekmesi (tema seçici). Tur bitince (tekrar izleme değilse)
        // MainTabView ödeme ekranını açar.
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
