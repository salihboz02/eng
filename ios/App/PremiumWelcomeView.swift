import SwiftUI
import UIKit

/// Premium satın alındıktan sonra ödeme ekranının içinde açılan teşekkür ekranı (PaywallView, `.welcome`).
/// Açılanları listeler; ana ekran simgesi Klasik ise Kuzey ışıkları'na geçirir (iOS kendi kısa bilgi
/// penceresini gösterir) ve bunu önizlemeyle anlatır. Kullanıcı zaten bir Premium simge seçtiyse
/// simgeye dokunulmaz. "Başla" ödeme ekranına döner: giriş daveti ya da kapanış (PaywallView).
struct PremiumWelcomeView: View {
    let onContinue: () -> Void

    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confettiStart: Date?
    /// Simge bu ekranda Kuzey ışıkları'na geçirildi mi?
    @State private var iconSwitched = false
    @State private var iconChecked = false

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 24) {
                    crown
                        .padding(.top, 40)
                    header
                    if iconSwitched {
                        iconCard
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    }
                    features
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            if let start = confettiStart {
                ConfettiBurst(start: start)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .id(start)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { continueBar }
        .background { NightBackground(dust: 70).ignoresSafeArea() }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .animation(.easeInOut(duration: 0.35), value: iconSwitched)
        .onAppear {
            if !reduceMotion && confettiStart == nil { confettiStart = Date() }
        }
        .task {
            await switchIconIfClassic()
        }
    }

    // MARK: Parçalar

    private var crown: some View {
        Image(systemName: "crown.fill")
            .font(.system(size: 34, weight: .semibold))
            .foregroundStyle(PaywallStyle.ink)
            .frame(width: 76, height: 76)
            .background(Glow.gradient, in: Circle())
            .shadow(color: Glow.pink.opacity(0.45), radius: 16, y: 6)
            .accessibilityHidden(true)
    }

    private var header: some View {
        VStack(spacing: 10) {
            Text("Teşekkürler!")
                .font(.system(.largeTitle, design: .serif, weight: .heavy))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text("LIDA Premium artık açık. İşte seni bekleyenler:")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    /// Klasik → Kuzey ışıkları önizlemesi.
    private var iconCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 18) {
                iconPreview(.classic, side: 56)
                    .opacity(0.55)
                Image(systemName: "arrow.right")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Glow.gradient)
                iconPreview(.aurora, side: 76)
                    .shadow(color: Glow.violet.opacity(0.5), radius: 14, y: 6)
            }
            Text("Simgen Kuzey ışıkları oldu")
                .font(.headline)
                .multilineTextAlignment(.center)
            Text("İstersen Kişiselleştir → Uygulama simgesi'nden başka bir simge seçebilirsin.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.1), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private func iconPreview(_ icon: AppIcon, side: CGFloat) -> some View {
        Image(icon.previewName)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: side * 0.225, style: .continuous))
            .accessibilityHidden(true)
    }

    private var features: some View {
        VStack(alignment: .leading, spacing: 16) {
            row(symbol: "paintpalette.fill", tint: .pink,
                title: Text("Bütün temalar"),
                detail: Text("Doğa, gece, macera ve dahası; widget'ta da"))
            row(symbol: "square.grid.2x2.fill", tint: .orange,
                title: Text("Bütün kategoriler"),
                detail: Text("İstediğin konudan kelime öğren"))
            row(symbol: "map.fill", tint: .teal,
                title: Text("Yol haritasının \(PathPlan.freeDays + 1, specifier: "%lld")–\(PathPlan.totalDays, specifier: "%lld"). günleri"),
                detail: Text("Yolculuğun kesintisiz sürer"))
            row(symbol: "rectangle.3.group.fill", tint: .blue,
                title: Text("Orta ve büyük widget'lar"),
                detail: Text("Günün Kelimesi'nin büyük boyları ve Seri widget'ı"))
            row(symbol: "infinity", tint: .purple,
                title: Text("Sınırsız pratik"),
                detail: Text("Telaffuz koçu, kelime avı ve oyunlarda günlük sınır yok"))
            row(symbol: "app.badge.fill", tint: .indigo,
                title: Text("Premium uygulama simgeleri"),
                detail: Text("Ana ekranın için altı yeni simge"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.1), lineWidth: 1)
        }
    }

    private func row(symbol: String, tint: Color, title: Text, detail: Text) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.subheadline.weight(.semibold))
                detail
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var continueBar: some View {
        Button {
            onContinue()
        } label: {
            Text("Başla")
                .font(.headline.weight(.bold))
                .foregroundStyle(PaywallStyle.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(PaywallStyle.button, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: Glow.pink.opacity(0.35), radius: 14, y: 6)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background {
            LinearGradient(stops: [
                .init(color: PaywallStyle.night.opacity(0), location: 0),
                .init(color: PaywallStyle.night.opacity(0.92), location: 0.3),
                .init(color: PaywallStyle.night, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .padding(.top, -28)
            .ignoresSafeArea(edges: .bottom)
        }
    }

    // MARK: Simge

    /// Simge Klasik ise Kuzey ışıkları'na geçer. Premium bayrağı ayarlara yazılana kadar bekler
    /// (yazılmadan geçilirse AppIconManager simgeyi Klasik'e geri döndürebilir).
    private func switchIconIfClassic() async {
        guard !iconChecked else { return }
        iconChecked = true
        let app = UIApplication.shared
        guard app.supportsAlternateIcons, AppIcon.current == .classic else { return }
        // Sayfa geçişi bitsin, Premium bayrağı yerleşsin (en çok ~5 sn).
        for _ in 0..<10 {
            do {
                try await Task.sleep(for: .milliseconds(500))
            } catch {
                return
            }
            if model.isPremium { break }
        }
        guard model.isPremium, AppIcon.current == .classic else { return }
        do {
            try await app.setAlternateIconName(AppIcon.aurora.iconName)
            iconSwitched = AppIcon.current == .aurora
        } catch {
            // Simge değişmezse bölüm gösterilmez; kullanıcı Kişiselleştir'den seçebilir.
        }
    }
}
