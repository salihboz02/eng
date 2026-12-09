import SwiftUI
import UIKit
import WidgetKit
import AVFoundation
import StoreKit

@main
struct EngApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var premium = PremiumStore()
    @StateObject private var account = AccountStore()
    @Environment(\.scenePhase) private var scenePhase
    #if DRIVER
    /// Deneme derlemesi: komutla gezme (DebugDriver.swift); görünüm geçersiz kılması buradan.
    @StateObject private var driver = DebugDriver.shared
    #endif

    /// Kişiselleştir → Görünüm (deneme derlemesinde sürücünün `scheme` komutu öne geçer).
    private var colorScheme: ColorScheme? {
        #if DRIVER
        if let override = driver.scheme { return override.colorScheme }
        #endif
        return model.settings.appearance.colorScheme
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(premium)
                .environmentObject(account)
                // Ödeme ekranının isteğe bağlı okuduğu hesap (giriş daveti; AccountPrompt.swift).
                .environment(\.accountStore, account)
                // Düğmeler ve seçili sekme temanın renginde (Kişiselleştir → Tema).
                .themeAccent(model.settings.activeTheme)
                // Kişiselleştir → Görünüm: Otomatik (telefonu izle), Gündüz ya da Gece.
                .preferredColorScheme(colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                // Widget'taki "Sonraki" sırayı ilerletmiş olabilir; uygulama aynı kelimeyi göstersin.
                model.syncFromWidget()
                // Dinamik Ada'daki günün sorusu cevaplandıysa XP'si alınır; bugünün sorusu yoksa
                // başlatılır (Live Activity yalnızca uygulama öndeyken başlatılabilir; LiveQuiz.swift).
                model.syncLiveQuiz()
                Task { @MainActor in LiveQuiz.shared.appBecameActive() }
                // Uygulamaya her dönüşte widget'ları tazele.
                WidgetCenter.shared.reloadAllTimelines()
            case .background:
                // Hatırlatmalar günün durumuna göre yeniden kurulur (bugün çalıştıysan bugünkü gelmez).
                model.refreshReminders()
                // Giriş yapılmışsa ilerleme değiştiyse buluta yedeklenir.
                Task { await account.backupIfChanged(model: model) }
                // Günün sorusu bugün henüz açılmadıysa Dinamik Ada'da açılır (günde bir kez).
                Task { @MainActor in LiveQuiz.shared.appEnteredBackground() }
            default:
                break
            }
        }
    }
}

/// Uygulamanın sekmeleri.
enum AppTab: Hashable {
    case today
    case lessons
    case practice
    case journey
    /// Kişiselleştir (tema, görünüm, simge…); Ayarlar bu sekmenin sağ üstündeki dişliden açılır.
    case personalize
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    /// Uygulama içi tur (gerçek yerleri gösterir); `.coachMark(_:)` işaretleri çerçevelerini buna yazar.
    @State private var tour = CoachTour()

    var body: some View {
        ZStack {
            if model.settings.onboarded {
                MainTabView()
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) { ToastOverlay() }
        .animation(.easeInOut(duration: 0.35), value: model.settings.onboarded)
        .environment(tour)
        #if DRIVER
        // Deneme derlemesi: komutla gezme (açılış argümanları ve Documents/lida-cmd.txt).
        .debugDriver(model: model, premium: premium, tour: tour)
        #endif
        // Premium durumu ayarlara yazılır ki widget da görsün.
        .onChange(of: premium.isActive, initial: true) { _, active in
            model.setPremium(active)
        }
        // Widget bağlantıları: lida://premium (kilitli orta/büyük ve Seri widget'ı),
        // lida://journey (seri widget'ı). Eski polyglow:// ve eng:// adresleri de kabul edilir;
        // bilinmeyen adresler yok sayılır.
        .onOpenURL { url in
            guard let scheme = url.scheme?.lowercased(), ["lida", "polyglow", "eng"].contains(scheme) else { return }
            switch url.host() {
            case "premium":
                if !premium.isActive { model.paywallRequested = true }
            case "journey":
                model.tab = .journey
            default:
                break
            }
        }
    }
}

/// Sekmeler: Bugün · Dersler · Pratik · İlerleme · Kişiselleştir (Ayarlar onun sağ üstündeki dişlide).
struct MainTabView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @EnvironmentObject private var account: AccountStore
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase
    @Environment(CoachTour.self) private var tour: CoachTour?
    /// Kendiliğinden açılan ödeme ekranının kapısı (sıklık kuralı: PaywallSchedule).
    @State private var gate = PaywallGate()
    /// Premium'dan sonra giriş yapılmadıysa açılışlarda gelen giriş daveti (AccountPrompt.swift).
    @State private var accountGate = AccountPromptGate()
    /// İşlenen son ders/oyun anı (`model.paywallMoment`); nil: görünüm yeni kuruldu, eski an yeniden işlenmez.
    @State private var handledMoment: Int?
    /// Açılıştan sonraki widget rehberi (ödeme ekranından sonra, turdan önce; `presentOnboardingWidgetGuide`).
    @State private var showWidgetGuide = false
    /// Açılış rehberi ekranda göründü mü? (Görünmezse istek bırakılır, tur beklemez.)
    @State private var widgetGuideAppeared = false
    #if DRIVER
    /// Deneme derlemesi: sürücünün açtığı sayfalar (DebugDriver.swift).
    @ObservedObject private var driver = DebugDriver.shared
    #endif

