import SwiftUI
import AuthenticationServices
import MessageUI

/// Ayarlar → Hesap: Apple, Google ya da Facebook ile giriş, yedekleme, çıkış ve hesabı silme.
struct AccountSection: View {
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var model: AppModel
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.colorScheme) private var scheme
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var appleDelete = false

    var body: some View {
        Section {
            if let user = account.user {
                signedIn(user)
            } else if account.isConfigured {
                signInButtons
            } else {
                Label("Giriş bu sürümde henüz açık değil.", systemImage: "person.crop.circle.badge.clock")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Hesap")
        } footer: {
            if account.user == nil {
                Text("İsteğe bağlı. Giriş yaparsan ilerlemen buluta yedeklenir, yeni telefonunda geri gelir.")
            } else {
                Text("İlerlemen uygulamadan çıkınca kendiliğinden yedeklenir.")
            }
        }
        .confirmationDialog("Çıkış yapılsın mı?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Çıkış yap", role: .destructive) {
                account.signOut()
                // Kendi isteğiyle çıkan Premium kullanıcıya giriş daveti hemen değil, en erken bir saat sonra.
                AccountPromptSchedule.recordShown()
            }
        } message: {
            Text("Telefonundaki ilerleme yerinde kalır; yedeğin bulutta durur.")
        }
        .confirmationDialog("Hesabın silinsin mi?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Hesabı ve yedeği sil", role: .destructive) { startDelete() }
        } message: {
            Text("Hesabın ve buluttaki yedeğin kalıcı olarak silinir; telefonundaki ilerleme kalır. Onay için bir kez daha giriş yapman istenir.")
        }
        .sheet(isPresented: $appleDelete) { appleDeleteSheet }
        // Giriş daveti açıkken (ör. Ayarlar'dan açılan ödeme ekranının içinde) pencereleri davet gösterir.
        .accountDialogs(enabled: !account.promptOpen)
    }

    // MARK: - Giriş

    @ViewBuilder
    private var signInButtons: some View {
        #if SIDELOAD
        Text("Apple ile giriş App Store sürümünde açılır (ücretsiz imzada bu izin yok).")
            .font(.footnote)
            .foregroundStyle(.secondary)
        #endif
        SignInButtons()
    }

    // MARK: - Girişten sonra

    @ViewBuilder
    private func signedIn(_ user: AccountUser) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: user.label)
                    .font(.headline)
                Text(lastBackupText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: user.provider.symbol)
                .foregroundStyle(.tint)
        }
        Button {
            Task { await account.backupNow(model: model) }
        } label: {
            Label("Şimdi yedekle", systemImage: "icloud.and.arrow.up")
        }
        .disabled(account.busy)
        Button {
            Task { await account.restoreNow(model: model) }
        } label: {
            Label("Yedekten geri yükle", systemImage: "icloud.and.arrow.down")
        }
        .disabled(account.busy)
        Button("Çıkış yap") { confirmSignOut = true }
            .disabled(account.busy)
        Button("Hesabı sil", role: .destructive) { confirmDelete = true }
            .disabled(account.busy)
        if account.busy {
            ProgressView()
                .frame(maxWidth: .infinity)
        }
    }

    private var lastBackupText: String {
        guard let date = account.lastBackup else { return String(localized: "Henüz yedeklenmedi") }
        let when = date.formatted(date: .abbreviated, time: .shortened)
        return String(localized: "Son yedek: \(when)")
    }

    // MARK: - Silme

    private func startDelete() {
        guard let user = account.user else { return }
        switch user.provider {
        case .apple: appleDelete = true
        case .google: Task { await google(forDelete: true) }
        case .facebook: Task { await facebook(forDelete: true) }
        }
    }

    /// Apple hesabını silmeden önce Apple ile yeniden onay (yetkiyi geri almak için gerekir).
    private var appleDeleteSheet: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.crop.circle.badge.xmark")
                .font(.system(size: 46))
                .foregroundStyle(.red)
            Text("Silmeyi onayla")
                .font(.title3.weight(.bold))
            Text("Hesabını silmek için Apple ile bir kez daha giriş yap.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            SignInWithAppleButton(.continue) { request in
                account.prepareApple(request)
            } onCompletion: { result in
                appleDelete = false
                Task { await account.deleteWithApple(result) }
            }
            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
            .frame(height: 50)
            Button("Vazgeç") { appleDelete = false }
                .padding(.top, 4)
        }
        .padding(24)
        .presentationDetents([.medium])
    }

    // MARK: - Google

    private func google(forDelete: Bool) async {
        guard let request = account.googleRequest() else { return }
        do {
            let callback = try await webAuthenticationSession.authenticate(using: request.url,
                                                                           callbackURLScheme: request.scheme)
            if forDelete {
                await account.deleteWithGoogle(callback: callback, request: request)
            } else {
                await account.completeGoogle(callback: callback, request: request, model: model)
            }
        } catch {
            account.reportAuthError(error)
        }
    }

    // MARK: - Facebook

    private func facebook(forDelete: Bool) async {
        guard let request = account.facebookRequest() else { return }
        do {
            let callback = try await webAuthenticationSession.authenticate(using: request.url,
                                                                           callbackURLScheme: request.scheme)
            if forDelete {
                await account.deleteWithFacebook(callback: callback, request: request)
            } else {
                await account.completeFacebook(callback: callback, request: request, model: model)
            }
        } catch {
            account.reportAuthError(error)
        }
    }
}

// MARK: - Ortak giriş parçaları

