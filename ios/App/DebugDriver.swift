#if DRIVER
#if !SIDELOAD
#error("DRIVER bayrağı SIDELOAD ile birlikte verilmeli (DevSwitch kullanılıyor)")  // l10n-ignore
#endif
// Yalnız imzasız deneme derlemesinde (DRIVER bayrağı, ayrı "LIDA Test" uygulaması): uygulamayı komutla gezdirmek için. Dokunma
// yapılamayan ortamda (USB + pymobiledevice3) ekran görüntüsü almak için sekme, sayfa, tema,
// görünüm, yazı boyu, tur ve kaydırma komutları. TestFlight/App Store derlemesinde bu dosya boştur.
//
// Komut kaynakları:
//   1) Açılış argümanları: `-lida "<komut>"` (birden çok kez; sırayla).
//   2) Canlı: Documents/lida-cmd.txt (her satır bir komut). Uygulama öndeyken ~0,5 sn'de bir
//      okunur, okununca silinir.
// Her komuttan sonra stdout'a `LIDA-DRIVER ok <komut>` ya da `LIDA-DRIVER err <komut>: <neden>`
// yazılır ve Documents/lida-driver.log sonuna eklenir. Bu dosyadaki metinler arayüz değildir.
// Komutlarda boşluk yerine ":" da kullanılabilir (`tab:lessons`).

import SwiftUI
import UIKit
import Combine

/// Görünümlere giden komut olayları (görünüm kendi @State'ini değiştirir).
enum DriverAction {
    /// Kişiselleştir yığını bu sayfalara (Ayarlar, Destek ve hakkında).
    case route([SettingsRoute])
    /// Açık sayfaları kapat (görünümler kendi sayfalarını kapatır).
    case close
    /// Dersler: günün dersini başlat.
    case lessonStart
    /// Pratik: oyunu başlat (günlük hak düşmez).
    case game(PracticeMode)
    /// Açılış akışında adım (1'den).
    case onboardingStep(Int)
    /// Açılışı son "Başla" düğmesiyle aynı yoldan bitir (şu anki seçimlerle).
    case onboardingFinish
}

/// Sürücünün kendisinin açtığı sayfalar (MainTabView gösterir).
enum DriverSheet: String, Identifiable {
    case widgetGuide = "widgetguide"
    case widgetGuideOnboarding = "widgetguide-onboarding"
    case placement

    var id: String { rawValue }
}

/// Görünüm geçersiz kılması (yalnız bu oturum).
enum DriverScheme: String {
    case light, dark, system

    var colorScheme: ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}

@MainActor
final class DebugDriver: ObservableObject {
    static let shared = DebugDriver()

    /// Görünümlere giden olaylar (`.onReceive`).
    let actions = PassthroughSubject<DriverAction, Never>()
    /// Görünüm geçersiz kılması; nil: uygulamanın ayarı (Kişiselleştir → Görünüm).
    @Published var scheme: DriverScheme?
    /// Yazı boyu geçersiz kılması; nil: telefonun ayarı.
    @Published var typeSize: DynamicTypeSize?
    /// Sürücünün açtığı sayfa.
    @Published var sheet: DriverSheet?

    private weak var model: AppModel?
    private weak var premium: PremiumStore?
    private weak var tour: CoachTour?
    private var queue: [String] = []
    private var running = false
    private var launchDone = false
    /// Son yoklamada görülen, satır sonuyla bitmeyen içerik (yazılırken okunmasın).
    private var pendingPartial: String?

    private init() {}

    // MARK: Bağlantı

    func attach(model: AppModel, premium: PremiumStore, tour: CoachTour) {
        self.model = model
        self.premium = premium
        self.tour = tour
        guard !launchDone else { return }
        launchDone = true
        let commands = Self.launchCommands()
        if !commands.isEmpty {
            Task { @MainActor in
                // Arayüz otursun.
                try? await Task.sleep(for: .milliseconds(900))
                self.enqueue(commands)
            }
        }
    }

    /// `-lida <komut>` argümanları, sırayla.
    private static func launchCommands() -> [String] {
        let args = ProcessInfo.processInfo.arguments
        var result: [String] = []
        var i = 0
        while i < args.count {
            if args[i] == "-lida", i + 1 < args.count {
                result.append(args[i + 1])
                i += 2
            } else {
                i += 1
            }
        }
        return result
    }