    var body: some View {
        TabView(selection: $model.tab) {
            HomeView()
                .classicTabBarBackground()
                .tabItem { Label("Bugün", systemImage: "sun.max.fill") }
                .tag(AppTab.today)
            // En büyük erişilebilirlik boylarında ekranlar yatayda taşıyordu: Bugün gibi AX2'de durur
            // (sekmelerin açtığı sayfalar da bu sınırı miras alır).
            LessonsView()
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .tabItem { Label("Dersler", systemImage: "book.fill") }
                .tag(AppTab.lessons)
            PracticeView()
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .tabItem { Label("Pratik", systemImage: "gamecontroller.fill") }
                .tag(AppTab.practice)
            JourneyView()
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .classicTabBarBackground(dark: true)
                .tabItem { Label("İlerleme", systemImage: "star.fill") }
                .tag(AppTab.journey)
            // Ayarlar yığını (Ayarlar, Destek ve hakkında) bu sekmenin NavigationStack'inde: sınır onlara da geçer.
            SettingsPersonalizeView()
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                .tabItem { Label("Kişiselleştir", systemImage: "paintpalette.fill") }
                .tag(AppTab.personalize)
        }
        .minimizesTabBarOnScroll()
        // Uygulama turu: gerçek yerleri gösteren kaplama (CoachTourView); sekme çubuğunu da örter.
        .overlay {
            if let tour, tour.isActive {
                CoachTourView(tour: tour, onFinish: { _ in })
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: tour?.isActive ?? false)
        // Sekme değişince hafif titreşim (turun kendisi sekme değiştirirken değil).
        .haptic(.tap, trigger: model.tab, when: { _, _ in tour?.isActive != true })
        .sheet(isPresented: $model.paywallRequested, onDismiss: { gate.sheetDismissed() }) {
            PaywallView(highlight: gate.note)
                .environmentObject(premium)
                .environmentObject(model)
                .onAppear { gate.sheetAppeared() }
        }
        .sheet(isPresented: $showWidgetGuide) {
            WidgetGuideView(onboarding: true)
                .environmentObject(model)
                .onAppear { widgetGuideAppeared = true }
        }
        // Açılış yeni bittiyse önce ödeme ekranı; sonra tur bir kez: açılış bitince (yeni kullanıcı) ya da
        // güncellemeden sonraki ilk açılışta.
        .task {
            await startTourIfNeeded()
        }
        // Ders ya da oyun turu bitip ekranı kapanınca ödeme ekranı kapısı denenir (sıklık: PaywallSchedule).
        // Kapanan sayfanın animasyonu ve sonuçtaki kutlamalar (rozet, görev) önce biter.
        // Yalnız yeni bir an (son işlenenden büyük) denenir; puan isteme penceresi bekliyorsa denenmez.
        .task(id: model.paywallMoment) {
            let moment = model.paywallMoment
            guard let handled = handledMoment else {
                handledMoment = moment
                return
            }
            guard moment > handled else { return }
            handledMoment = moment
            do {
                try await Task.sleep(for: .seconds(1.2))
            } catch {
                return
            }
            await waitForToasts()
            guard !Task.isCancelled, !model.reviewRequested else { return }
            gate.present(.milestone, model: model, premium: premium, tour: tour)
        }
        // Uygulama öne gelince (ve Premium durumu ilk kez okununca) ödeme ekranı kapısı denenir.
        .task(id: "\(scenePhase)-\(premium.entitlementsChecked)") {
            guard scenePhase == .active else { return }
            do {
                try await Task.sleep(for: .seconds(0.8))
            } catch {
                return
            }
            gate.present(.launch, model: model, premium: premium, tour: tour)
        }
        // Premium açık ama giriş yok: uygulama öne gelince (Premium durumu okununca, Premium açılınca,
        // çıkış yapılınca) giriş daveti denenir. Sıklık: AccountPromptSchedule.
        .task(id: "\(scenePhase)-\(premium.entitlementsChecked)-\(premium.isActive)-\(account.user == nil)") {
            guard scenePhase == .active else { return }
            do {
                try await Task.sleep(for: .seconds(1.2))
            } catch {
                return
            }
            accountGate.present(model: model, premium: premium, account: account, tour: tour)
        }
        .sheet(isPresented: $accountGate.isPresented) {
            AccountPromptView(reason: .reminder, onClose: { accountGate.isPresented = false })
                .environmentObject(account)
                .environmentObject(model)
        }
        #if DRIVER
        .sheet(item: $driver.sheet) { sheet in
            switch sheet {
            case .widgetGuide:
                WidgetGuideView()
                    .environmentObject(model)
            case .widgetGuideOnboarding:
                WidgetGuideView(onboarding: true)
                    .environmentObject(model)
            case .placement:
                PlacementView(pair: model.store.effectivePair(model.settings), current: model.settings.level,
                              onApply: { found in model.settings.level = found })
                    .environmentObject(model)
            }
        }
        .onDriver { action in
            if case .close = action {
                showWidgetGuide = false
                accountGate.isPresented = false
            }
        }
        #endif
        // Premium kapanınca (abonelik bitti, iade) seçili uygulama simgesi ücretsiz kurala göre
        // düzeltilir (AppIconManager, AppIconPicker.swift). Açılışta da bakılır: Premium kapalıyken
        // kalmış alternatif simge sıfırlanır (simge zaten varsayılansa hiçbir şey yapılmaz).
        .onChange(of: model.isPremium, initial: true) { _, isOn in
            AppIconManager.enforce(premium: isOn)
        }
        // Mutlu bir anda (seri, seviye, bütün görevler) sürüm başına bir kez puan iste;
        // kutlama görünsün diye biraz bekle. Apple yılda en çok 3 kez gösterir.
        .task(id: model.reviewRequested) {
            guard model.reviewRequested else { return }
            do {
                try await Task.sleep(for: .seconds(2.5))
            } catch {
                return
            }
            model.reviewRequested = false
            requestReview()
        }
    }

    /// Açılış yeni bittiyse önce ödeme ekranı denenir (kapı: Premium değilse; kurulum gününün ilk
    /// gösterimi). Ekran kapanınca (satın almadan sonraki giriş daveti ekranın içinde akar) ya da hiç
    /// açılmadıysa hemen, widget rehberi gelir (widget ana ekranda yoksa); o da kapanınca tur hiç
    /// izlenmediyse Bugün sekmesinde başlar. Tur bitince ödeme ekranı açılmaz.
    private func startTourIfNeeded() async {
        let paywallFirst = model.paywallAfterOnboarding
        // Tur başlayana dek kutlamalar sırada bekler (ToastOverlay); her durumda en sonda bırakılır.
        defer {
            if model.paywallAfterOnboarding { model.paywallAfterOnboarding = false }
        }
        guard let tour, !tour.isActive else { return }
        let tourPending = !UserDefaults.standard.bool(forKey: CoachTourView.doneKey)
        guard paywallFirst || tourPending else { return }
        do {
            try await Task.sleep(for: .seconds(0.8))
        } catch {
            return
        }
        if paywallFirst {
            await presentOnboardingPaywall()
            await presentOnboardingWidgetGuide()
        }
        guard tourPending, !Task.isCancelled, !tour.isActive, !model.paywallRequested, !showWidgetGuide else { return }
        model.tab = .today
        tour.start()
    }

    /// Açılıştan hemen sonraki ödeme ekranı: Premium durumu henüz okunmadıysa en çok 3 sn beklenir;
    /// ekran açıldıysa kapanana ve kapanma animasyonu bitene dek beklenir. Sayfa 4 sn içinde görünmezse
    /// istek bırakılır (tur başlasın, kutlamalar süresiz beklemesin).
    private func presentOnboardingPaywall() async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(3))
        while !premium.entitlementsChecked && clock.now < deadline && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(200))
        }
        guard !Task.isCancelled,
              gate.present(.onboarding, model: model, premium: premium, tour: tour) else { return }
        let appearBy = clock.now.advanced(by: .seconds(4))
        while model.paywallRequested && !Task.isCancelled {
            if !gate.sheetVisible && clock.now >= appearBy {
                model.paywallRequested = false
                gate.sheetDismissed()
                break
            }
            try? await Task.sleep(for: .milliseconds(300))
        }
        try? await Task.sleep(for: .milliseconds(500))
    }

    /// Açılıştan sonra (ödeme ekranı kapandıktan ya da hiç açılmadıktan sonra) widget rehberi bir kez:
    /// ana ekranda LIDA widget'ı zaten varsa ya da başka bir sayfa açıksa açılmaz. Rehber açıkken
    /// ödeme ekranı ve giriş daveti açılmaz (tur henüz izlenmedi; `PresentationProbe`), kutlamalar
    /// `paywallAfterOnboarding` sürdükçe bekler. Kapanana ve kapanma animasyonu bitene dek beklenir;
    /// sayfa (uygulama öndeyken geçen) 4 sn içinde görünmezse istek bırakılır (tur başlasın).
    private func presentOnboardingWidgetGuide() async {
        guard !Task.isCancelled, !model.paywallRequested, !showWidgetGuide,
              tour?.isActive != true, !PresentationProbe.somethingPresented else { return }
        let presence = await WidgetPresence.current(premium: model.isPremium)
        guard !presence.home, !Task.isCancelled, !model.paywallRequested,
              !PresentationProbe.somethingPresented else { return }
        let clock = ContinuousClock()
        // 4 sn üst süre yalnız uygulama öndeyken sayılır: arka plana geçişte rehber görünmeden kapanmasın.
        var waited: Duration = .zero
        var last = clock.now
        widgetGuideAppeared = false
        showWidgetGuide = true
        while showWidgetGuide && !Task.isCancelled {
            let now = clock.now
            if UIApplication.shared.applicationState == .active { waited += last.duration(to: now) }
            last = now
            if !widgetGuideAppeared && waited >= .seconds(4) {
                showWidgetGuide = false
                break
            }
            try? await Task.sleep(for: .milliseconds(300))
        }
        try? await Task.sleep(for: .milliseconds(500))
    }

    /// Ekrandaki kutlamalar (rozet, görev) bitene dek, en çok 6 sn bekler; ödeme ekranının
    /// arkasında kalıp görülmeden silinmesinler.
    private func waitForToasts() async {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(6))
        while !model.toasts.isEmpty && clock.now < deadline && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }
}

