import SwiftUI
import UIKit

// Ana ekrandaki uygulama simgesi (Kişiselleştir → Uygulama simgesi). Klasik simge herkese açık, diğerleri
// Premium'a özel; Premium bitince AppIconManager simgeyi Klasik'e döndürür.
// Alternatif simgeler Assets.xcassets'teki AppIcon-<Ad> setleridir (tools/make_icon.py üretir) ve
// ios/project.yml'deki ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES listesinde durur. Alternatif
// simgeler UIImage ile okunamadığı için seçicide IconPreview-<Ad> önizlemeleri gösterilir.

/// Uygulama simgeleri. Ham değer, Assets.xcassets'teki adların sonudur (AppIcon-<Ad>, IconPreview-<Ad>).
enum AppIcon: String, CaseIterable, Identifiable {
    case classic = "Default"  // l10n-ignore
    case night = "Night"  // l10n-ignore
    case sunset = "Sunset"  // l10n-ignore
    case ocean = "Ocean"  // l10n-ignore
    case sakura = "Sakura"  // l10n-ignore
    case gold = "Gold"  // l10n-ignore
    case aurora = "Aurora"  // l10n-ignore

    var id: String { rawValue }

    /// setAlternateIconName'e verilen ad; Klasik (ana simge) için nil.
    var iconName: String? { self == .classic ? nil : "AppIcon-\(rawValue)" }

    /// Seçicideki önizleme görseli.
    var previewName: String { "IconPreview-\(rawValue)" }

    var title: String {
        switch self {
        case .classic: return String(localized: "Klasik")
        case .night: return String(localized: "Gece")
        case .sunset: return String(localized: "Gün batımı")
        case .ocean: return String(localized: "Okyanus")
        case .sakura: return String(localized: "Sakura")
        case .gold: return String(localized: "Altın")
        case .aurora: return String(localized: "Kuzey ışıkları")
        }
    }

    /// Ücretsiz sürümde yalnızca Klasik açık.
    var isFree: Bool { self == .classic }

    /// Ana ekranda şu an görünen simge.
    @MainActor static var current: AppIcon {
        let name = UIApplication.shared.alternateIconName
        return allCases.first { $0.iconName == name } ?? .classic
    }
}

/// Kişiselleştir → Uygulama simgesi. Kendi NavigationStack'i yok: Kişiselleştir sekmesinin yığınına itilir.
struct AppIconPickerView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(\.colorScheme) private var scheme
    @State private var current: AppIcon = .classic
    @State private var showPaywall = false
    @State private var paywallNote: String?
    /// Ödeme ekranında Premium alınırsa geçilecek simge.
    @State private var pending: AppIcon?
    @State private var failed = false

    private var isPremium: Bool { model.isPremium }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                hero

                LazyVGrid(columns: columns, spacing: 22) {
                    ForEach(AppIcon.allCases) { icon in
                        AppIconTile(icon: icon,
                                    selected: current == icon,
                                    locked: !isPremium && !icon.isFree) {
                            choose(icon)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 18)
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                VStack(spacing: 6) {
                    if !isPremium {
                        Text("Klasik simge herkese açık; diğerleri Premium'a özel.")
                    }
                    Text("Simgeyi değiştirince iOS kısa bir bilgi penceresi gösterir.")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Uygulama simgesi")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { current = AppIcon.current }
        .sheet(isPresented: $showPaywall, onDismiss: { paywallClosed() }) {
            PaywallView(highlight: paywallNote)
                .environmentObject(premium)
                .environmentObject(model)
        }
        .alert("Simge değiştirilemedi", isPresented: $failed) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text("Biraz sonra tekrar dene.")
        }
    }

    /// Ana ekrandaki görünüm: seçili simge, uygulamanın teması üstünde.
    private var hero: some View {
        let theme = model.settings.activeTheme
        return VStack(spacing: 8) {
            Image(current.previewName)
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: 84, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 84 * 0.225, style: .continuous))
                .shadow(color: .black.opacity(0.3), radius: 10, y: 5)
                .id(current)
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            Text(Brand.name)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.ink(for: scheme))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 180)
        .background {
            ThemedBackground(theme: theme, topic: .daily, symbolSize: 90)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .animation(.easeInOut(duration: 0.25), value: current)
        .accessibilityHidden(true)
    }

    private func choose(_ icon: AppIcon) {
        guard icon != current else { return }
        guard isPremium || icon.isFree else {
            pending = icon
            paywallNote = String(localized: "\(icon.title) simgesi Premium'a özel")
            showPaywall = true
            return
        }
        apply(icon)
    }

    /// Ödeme ekranı kapandı: Premium alındıysa dokunulan simgeye geç.
    private func paywallClosed() {
        if let icon = pending, premium.isActive || model.isPremium {
            apply(icon)
        }
        pending = nil
    }

    private func apply(_ icon: AppIcon) {
        guard UIApplication.shared.supportsAlternateIcons else {
            failed = true
            return
        }
        current = icon
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(icon.iconName)
            } catch {
                failed = true
            }
            current = AppIcon.current
        }
    }
}

