import SwiftUI
import UIKit
import AuthenticationServices
import CryptoKit
import Security

// İsteğe bağlı hesap: Apple, Google ya da Facebook ile giriş ve ilerlemenin buluta yedeklenmesi.
// Firebase Authentication ve Cloud Firestore'un REST arayüzü kullanılır; SDK yok.
// Kurulum (Firebase projesi, GitHub secret'ı): docs/GIRIS.md

// MARK: - Yapılandırma

/// Firebase projesinin bilgileri. CI, GitHub'daki FIREBASE_PLIST_B64 secret'ından
/// App/GoogleService-Info.plist dosyasını yazar (commit edilmez). Dosya yoksa giriş kapalıdır;
/// uygulamanın geri kalanı hesapsız çalışır.
struct FirebaseConfig {
    let apiKey: String
    let projectID: String
    let googleClientID: String?
    let reversedClientID: String?
    /// Facebook Uygulama Kimliği (yalnız rakam). Info.plist'teki FacebookAppID anahtarından gelir; CI onu
    /// isteğe bağlı FACEBOOK_APP_ID secret'ından yapı ayarı olarak verir. Boşsa Facebook ile giriş kapalı.
    let facebookAppID: String?

    static let current: FirebaseConfig? = {
        guard let url = Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let plist = (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: Any],
              let apiKey = plist["API_KEY"] as? String, !apiKey.isEmpty,
              let projectID = plist["PROJECT_ID"] as? String, !projectID.isEmpty
        else { return nil }
        let client = plist["CLIENT_ID"] as? String
        let reversed = plist["REVERSED_CLIENT_ID"] as? String
        return FirebaseConfig(apiKey: apiKey, projectID: projectID,
                              googleClientID: (client?.isEmpty ?? true) ? nil : client,
                              reversedClientID: (reversed?.isEmpty ?? true) ? nil : reversed,
                              facebookAppID: facebookAppIDFromInfo())
    }()

    /// Info.plist'teki FacebookAppID; boş ya da yalnız rakam değilse (ör. açılmamış "$(...)") nil.
    private static func facebookAppIDFromInfo() -> String? {
        let raw = (Bundle.main.object(forInfoDictionaryKey: "FacebookAppID") as? String) ?? ""  // l10n-ignore
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return value
    }

    var supportsGoogle: Bool { googleClientID != nil && reversedClientID != nil }
    var supportsFacebook: Bool { facebookAppID != nil }
}

// MARK: - Kullanıcı

/// Giriş yapmış kullanıcı. Anahtar zincirinde (Keychain) saklanır; yenileme anahtarı içerir.
/// Sağlayıcı yedeğe (Backup) yazılmaz. Kayıtlı kullanıcının sağlayıcısı bu sürümün tanımadığı bir değerse
/// çözme hata verir ve AccountStore oturumu sessizce kapatır (çökmez); kullanıcı yeniden giriş yapar.
struct AccountUser: Codable, Equatable {
    enum Provider: String, Codable {
        case apple = "apple.com"
        case google = "google.com"
        case facebook = "facebook.com"

        var title: String {
            switch self {
            case .apple: return "Apple"  // l10n-ignore
            case .google: return "Google"  // l10n-ignore
            case .facebook: return "Facebook"  // l10n-ignore
            }
        }

        var symbol: String {
            switch self {
            case .apple: return "applelogo"
            case .google: return "g.circle.fill"
            case .facebook: return "f.circle.fill"
            }
        }
    }

    var uid: String
    var email: String?
    var name: String?
    var provider: Provider
    var refreshToken: String

    /// Ekranda gösterilen ad: ad, yoksa e-posta, yoksa sağlayıcı.
    var label: String {
        if let name, !name.isEmpty { return name }
        if let email, !email.isEmpty { return email }
        return provider.title
    }
}

/// Anahtar zinciri: yenileme anahtarı yalnızca bu cihazda, kilit ilk açıldıktan sonra okunur.
enum Keychain {
    // Eski adla (Polyglow) kalır: değişirse kayıtlı girişler okunamaz.
    private static let service = "polyglow.account"

