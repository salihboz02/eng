import SwiftUI
import WidgetKit
import AVFoundation

@main
struct EngApp: App {
    @StateObject private var model = AppModel()
    @StateObject private var premium = PremiumStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(premium)
                .tint(Theme.accent)
                // Ayarlar → Görünüm: Otomatik (telefonu izle), Gündüz ya da Gece.
                .preferredColorScheme(model.settings.appearance.colorScheme)
        }
        .onChange(of: scenePhase) { _, phase in
            // Uygulamaya her dönüşte widget'ı tazele.
            if phase == .active { WidgetCenter.shared.reloadAllTimelines() }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore

    var body: some View {
        ZStack {
            if model.settings.onboarded {
                HomeView()
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: model.settings.onboarded)
        // Premium durumu ayarlara yazılır ki widget da görsün.
        .onChange(of: premium.isActive, initial: true) { _, active in
            model.setPremium(active)
        }
        // Kilitli büyük widget'a dokununca: eng://premium
        .onOpenURL { url in
            if url.scheme == "eng", url.host() == "premium", !premium.isActive {
                model.paywallRequested = true
            }
        }
    }
}

/// Uygulama durumu. Ayar değişince kaydeder ve widget'ları yeniler.
final class AppModel: ObservableObject {
    @Published var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Ana ekranın ödeme ekranını açması isteniyor (widget bağlantısı, davet kartı).
    @Published var paywallRequested = false
    @Published private(set) var usage = DailyUsage.load()

    let store = WordStore.shared
    private let speech = AVSpeechSynthesizer()

    init() {
        settings = AppSettings.load()
    }

    var isPremium: Bool { settings.premium }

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

    /// Metni seslendirir; dil verilmezse öğrenilen dil.
    func speak(_ text: String, language: Language? = nil) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: (language ?? settings.targetLanguage).voiceCode)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        speech.speak(utterance)
    }

    /// Uygulamada ve widget'ta sıradaki kelimeye geç.
    func next() {
        settings.shift += 1
    }

    /// Kamerayla bulunan kelimeyi koleksiyonun başına ekler ("kelime|anlam").
    func addHunted(word: String, meaning: String) {
        var list = settings.hunted.filter { !$0.hasPrefix(word + "|") }
        list.insert("\(word)|\(meaning)", at: 0)
        settings.hunted = list
    }

    func markKnown(_ word: Word) {
        settings.known.insert(word.id)
    }

    func resetKnown() {
        settings.known.removeAll()
    }
}

enum Theme {
    static let accent = Color(red: 0.33, green: 0.30, blue: 0.86)
    static let accentSoft = Color(red: 0.33, green: 0.30, blue: 0.86).opacity(0.12)
}