/// Seçicideki kutucuk: ana ekrandaki gibi köşeleri yuvarlatılmış önizleme ve adı.
private struct AppIconTile: View {
    let icon: AppIcon
    let selected: Bool
    let locked: Bool
    let action: () -> Void
    @Environment(\.accentInk) private var accentInk

    private let side: CGFloat = 72
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: side * 0.225, style: .continuous) }
    private var ring: RoundedRectangle { RoundedRectangle(cornerRadius: side * 0.225 + 5, style: .continuous) }
    private var stateText: String {
        selected ? String(localized: "Seçili") : (locked ? String(localized: "Premium") : "")
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(icon.previewName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(shape)
                    .overlay { shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5) }
                    .shadow(color: .black.opacity(0.15), radius: 5, y: 3)
                    .padding(5)
                    .overlay {
                        ring.strokeBorder(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.clear),
                                          lineWidth: 3)
                    }
                    .overlay(alignment: .topTrailing) { badge }
                Text(icon.title)
                    .font(.caption.weight(selected ? .semibold : .regular))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Yalnız seçilen kutucuk titreşir (seçimi bırakan sessiz).
        .haptic(.select, trigger: selected, when: { _, isSelected in isSelected })
        .accessibilityLabel(icon.title)
        .accessibilityValue(stateText)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var badge: some View {
        if locked {
            Image(systemName: "lock.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.black.opacity(0.55), in: Circle())
                .offset(x: 2, y: -2)
        } else if selected {
            Image(systemName: "checkmark")
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(accentInk)
                .frame(width: 22, height: 22)
                .background(.tint, in: Circle())
                .overlay { Circle().strokeBorder(Color(.secondarySystemGroupedBackground), lineWidth: 2) }
                .offset(x: 2, y: -2)
        }
    }
}

/// Premium bitince alternatif simgeyi Klasik'e döndürür. EngApp, Premium kapanınca çağırır.
@MainActor
enum AppIconManager {
    /// Son bildirilen Premium durumu; öne gelmeyi bekleyen geri dönüş bunu yeniden kontrol eder.
    private static var lastPremium = true
    /// Uygulama öndeyken değilse didBecomeActive gözlemcisi.
    private static var observer: NSObjectProtocol?

    /// Ertelenen geri dönüş hâlâ gerekli mi? Arada Premium yeniden açıldıysa (ayarlara yazılır) hayır.
    private static var stillFree: Bool { !lastPremium && !AppSettings.load().premium }

    /// Premium kapalıyken alternatif simge seçiliyse Klasik'e döner; Premium açıkken bir şey yapmaz.
    /// iOS simgeyi yalnızca uygulama öndeyken değiştirir: değilse uygulama öne gelince denenir.
    static func enforce(premium: Bool) {
        lastPremium = premium
        guard !premium else {
            stopWaiting()
            return
        }
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, app.alternateIconName != nil else { return }
        if app.applicationState == .active {
            stopWaiting()
            reset(retries: 1)
        } else if observer == nil {
            observer = NotificationCenter.default.addObserver(
                forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { _ in
                Task { @MainActor in
                    AppIconManager.stopWaiting()
                    if AppIconManager.stillFree { AppIconManager.reset(retries: 1) }
                }
            }
        }
    }

    private static func stopWaiting() {
        if let token = observer { NotificationCenter.default.removeObserver(token) }
        observer = nil
    }

    /// Simgeyi Klasik'e döndürür; açılışın hemen ardından iOS reddederse biraz sonra yeniden dener.
    private static func reset(retries: Int) {
        guard UIApplication.shared.alternateIconName != nil else { return }
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(nil)
            } catch {
                guard retries > 0 else { return }
                try? await Task.sleep(for: .seconds(1.5))
                if AppIconManager.stillFree { AppIconManager.reset(retries: retries - 1) }
            }
        }
    }
}
