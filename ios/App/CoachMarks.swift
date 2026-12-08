import SwiftUI
import UIKit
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

/// Turun durumu: açık mı, hangi adımda; işaretli yerlerin ölçerleri. RootView'da bir tane oluşturulur
/// ve `.environment(_:)` ile verilir. Adımların içeriği ve kaplama başka dosyada (CoachTourView).
///
/// Ölçüm neden UIKit'le? SwiftUI'nin `.global` çerçevesi ve `onGeometryChange` bildirimleri, UIKit'in
/// kendisi kaydırdığı ya da taşıdığı içerikte (Form/List hücreleri, gezinme çubuğunun büyük başlığı,
/// iOS 26'da küçülen sekme çubuğu, ayrı barındırıcıdaki sekme içerikleri) eski ya da farklı bir köke göre
/// kalabiliyordu; ışık cihazın güvenli alanına göre değişen bir miktar kayıyordu. Şimdi her işaretin
/// arkasında görünmez bir `UIView` (CoachProbeView) var; tur o anki çerçeveyi her okumada
/// `convert(_:to: window)` ile pencere koordinatlarında alır. Kaplama da kendi pencere çerçevesini aynı
/// yolla ölçer; ikisi aynı uzayda olduğu için cihaz modeli, güvenli alan, kaydırma ve yazı boyu fark etmez.
@Observable
@MainActor
final class CoachTour {
    /// Tur ekranda mı?
    var isActive = false
    /// Şu anki adımın sırası (0'dan).
    var step: Int = 0
    /// Ayarlar'dan "tekrar izle" ile mi açıldı? (Bitince yol günü başlatılmaz.)
    /// `finish()` bunu sıfırlamaz; bir sonraki `start` yazar.
    var isReplay = false
    /// Ekranda görünmeyen yer: bu yeri içeren kaydırma alanı onu ortaya getirir (`ScrollViewReader`
    /// ile `.onChange`; yerin görünümünde `.id(CoachMarkID)` olmalı). Her adımın başında nil olur.
    var scrollTarget: CoachMarkID?

    /// İşaretlerin ölçerleri (zayıf başvuru; kaybolan görünümün ölçeri kendiliğinden düşer).
    @ObservationIgnored private var probes: [CoachProbeEntry] = []
    /// Ölçer sırası: aynı parçayı bir an iki görünüm taşırsa (ör. `.id` ile yeniden yaratılan kelime
    /// kartı) en son geleni sayılır.
    @ObservationIgnored private var serial = 0

    init() {}

    /// Turu baştan başlatır. `replay`: Ayarlar'dan tekrar izleme.
    func start(replay: Bool = false) {
        step = 0
        scrollTarget = nil
        isReplay = replay
        isActive = true
        probes.removeAll { $0.view == nil }
    }

    /// Turu kapatır (bitti ya da atlandı).
    func finish() {
        isActive = false
        step = 0
        scrollTarget = nil
        probes.removeAll { $0.view == nil }
    }

    /// Bir işaretin ölçeri oluştu.
    func attach(_ view: CoachProbeView) {
        probes.removeAll { $0.view == nil || $0.view === view }
        serial &+= 1
        view.serial = serial
        probes.append(CoachProbeEntry(view: view))
    }

    /// Yerin o anki çerçevesi, pencere koordinatlarında: her parçanın en son gelen canlı (ekranda,
    /// gizli değil, işareti açık) ölçerinin birleşimi. Yer görünmüyorsa nil.
    func windowFrame(of id: CoachMarkID) -> CGRect? {
        var latest: [Int: (serial: Int, rect: CGRect)] = [:]
        for entry in probes {
            guard let view = entry.view, view.markID == id, view.isLive,
                  let rect = view.frameInWindow else { continue }
            if let current = latest[view.part], current.serial > view.serial { continue }
            latest[view.part] = (serial: view.serial, rect: rect)
        }
        var union: CGRect?
        for item in latest.values {
            union = union.map { $0.union(item.rect) } ?? item.rect
        }
        return union
    }
}

/// Ölçer kaydı (zayıf başvuru).
private struct CoachProbeEntry {
    weak var view: CoachProbeView?
}

/// İşaretli görünümün arkasındaki görünmez UIKit görünümü: boyutu işaretli görünümle aynıdır.
/// Dokunmaları ve erişilebilirliği etkilemez.
final class CoachProbeView: UIView {
    var markID: CoachMarkID?
    var part = 0
    var serial = 0
    /// İşaret açık ve görünüm ekranda (onAppear ile onDisappear arası) mı?
    var isLive = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        backgroundColor = .clear
    }

    /// O anki UIKit düzeninden pencere koordinatlarındaki çerçeve. Pencerede değilse (ör. seçili
    /// olmayan sekme), kendisi ya da bir atası gizliyse ya da boyutu yoksa nil.
    var frameInWindow: CGRect? {
        guard let window, bounds.width > 1, bounds.height > 1 else { return nil }
        var node: UIView? = self
        while let current = node {
            if current.isHidden || current.alpha < 0.01 { return nil }
            node = current.superview
        }
        return convert(bounds, to: window)
    }
}

/// Ölçeri SwiftUI'ye yerleştirir.
private struct CoachProbe: UIViewRepresentable {
    let tour: CoachTour
    let id: CoachMarkID
    let part: Int
    let live: Bool

    func makeUIView(context: Context) -> CoachProbeView {
        let view = CoachProbeView(frame: .zero)
        apply(to: view)
        tour.attach(view)
        return view
    }

    func updateUIView(_ uiView: CoachProbeView, context: Context) {
        apply(to: uiView)
    }

    private func apply(to view: CoachProbeView) {
        view.markID = id
        view.part = part
        view.isLive = live
    }
}

extension View {
    /// Bu görünümü turda gösterilecek yer olarak işaretler (tur açıkken arkasına görünmez bir ölçer koyar).
    /// Birden çok görünüm aynı yerin farklı parçaları olabilir (`part`); ışık hepsini saran kutuyu açar.
    /// `enabled` false iken yer bu görünümle gösterilmez. Ortamda `CoachTour` yoksa hiçbir şey yapmaz.
    func coachMark(_ id: CoachMarkID, part: Int = 0, enabled: Bool = true) -> some View {
        modifier(CoachMarkReporter(id: id, part: part, enabled: enabled))
    }
}

private struct CoachMarkReporter: ViewModifier {
    let id: CoachMarkID
    let part: Int
    let enabled: Bool
    @Environment(CoachTour.self) private var tour: CoachTour?
    /// Görünüm ekranda mı (onAppear ile onDisappear arası)? Gizli sekmedeki görünüm sayılmaz.
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .background {
                // Ölçer yalnız tur açıkken ve işaret açıkken var; normal kullanımda (ve ImageRenderer'da,
                // ortamda tur yokken) hiçbir UIKit görünümü eklenmez.
                if let tour, tour.isActive, enabled {
                    CoachProbe(tour: tour, id: id, part: part, live: visible)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .onAppear { visible = true }
            .onDisappear { visible = false }
    }
}
