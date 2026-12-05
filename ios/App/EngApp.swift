import SwiftUI
import WidgetKit
import AVFoundation

@main
struct EngApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(Theme.accent)
        }
        .onChange(of: scenePhase) { _, phase in
            // Uygulamaya her dönüşte widget'ı tazele.
            if phase == .active { WidgetCenter.shared.reloadAllTimelines() }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel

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

    let store = WordStore.shared
    private let speech = AVSpeechSynthesizer()

    init() {
        settings = AppSettings.load()
    }

    func speak(_ text: String) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        speech.speak(utterance)
    }

    /// Uygulamada ve widget'ta sıradaki kelimeye geç.
    func next() {
        settings.shift += 1
    }

    /// Kamerayla bulunan kelimeyi koleksiyonun başına ekler.
    func addHunted(english: String, turkish: String) {
        var list = settings.hunted.filter { !$0.hasPrefix(english + "|") }
        list.insert("\(english)|\(turkish)", at: 0)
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