private extension View {
    /// iOS 17-18: sekme çubuğunun zemini hep dolu, manzara ya da gökyüzü üstünde simgeler okunsun;
    /// `dark` çubuğu koyu yapar (İlerleme'nin gece gökyüzü). iOS 26'da hiçbiri uygulanmaz: sistemin
    /// cam (Liquid Glass) çubuğu altındaki içeriğe göre kendini ayarlar, bu ayarlar camı bastırırdı.
    @ViewBuilder
    func classicTabBarBackground(dark: Bool = false) -> some View {
        if #available(iOS 26, *) {
            self
        } else if dark {
            self
                .toolbarBackground(.visible, for: .tabBar)
                .toolbarColorScheme(.dark, for: .tabBar)
        } else {
            self.toolbarBackground(.visible, for: .tabBar)
        }
    }

    /// iOS 26: aşağı kaydırınca cam sekme çubuğu küçülür, içerik daha çok görünür; dokununca açılır.
    /// Önceki sürümlerde değişiklik yok.
    @ViewBuilder
    func minimizesTabBarOnScroll() -> some View {
        if #available(iOS 26, *) {
            self.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }
}

/// Tema rengiyle dolu büyük düğme (.borderedProminent yerine). Yazı rengi temadan gelir (`accentInk`).
struct AccentButtonStyle: ButtonStyle {
    @Environment(\.accentInk) private var ink
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(ink)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(.tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == AccentButtonStyle {
    /// Tema rengiyle dolu düğme.
    static var accent: AccentButtonStyle { AccentButtonStyle() }
}
