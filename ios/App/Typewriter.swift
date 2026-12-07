import SwiftUI
import UIKit

/// Harf harf yazılan metin (daktilo efekti). Her harfte (boşluklar hariç) yazıyla aynı anda hafif
/// bir titreşim olur; metin çok hızlı yazılıyorsa titreşim seyrelir (iki titreşim arası en az 30 ms).
///
/// - Metin önceden çevrilmiş verilir: `TypewriterText(String(localized: "Merhaba!"))`. Düz metin
///   çevrilmez (çeviri denetimi onu "String olarak kalmış metin" diye uyarır).
/// - Yazılmamış kısım saydam durur: satırlar baştan yerini alır, yazarken kelimeler satır atlamaz.
/// - Dokununca ya da `completeTrigger` değişince hemen tamamlanır; akışı yavaşlatmaz.
/// - Hareketi Azalt (Reduce Motion) açıksa metin hemen tam görünür, titreşim olmaz.
/// - `isActive` false iken yazmaya başlamaz (kaydırmalı sayfada sayfa görünene kadar bekler);
///   yazarken false olursa (sayfa kaydırıldı) metin tamamlanır.
/// - Yazı bitince ya da tamamlatılınca `onFinish` bir kez çağrılır.
struct TypewriterText: View {
    private let text: String
    private let isActive: Bool
    private let characterDelay: Double
    private let startDelay: Double
    private let haptics: Bool
    private let completeTrigger: Int
    private let onFinish: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Yazılmış harf (Character) sayısı.
    @State private var shown = 0
    @State private var finished = false

    /// İki titreşim arasındaki en kısa süre: daha hızlı yazılan metinde her harf titremez.
    private static let minimumHapticGap: Duration = .milliseconds(30)
    private static let hapticIntensity: CGFloat = 0.5

    /// - Parameters:
    ///   - text: Çevrilmiş metin (`String(localized:)`).
    ///   - isActive: true olunca yazmaya başlar.
    ///   - characterDelay: Harf başına süre (saniye). Varsayılan hızda her harf titrer.
    ///   - startDelay: Yazmaya başlamadan önce bekleme (saniye).
    ///   - haptics: Harflerde titreşim olsun mu?
    ///   - completeTrigger: Değişince (görünüm etkinse) yazı hemen tamamlanır; ör. sayfaya dokununca.
    ///   - onFinish: Yazı bitince bir kez çağrılır.
    init(_ text: String,
         isActive: Bool = true,
         characterDelay: Double = 0.04,
         startDelay: Double = 0,
         haptics: Bool = true,
         completeTrigger: Int = 0,
         onFinish: (() -> Void)? = nil) {
        self.text = text
        self.isActive = isActive
        self.characterDelay = characterDelay
        self.startDelay = startDelay
        self.haptics = haptics
        self.completeTrigger = completeTrigger
        self.onFinish = onFinish
    }

    var body: some View {
        let characters = Array(text)
        let visible = reduceMotion || finished ? characters.count : min(shown, characters.count)
        // İki parça tek Text (interpolasyonla): yazılmamış kısım saydam ama yerini tutar.
        let typed: Text = Text(verbatim: String(characters[..<visible]))
        let rest: Text = Text(verbatim: Self.placeholder(characters[visible...])).foregroundStyle(.clear)
        Text("\(typed)\(rest)")
            .accessibilityLabel(Text(verbatim: text))
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded { finish() })
            .task(id: Run(text: text, active: isActive)) { await runTyping() }
            .onChange(of: text) { _, _ in
                shown = 0
                finished = false
            }
            .onChange(of: isActive) { _, active in
                // Yazı bitmeden sayfa kaydırıldı: geri dönünce yarım kalmış görünmesin.
                if !active && shown > 0 { finish() }
            }
            .onChange(of: completeTrigger) { _, _ in
                if isActive { finish() }
            }
    }

    /// Harfleri tek tek açar. Görev iptal edilirse (metin değişti, görünüm kalktı) yazı olduğu gibi kalır.
    @MainActor
    private func runTyping() async {
        guard isActive, !finished else { return }
        let characters = Array(text)
        guard !reduceMotion, shown < characters.count else {
            finish()
            return
        }
        // Titreşim motoru önceden hazırlanır: ilk harf gecikmesiz titrer.
        let generator = haptics ? UIImpactFeedbackGenerator(style: .light) : nil
        generator?.prepare()
        let clock = ContinuousClock()
        var lastTap: ContinuousClock.Instant?
        do {
            if shown == 0 && startDelay > 0 {
                try await Task.sleep(for: .seconds(startDelay))
                generator?.prepare()
            }
            while shown < characters.count {
                try await Task.sleep(for: .seconds(characterDelay))
                if finished || Task.isCancelled { return }
                let character = characters[shown]
                shown += 1
                guard let generator, !character.isWhitespace else { continue }
                let now = clock.now
                if let lastTap, lastTap.duration(to: now) < Self.minimumHapticGap { continue }
                generator.impactOccurred(intensity: Self.hapticIntensity)
                generator.prepare()
                lastTap = now
            }
            finish()
        } catch {
            // İptal edildi; yeni görev (varsa) kaldığı yerden devam eder.
        }
    }

    /// Metni hemen tamamlar; `onFinish` bir kez çağrılır.
    private func finish() {
        guard !finished else { return }
        finished = true
        shown = text.count
        onFinish?()
    }

    /// Yazılmamış kısım saydam çizilir. Renkli emojiler saydam rengi dinlemez; onların yerine
    /// yaklaşık aynı genişlikte görünmez bir boşluk konur ki emoji yazılmadan görünmesin.
    private static func placeholder(_ rest: ArraySlice<Character>) -> String {
        String(rest.map { isColorEmoji($0) ? "\u{3000}" : $0 })  // l10n-ignore
    }

    private static func isColorEmoji(_ character: Character) -> Bool {
        let scalars = character.unicodeScalars
        guard let first = scalars.first else { return false }
        if first.properties.isEmojiPresentation { return true }
        return first.properties.isEmoji && scalars.contains { $0.value == 0xFE0F }
    }

    /// Yazma görevinin kimliği: metin değişince ya da görünüm etkinleşince görev yeniden başlar.
    private struct Run: Equatable {
        let text: String
        let active: Bool
    }
}
