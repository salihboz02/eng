import SwiftUI
import WidgetKit
import AVFoundation
import StoreKit

@main
struct EngApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var premium = PremiumStore()
    @StateObject private var account = AccountStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(premium)
                .environmentObject(account)
                // Düğmeler ve seçili sekme temanın renginde (Ayarlar → Tema).
                .themeAccent(model.settings.activeTheme)
                // Ayarlar → Görünüm: Otomatik (telefonu izle), Gündüz ya da Gece.
                .preferredColorScheme(model.settings.appearance.colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                // Widget'taki "Sonraki" sırayı ilerletmiş olabilir; uygulama aynı kelimeyi göstersin.
                model.syncFromWidget()
                // Uygulamaya her dönüşte widget'ları tazele.
                WidgetCenter.shared.reloadAllTimelines()
            case .background:
                // Hatırlatmalar günün durumuna göre yeniden kurulur (bugün çalıştıysan bugünkü gelmez).
                model.refreshReminders()
                // Giriş yapılmışsa ilerleme değiştiyse buluta yedeklenir.
                Task { await account.backupIfChanged(model: model) }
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
    case settings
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

/// Sekmeler: Bugün · Pratik · İlerleme · Ayarlar.
struct MainTabView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        TabView(selection: $model.tab) {
            HomeView()
                .classicTabBarBackground()
                .tabItem { Label("Bugün", systemImage: "sun.max.fill") }
                .tag(AppTab.today)
            LessonsView()
                .tabItem { Label("Dersler", systemImage: "book.fill") }
                .tag(AppTab.lessons)
            PracticeView()
                .tabItem { Label("Pratik", systemImage: "gamecontroller.fill") }
                .tag(AppTab.practice)
            JourneyView()
                .classicTabBarBackground(dark: true)
                .tabItem { Label("İlerleme", systemImage: "star.fill") }
                .tag(AppTab.journey)
            SettingsView()
                .tabItem { Label("Ayarlar", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .minimizesTabBarOnScroll()
        .sheet(isPresented: $model.paywallRequested) {
            PaywallView()
                .environmentObject(premium)
                .environmentObject(model)
        }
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

/// Tema rengiyle dolu büyük düğme (.borderedProminent yerine). Yazı rengi temadan gelir:
/// Siyah beyaz temanın gece halinde düğme beyaz, yazısı koyu olur.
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
