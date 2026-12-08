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

/// Favori ekleme/çıkarma sonucu.
enum FavoriteResult {
    case added, removed, limitReached
}

/// Uygulama durumu. Ayar değişince kaydeder ve widget'ları yeniler.
final class AppModel: ObservableObject {
    @Published var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            WidgetCenter.shared.reloadAllTimelines()
            if settings.reminderOn != oldValue.reminderOn
                || settings.reminderMinutes != oldValue.reminderMinutes
                || settings.pair != oldValue.pair {
                refreshReminders()
            }
        }
    }

    /// XP, seri, görevler, rozetler ve gökyüzü.
    @Published private(set) var journey: Journey
    /// Seçili sekme (seri widget'ı İlerleme'yi açar).
    @Published var tab: AppTab = .today
    /// Sırada bekleyen kutlamalar.
    @Published private(set) var toasts: [Toast] = []
    /// Ana ekranın ödeme ekranını açması isteniyor (widget bağlantısı, davet kartı).
    @Published var paywallRequested = false
    /// Puan isteme penceresi gösterilsin (MainTabView gösterir).
    @Published var reviewRequested = false
    @Published private(set) var usage = DailyUsage.load()

    let store = WordStore.shared
    private let speech = AVSpeechSynthesizer()

    init() {
        let loaded = AppSettings.load()
        settings = loaded
        if let stored = Journey.stored() {
            journey = stored
        } else {
            // İlk açılış ya da önceki sürümden geçiş: bilinen kelimeler gökyüzüne yıldız olur.
            var fresh = Journey()
            fresh.adopt(known: loaded.known)
            fresh.save()
            journey = fresh
        }
    }

    var isPremium: Bool { settings.premium }

    /// Ana ekran widget'ındaki "Sonraki" düğmesi sırayı (shift) diskte ilerletir; burada alınır.
    func syncFromWidget() {
        let stored = AppSettings.load()
        if stored.shift != settings.shift { settings.shift = stored.shift }
    }

    // MARK: - Yedek (Ayarlar → Hesap)

    /// Buluta yüklenecek ilerleme.
    var backupSnapshot: Backup { Backup(settings: settings, journey: journey) }

    /// Buluttaki yedeği bu telefona uygular (Premium durumu değişmez).
    func restore(_ backup: Backup) {
        var restored = settings
        backup.apply(to: &restored)
        settings = restored
        journey = backup.journey
        journey.save()
        WidgetCenter.shared.reloadAllTimelines()
        refreshReminders()
    }

    func setPremium(_ value: Bool) {
        if settings.premium != value { settings.premium = value }
    }

    /// Bugün kalan ücretsiz hak (Premium'da sınırsız).
    func remainingUses(_ feature: DailyUsage.Feature) -> Int {
        isPremium ? Int.max : max(0, DailyUsage.freeLimit - usage.used(feature))
    }

    /// Ücretsiz haktan bir tane düşer. Hak kalmadıysa false.
    @discardableResult
    func useFeature(_ feature: DailyUsage.Feature) -> Bool {
        if isPremium { return true }
        guard remainingUses(feature) > 0 else { return false }
        usage.add(feature)
        usage.save()
        return true
    }

    /// Kelime favorilerde mi?
    func isFavorite(_ w: Word) -> Bool { settings.favorites.contains(w.id) }

    /// Favoriye ekler ya da çıkarır. Premium değilken favori sayısı sınırda ise ekleme yapılmaz.
    func toggleFavorite(_ w: Word) -> FavoriteResult {
        if isFavorite(w) {
            settings.favorites.removeAll { $0 == w.id }
            return .removed
        }
        // Sınır şu anki öğrenilen dilin favorilerine göre: başka dildeki ya da artık bulunamayan
        // kimlikler burada görünmediği için silinemez, sınırı doldurmamalı.
        guard isPremium || favoriteCount < AppSettings.freeFavoriteLimit else { return .limitReached }
        settings.favorites.insert(w.id, at: 0)
        return .added
    }

    /// Şu anki öğrenilen dile ait favori sayısı.
    var favoriteCount: Int { store.favoriteWords(settings: settings).count }

    /// Metni seslendirir; dil verilmezse öğrenilen dil.
    func speak(_ text: String, language: Language? = nil) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: (language ?? settings.targetLanguage).voiceCode)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        speech.speak(utterance)
        record(.listen)
    }

    /// Uygulamada ve widget'ta sıradaki kelimeye geç.
    func next() {
        settings.shift += 1
        record(.browse)
    }

    /// Kamerayla bulunan kelimeyi koleksiyonun başına ekler ("kelime|anlam").
    func addHunted(word: String, meaning: String) {
        var list = settings.hunted.filter { !$0.hasPrefix(word + "|") }
        list.insert("\(word)|\(meaning)", at: 0)
        settings.hunted = list
    }

    func markKnown(_ word: Word) {
        settings.known.insert(word.id)
        record(.learn(word.id))
    }

    func resetKnown() {
        settings.known.removeAll()
    }

    // MARK: - İlerleme

    /// Bir öğrenme olayını kaydeder (XP, seri, görevler, rozetler); önemli anlarda kutlar.
    func record(_ event: JourneyEvent) {
        let before = streakSnapshot
        let update = journey.record(event, seed: settings.seed)
        journey.save()
        if streakSnapshot != before {
            WidgetCenter.shared.reloadTimelines(ofKind: Journey.widgetKind)
        }
        celebrate(update)
    }

    /// Tekrar cevabı: doğruysa kelime bir üst kutuya, yanlışsa 1. kutuya; XP ve görev işlenir.
    func review(_ word: Word, correct: Bool) {
        journey.grade(word.id, correct: correct)
        record(.review(correct: correct))
    }

    /// Oyunda bilinemeyen kelime tekrar kutusuna (1. kutu, yarın) girer.
    func missed(_ word: Word) {
        journey.grade(word.id, correct: false)
        journey.save()
    }

    func dismissToast(_ toast: Toast) {
        toasts.removeAll { $0.id == toast.id }
    }

    /// Seri widget'ında görünen değerler; değişince widget yenilenir.
    private var streakSnapshot: [Int] {
        [journey.currentStreak(), journey.doneCount(seed: settings.seed), journey.level, journey.isActive() ? 1 : 0]
    }

    private func celebrate(_ update: JourneyUpdate) {
        var queue: [Toast] = []
        for quest in update.quests {
            queue.append(Toast(symbol: quest.symbol, title: String(localized: "Görev tamam · +\(QuestKind.reward) XP"), detail: quest.title))
        }
        if update.allQuests {
            queue.append(Toast(symbol: "sparkles", title: String(localized: "Bugünün görevleri bitti!"),
                               detail: String(localized: "Bonus +\(QuestKind.bonus) XP. Yarın yeni görevler gelecek."),
                               share: .sky))
        }
        if let level = update.levelUp {
            queue.append(Toast(symbol: "star.circle.fill", title: String(localized: "Seviye \(level): \(Journey.rankName(level))"),
                               detail: String(localized: "Yeni bir seviyeye yükseldin"), share: .sky))
        }
        for badge in update.badges {
            queue.append(Toast(symbol: badge.symbol, title: String(localized: "Yeni rozet: \(badge.title)"), detail: badge.detail,
                               share: .badge(badge)))
        }
        // Çok sayıda kutlama birikmesin.
        toasts = Array((toasts + queue).prefix(5))

        let happy = (update.allQuests && journey.currentStreak() >= 3)
            || (update.levelUp ?? 0) >= 3
            || update.badges.contains(.streak7)
        if happy { askForReviewOncePerVersion() }
    }

    /// Bu sürümde daha önce sorulmadıysa puan isteme penceresini ister.
    private func askForReviewOncePerVersion() {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let key = "reviewAskedVersion"
        guard UserDefaults.standard.string(forKey: key) != version else { return }
        UserDefaults.standard.set(version, forKey: key)
        reviewRequested = true
    }

    // MARK: - Hatırlatma

    func refreshReminders() {
        Reminders.reschedule(settings: settings, journey: journey, store: store)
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
