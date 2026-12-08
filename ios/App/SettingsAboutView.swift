import SwiftUI

/// Ayarlar → Destek ve hakkında: geri bildirim, puanlama, öneri, yasal bağlantılar, sürüm, turu
/// tekrar izleme ve (yalnız deneme sürümünde) Geliştirici bölümü. Kişiselleştir sekmesinin yığınına
/// (Ayarlar'ın üstüne) itilir (`SettingsRoute.about`).
struct SettingsAboutView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var premium: PremiumStore
    @Environment(CoachTour.self) private var tour: CoachTour?
    @Environment(\.openURL) private var openURL
    /// Kişiselleştir yığınını köke döndürür (Ayarlar ve bu sayfa kapanır). Tekrar izlemede çağrılır.
    var popToRoot: () -> Void = {}

    init(popToRoot: @escaping () -> Void = {}) {
        self.popToRoot = popToRoot
    }
    @State private var showMail = false
    #if SIDELOAD
    @State private var devPremium = DevSwitch.premium
    #endif

    var body: some View {
        Form {
            supportSection

            aboutSection

            Section {
                Button(action: replayTour) {
                    Label("Uygulama turunu tekrar izle", systemImage: "hand.point.up.left.fill")
                }
                .disabled(tour == nil)
            } footer: {
                Text("Bugün ekranına dönüp uygulamanın önemli yerlerini yeniden gösterir.")
            }

            #if SIDELOAD
            Section {
                Toggle("Premium açık", isOn: $devPremium)
                Button("Açılışı yeniden göster", action: resetOnboarding)
            } header: {
                Text("Geliştirici (deneme sürümü)")
            } footer: {
                Text("Bu bölüm sadece iloader ile kurulan deneme sürümünde var; App Store sürümünde görünmez. Kapatıp ücretsiz sürümü ve ödeme ekranını deneyebilirsin.")
            }
            #endif
        }
        .navigationTitle("Destek ve hakkında")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showMail) {
            MailComposer(recipient: Brand.feedbackEmail,
                         subject: Feedback.subject,
                         body: Feedback.body(settings: model.settings)) {
                showMail = false
            }
            .ignoresSafeArea()
        }
        #if SIDELOAD
        .onChange(of: devPremium) { _, value in
            DevSwitch.premium = value
            Task { await premium.refreshEntitlements() }
        }
        #endif
    }

    /// Geri bildirim, gizlilik politikası ve kullanım koşulları.
    private var supportSection: some View {
        Section {
            Button(action: sendFeedback) {
                Label("Geri bildirim gönder", systemImage: "envelope.fill")
            }
            Link(destination: Links.privacy) {
                Label("Gizlilik politikası", systemImage: "hand.raised.fill")
            }
            Link(destination: Links.terms) {
                Label("Kullanım koşulları", systemImage: "doc.text")
            }
        } header: {
            Text("Destek")
        } footer: {
            Text("Öneri, hata ya da soru için: \(Brand.feedbackEmail)")
        }
    }

    /// Sürüm, uygulamayı önerme ve puanlama.
    private var aboutSection: some View {
        Section {
            HStack(spacing: 14) {
                LidaMark(size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Brand.name)
                        .font(.headline)
                    Text(verbatim: Brand.expansion)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Sürüm \(Brand.version)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            if let url = Brand.shareURL {
                ShareLink(item: url,
                          message: Text("Kilit ekranında her gün yeni bir kelime öğreniyorum. Sen de dene:")) {
                    Label("LIDA'yı arkadaşına öner", systemImage: "heart.fill")
                }
            }
            if let review = Brand.reviewURL {
                Link(destination: review) {
                    Label("Uygulamayı puanla", systemImage: "star.fill")
                }
            }
        } header: {
            Text("Hakkında")
        } footer: {
            Text("Reklam yok, takip yok. Giriş yapmazsan ilerlemen yalnızca bu telefonda saklanır.")
        }
    }

    /// Mail ayarlıysa uygulamanın içinde e-posta, değilse varsayılan e-posta uygulaması.
    private func sendFeedback() {
        if Feedback.canCompose {
            showMail = true
        } else if let url = Feedback.mailtoURL(settings: model.settings) {
            openURL(url)
        }
    }

    #if SIDELOAD
    /// Deneme sürümü: açılış, uygulama turu ve ödeme ekranı sayaçları ilk kurulumdaki gibi olur.
    private func resetOnboarding() {
        UserDefaults.standard.removeObject(forKey: CoachTourView.doneKey)
        PaywallSchedule.reset()
        model.settings.onboarded = false
    }
    #endif

    /// Bugün sekmesine geçer, Kişiselleştir yığınını köke döndürür (turun son adımı oradaki tema
    /// seçicidir) ve sekme geçişi bitince turu baştan başlatır.
    private func replayTour() {
        guard let tour else { return }
        model.tab = .today
        popToRoot()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            tour.start(replay: true)
        }
    }
}
