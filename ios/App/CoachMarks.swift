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
    case personalize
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
    /// Ayarlar'dan "tekrar izle" ile mi açıldı? (Bitince ödeme ekranı denenmez, yol günü başlatılmaz.)
    /// `finish()` bunu sıfırlamaz; bir sonraki `start` yazar.
    var isReplay = false
    /// İşaretli yerlerin global koordinatlardaki çerçeveleri; görünmeyen yer listede olmaz.
    /// Bir yer birden çok parçadan oluşabilir (`coachMark(_:part:)`); çerçeve parçaların birleşimidir.
    var frames: [CoachMarkID: CGRect] = [:]
    /// Ekranda görünmeyen yer: bu yeri içeren kaydırma alanı onu ortaya getirir (`ScrollViewReader`
    /// ile `.onChange`; yerin görünümünde `.id(CoachMarkID)` olmalı). Her adımın başında nil olur.
    var scrollTarget: CoachMarkID?
    /// Artınca bütün işaretler çerçevelerini o anki düzenden yeniden ölçüp yazar. Tur her adımda
    /// yeri göstermeden hemen önce artırır: `onGeometryChange` yalnız değişimde yazar; geçişle
    /// yeniden yaratılan görünüm (ör. `.id` ile değişen kelime kartı) ya da SwiftUI düzeni dışında
    /// kayan görünüm eski bir çerçeve bırakabilir.
    var measureTick = 0

    /// Çerçeveyi yazan görünümler: yer → parça → (sahip, çerçeve) listesi (en son yazan sonda).
    /// Aynı parça bir an iki görünümde olabilir (ör. `.id` ile yeniden yaratılan kelime kartı);
    /// kaybolan görünüm yalnız kendi kaydını siler, ötekinin çerçevesi kalır.
    @ObservationIgnored private var sources: [CoachMarkID: [Int: [CoachMarkSource]]] = [:]

    init() {}

    /// Turu baştan başlatır. `replay`: Ayarlar'dan tekrar izleme.
    func start(replay: Bool = false) {
        step = 0
        scrollTarget = nil
        isReplay = replay
        isActive = true
    }

    /// Turu kapatır (bitti ya da atlandı).
    func finish() {
        isActive = false
        step = 0
        scrollTarget = nil
    }

    /// Bir görünüm yerin (parçasının) çerçevesini yazar.
    func report(_ id: CoachMarkID, part: Int, owner: UUID, frame: CGRect) {
        var list = sources[id]?[part] ?? []
        list.removeAll { $0.owner == owner }
        list.append(CoachMarkSource(owner: owner, frame: frame))
        sources[id, default: [:]][part] = list
        refresh(id)
    }

    /// Görünüm kayboldu: yalnız kendi yazdığı çerçeve silinir.
    func withdraw(_ id: CoachMarkID, part: Int, owner: UUID) {
        guard var list = sources[id]?[part], list.contains(where: { $0.owner == owner }) else { return }
        list.removeAll { $0.owner == owner }
        sources[id, default: [:]][part] = list.isEmpty ? nil : list
        refresh(id)
    }

    /// Yerin çerçevesi: her parçanın en son yazılan çerçevesinin birleşimi.
    private func refresh(_ id: CoachMarkID) {
        var union: CGRect?
        for list in (sources[id] ?? [:]).values {
            guard let frame = list.last?.frame else { continue }
            union = union.map { $0.union(frame) } ?? frame
        }
        if frames[id] != union {
            frames[id] = union
        }
    }
}

/// Bir yerin çerçevesini yazan görünüm kaydı.
private struct CoachMarkSource {
    let owner: UUID
    let frame: CGRect
}

extension View {
    /// Bu görünümü turda gösterilecek yer olarak işaretler: global çerçevesini `CoachTour.frames`'e yazar.
    /// Birden çok görünüm aynı yerin farklı parçaları olabilir (`part`); ışık hepsini saran kutuyu açar.
    /// `enabled` false iken çerçeve yazılmaz (önceden yazdığı silinir). Ortamda `CoachTour` yoksa
    /// hiçbir şey yapmaz.
    func coachMark(_ id: CoachMarkID, part: Int = 0, enabled: Bool = true) -> some View {
        modifier(CoachMarkReporter(id: id, part: part, enabled: enabled))
    }
}

private struct CoachMarkReporter: ViewModifier {
    let id: CoachMarkID
    let part: Int
    let enabled: Bool
    @Environment(CoachTour.self) private var tour: CoachTour?
    /// Bu görünümün kimliği: kaybolurken yalnız kendi çerçevesini siler.
    @State private var owner = UUID()
    /// Son bilinen çerçeve: görünüm yeniden belirince (sekme dönüşü) çerçeve değişmemiş olsa da geri yazılır.
    @State private var lastFrame: CGRect?
    /// Görünüm ekranda mı (onAppear ile onDisappear arası)? `measureTick` ölçümü yalnız görünür
    /// işarette yazılır; gizli sekmedeki görünümün eski çerçevesi geri eklenmesin.
    @State private var visible = false

    func body(content: Content) -> some View {
        let tick = tour?.measureTick ?? 0
        return content
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { rect in
                lastFrame = rect
                report(rect)
            }
            // Tur isteyince (adım gösterilmeden önce) çerçeve o anki düzenden yeniden okunur.
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .onChange(of: tick) { _, _ in
                            guard visible else { return }
                            let rect = proxy.frame(in: .global)
                            lastFrame = rect
                            report(rect)
                        }
                }
                .accessibilityHidden(true)
            }
            .onAppear {
                visible = true
                if let lastFrame { report(lastFrame) }
            }
            .onDisappear {
                visible = false
                tour?.withdraw(id, part: part, owner: owner)
            }
            .onChange(of: enabled) { _, on in
                if on {
                    if let lastFrame { report(lastFrame) }
                } else {
                    tour?.withdraw(id, part: part, owner: owner)
                }
            }
    }

    private func report(_ rect: CGRect) {
        guard enabled, let tour else { return }
        tour.report(id, part: part, owner: owner, frame: rect)
    }
}
