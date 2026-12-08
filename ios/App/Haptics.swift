import SwiftUI
import UIKit

/// Uygulamadaki titreşim anları. Yoğunluklar `Haptics.play` içinde tek yerde ayarlanır.
enum HapticEvent: Hashable, Sendable {
    /// Düğmeye dokunma.
    case tap
    /// Seçim değişti (şık, sekme, sayfa).
    case select
    /// Doğru cevap, kayıt tamam.
    case success
    /// Yanlış cevap.
    case error
    /// Uyarı (hak bitti, sınır).
    case warning
    /// Ödül (XP, sandık).
    case reward
    /// Büyük kutlama (gün bitti, seviye, konfeti).
    case celebrate
    /// Daktilo harfi (en çok 40 ms'de bir).
    case type
}

/// Titreşim motoru: üreteçler önbellekte tutulur ve önceden hazırlanır (ilk vuruş gecikmesiz).
/// Telefonun "Sistem titreşimleri" ayarı kapalıysa UIKit hiç titretmez.
///
/// Yoğunluk tablosu:
/// tap: impact .medium 0.85 · select: .rigid 0.6 · success: notification .success + 90 ms sonra .rigid 1.0 ·
/// error: .error + .heavy 0.9 · warning: .warning · reward: .heavy 1.0, 100 ms sonra .success ·
/// celebrate: 100 ms arayla 3 artan .heavy (0.7 / 0.85 / 1.0) + .success · type: .rigid 0.75 (≥40 ms arayla).
@MainActor
enum Haptics {
    /// İki daktilo vuruşu arasındaki en kısa süre.
    static let minimumTypeGap: Duration = .milliseconds(40)

    private static var impacts: [UIImpactFeedbackGenerator.FeedbackStyle: UIImpactFeedbackGenerator] = [:]
    private static let notifier = UINotificationFeedbackGenerator()
    private static let clock = ContinuousClock()
    private static var lastType: ContinuousClock.Instant?

    /// Olayın titreşimini çalar.
    static func play(_ e: HapticEvent) {
        switch e {
        case .tap:
            impact(.medium, 0.85)
        case .select:
            impact(.rigid, 0.6)
        case .success:
            notify(.success)
            later(.milliseconds(90)) { Haptics.impact(.rigid, 1.0) }
        case .error:
            notify(.error)
            impact(.heavy, 0.9)
        case .warning:
            notify(.warning)
        case .reward:
            impact(.heavy, 1.0)
            later(.milliseconds(100)) { Haptics.notify(.success) }
        case .celebrate:
            impact(.heavy, 0.7)
            later(.milliseconds(100)) { Haptics.impact(.heavy, 0.85) }
            later(.milliseconds(200)) { Haptics.impact(.heavy, 1.0) }
            later(.milliseconds(300)) { Haptics.notify(.success) }
        case .type:
            let now = clock.now
            if let lastType, lastType.duration(to: now) < minimumTypeGap { return }
            lastType = now
            impact(.rigid, 0.75)
        }
    }

    /// Daktilo için: boşluk ve satır sonu titretmez, diğer harfler `.type` çalar.
    static func typed(_ character: Character) {
        guard !character.isWhitespace else { return }
        play(.type)
    }

    /// Olayın üreteçlerini hazırlar; titreşim birazdan gelecekse (ekran açılırken) çağrılır.
    static func prepare(_ e: HapticEvent) {
        switch e {
        case .tap:
            generator(.medium).prepare()
        case .select, .type:
            generator(.rigid).prepare()
        case .success:
            notifier.prepare()
            generator(.rigid).prepare()
        case .error, .reward, .celebrate:
            notifier.prepare()
            generator(.heavy).prepare()
        case .warning:
            notifier.prepare()
        }
    }

    // MARK: - Yardımcılar

    private static func generator(_ style: UIImpactFeedbackGenerator.FeedbackStyle) -> UIImpactFeedbackGenerator {
        if let cached = impacts[style] { return cached }
        let made = UIImpactFeedbackGenerator(style: style)
        impacts[style] = made
        return made
    }

    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle, _ intensity: CGFloat) {
        let g = generator(style)
        g.impactOccurred(intensity: intensity)
        // Bir sonraki vuruş da gecikmesiz gelsin.
        g.prepare()
    }

    private static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        notifier.notificationOccurred(type)
        notifier.prepare()
    }

    /// Gecikmeli vuruş (ana iş parçacığında).
    private static func later(_ delay: Duration, _ hit: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: delay)
            hit()
        }
    }
}

extension View {
    /// `trigger` değişince `e` titreşimini çalar. `when` verilirse yalnız (eski, yeni) için true
    /// döndüğünde çalar. Görünüm açılınca üreteçler hazırlanır.
    func haptic<T: Equatable>(_ e: HapticEvent, trigger: T, when: ((T, T) -> Bool)? = nil) -> some View {
        let pick: (T, T) -> HapticEvent? = { old, new in
            if let when, !when(old, new) { return nil }
            return e
        }
        return modifier(HapticTrigger(trigger: trigger, pick: pick, prepared: e))
    }

    /// `trigger` değişince `pick(eski, yeni)` hangi olayı verirse onu çalar; nil ise sessiz.
    func haptic<T: Equatable>(trigger: T, _ pick: @escaping (T, T) -> HapticEvent?) -> some View {
        modifier(HapticTrigger(trigger: trigger, pick: pick, prepared: nil))
    }
}

private struct HapticTrigger<T: Equatable>: ViewModifier {
    let trigger: T
    let pick: (T, T) -> HapticEvent?
    let prepared: HapticEvent?

    func body(content: Content) -> some View {
        content
            .onAppear {
                if let prepared { Haptics.prepare(prepared) }
            }
            .onChange(of: trigger) { old, new in
                if let e = pick(old, new) { Haptics.play(e) }
            }
    }
}