    static func read(_ account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    static func write(_ data: Data, for account: String) {
        delete(account)
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Yedek

/// Buluta yedeklenen ilerleme: ayarlar ve yolculuk (XP, seri, görevler, rozetler, yıldızlar,
/// tekrar kutuları). Premium durumu yedeklenmez; App Store'dan öğrenilir.
struct Backup: Codable {
    var version = 1
    var savedAt = Date()
    var level: Int
    var topics: [String]
    var intervalMinutes: Int
    var seed: String
    var known: [String]
    var shift: Int
    var theme: String
    var hunted: [String]
    var appearance: String
    var nativeLanguage: String
    var targetLanguage: String
    var reminderOn: Bool
    var reminderMinutes: Int
    /// Seçilen sınav paketi; "" seçim yok demek. Eski yedeklerde alan yok (nil): seçim yerinde kalır.
    var exam: String?
    var journey: Journey

    init(settings: AppSettings, journey: Journey) {
        level = settings.level.rawValue
        topics = settings.orderedTopics.map(\.rawValue)
        intervalMinutes = settings.intervalMinutes
        seed = String(settings.seed)
        known = settings.known.sorted()
        shift = settings.shift
        theme = settings.theme.rawValue
        hunted = settings.hunted
        appearance = settings.appearance.rawValue
        nativeLanguage = settings.nativeLanguage.rawValue
        targetLanguage = settings.targetLanguage.rawValue
        reminderOn = settings.reminderOn
        reminderMinutes = settings.reminderMinutes
        exam = settings.exam?.rawValue ?? ""
        self.journey = journey
    }

    /// Yedeği ayarlara uygular. Tanınmayan değerler (daha yeni bir sürümden) yerinde kalır.
    func apply(to s: inout AppSettings) {
        s.onboarded = true
        if let restoredLevel = Level(rawValue: level) { s.level = restoredLevel }
        let restoredTopics = Set(topics.compactMap(Topic.init(rawValue:)))
        if !restoredTopics.isEmpty { s.topics = restoredTopics }
        if AppSettings.intervalOptions.contains(intervalMinutes) { s.intervalMinutes = intervalMinutes }
        if let restoredSeed = UInt64(seed) { s.seed = restoredSeed }
        s.known = Set(known)
        s.shift = shift
        // Bilinmeyen tema adı (kaldırılan eski çizim teması ya da daha yeni sürüm) yerel temayı değiştirmez.
        if let restoredTheme = WordTheme(rawValue: theme) { s.theme = restoredTheme }
        s.hunted = hunted
        if let restoredAppearance = Appearance(rawValue: appearance) { s.appearance = restoredAppearance }
        if let native = Language(rawValue: nativeLanguage), let target = Language(rawValue: targetLanguage),
           native != target {
            s.nativeLanguage = native
            s.targetLanguage = target
        }
        s.reminderOn = reminderOn
        s.reminderMinutes = min(max(reminderMinutes, 0), 24 * 60 - 1)
        if let exam {
            if exam.isEmpty {
                s.exam = nil
            } else if let pack = ExamPack(rawValue: exam) {
                s.exam = pack
            }
        }
    }

    var hasProgress: Bool { journey.xp > 0 || !known.isEmpty }

    /// "1240 XP · 85 kelime"
    var summary: String {
        let xp = journey.xp
        let words = known.count
        return "\(xp) XP · " + String(localized: "\(words) kelime")
    }
}

// MARK: - Firebase REST

/// Firebase Authentication ve Cloud Firestore'un REST arayüzü.
struct FirebaseClient {
    let config: FirebaseConfig

    struct Session {
        var idToken: String
        var refreshToken: String
        var uid: String
        var email: String?
        var name: String?
        var expiresAt: Date
    }

    struct Failure: LocalizedError {
        let code: String
        var errorDescription: String? { code }
    }

    // MARK: Kimlik

    /// Sağlayıcının belirteciyle Firebase'e girer (hesap yoksa açılır). Apple ve Google kimlik belirteci
    /// (id_token), Facebook erişim belirteci (access_token) verir.
    func signIn(idpToken: String, provider: AccountUser.Provider, nonce: String?) async throws -> Session {
        var postBody: String
        switch provider {
        case .facebook:
            postBody = "access_token=\(Self.percentEncode(idpToken))&providerId=\(provider.rawValue)"
        case .apple, .google:
            postBody = "id_token=\(idpToken)&providerId=\(provider.rawValue)"
        }
        if let nonce { postBody += "&nonce=\(nonce)" }
        let json = try await send(
            "https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=\(config.apiKey)",
            json: ["postBody": postBody, "requestUri": "http://localhost",
                   "returnIdpCredential": true, "returnSecureToken": true])
        // Aynı e-posta başka bir giriş yöntemiyle kayıtlıysa Firebase onay ister (docs/GIRIS.md).
        if (json["needConfirmation"] as? Bool) == true { throw Failure(code: "NEED_CONFIRMATION") }
        guard let idToken = json["idToken"] as? String,
              let refresh = json["refreshToken"] as? String,
              let uid = json["localId"] as? String
        else { throw Failure(code: "NO_TOKEN") }
        let name = (json["displayName"] as? String) ?? (json["fullName"] as? String)
        return Session(idToken: idToken, refreshToken: refresh, uid: uid,
                       email: json["email"] as? String, name: name,
                       expiresAt: Date().addingTimeInterval(Self.seconds(json["expiresIn"]) - 60))
    }

    /// Süresi dolan kimlik belirtecini yeniler.
    func refresh(_ refreshToken: String) async throws -> Session {
        let json = try await send("https://securetoken.googleapis.com/v1/token?key=\(config.apiKey)",
                                  form: ["grant_type": "refresh_token", "refresh_token": refreshToken])
        guard let idToken = json["id_token"] as? String,
              let refresh = json["refresh_token"] as? String,
              let uid = json["user_id"] as? String
        else { throw Failure(code: "NO_TOKEN") }
        return Session(idToken: idToken, refreshToken: refresh, uid: uid, email: nil, name: nil,
                       expiresAt: Date().addingTimeInterval(Self.seconds(json["expires_in"]) - 60))
    }

    func deleteAccount(idToken: String) async throws {
        _ = try await send("https://identitytoolkit.googleapis.com/v1/accounts:delete?key=\(config.apiKey)",
                           json: ["idToken": idToken])
    }

    /// Hesap silinirken Apple ile girişin yetkisini geri alır (App Store bunu ister).
    func revokeApple(authorizationCode: String, idToken: String) async throws {
        _ = try await send("https://identitytoolkit.googleapis.com/v1/accounts:revokeToken?key=\(config.apiKey)",
                           json: ["providerId": "apple.com", "tokenType": "CODE",
                                  "token": authorizationCode, "idToken": idToken])
    }

    /// Hesap silinirken LIDA'nın Facebook iznini geri alır (Facebook'ta "Uygulamalar ve web siteleri"nden
    /// kalkar). Belirteç yalnızca bu istekte kullanılır; loglanmaz, saklanmaz.
    func revokeFacebook(accessToken: String) async throws {
        let address = "https://graph.facebook.com/\(Self.facebookGraphVersion)/me/permissions"  // l10n-ignore
        _ = try await send(address, method: "DELETE", bearer: accessToken)
    }

    // MARK: Google girişi (OAuth, PKCE)

    struct GoogleRequest {
        let url: URL
        let scheme: String
        let redirectURI: String
        let verifier: String
        let state: String
    }

    func googleRequest() -> GoogleRequest? {
        guard let clientID = config.googleClientID, let scheme = config.reversedClientID,
              var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")
        else { return nil }
        let verifier = Self.randomString(64)
        let state = Self.randomString(24)
        let redirect = "\(scheme):/oauth2redirect"
        let challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirect),
            URLQueryItem(name: "response_type", value: "code"),
            // Yalnızca kimlik ve e-posta: ad ve profil fotoğrafı Firebase'e gitmez (docs/GIZLILIK.md).
            URLQueryItem(name: "scope", value: "openid email"),  // l10n-ignore
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "prompt", value: "select_account"),
        ]
        guard let url = components.url else { return nil }
        return GoogleRequest(url: url, scheme: scheme, redirectURI: redirect, verifier: verifier, state: state)
    }