    // MARK: Dosya

    private static var documents: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    }

    private static var commandFile: URL? { documents?.appendingPathComponent("lida-cmd.txt") }  // l10n-ignore
    private static var logFile: URL? { documents?.appendingPathComponent("lida-driver.log") }  // l10n-ignore

    /// Uygulama öndeyken çağrılır; görev iptal edilene dek yoklar.
    func poll() async {
        while !Task.isCancelled {
            readCommandFile()
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    private func readCommandFile() {
        guard let url = Self.commandFile,
              FileManager.default.fileExists(atPath: url.path),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        if text.isEmpty { return }
        // Satır sonuyla bitmiyorsa yazılıyor olabilir: bir yoklama bekle, değişmediyse al.
        if !text.hasSuffix("\n") && pendingPartial != text {
            pendingPartial = text
            return
        }
        pendingPartial = nil
        try? FileManager.default.removeItem(at: url)
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        enqueue(lines)
    }

    // MARK: Sıra

    func enqueue(_ commands: [String]) {
        queue.append(contentsOf: commands)
        guard !running else { return }
        running = true
        Task { @MainActor in
            while !self.queue.isEmpty {
                let command = self.queue.removeFirst()
                await self.execute(command)
            }
            self.running = false
        }
    }

    private func report(_ command: String, error: String? = nil, info: String? = nil) {
        var line: String
        if let error {
            line = "LIDA-DRIVER err \(command): \(error)"  // l10n-ignore
        } else {
            line = "LIDA-DRIVER ok \(command)"  // l10n-ignore
            if let info { line += " " + info }
        }
        print(line)
        appendLog(line)
    }

    private func appendLog(_ line: String) {
        guard let url = Self.logFile, let data = (line + "\n").data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }

    // MARK: Komutlar

    private func execute(_ raw: String) async {
        let command = raw.replacingOccurrences(of: ":", with: " ")
        let words = command.split(separator: " ").map { String($0) }
        guard let head = words.first?.lowercased() else { return }
        let arg = words.count > 1 ? words[1].lowercased() : ""
        let rest = Array(words.dropFirst())
        guard let model, let tour else {
            report(raw, error: "driver not attached yet")  // l10n-ignore
            return
        }
        let needsMain: Set<String> = ["tab", "next", "lesson", "game", "tour", "celebrate"]
        if needsMain.contains(head) && !model.settings.onboarded {
            report(raw, error: "onboarding is showing; finish it first")  // l10n-ignore
            return
        }

        switch head {
        case "help":
            report(raw, info: "tab|sheet|theme|premium|scheme|type|tour|next|scroll|onboarding [finish|step <n>]|onboarding-step|lesson|game|celebrate|wait|state")  // l10n-ignore

        case "wait":
            let seconds = Double(arg) ?? 1
            try? await Task.sleep(for: .milliseconds(Int(max(0, min(seconds, 30)) * 1000)))
            report(raw)

        case "tab":
            guard let tab = Self.tab(arg) else {
                report(raw, error: "unknown tab (today|lessons|practice|journey|personalize)")  // l10n-ignore
                return
            }
            model.tab = tab
            report(raw)

        case "sheet":
            await sheetCommand(arg, raw: raw, model: model)

        case "theme":
            guard let name = rest.first, let theme = WordTheme(rawValue: name) ?? WordTheme(rawValue: name.lowercased()) else {
                let names = WordTheme.allCases.map(\.rawValue).joined(separator: ",")
                report(raw, error: "unknown theme; one of: \(names)")  // l10n-ignore
                return
            }
            model.settings.theme = theme
            let active = model.settings.activeTheme
            report(raw, info: active == theme ? nil : "(locked without premium; active=\(active.rawValue); try: premium on)")  // l10n-ignore

        case "premium":
            guard arg == "on" || arg == "off" else {
                report(raw, error: "use: premium on|off")  // l10n-ignore
                return
            }
            DevSwitch.premium = arg == "on"
            await premium?.refreshEntitlements()
            report(raw, info: "premium=\(model.isPremium)")  // l10n-ignore

        case "scheme":
            switch arg {
            case "light", "dark", "system":
                scheme = DriverScheme(rawValue: arg)
            case "app", "off", "reset":
                scheme = nil
            default:
                report(raw, error: "use: scheme light|dark|system|app")  // l10n-ignore
                return
            }
            report(raw)

        case "type":
            if arg == "system" || arg == "off" || arg == "reset" {
                typeSize = nil
                report(raw)
            } else if let size = Self.typeSize(arg) {
                typeSize = size
                report(raw)
            } else {
                report(raw, error: "use: type xsmall|small|medium|large|xlarge|xxlarge|xxxlarge|ax1…ax5|system")  // l10n-ignore
            }

        case "tour":
            await tourCommand(rest, raw: raw, model: model, tour: tour)

        case "next":
            let count = max(1, min(Int(arg) ?? 1, 200))
            if model.tab != .today {
                model.tab = .today
                try? await Task.sleep(for: .milliseconds(400))
            }
            for _ in 0..<count {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { model.next() }
            }
            report(raw, info: "shift=\(model.settings.shift)")  // l10n-ignore

        case "scroll":
            // `tab X`'ten hemen sonra sekme henüz kurulmamış olabilir: kaydırma görünümü yoksa
            // ~1,5 sn'ye kadar kısa aralıklarla yeniden dene.
            var result = Self.scroll(arg)
            var waited = 0
            while Self.retriesScroll(result.error) && waited < 1500 {
                try? await Task.sleep(for: .milliseconds(150))
                waited += 150
                result = Self.scroll(arg)
            }
            if let error = result.error {
                report(raw, error: error)
            } else {
                report(raw, info: result.info)
            }

        case "onboarding":
            if arg == "step" {
                await onboardingStep(words.count > 2 ? words[2] : "", raw: raw, model: model)
            } else if arg == "finish" {
                // Açılıştaki son "Başla" ile aynı yol (OnboardingView); sonrası normal akış
                // (ödeme ekranı → widget rehberi → tur).
                guard !model.settings.onboarded else {
                    report(raw, error: "onboarding is not showing; send: onboarding")  // l10n-ignore
                    return
                }
                actions.send(.onboardingFinish)
                report(raw)
            } else {
                // Ayarlar → Geliştirici → "Açılışı yeniden göster" ile aynı: veri silinmez; açılış biter
                // bitmez ödeme ekranı → widget rehberi → tur.
                tour.finish()
                sheet = nil
                model.paywallRequested = false
                UserDefaults.standard.removeObject(forKey: CoachTourView.doneKey)
                PaywallSchedule.reset()
                model.settings.onboarded = false
                report(raw)
            }

        case "onboarding-step":
            await onboardingStep(arg, raw: raw, model: model)

        case "lesson":
            guard arg == "start" else {
                report(raw, error: "use: lesson start")  // l10n-ignore
                return
            }
            await switchTab(.lessons, model: model)
            actions.send(.lessonStart)
            report(raw)

        case "game":
            guard let mode = PracticeMode(rawValue: arg) ?? PracticeMode.allCases.first(where: { $0.rawValue.lowercased() == arg }) else {
                let names = PracticeMode.allCases.map(\.rawValue).joined(separator: ",")
                report(raw, error: "unknown mode; one of: \(names)")  // l10n-ignore
                return
            }
            await switchTab(.practice, model: model)
            actions.send(.game(mode))
            report(raw)

        case "celebrate":
            switch arg {
            case "", "toast":
                model.showToast(Toast(symbol: "sparkles",
                                      title: "Driver test toast",  // l10n-ignore
                                      detail: "Celebration preview",  // l10n-ignore
                                      share: .sky))
                report(raw)
            case "path":
                await switchTab(.journey, model: model)
                let day = max(1, model.journey.pathDay)
                model.pathCelebration = PathCelebration(day: day, stars: 3, xp: 60, chest: false, finale: false)
                report(raw)
            default:
                report(raw, error: "use: celebrate [toast|path]")  // l10n-ignore
            }

        case "state":
            report(raw, info: stateJSON(model: model, tour: tour))

        default:
            report(raw, error: "unknown command (try: help)")  // l10n-ignore
        }
    }

    private func switchTab(_ tab: AppTab, model: AppModel) async {
        guard model.tab != tab else { return }
        model.tab = tab
        // Sekme görünümü kurulsun (ilk kez açılan sekme olayları ancak sonra alır).
        try? await Task.sleep(for: .milliseconds(500))
    }

    private func sheetCommand(_ arg: String, raw: String, model: AppModel) async {
        if arg == "close" {
            sheet = nil
            model.paywallRequested = false
            actions.send(.close)
            report(raw)
            return
        }
        guard model.settings.onboarded else {
            report(raw, error: "onboarding is showing; finish it first")  // l10n-ignore
            return
        }
        switch arg {
        case "settings", "about":
            await switchTab(.personalize, model: model)
            actions.send(.route(arg == "about" ? [.settings, .about] : [.settings]))
            report(raw)
        case "paywall", "widgetguide", "widgetguide-onboarding", "placement":
            if PresentationProbe.somethingPresented {
                report(raw, error: "another sheet is open; send: sheet close")  // l10n-ignore
                return
            }
            if arg == "paywall" {
                model.paywallRequested = true
            } else {
                sheet = DriverSheet(rawValue: arg)
            }
            report(raw)
        default:
            report(raw, error: "use: sheet paywall|widgetguide|widgetguide-onboarding|settings|about|placement|close")  // l10n-ignore
        }
    }

    private func tourCommand(_ rest: [String], raw: String, model: AppModel, tour: CoachTour) async {
        let sub = rest.first?.lowercased() ?? ""
        switch sub {
        case "start":
            // Ayarlar → "Uygulama turunu tekrar izle" ile aynı yol.
            sheet = nil
            model.paywallRequested = false
            actions.send(.close)
            model.tab = .today
            try? await Task.sleep(for: .milliseconds(600))
            tour.start(replay: true)
            report(raw)
        case "next":
            guard tour.isActive else {
                report(raw, error: "tour is not running")  // l10n-ignore
                return
            }
            tour.step += 1
            report(raw, info: "step=\(tour.step + 1)")  // l10n-ignore
        case "step":
            guard tour.isActive else {
                report(raw, error: "tour is not running")  // l10n-ignore
                return
            }
            guard rest.count > 1, let n = Int(rest[1]), n >= 1 else {
                report(raw, error: "use: tour step <n> (1-based)")  // l10n-ignore
                return
            }
            tour.step = n - 1
            report(raw)
        case "stop":
            UserDefaults.standard.set(true, forKey: CoachTourView.doneKey)
            tour.finish()
            report(raw)
        default:
            report(raw, error: "use: tour start|next|step <n>|stop")  // l10n-ignore
        }
    }

    private func onboardingStep(_ arg: String, raw: String, model: AppModel) async {
        guard let n = Int(arg), n >= 1 else {
            report(raw, error: "use: onboarding-step <n> (1-based)")  // l10n-ignore
            return
        }
        if model.settings.onboarded {
            report(raw, error: "onboarding is not showing; send: onboarding")  // l10n-ignore
            return
        }
        actions.send(.onboardingStep(n))
        report(raw)
    }

    // MARK: Durum

    private func stateJSON(model: AppModel, tour: CoachTour) -> String {
        let s = model.settings
        var top = Self.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        let dict: [String: Any] = [
            "tab": Self.tabName(model.tab),
            "theme": s.theme.rawValue,
            "activeTheme": s.activeTheme.rawValue,
            "appearance": "\(s.appearance)",
            "scheme": scheme?.rawValue ?? "app",
            "type": typeSize.map { "\($0)" } ?? "system",
            "premium": model.isPremium,
            "onboarded": s.onboarded,
            "paywall": model.paywallRequested,
            "driverSheet": sheet?.rawValue ?? "",
            "presented": PresentationProbe.somethingPresented,
            "topController": top.map { String(describing: type(of: $0)) } ?? "",
            "tourActive": tour.isActive,
            "tourStep": tour.isActive ? tour.step + 1 : 0,
            "toasts": model.toasts.count,
            "shift": s.shift,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    // MARK: Yardımcılar

    private static func tab(_ name: String) -> AppTab? {
        switch name {
        case "today": return .today
        case "lessons": return .lessons
        case "practice": return .practice
        case "journey": return .journey
        case "personalize": return .personalize
        default: return nil
        }
    }

    private static func tabName(_ tab: AppTab) -> String {
        switch tab {
        case .today: return "today"
        case .lessons: return "lessons"
        case .practice: return "practice"
        case .journey: return "journey"
        case .personalize: return "personalize"
        }
    }

    private static func typeSize(_ name: String) -> DynamicTypeSize? {
        switch name {
        case "xsmall": return .xSmall
        case "small": return .small
        case "medium": return .medium
        case "large": return .large
        case "xlarge": return .xLarge
        case "xxlarge": return .xxLarge
        case "xxxlarge": return .xxxLarge
        case "ax1": return .accessibility1
        case "ax2": return .accessibility2
        case "ax3": return .accessibility3
        case "ax4": return .accessibility4
        case "ax5": return .accessibility5
        default: return nil
        }
    }

    private static var keyWindow: UIWindow? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        return windows.first(where: { $0.isKeyWindow }) ?? windows.first
    }

    private static let noScrollView = "no vertical scroll view on screen"  // l10n-ignore

    /// Ekran henüz kurulmadığı için olabilecek hatalar (yeniden denenir).
    private static func retriesScroll(_ error: String?) -> Bool {
        error == noScrollView || error == "no view"  // l10n-ignore
    }

    /// En üstteki ekranın (açık sayfa varsa onun) en büyük dikey kaydırma alanını kaydırır.
    /// SwiftUI ScrollView ve Form/List UIKit'te UIScrollView olduğu için her ekranda çalışır.
    private static func scroll(_ how: String) -> (error: String?, info: String?) {
        guard ["top", "bottom", "down", "up"].contains(how) else {
            return ("use: scroll top|bottom|down|up", nil)  // l10n-ignore
        }
        guard let window = keyWindow else { return ("no window", nil) }  // l10n-ignore
        var top = window.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        guard let root = top?.view else { return ("no view", nil) }  // l10n-ignore

        var best: UIScrollView?
        var bestArea: CGFloat = 0
        func isShown(_ view: UIView) -> Bool {
            var node: UIView? = view
            while let current = node {
                if current.isHidden || current.alpha < 0.01 { return false }
                node = current.superview
            }
            return view.window != nil
        }
        func visit(_ view: UIView) {
            if let scroll = view as? UIScrollView, !(view is UITextView), isShown(scroll) {
                let inset = scroll.adjustedContentInset
                let vertical = scroll.contentSize.height + inset.top + inset.bottom > scroll.bounds.height + 1
                let rect = scroll.convert(scroll.bounds, to: window).intersection(window.bounds)
                let area = rect.isNull ? 0 : rect.width * rect.height
                if vertical && area > bestArea {
                    best = scroll
                    bestArea = area
                }
            }
            for sub in view.subviews { visit(sub) }
        }
        visit(root)
        guard let scroll = best else { return (noScrollView, nil) }

        let inset = scroll.adjustedContentInset
        let minY = -inset.top
        let maxY = max(minY, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
        let page = max(100, scroll.bounds.height - inset.top - inset.bottom - 60)
        let current = scroll.contentOffset.y
        let target: CGFloat
        switch how {
        case "top": target = minY
        case "bottom": target = maxY
        case "down": target = min(maxY, current + page)
        default: target = max(minY, current - page)
        }
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: target), animated: true)
        return (nil, "y=\(Int(target - minY))/\(Int(maxY - minY))")  // l10n-ignore
    }
}

// MARK: - Görünüm bağlantıları

extension View {
    /// RootView'a: sürücüyü bağlar, açılış argümanlarını uygular, uygulama öndeyken komut dosyasını
    /// yoklar, yazı boyu geçersiz kılmasını uygular.
    func debugDriver(model: AppModel, premium: PremiumStore, tour: CoachTour) -> some View {
        modifier(DebugDriverHost(model: model, premium: premium, tour: tour))
    }

    /// Sürücünün olaylarını alır (yalnız DRIVER).
    func onDriver(_ perform: @escaping (DriverAction) -> Void) -> some View {
        onReceive(DebugDriver.shared.actions, perform: perform)
    }
}

private struct DebugDriverHost: ViewModifier {
    let model: AppModel
    let premium: PremiumStore
    let tour: CoachTour
    @ObservedObject private var driver = DebugDriver.shared
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            // Kimlik değişmesin diye koşullu görünüm değil, ortam dönüşümü.
            .transformEnvironment(\.dynamicTypeSize) { size in
                if let override = driver.typeSize { size = override }
            }
            .onAppear {
                driver.attach(model: model, premium: premium, tour: tour)
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await driver.poll()
            }
    }
}
#endif