/// Apple (imzasız SIDELOAD derlemesinde gizli), Google ve Facebook ile giriş düğmeleri (Google ve
/// Facebook yalnız ayarlıysa), sürerken dönen çark.
/// Ayarlar → Hesap ve giriş daveti (AccountPromptView) kullanır. Ortamda `AccountStore` ve
/// `AppModel` olmalı. `card`: liste dışında (davet ekranı) büyük, tam genişlik düğmeler.
struct SignInButtons: View {
    var card = false

    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var model: AppModel
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        #if !SIDELOAD
        SignInWithAppleButton(.signIn) { request in
            account.prepareApple(request)
        } onCompletion: { result in
            Task { await account.completeApple(result, model: model) }
        }
        .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
        .frame(height: card ? 50 : 46)
        .frame(maxWidth: card ? .infinity : nil)
        .disabled(account.busy)
        #endif
        if account.supportsGoogle {
            providerButton(Label("Google ile giriş yap", systemImage: "g.circle.fill")) {
                Task { await google() }
            }
        }
        if account.supportsFacebook {
            providerButton(Label("Facebook ile giriş yap", systemImage: "f.circle.fill")) {
                Task { await facebook() }
            }
        }
        if account.busy {
            ProgressView()
                .frame(maxWidth: .infinity)
        }
    }

    /// Google/Facebook düğmesi: davet ekranında (`card`) büyük ve tam genişlik, listede düz satır.
    @ViewBuilder
    private func providerButton(_ label: Label<Text, Image>, action: @escaping () -> Void) -> some View {
        if card {
            Button(action: action) {
                label
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(Color.primary.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(account.busy)
        } else {
            Button(action: action) {
                label
            }
            .disabled(account.busy)
        }
    }

    private func google() async {
        guard let request = account.googleRequest() else { return }
        do {
            let callback = try await webAuthenticationSession.authenticate(using: request.url,
                                                                           callbackURLScheme: request.scheme)
            await account.completeGoogle(callback: callback, request: request, model: model)
        } catch {
            account.reportAuthError(error)
        }
    }

    private func facebook() async {
        guard let request = account.facebookRequest() else { return }
        do {
            let callback = try await webAuthenticationSession.authenticate(using: request.url,
                                                                           callbackURLScheme: request.scheme)
            await account.completeFacebook(callback: callback, request: request, model: model)
        } catch {
            account.reportAuthError(error)
        }
    }
}

/// Girişten sonraki ortak pencereler: bulutta da telefonda da ilerleme varsa seçim, hesap mesajları.
/// Ortamda `AccountStore` ve `AppModel` olmalı.
private struct AccountDialogs: ViewModifier {
    /// false: pencereler bağlanmaz (aynı durumu başka bir görünüm gösteriyor).
    let enabled: Bool
    @EnvironmentObject private var account: AccountStore
    @EnvironmentObject private var model: AppModel

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Bu hesapta bir yedek var", isPresented: conflictShown,
                                titleVisibility: .visible, presenting: account.conflict) { cloud in
                Button("Yedeği yükle (\(cloud.summary))") {
                    Task { await account.resolveConflict(useCloud: true, model: model) }
                }
                Button("Bu telefondakini sakla") {
                    Task { await account.resolveConflict(useCloud: false, model: model) }
                }
            } message: { cloud in
                Text("Bulutta \(cloud.summary), bu telefonda \(model.backupSnapshot.summary) var. Hangisiyle devam edelim? Diğeri silinir.")
            }
            .alert("Hesap", isPresented: messageShown) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text(account.message ?? "")
            }
    }

    private var conflictShown: Binding<Bool> {
        let enabled = enabled
        return Binding(get: { enabled && account.conflict != nil },
                       set: { shown in if enabled && !shown { account.conflict = nil } })
    }

    private var messageShown: Binding<Bool> {
        let enabled = enabled
        return Binding(get: { enabled && account.showsMessage },
                       set: { shown in if enabled && !shown { account.showsMessage = false } })
    }
}

extension View {
    /// Giriş çakışması seçimi ve hesap mesajı pencereleri (AccountDialogs). `enabled` false iken
    /// bağlanmaz: aynı anda iki görünüm aynı pencereyi açmaya çalışmasın.
    func accountDialogs(enabled: Bool = true) -> some View {
        modifier(AccountDialogs(enabled: enabled))
    }
}

// MARK: - Geri bildirim

/// "Geri bildirim gönder": Mail uygulaması ayarlıysa uygulamanın içinde e-posta penceresi,
/// değilse mailto: bağlantısı. Sürüm ve dil bilgisi gövdeye eklenir; kullanıcı gönderirken görür.
@MainActor
enum Feedback {
    static var canCompose: Bool { MFMailComposeViewController.canSendMail() }

    static var subject: String { String(localized: "LIDA geri bildirim") }

    static func body(settings: AppSettings) -> String {
        let version = Brand.version
        let system = UIDevice.current.systemVersion
        let pair = "\(settings.nativeLanguage.rawValue) → \(settings.targetLanguage.rawValue)"
        return "\n\n\n—\nLIDA \(version) · iOS \(system) · \(pair)"  // l10n-ignore
    }

    static func mailtoURL(settings: AppSettings) -> URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = Brand.feedbackEmail
        components.queryItems = [URLQueryItem(name: "subject", value: subject),
                                 URLQueryItem(name: "body", value: body(settings: settings))]
        return components.url
    }
}

/// Uygulamanın içindeki e-posta penceresi.
struct MailComposer: UIViewControllerRepresentable {
    let recipient: String
    let subject: String
    let body: String
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.setToRecipients([recipient])
        controller.setSubject(subject)
        controller.setMessageBody(body, isHTML: false)
        controller.mailComposeDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let onFinish: () -> Void

        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult, error: Error?) {
            onFinish()
        }
    }
}