    /// Google'ın geri dönüş adresindeki kodu kimlik belirtecine (id_token) çevirir.
    func googleIDToken(callback: URL, request: GoogleRequest) async throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if let error = value("error") { throw Failure(code: error) }
        guard value("state") == request.state else { throw Failure(code: "STATE_MISMATCH") }
        guard let code = value("code"), let clientID = config.googleClientID else { throw Failure(code: "NO_CODE") }
        let json = try await send("https://oauth2.googleapis.com/token",
                                  form: ["code": code, "client_id": clientID,
                                         "redirect_uri": request.redirectURI,
                                         "grant_type": "authorization_code",
                                         "code_verifier": request.verifier])
        guard let idToken = json["id_token"] as? String else { throw Failure(code: "NO_ID_TOKEN") }
        return idToken
    }

    // MARK: Facebook girişi (OAuth, belirteç akışı; SDK yok)

    struct FacebookRequest {
        let url: URL
        /// Geri dönüş şeması: fb<Uygulama Kimliği>. ASWebAuthenticationSession bu şemayı kendisi yakalar;
        /// Info.plist'te URL türü olarak kayıtlı olması gerekmez (Google'ınki de kayıtlı değil).
        let scheme: String
        let state: String
    }

    /// Graph API sürümü (giriş penceresi ve izin geri alma). Facebook bir sürümü ~2 yıl destekler;
    /// o kadar zamanda bir buradan güncellenir.
    static let facebookGraphVersion = "v23.0"  // l10n-ignore

    func facebookRequest() -> FacebookRequest? {
        guard let appID = config.facebookAppID,
              var components = URLComponents(string: "https://www.facebook.com/\(Self.facebookGraphVersion)/dialog/oauth")
        else { return nil }
        let scheme = "fb\(appID)"
        let state = Self.randomString(24)
        components.queryItems = [
            URLQueryItem(name: "client_id", value: appID),
            URLQueryItem(name: "redirect_uri", value: "\(scheme)://authorize/"),
            URLQueryItem(name: "response_type", value: "token"),
            URLQueryItem(name: "scope", value: "public_profile,email"),  // l10n-ignore
            URLQueryItem(name: "state", value: state),
        ]
        guard let url = components.url else { return nil }
        return FacebookRequest(url: url, scheme: scheme, state: state)
    }

    /// Facebook'un geri dönüş adresinden erişim belirtecini (access_token) okur. Önce `state` doğrulanır.
    /// Belirteç yalnızca adresin parçasından (#...) okunur; hata ise sorguda (?error=...) ya da parçada
    /// olabilir. Kullanıcı izni reddettiyse ya da `state`'i uymayan bir hata dönüşüyse "USER_CANCELED"
    /// (sessiz geçilir). Belirteç loglanmaz, saklanmaz.
    func facebookAccessToken(callback: URL, request: FacebookRequest) throws -> String {
        let components = URLComponents(url: callback, resolvingAgainstBaseURL: false)
        // Parça elle ayrıştırılır (ad=değer&...); Facebook bazen sona "#_=_" ekler, zararsız.
        let fragmentItems: [URLQueryItem] = (components?.percentEncodedFragment ?? "")
            .split(separator: "&")
            .map { pair in
                let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let name = String(parts[0]).removingPercentEncoding ?? String(parts[0])
                let raw = parts.count > 1 ? String(parts[1]) : ""
                return URLQueryItem(name: name, value: raw.removingPercentEncoding ?? raw)
            }
        let items = (components?.queryItems ?? []) + fragmentItems
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        let error = value("error")
        guard value("state") == request.state else {
            // State'i olmayan ya da uymayan bir hata dönüşü bu isteğe ait değil: sessizce iptal.
            throw Failure(code: error == nil ? "STATE_MISMATCH" : "USER_CANCELED")
        }
        if let error {
            if error == "access_denied" || value("error_reason") == "user_denied" {
                throw Failure(code: "USER_CANCELED")
            }
            throw Failure(code: error)
        }
        guard let token = fragmentItems.first(where: { $0.name == "access_token" })?.value, !token.isEmpty
        else { throw Failure(code: "NO_ACCESS_TOKEN") }
        return token
    }

    // MARK: Yedek (Firestore: users/{uid}; kurallar yalnızca sahibine izin verir)

    private func documentURL(_ uid: String) -> String {
        "https://firestore.googleapis.com/v1/projects/\(config.projectID)/databases/(default)/documents/users/\(uid)"
    }

    func loadBackup(uid: String, idToken: String) async throws -> Backup? {
        let json: [String: Any]
        do {
            json = try await send(documentURL(uid), method: "GET", bearer: idToken)
        } catch let failure as Failure where failure.code == "NOT_FOUND" {
            return nil
        }
        guard let fields = json["fields"] as? [String: Any],
              let text = (fields["backup"] as? [String: Any])?["stringValue"] as? String
        else { return nil }
        return try JSONDecoder().decode(Backup.self, from: Data(text.utf8))
    }

    func saveBackup(_ backup: Backup, uid: String, idToken: String) async throws {
        let text = String(decoding: try JSONEncoder().encode(backup), as: UTF8.self)
        let stamp = ISO8601DateFormatter().string(from: backup.savedAt)
        _ = try await send(documentURL(uid), method: "PATCH", bearer: idToken,
                           json: ["fields": ["backup": ["stringValue": text],
                                             "updatedAt": ["timestampValue": stamp],
                                             "app": ["stringValue": Brand.version]]])
    }

    func deleteBackup(uid: String, idToken: String) async throws {
        _ = try await send(documentURL(uid), method: "DELETE", bearer: idToken)
    }

    // MARK: Ağ

    private func send(_ address: String, method: String = "POST", bearer: String? = nil,
                      json: [String: Any]? = nil, form: [String: String]? = nil) async throws -> [String: Any] {
        guard let url = URL(string: address) else { throw Failure(code: "BAD_URL") }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        // Google Cloud'da API anahtarı iOS uygulamasına kısıtlanırsa bu başlık gerekir.
        if let bundle = Bundle.main.bundleIdentifier {
            request.setValue(bundle, forHTTPHeaderField: "X-Ios-Bundle-Identifier")  // l10n-ignore
        }
        if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }  // l10n-ignore
        if let json {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")  // l10n-ignore
            request.httpBody = try JSONSerialization.data(withJSONObject: json)
        } else if let form {
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")  // l10n-ignore
            request.httpBody = Data(Self.formEncode(form).utf8)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        let object = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            // Firebase: {"error": {"message": "INVALID_IDP_RESPONSE : …"}},
            // Firestore: {"error": {"status": "PERMISSION_DENIED", "message": "Missing or …"}},
            // Google: {"error": "invalid_grant"}.
            if let error = object["error"] as? [String: Any] {
                let status = error["status"] as? String
                if status == "NOT_FOUND" { throw Failure(code: "NOT_FOUND") }
                let first = (error["message"] as? String)?.components(separatedBy: " ").first ?? ""
                if !first.isEmpty, first.allSatisfy({ $0.isUppercase || $0.isNumber || $0 == "_" }) {
                    throw Failure(code: first)
                }
                if let status { throw Failure(code: status) }
            }
            if let error = object["error"] as? String { throw Failure(code: error) }
            throw Failure(code: status == 404 ? "NOT_FOUND" : "HTTP_\(status)")
        }
        return object
    }

    private static func seconds(_ value: Any?) -> TimeInterval {
        if let text = value as? String, let number = Double(text) { return number }
        if let number = value as? Double { return number }
        if let number = value as? Int { return TimeInterval(number) }
        return 3600
    }

    static func randomString(_ length: Int) -> String {
        let characters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in characters[Int.random(in: 0..<characters.count, using: &generator)] })
    }

    static func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func formEncode(_ form: [String: String]) -> String {
        form.map { key, value in "\(key)=\(percentEncode(value))" }
            .joined(separator: "&")
    }

    private static func percentEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

