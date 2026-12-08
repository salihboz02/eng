import SwiftUI
import Observation

/// Uygulama içi turun gösterdiği gerçek yerler. Her yer kendi görünümünde `.coachMark(_:)` ile işaretlenir.
enum CoachMarkID: Hashable, CaseIterable {
    case wordCard
    case nextButton
    case coachButton
    case cameraButton
    case searchButton
    case lessonsToday
    case examCard
    case practiceGames
    case journeyPath
}

/// Turun durumu: açık mı, hangi adımda, işaretli yerlerin ekrandaki (global) çerçeveleri.
/// RootView'da bir tane oluşturulur ve `.environment(_:)` ile verilir. Adımların içeriği ve kaplama
/// başka dosyada (CoachTourView).
@Observable
@MainActor
final class CoachTour {
    /// Tur ekranda mı?
    var isActive = false
    /// Şu anki adımın sırası (0'dan).
    var step: Int = 0
    /// İşaretli yerlerin global koordinatlardaki çerçeveleri; görünmeyen yer listede olmaz.
    var frames: [CoachMarkID: CGRect] = [:]

    init() {}

    /// Turu baştan başlatır.
    func start() {
        step = 0
        isActive = true
    }

    /// Turu kapatır (bitti ya da atlandı).
    func finish() {
        isActive = false
        step = 0
    }
}

extension View {
    /// Bu görünümü turda gösterilecek yer olarak işaretler: global çerçevesini `CoachTour.frames`'e yazar.
    /// Ortamda `CoachTour` yoksa hiçbir şey yapmaz.
    func coachMark(_ id: CoachMarkID) -> some View {
        modifier(CoachMarkReporter(id: id))
    }
}

private struct CoachMarkReporter: ViewModifier {
    let id: CoachMarkID
    @Environment(CoachTour.self) private var tour: CoachTour?
    /// Son bilinen çerçeve: görünüm yeniden belirince (sekme dönüşü) çerçeve değişmemiş olsa da geri yazılır.
    @State private var lastFrame: CGRect?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { rect in
                lastFrame = rect
                report(rect)
            }
            .onAppear {
                if let lastFrame { report(lastFrame) }
            }
            .onDisappear {
                guard let tour, tour.frames[id] != nil else { return }
                tour.frames[id] = nil
            }
    }

    private func report(_ rect: CGRect) {
        guard let tour, tour.frames[id] != rect else { return }
        tour.frames[id] = rect
    }
}