// MARK: - Hesap durumu

/// Hesap: giriş, buluta yedek, geri yükleme, çıkış ve hesabı silme.
@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var user: AccountUser?
    @Published private(set) var busy = false
    @Published private(set) var lastBackup: Date?
    /// Girişte bulutta da telefonda da ilerleme var: kullanıcı hangisinin kalacağını seçer.
    @Published var conflict: Backup?
    @Published var message: String?
    @Published var showsMessage = false
    /// Son girişte ilk eşitleme (yedeği okuma, gerekirse yükleme ya da çakışma seçimi) başarıyla
    /// bitti mi? Giriş daveti "Giriş yapıldı" bildirimini yalnız bu true iken gösterir.
    @Published private(set) var signInSynced = false
    /// Açık giriş daveti sayısı (AccountPromptView). Davet açıkken çakışma seçimi ve hesap mesajını
    /// yalnız davet gösterir; Ayarlar → Hesap'taki pencereler bağlanmaz (`accountDialogs(enabled:)`).
    @Published var openPrompts = 0
    var promptOpen: Bool { openPrompts > 0 }

    let client: FirebaseClient?
    private var session: FirebaseClient.Session?
    private var appleNonce: String?
    private var lastUploaded: Data?

    private static let keychainKey = "user"
    private static let lastBackupKey = "accountLastBackup"
    /// Anahtar zinciri uygulama silinince de kalır; yeni kurulumda eski oturum açılmasın diye.
    private static let activeKey = "accountActive"

    init() {
        client = FirebaseConfig.current.map { FirebaseClient(config: $0) }
        if UserDefaults.standard.bool(forKey: Self.activeKey),
           let data = Keychain.read(Self.keychainKey),
           let saved = try? JSONDecoder().decode(AccountUser.self, from: data) {
            user = saved
        } else {
            Keychain.delete(Self.keychainKey)
        }
        lastBackup = UserDefaults.standard.object(forKey: Self.lastBackupKey) as? Date
    }

    var isConfigured: Bool { client != nil }
    var supportsGoogle: Bool { client?.config.supportsGoogle ?? false }
    var supportsFacebook: Bool { client?.config.supportsFacebook ?? false }

    /// Bu derlemede giriş yapılabilir mi? Firebase ayarı yoksa hayır; imzasız (SIDELOAD) derlemede
    /// Apple ile giriş gizli olduğundan yalnız Google ya da Facebook ayarlıysa. Giriş daveti
    /// (AccountPrompt.swift) buna bakar: giriş mümkün değilse hiç açılmaz.
    var signInAvailable: Bool {
        guard isConfigured else { return false }
        #if SIDELOAD
        return supportsGoogle || supportsFacebook
        #else
        return true
        #endif
    }

    // MARK: Apple

    func prepareApple(_ request: ASAuthorizationAppleIDRequest) {
        let raw = FirebaseClient.randomString(32)
        appleNonce = raw
        request.requestedScopes = [.fullName, .email]
        request.nonce = FirebaseClient.sha256(raw)
    }

    func completeApple(_ result: Result<ASAuthorization, Error>, model: AppModel) async {
        guard let token = appleToken(from: result) else { return }
        await signIn(idpToken: token.idToken, provider: .apple, nonce: token.nonce, name: token.name, model: model)
    }

    private struct AppleToken {
        let idToken: String
        let nonce: String
        let name: String?
        let code: String?
    }

    private func appleToken(from result: Result<ASAuthorization, Error>) -> AppleToken? {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled { report(error) }
            return nil
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken,
                  let idToken = String(data: data, encoding: .utf8),
                  let nonce = appleNonce
            else {
                report(FirebaseClient.Failure(code: "APPLE_TOKEN"))
                return nil
            }
            let name = credential.fullName.map {
                PersonNameComponentsFormatter.localizedString(from: $0, style: .default)
            }
            let code = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
            return AppleToken(idToken: idToken, nonce: nonce, name: (name?.isEmpty ?? true) ? nil : name, code: code)
        }
    }

    // MARK: Google

    func googleRequest() -> FirebaseClient.GoogleRequest? { client?.googleRequest() }

    func completeGoogle(callback: URL, request: FirebaseClient.GoogleRequest, model: AppModel) async {
        guard let client else { return }
        do {
            let token = try await client.googleIDToken(callback: callback, request: request)
            await signIn(idpToken: token, provider: .google, nonce: nil, name: nil, model: model)
        } catch {
            report(error)
        }
    }

    // MARK: Facebook

    func facebookRequest() -> FirebaseClient.FacebookRequest? { client?.facebookRequest() }

    func completeFacebook(callback: URL, request: FirebaseClient.FacebookRequest, model: AppModel) async {
        guard let client else { return }
        do {
            let token = try client.facebookAccessToken(callback: callback, request: request)
            await signIn(idpToken: token, provider: .facebook, nonce: nil, name: nil, model: model)
        } catch {
            reportAuthError(error)
        }
    }

    /// Giriş penceresi kapatıldıysa (ya da Facebook'ta izin verilmediyse) sessiz kal; başka bir hatayı göster.
    func reportAuthError(_ error: Error) {
        if let webError = error as? ASWebAuthenticationSessionError, webError.code == .canceledLogin { return }
        if (error as? FirebaseClient.Failure)?.code == "USER_CANCELED" { return }
        report(error)
    }

    // MARK: Giriş

    private func signIn(idpToken: String, provider: AccountUser.Provider, nonce: String?, name: String?,
                        model: AppModel) async {
        guard let client else { return }
        busy = true
        defer { busy = false }
        signInSynced = false
        do {
            let fresh = try await client.signIn(idpToken: idpToken, provider: provider, nonce: nonce)
            session = fresh
            store(AccountUser(uid: fresh.uid, email: fresh.email, name: fresh.name ?? name,
                              provider: provider, refreshToken: fresh.refreshToken))
            let local = model.backupSnapshot
            if let cloud = try await client.loadBackup(uid: fresh.uid, idToken: fresh.idToken), cloud.hasProgress {
                if local.hasProgress {
                    conflict = cloud
                } else {
                    apply(cloud, model: model)
                    signInSynced = true
                    let summary = cloud.summary
                    say(String(localized: "Yedeğin geri yüklendi: \(summary)"))
                }
            } else {
                try await upload(local)
                signInSynced = true
            }
        } catch {
            report(error)
        }
    }

    // MARK: Yedek

    /// "Şimdi yedekle".
    func backupNow(model: AppModel) async {
        busy = true
        defer { busy = false }
        do {
            try await upload(model.backupSnapshot)
            say(String(localized: "İlerlemen yedeklendi."))
        } catch {
            report(error)
        }
    }

    /// "Yedekten geri yükle".
    func restoreNow(model: AppModel) async {
        guard let client else { return }
        busy = true
        defer { busy = false }
        do {
            let token = try await validToken()
            guard let cloud = try await client.loadBackup(uid: token.uid, idToken: token.idToken) else {
                say(String(localized: "Bu hesapta henüz yedek yok."))
                return
            }
            apply(cloud, model: model)
            let summary = cloud.summary
            say(String(localized: "Yedeğin geri yüklendi: \(summary)"))
        } catch {
            report(error)
        }
    }

    /// Girişte iki taraf da doluysa kullanıcının seçimi.
    func resolveConflict(useCloud: Bool, model: AppModel) async {
        guard let cloud = conflict else { return }
        if useCloud {
            apply(cloud, model: model)
            signInSynced = true
            conflict = nil
            return
        }
        busy = true
        defer { busy = false }
        conflict = nil
        do {
            try await upload(model.backupSnapshot)
            signInSynced = true
        } catch {
            report(error)
        }
    }

    /// Uygulama arka plana geçince: ilerleme değiştiyse sessizce yedekler. Buluttaki yedek daha
    /// ilerideyse (başka telefonda çalışılmış) üstüne yazmaz.
    func backupIfChanged(model: AppModel) async {
        guard let client, user != nil, conflict == nil else { return }
        let backup = model.backupSnapshot
        guard Self.fingerprint(backup) != lastUploaded else { return }
        let work = BackgroundWork()
        work.begin()
        defer { work.end() }
        do {
            let token = try await validToken()
            if let cloud = try await client.loadBackup(uid: token.uid, idToken: token.idToken),
               cloud.journey.xp > backup.journey.xp {
                return
            }
            try await upload(backup)
        } catch {
            // Sessiz: bir sonraki seferde yeniden denenir.
        }
    }

    private func upload(_ backup: Backup) async throws {
        guard let client else { return }
        let token = try await validToken()
        try await client.saveBackup(backup, uid: token.uid, idToken: token.idToken)
        lastUploaded = Self.fingerprint(backup)
        noteBackup(backup.savedAt)
    }

    private func apply(_ cloud: Backup, model: AppModel) {
        model.restore(cloud)
        lastUploaded = Self.fingerprint(cloud)
        noteBackup(cloud.savedAt)
    }

    /// Geçerli bir kimlik belirteci; süresi dolduysa yenilenir.
    private func validToken() async throws -> (idToken: String, uid: String) {
        guard let client, let user else { throw FirebaseClient.Failure(code: "SIGNED_OUT") }
        if let session, session.expiresAt > Date() { return (session.idToken, session.uid) }
        let fresh = try await client.refresh(user.refreshToken)
        session = fresh
        if fresh.refreshToken != user.refreshToken {
            var updated = user
            updated.refreshToken = fresh.refreshToken
            store(updated)
        }
        return (fresh.idToken, fresh.uid)
    }

    // MARK: Çıkış ve silme

    func signOut() {
        Keychain.delete(Self.keychainKey)
        UserDefaults.standard.removeObject(forKey: Self.activeKey)
        UserDefaults.standard.removeObject(forKey: Self.lastBackupKey)
        user = nil
        session = nil
        lastUploaded = nil
        conflict = nil
        lastBackup = nil
        signInSynced = false
    }

    func deleteWithApple(_ result: Result<ASAuthorization, Error>) async {
        guard let token = appleToken(from: result) else { return }
        await deleteAccount(idpToken: token.idToken, nonce: token.nonce, appleCode: token.code)
    }

    func deleteWithGoogle(callback: URL, request: FirebaseClient.GoogleRequest) async {
        guard let client else { return }
        do {
            let token = try await client.googleIDToken(callback: callback, request: request)
            await deleteAccount(idpToken: token, nonce: nil, appleCode: nil)
        } catch {
            report(error)
        }
    }

    func deleteWithFacebook(callback: URL, request: FirebaseClient.FacebookRequest) async {
        guard let client else { return }
        do {
            let token = try client.facebookAccessToken(callback: callback, request: request)
            await deleteAccount(idpToken: token, nonce: nil, appleCode: nil)
        } catch {
            reportAuthError(error)
        }
    }

    /// Hesabı ve buluttaki yedeği siler. Önce aynı hesapla yeniden giriş istenir: Firebase yakın
    /// zamanda giriş ister, Apple da yetkinin geri alınmasını ister.
    private func deleteAccount(idpToken: String, nonce: String?, appleCode: String?) async {
        guard let client, let user else { return }
        busy = true
        defer { busy = false }
        do {
            let fresh = try await client.signIn(idpToken: idpToken, provider: user.provider, nonce: nonce)
            guard fresh.uid == user.uid else { throw FirebaseClient.Failure(code: "DIFFERENT_ACCOUNT") }
            try? await client.deleteBackup(uid: fresh.uid, idToken: fresh.idToken)
            if user.provider == .apple, let appleCode {
                try? await client.revokeApple(authorizationCode: appleCode, idToken: fresh.idToken)
            }
            if user.provider == .facebook {
                // Yeniden girişteki erişim belirteciyle Facebook izni geri alınır; hata yok sayılır.
                try? await client.revokeFacebook(accessToken: idpToken)
            }
            try await client.deleteAccount(idToken: fresh.idToken)
            signOut()
            // Hesabını silen kullanıcıya giriş daveti bir daha gösterilmez.
            AccountPromptSchedule.optOut()
            say(String(localized: "Hesabın ve buluttaki yedeğin silindi. Telefonundaki ilerleme yerinde duruyor."))
        } catch {
            report(error)
        }
    }

    // MARK: Yardımcılar

    private func store(_ account: AccountUser) {
        user = account
        UserDefaults.standard.set(true, forKey: Self.activeKey)
        if let data = try? JSONEncoder().encode(account) { Keychain.write(data, for: Self.keychainKey) }
    }

    private func noteBackup(_ date: Date) {
        lastBackup = date
        UserDefaults.standard.set(date, forKey: Self.lastBackupKey)
    }

    private func say(_ text: String) {
        message = text
        showsMessage = true
    }

    private func report(_ error: Error) {
        let code = (error as? FirebaseClient.Failure)?.code ?? ""
        switch code {
        case "CREDENTIAL_TOO_OLD_LOGIN_AGAIN", "TOKEN_EXPIRED", "INVALID_REFRESH_TOKEN", "USER_NOT_FOUND",
             "USER_DISABLED", "SIGNED_OUT", "UNAUTHENTICATED":
            say(String(localized: "Oturumun sona ermiş. Çıkış yapıp yeniden giriş yap."))
        case "NEED_CONFIRMATION":
            say(String(localized: "Bu e-posta başka bir giriş yöntemiyle kayıtlı. O yöntemle giriş yap."))
        case "DIFFERENT_ACCOUNT":
            say(String(localized: "Silmek için aynı hesapla giriş yapmalısın."))
        case "OPERATION_NOT_ALLOWED":
            say(String(localized: "Bu giriş yöntemi şu an kapalı."))
        default:
            if error is URLError {
                say(String(localized: "İnternet bağlantını kontrol edip tekrar dene."))
            } else {
                let detail = code.isEmpty ? error.localizedDescription : code
                say(String(localized: "Bir sorun çıktı (\(detail)). Biraz sonra tekrar dene."))
            }
        }
    }

    /// Yedeğin tarih dışındaki içeriği: değişmediyse yeniden yüklenmez.
    private static func fingerprint(_ backup: Backup) -> Data? {
        var copy = backup
        copy.savedAt = Date(timeIntervalSince1970: 0)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(copy)
    }
}

/// Arka plana geçerken yedeğin yüklenebilmesi için kısa bir çalışma izni.
@MainActor
private final class BackgroundWork {
    private var id: UIBackgroundTaskIdentifier = .invalid

    func begin() {
        id = UIApplication.shared.beginBackgroundTask(withName: "polyglow.backup") { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
