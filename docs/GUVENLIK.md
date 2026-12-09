# LIDA — Güvenlik denetimi

*Tarih: 6 Aralık 2026 · Kapsam: depo ve tüm git geçmişi, GitHub Actions (CI), iOS uygulama kodu ·
Yöntem: otomatik tarama + statik inceleme. Cihaz üzerinde dinamik test yapılamadı (bkz. §7).*

## Özet

- **Sızmış anahtar yok.** İzlenen bütün dosyalarda ve 7 commit'lik geçmişin tamamında (103 dosya
  sürümü, commit mesajları) GitHub/Apple/AWS/Google anahtarı, özel anahtar, parola, Team ID ya da
  telefon numarası bulunmadı.
- **Yayından önce kapanması gereken üç konu:**
  1. Kişisel Gmail adresin 7 commit'in tamamında ve herkese açık Actions kayıtlarında görünüyor (G-1).
  2. Depo ve CI'ın ürettiği IPA'lar herkese açık; son iki IPA'da Premium'u açan geliştirici anahtarı
     var (G-2, G-3).
  3. Widget, Premium bilgisini süresiz bir önbellekten okuyor: deneme ya da abonelik bitse de
     uygulama açılmadıkça Premium açık kalıyor (A-1). **Düzeltildi (8 Aralık 2026):** widget
     Premium'u artık App Store'dan kendisi doğruluyor.
- **CI sertleştirildi** (§3): en az yetkili token, commit SHA'sına sabitlenmiş eylemler, yalnızca
  `main`'den TestFlight, `.p8` anahtarının güvenli işlenmesi, geliştirici anahtarı sürüme girerse
  ya da gizlilik bildirimi eksikse yüklemeyi durduran kontroller, sabit XcodeGen, gizli bilgi taraması.
- İmzasız IPA'nın derlenişi, `ios/build/Eng.ipa` yolu, `Eng-ipa` adı ve `SIDELOAD` bayrağı **aynen**
  duruyor.

## 1. Kapsam ve yöntem

| Alan | Ne yapıldı |
|---|---|
| Gizli bilgi ve kişisel veri | Yeni [`tools/security_scan.py`](../tools/security_scan.py) ile izlenen ve henüz eklenmemiş dosyalar, `--history` ile de geçmişteki her dosya sürümü (ikili dosyalar dahil), commit mesajları ve yazar/committer e-postaları tarandı. Bağımsız ikinci kontrol olarak `git log -p --all` çıktısında desenler tek tek sayıldı. Aranan: GitHub token'ları (`ghp_`, `github_pat_` …), özel anahtar blokları (`-----BEGIN … PRIVATE KEY-----`), `.p8/.p12/.mobileprovision/.env` dosyaları, AWS/Google/Slack/Stripe/npm anahtarları, koda yazılmış parolalar (`password=` vb.), Apple Team ID, App Store Connect anahtar dosyası ve issuer ID, e-posta, telefon. Tarayıcı önce sahte anahtarlarla sınandı: 20 olumlu örneğin (18 metin deseni, 2 hassas dosya adı) hepsini yakaladı, 14 olumsuz örnekte yanlış alarm vermedi. Bulunan değerler hiçbir çıktıya yazılmadı. |
| CI | `.github/workflows/ios.yml` satır satır incelendi. Eylemlerin SHA'ları GitHub API'den çözüldü. Yeni adımlar Linux'ta sahte (stub) araçlarla çalıştırıldı: anahtar dosyası izinleri, sızıntı kontrolü (temiz / sızıntılı / eksik arşiv), gizlilik bildirimi kontrolü, XcodeGen SHA-256 kontrolü, IPA yetki plist'i. YAML Python ile ayrıştırıldı, bütün `run` betikleri `bash -n` ile denetlendi, imzasız yoldaki betiklerin eskisiyle birebir aynı olduğu karşılaştırıldı. |
| Uygulama | `ios/App`, `ios/Shared`, `ios/Widget` altındaki 14 Swift dosyası (≈3.100 satır) ve `ios/project.yml` okundu: URL şeması, StoreKit 2, App Group'taki `premium` bayrağı, Info.plist/ATS/yetkiler, kamera/mikrofon/konuşma, loglama, çökme noktaları, paylaşım görseli. |
| GitHub (salt okunur) | Herkese açık API ile, oturum açmadan: depo görünürlüğü, Actions çalıştırmaları ve artifact'ler. |

## 2. Bulgular

**Önem:** *Yüksek* = gerçekleşirse doğrudan para ya da gizlilik kaybı veya mağaza reddi;
*Orta* = yayından önce kapatılmalı, etkisi sınırlı; *Düşük* = etkisi küçük ya da istismarı zor.

| # | Bulgu | Önem | Durum |
|---|---|---|---|
| G-1 | Kişisel Gmail adresi 7 commit'in yazar/committer alanında ve herkese açık Actions çalıştırma kayıtlarında | Orta | kullanıcı kararı |
| G-2 | Depo herkese açık: kod ve kelime içeriği kopyalanabilir | Orta | kullanıcı kararı |
| G-3 | Herkese açık 6 `Eng-ipa` artifact'i; son ikisinde Premium'u açan geliştirici anahtarı var | Orta | kullanıcı kararı |
| G-4 | Eylemler etikete (`@v7`) bağlıydı; etiket başka koda taşınırsa o kod çalışırdı | Orta | düzeltildi |
| G-5 | `GITHUB_TOKEN` yetkileri iş akışında kısıtlanmamıştı | Düşük | düzeltildi |
| G-6 | Checkout token'ı iş boyunca `.git/config` içinde kalıyordu | Düşük | düzeltildi |
| G-7 | TestFlight yüklemesi her daldan tetiklenebiliyordu | Orta | düzeltildi |
| G-8 | `.p8` anahtarı `echo` ile, varsayılan izinlerle yazılıyor, hiç silinmiyordu | Orta | düzeltildi |
| G-9 | Geliştirici Premium anahtarı mağaza derlemesine sızsa hiçbir şey yakalamazdı (bugün kod doğru, olası risk) | Yüksek | düzeltildi |
| G-10 | XcodeGen sürümü sabit değildi; Homebrew her derlemede en yenisini kurardı | Düşük | düzeltildi |
| G-11 | Başkasının fork'undan gelen PR da `Eng-ipa` adıyla IPA yayımlayabilirdi | Düşük | düzeltildi |
| G-12 | Otomatik gizli bilgi taraması yoktu | Düşük | düzeltildi |
| A-1 | Widget Premium'u süresiz önbellekten okuyor (deneme, abonelik sonu, iade sonrası açık kalıyor) | Orta | düzeltildi (widget StoreKit'e soruyor, 8 Aralık 2026) |
| A-2 | `PrivacyInfo.xcprivacy` yok (UserDefaults gerekçeli API bildirimi) | Yüksek (yayın engeli) | düzeltildi (`ios/Shared/PrivacyInfo.xcprivacy`) |
| A-3 | Gizlilik politikası ve destek bağlantısı bu depoya bağlı; depo özel olunca 404 olur | Orta (depo özel olursa yayın engeli) | düzeltildi (ayrı public site, GitHub Pages) |
| A-4 | Fatura ek süresindeki (grace period) aboneler Premium'u erken kaybediyor | Düşük | düzeltildi (8 Aralık 2026) |
| A-5 | `eng://` şeması çok genel; başka bir uygulamayla çakışabilir | Düşük | düzeltildi (`lida://`, 8 Aralık 2026) |
| A-6 | Mikrofon biçimi geçersizken `installTap` uygulamayı çökertebilir | Düşük | düzeltildi (biçim denetimi `begin()`'de) |
| A-7 | Kelime avı koleksiyonu sınırsız büyüyor; widget her güncellemede hepsini yüklüyor | Düşük | ana oturumda düzeltilecek |
| A-8 | Günlük ücretsiz haklar cihazda tutuluyor; tarih değiştirerek sıfırlanabilir | Düşük | kullanıcı kararı |
| D-1 | Belge, bütün depolarına tam yetki veren klasik token (`repo` + `workflow`) öneriyor | Düşük | ana oturumda düzeltilecek |

### G-1 · Kişisel e-posta herkese açık

- **Nerede:** 7 commit'in hepsinde yazar ve committer e-postası aynı kişisel Gmail adresi. Aynı adres
  GitHub'ın herkese açık Actions API'sinde de, 7 çalıştırmanın `head_commit` alanında görünüyor.
  (Değer bu raporda ve tarama çıktılarında yazılmadı.)
- **Risk:** spam ve oltalama, adın ve GitHub hesabınla kişisel adresinin eşleştirilmesi. Klonlarda ve
  arşivlerde kalıcı olabilir.
- **Yapılan / yapılacak:** ana oturum gelecek commit'leri GitHub'ın `…@users.noreply.github.com`
  adresine geçiriyor. Senin yapacakların:
  1. GitHub → **Settings → Emails** → **Keep my email addresses private** ve
     **Block command line pushes that expose my email** kutularını işaretle.
  2. **Geçmişi temizlemek senin kararın:** commit SHA'ları değişir ve `main`'e zorla push gerekir.
     Açık oturumlar ya da dallar varsa önce onları bitir. İstersen (`git-filter-repo` kurulu olmalı;
     araç yalnızca temiz bir klonda çalışır, `KIMLIK+kullanici` adresini GitHub → Settings → Emails
     sayfasında görürsün):

     ```bash
     git clone https://github.com/KULLANICI/eng.git eng-temiz && cd eng-temiz
     printf '%s\n' 'Ad <KIMLIK+kullanici@users.noreply.github.com> <eski-adres>' > ../mailmap.txt
     git filter-repo --mailmap ../mailmap.txt
     git remote add origin https://github.com/KULLANICI/eng.git
     git push --force origin main
     ```

     Ardından eski klasördeki çalışmayı bu yeni geçmişe taşı (eski klasörden push etme).

     Sonra **Actions** sekmesinden eski çalıştırmaları sil (adres orada da duruyor). Depo özel
     yapılırsa bu kayıtlar da herkesten gizlenir. Depo 1 günlük, fork'u ve yıldızı yok; temizlik
     hâlâ etkili. Yine de adres bir yerlere kopyalanmış olabilir, bunu kabul et.

### G-2 ve G-3 · Herkese açık depo ve IPA'lar

- Depo herkese açık: kaynak kod, `words/` altındaki kelime içeriği ve `scriptable/eng.js` herkesçe
  kopyalanabilir.
- Actions'ta 6 `Eng-ipa` artifact'i var, 4–5 Ocak 2027'ye kadar duruyorlar. Oturum açmadan indirme
  isteği 401 dönüyor, ama **GitHub hesabı olan herkes** indirebiliyor. Premium commit'inden sonra
  derlenen son ikisinde Ayarlar → Destek ve hakkında → Geliştirici anahtarı var ve varsayılan olarak **açık**: indiren
  herkes Premium'u bedavaya kullanabilir. Bunun için IPA'yı kendi Apple ID'siyle imzalayıp her 7
  günde yenilemesi gerekir; zahmetli ama mümkün.
- **Öneri:** App Store'a çıkmadan önce depoyu **özel** yap (dakika dengesi için §5). Bunun öncesinde
  A-3'ü çöz. Beklemeden yapılabilecek bir şey de şu: **Actions → çalıştırma → Artifacts** altından
  mevcut `Eng-ipa`'ları sil.

### G-4 … G-12 · CI

Ayrıntılar ve gerekçeler §3'te.

### A-1 · Widget Premium önbelleğine süresiz güveniyor

- **Nerede:** `ios/Widget/EngWidget.swift` (`getSnapshot` / `getTimeline` → `settings.premium`) ve
  `ios/Shared/AppSettings.swift` (`activeTopics`, `activeTheme`).
- **Uygulama tarafı doğru:** `PremiumStore.refreshEntitlements()` her açılışta StoreKit'e soruyor ve
  `RootView` sonucu App Group'taki bayrağa yazıyor. Uygulamada bayrak yalnızca önbellek.
- **Sorun:** widget yalnızca bayrağı okuyor, bayrak da ancak uygulama açılınca güncelleniyor. 1 haftalık
  deneme başlatılıp hemen iptal edilir ve uygulama bir daha açılmazsa, orta/büyük Günün Kelimesi ve
  Seri widget'ı (ana ekran ve kilit ekranı) ile Premium kategoriler/temalar widget'ta **süresiz** açık
  kalır. İadede de durum aynı.
- **Düzeltme (birini seç):**
  1. Widget `getTimeline` içinde StoreKit 2 ile kendisi doğrulasın: `Transaction.currentEntitlements`
     widget uzantısında çalışır. Doğrulanamazsa Premium **kapalı** sayılsın.
  2. Uygulama bayrağın yanına bir bitiş tarihi yazsın (`premiumUntil` = aboneliğin
     `expirationDate`'i; yalnızca yıllık ve aylık abonelik var, ömür boyu ürün yok). Widget Premium'u yalnızca
     `Date() < premiumUntil` iken açık saysın ve zaman çizelgesini o tarihte yenilesin
     (`policy: .after(premiumUntil)`).
- **Durum (8 Aralık 2026): düzeltildi, 1. yol.** Ürün kimlikleri ve hak denetimi iki hedefin ortak
  dosyasında: `ios/Shared/PremiumEntitlement.swift` (`hasActiveEntitlement()`:
  `Transaction.currentEntitlements`, yalnız `.verified`, kimliği bizim ürünlerimizden biri ve
  `revocationDate == nil` olanlar). İki widget da (`EngWidget.swift` → `timeline`,
  `StreakWidget.swift` → `getTimeline`) zaman çizelgesini kurarken bunu soruyor ve sonucu yalnız o
  zaman çizelgesindeki `settings.premium` üzerine yazıyor; App Group'taki önbelleğe **yazmıyor**
  (önbelleği yalnız uygulama yazar). StoreKit 1,5 saniyede cevap vermezse önbellek kullanılır; bu
  yalnız zaman aşımı içindir, StoreKit "hak yok" derse Premium kapalı sayılır. `getSnapshot` (widget
  galerisi önizlemesi) önbellekten okumaya devam ediyor; o yalnızca önizleme. İmzasız deneme
  derlemesinde (`SIDELOAD`) satın alma olmadığı için widget önbelleği (Ayarlar → Destek ve hakkında → Geliştirici) okur.
  Kalan boşluk: iOS widget zaman çizelgesini hemen yenilemeyebilir; deneme bittikten sonra widget,
  mevcut zaman çizelgesi bitene kadar (en çok birkaç saat) eski hâliyle kalabilir. Cihazda denenmedi
  (§7).

### A-2 · Gizlilik bildirimi yok

- App Store, gerekçeli API kullanan her paketten `PrivacyInfo.xcprivacy` ister. Uygulama da widget da
  `UserDefaults` kullanıyor (App Group). Bildirim eksikse yükleme App Store Connect'te geri çevrilir
  (ITMS-91053).
- **İçerik:** `NSPrivacyTracking` = false, `NSPrivacyTrackingDomains` = boş,
  `NSPrivacyCollectedDataTypes` = boş, `NSPrivacyAccessedAPITypes` →
  `NSPrivacyAccessedAPICategoryUserDefaults`, gerekçeler `CA92.1` (uygulamanın kendi ayarları) ve
  `1C8F.1` (App Group ile widget'la paylaşılan ayarlar).
- **İki pakete de girmeli:** `Eng.app` ve `EngWidget.appex`. Dosyayı `ios/Shared/` altına koymak
  ikisine de ekler. CI'daki yeni kontrol, ikisinden biri eksikse TestFlight yüklemesini durdurur.

### A-3 · Gizlilik politikası ve destek sayfası depoya bağlı

- `ios/App/PremiumStore.swift` → `Links.privacy`, depodaki `docs/GIZLILIK.md` dosyasına işaret ediyor.
  Politikadaki iletişim yolu da deponun Issues sayfası.
- App Store Connect herkese açık bir **Privacy Policy URL** ve **Support URL** ister; App Review bu
  bağlantıları açar. Depo özel olunca ikisi de 404 verir ve uygulama reddedilir (5.1.1).
- **Düzeltme:** gizlilik ve destek sayfalarını ayrı, herkese açık bir yerde yayınla. Örneğin yalnızca
  bu iki sayfayı içeren ayrı bir public depo + GitHub Pages; Free planda Pages yalnızca public depoda
  çalışır. Sonra `Links.privacy`'yi ve App Store Connect alanlarını güncelle. İletişim için kişisel
  Gmail yerine ayrı bir destek adresi kullan.

### A-4 · Fatura ek süresi (grace period)

`refreshEntitlements()` süresi geçmiş görünen işlemleri atlıyor
(`if let expiration = transaction.expirationDate, expiration < Date() { continue }`). Oysa
`Transaction.currentEntitlements` ek süredeki abonelikleri de döndürür ve bu aboneler Premium'u
korumalıdır. Bu bir güvenlik açığı değil, doğruluk hatası; App Store Connect'te Billing Grace Period
açılırsa ödeyen kullanıcı Premium'u erken kaybeder. **Düzeltme:** bu satırı kaldırıp
`currentEntitlements`'a güven (süresi bitenleri zaten döndürmez). Ya da
`Product.SubscriptionInfo.Status` ile `.inGracePeriod` durumuna izin ver.
**Durum (8 Aralık 2026): düzeltildi.** Satır kaldırıldı; `PremiumStore.refreshEntitlements()` artık
`PremiumEntitlement.activeProductID()`'ye soruyor ve süre denetimini `currentEntitlements`'a
bırakıyor (doğrulanmış, kimliği eşleşen, iade edilmemiş haklar sayılır). Ek süredeki aboneler
Premium'u korur. App Store Connect'te Billing Grace Period'u açmak `docs/BULUT_MAC.md`'de.

### A-5 · URL şeması

İşleyici güvenli: `RootView.onOpenURL` yalnızca `eng://premium` için ve Premium kapalıyken ödeme
ekranını açıyor, hiçbir parametre okumuyor. Ama `eng` kısa ve genel bir şema; aynı şemayı alan başka
bir uygulama widget'taki bağlantıyı yakalayabilir. **Düzeltme:** yeni adla benzersiz bir şemaya geç
(ör. `polyglow://premium`). `project.yml`'deki `CFBundleURLSchemes`, `EngWidget.swift`'teki
`.widgetURL` ve `EngApp.swift`'teki kontrol birlikte değişmeli.
**Durum (8 Aralık 2026):** yapıldı; uygulamanın yeni adıyla widget'lar `lida://` üretiyor. İşleyici
`lida`, `polyglow` ve `eng` şemalarını kabul ediyor ama yalnızca `premium` ve `journey` adreslerini
işliyor, parametre okumuyor; bilinmeyen şema ve adresler yok sayılıyor. `lida` da kısa bir şema, ama
`widgetURL` her zaman widget'ın ait olduğu uygulamayı açar. Eski `polyglow` ve `eng` şemaları mağaza
sürümünden sonraki bir güncellemede kaldırılabilir.

### A-6 · Mikrofon biçimi

`PronunciationView.swift` → `begin()`: `input.outputFormat(forBus: 0)` telefon görüşmesi sırasında ya
da başka bir uygulama mikrofonu tutarken 0 Hz / 0 kanal dönebilir. O biçimle `installTap` bir
Objective-C istisnası atar ve Swift bunu yakalayamaz, uygulama çöker. **Düzeltme:**
`guard format.sampleRate > 0, format.channelCount > 0 else { phase = .failed("Mikrofon şu an kullanılamıyor."); return }`.

### A-7 · Sınırsız koleksiyon

`AppModel.addHunted` listeyi sınırsız büyütüyor. Widget her zaman çizelgesinde `AppSettings.load()`
ile bu listeyi de yüklüyor, oysa widget'ların bellek sınırı düşük. **Düzeltme:** listeyi örneğin 500
kelimeyle sınırla.

### A-8 · Cihazdaki ücretsiz haklar

Günde 3 av / 3 telaffuz hakkı App Group'ta, yerel tarihe göre tutuluyor. Saati geri alarak ya da
uygulamayı silip kurarak sıfırlanabilir. Sunucusu olmayan bir uygulamada bu kabul edilebilir bir risk.
İstersen sayaç Keychain'e taşınarak silip kurmaya karşı dayanıklı hâle getirilebilir.

### D-1 · Klasik GitHub token'ı

`docs/TELEFONDA_DENE.md`, `repo` + `workflow` kapsamlı klasik bir token öneriyor. Klasik `repo`
kapsamı **bütün** depolarına tam erişim verir. **Belge düzeltmesi:** yerine ince ayarlı (fine-grained)
token öner: *Only select repositories* → bu depo; *Contents* ve *Workflows*: Read and write; süre en
çok 90 gün. Ya da `gh auth login` kullanılsın. **Senin yapacağın:** yeni token'a geçince eski klasik
token'ı GitHub → Settings → Developer settings → Tokens bölümünden sil. (Bu makinede git kimlik
bilgisini diske değil, 24 saatlik bellek önbelleğine yazıyor; bu iyi.)

### Sorunsuz bulunanlar

- Geçmişte ve dosyalarda hiçbir gizli bilgi yok. `ExportOptions.plist` yalnızca `TEAM_ID_PLACEHOLDER`
  içeriyor; gerçek değerler GitHub secret'larında.
- Kendi sunucusu yok; ATS istisnası yok. Ağ isteği yalnızca isteğe bağlı hesapta yapılır (aşağıda,
  "Hesap ve yedekleme"). Yetkiler: App Group ve Apple ile giriş.
  `ITSAppUsesNonExemptEncryption = false` doğru.
- Loglama yok (`print`, `os_log`, `Logger` kullanılmıyor).
- Kamera kareleri yalnızca bellekte, Vision ile cihazda işleniyor; kaydedilmiyor ve ekran kapanınca
  oturum duruyor. Mikrofon sesi yalnızca konuşma tanımaya gidiyor; destekleniyorsa cihazda işleniyor.
  Apple sunucusuna düşme ihtimali gizlilik politikasında yazıyor. İzinler açılışta değil, özellik
  kullanılınca isteniyor.
- StoreKit 2: yalnızca `.verified` işlemler kabul ediliyor, `revocationDate` kontrol ediliyor,
  doğrulanamayan satın alma Premium açmıyor. `Transaction.updates` dinleyicisi uygulama açılışında
  başlıyor; geri yükleme `AppStore.sync()` ile yapılıyor.
- Paylaşım görseli (`StoryCard`) yalnızca kelime, anlam, örnek, kategori ve marka satırını içeriyor;
  kişisel veri yok.
- Zorla açma (`!`) yalnızca sabit URL'lerde ve standart `layerClass` dönüşümünde. JSON okuma hataya
  dayanıklı. `Text(String)` kelime verisini düz metin olarak basıyor, Markdown enjeksiyonu yok.
- Geliştirici anahtarıyla ilgili bütün kod (`DevSwitch`, Ayarlar'daki bölüm) dört yerin hepsinde
  `#if SIDELOAD` içinde.

### Hesap ve yedekleme (sonradan eklendi)

Ayarlar → Hesap: Apple, Google ya da Facebook ile giriş, ilerlemenin Firestore'a yedeklenmesi
(`ios/App/Account.swift`, kurulum [GIRIS.md](GIRIS.md)). SDK yok; Firebase'in REST arayüzü HTTPS ile.
- Apple girişinde tek kullanımlık nonce (SHA-256), Google girişinde PKCE ve `state` denetimi.
- Yenileme anahtarı yalnızca Keychain'de, "bu cihaz, ilk kilit açıldıktan sonra"; uygulama silinip
  kurulunca eski oturum açılmaz. Kimlik belirteci yalnızca bellekte.
- Firestore kuralı: herkes yalnızca kendi `users/{uid}` belgesini okur ve yazar; alanlar ve boyut
  sınırlı. Premium durumu yedeğe girmez, App Store'dan öğrenilir.
- Hesabı silmek için aynı hesapla yeniden giriş istenir; yedek silinir, Apple yetkisi geri alınır,
  hesap silinir.
- Firebase API anahtarı uygulamaya gömülüdür, bu Firebase'de olağandır (gizli değil). Asıl koruma
  kurallardır. Mağaza öncesi anahtar iOS paket kimliğine ve gereken üç API'ye kısıtlanmalı
  ([GIRIS.md](GIRIS.md), 7. adım).
- `GoogleService-Info.plist` repoya girmez (`.gitignore`, tarama betiği de yakalar); CI secret'tan
  yazar.
- Facebook ile giriş (isteğe bağlı; yalnız `FACEBOOK_APP_ID` varsa görünür): SDK'sız implicit akış
  (`response_type=token`, ASWebAuthenticationSession). PKCE ve nonce yok, koruma yalnızca rastgele
  `state`: önce `state` doğrulanır (uymayan hata dönüşü sessizce yok sayılır), `access_token` yalnızca
  adresin `#` parçasından okunur. İzinler yalnız `public_profile,email`.
- Facebook erişim belirteci yalnızca bellekte: Firebase'e verilip bırakılır; Keychain'e, diske ya da
  loga yazılmaz.
- Hesap silinirken yeniden girişteki belirteçle `DELETE /me/permissions` çağrılır (Graph API sürümü
  `FirebaseClient.facebookGraphVersion`); LIDA kullanıcının Facebook "Uygulamalar ve web siteleri"
  listesinden kalkar. Hata yok sayılır (Apple'daki geri almayla aynı kalıp).
- Facebook App Secret yalnızca Firebase konsolundadır; uygulamaya ve CI'a girmez. `FACEBOOK_APP_ID`
  gizli değildir (Info.plist'e yazılır, IPA'da görünür); secret olması yalnızca isteğe bağlı açma içindir.
- **Kabul edilen risk:** kötü niyetli bir uygulama aynı `client_id` ile Facebook giriş penceresi açıp
  belirteç alabilir (Google akışıyla aynı sınıf; implicit akışta belirteç uygulamaya bağlanmaz).
  Korunan veri düşük değerlidir (ilerleme yedeği). Önlemler: `fb<ID>://authorize/` Facebook'un geçerli
  yönlendirme listesine ancak gerekirse eklenir; mağaza öncesi Firebase API anahtarı paket kimliğine
  kısıtlanır.

## 3. CI'da yapılan değişiklikler (`.github/workflows/ios.yml`)

| Değişiklik | Neden |
|---|---|
| En üstte `permissions: contents: read` | `GITHUB_TOKEN` yalnızca kodu okuyabilir. Ele geçirilmiş bir adım depoya yazamaz, release ya da issue açamaz (G-5). |
| Eylemler SHA'ya sabitlendi: `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1`, `actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9 # v7.0.2` | Etiket sonradan başka koda taşınsa da çalışan kod değişmez. SHA'lar `v7` etiketinden GitHub API ile çözüldü, yani önceki derlemelerle aynı kod (G-4). |
| Bütün checkout'larda `persist-credentials: false` | Token sonraki adımlar boyunca diskte kalmaz (G-6). |
| İş akışı üç işe bölündü: `secret-scan` (Linux), `build` (imzasız), `testflight` | Her iş yalnızca kendi koşulunda çalışır; secret'lar yalnızca `testflight` işine girer. |
| `testflight` yalnızca `workflow_dispatch` + "TestFlight'a yükle" + `refs/heads/main` ile ve `secret-scan` başarılıysa çalışır | Başka bir daldaki değiştirilmiş iş akışı ya da kod imzalanıp yüklenemez (G-7). |
| `.p8`: `umask 077` (klasör 700, dosya 600), `echo` yerine `printf '%s\n'`, `$RUNNER_TEMP/asc` altına yazılıyor, biçimi değer yazdırılmadan denetleniyor, `if: always()` adımında siliniyor; kimlik bilgileri bash dizisiyle geçiyor, secret'lar `run:` metnine `${{ }}` ile hiç gömülmüyor | Anahtar yalnızca iş süresince ve yalnızca sahibine okunur hâlde durur; iş nasıl biterse bitsin silinir (G-8). |
| **Yayın kapısı 1:** arşivden sonra, yüklemeden önce `.app` ve dSYM'lerde `devPremium` / `DevSwitch` aranıyor; bulunursa iş durur | Sideload'a özel geliştirici anahtarı mağazaya gidemez. Swift 15 bayta kadar olan dizeleri komutların içine gömebildiği için tür adı da aranıyor (G-9). |
| **Sağlama (yalnızca uyarı):** imzasız derlemede aynı dizelerin **göründüğü** doğrulanıyor | Görünmezse yayın kapısı kör olmuş demektir; derlemeyi bozmadan uyarır. |
| **Yayın kapısı 2:** `Eng.app` ve her `.appex` içinde `PrivacyInfo.xcprivacy` var mı, `plutil -lint` geçiyor mu | Eksik bildirim yüzünden yüklemenin Apple'da geri çevrilmesini önceden yakalar (A-2). |
| XcodeGen `brew install` yerine GitHub sürümünden: 2.49.0 + SHA-256 doğrulaması | Her derlemede aynı ve doğrulanmış araç. 2.49.0 bugün Homebrew'un kurduğu sürümle aynı (G-10). |
| Fork PR'ların IPA'sı yayımlanmıyor (`upload-artifact` adımında koşul) | Yabancı kodla derlenmiş bir IPA `Eng-ipa` adıyla senin indirdiklerine karışamaz. Kendi push ve PR'ların aynen yayımlanır (G-11). |
| `secret-scan` işi: `python3 tools/security_scan.py --github` | Anahtar ya da token içeren bir push kırmızı görünür; değerler loga yazılmaz (G-12). |
| `build` işine `concurrency` | Aynı dala yeni push gelince eski derleme iptal edilir ve dakika harcamaz. TestFlight hiç iptal edilmez. |

**Değişmeyenler:** imzasız derleme komutu ve `SIDELOAD` bayrağı, IPA paketleme, `ios/build/Eng.ipa`,
`Eng-ipa` adı, 30 günlük saklama süresi, Xcode seçimi, kelime üretimi. Bu adımların betikleri
eskisiyle birebir aynı; yalnızca koşulları adımdan iş seviyesine taşındı.

**İlk gerçek çalıştırmada bak:** `XcodeGen` adımı indirmeyi doğrulamalı, `secret-scan` yeşil olmalı,
"Sızıntı kontrolü görüyor mu" adımı uyarı değil "görünüyor" yazmalı.

**SHA'ları güncel tutmak:** sabit SHA kendiliğinden güncellenmez. En kolayı Dependabot:
`.github/dependabot.yml` →

```yaml
version: 2
updates:
  - package-ecosystem: github-actions
    directory: /
    schedule:
      interval: monthly
```

Elle güncellerken etiketin SHA'sını şöyle bul; `type: tag` dönerse bir kez daha çözmek gerekir:

```bash
curl -s https://api.github.com/repos/actions/checkout/git/ref/tags/v7
```

XcodeGen'i güncellerken `XCODEGEN_VERSION` ile `XCODEGEN_SHA256`'yı birlikte değiştir (iki işte de).
SHA-256 değeri, GitHub sürüm sayfasındaki `xcodegen.zip` dosyasının "sha256:" özetidir.

## 4. Senin yapacakların (GitHub ve Apple ayarları)

1. **E-posta gizliliği** (G-1): GitHub → Settings → Emails → iki kutu. Geçmişi temizleyip
   temizlememek senin kararın.
2. **Depoyu özel yap** (G-2, G-3): önce A-3'teki sayfaları başka bir yere taşı, sonra
   Settings → General → Danger Zone → *Change visibility*. Beklemeden de eski `Eng-ipa`
   artifact'lerini sil.
3. **Actions ayarları** (Settings → Actions → General):
   - *Workflow permissions* = **Read repository contents and packages permissions**;
   - *Allow GitHub Actions to create and approve pull requests* kapalı;
   - depo public kaldıkça *Fork pull request workflows* = **Require approval for all external
     contributors**.
4. **Token** (D-1): klasik token'ı ince ayarlı, yalnızca bu depoya yetkili bir token'la değiştir;
   eskisini sil.
5. **App Store Connect API anahtarı:** işe yarayan en düşük rolle oluştur. Önce *App Manager*'ı dene;
   otomatik imzalama sertifika oluşturamazsa *Admin* gerekir. Yalnızca GitHub secret'ı olarak sakla.
   Sızdığından şüphelenirsen App Store Connect → Users and Access → Integrations bölümünden iptal et.
6. **Depo public kalırsa ücretsiz olanlar:** Settings → Code security → *Secret scanning* ve
   *Push protection*; `main` için bir ruleset (zorla push'u ve silmeyi engelle; geçmişi temizleyeceksen
   önce temizle); `testflight` adlı bir Environment (yalnızca `main` + onay) ve secret'ları oraya
   taşımak. Environment'ı kurarsan `testflight` işine `environment: testflight` satırını ekle. Free
   planda **özel** depoda bunlar yok (ruleset ve Environment için Pro gerekir; secret scanning kişisel
   özel depolarda hiç yok), o zaman korumayı `tools/security_scan.py` ve CI kapıları sağlar.

## 5. Özel depo ve ücretsiz dakika dengesi

GitHub'ın resmi faturalama belgelerine göre (6 Aralık 2026'da okundu,
[Actions faturalama](https://docs.github.com/en/billing/concepts/product-billing/github-actions),
[runner fiyatları](https://docs.github.com/en/billing/reference/actions-runner-pricing)):

- **Public depo:** standart GitHub runner'ları ücretsiz ve aylık kotadan düşmez.
- **Özel depo, GitHub Free:** ayda **12 $** dahil kullanım; dakika olarak değil, para olarak
  tanımlı. Standart macOS runner'ı dakikası **0,062 $** → ayda yaklaşık **193 macOS dakikası**.
  Linux 2 çekirdek dakikası 0,006 $. Her iş en yakın tam dakikaya yuvarlanır.
- Kayıtlı ödeme yöntemi yoksa kota bitince Actions **durur**, sürpriz fatura gelmez. Ödeme yöntemi
  eklenirse aşım faturalanır ve bütçeyle sınırlanabilir.
- Free planda özel depolar için artifact depolama sınırı 500 MB (GitHub Packages ile ortak). IPA
  ≈1 MB × 30 gün saklama, rahat sığar.

**Bu projede ölçülen:** son çalıştırmada derleme işi ≈1 dakika sürdü (`xcodebuild` 47 sn). Yedi
çalıştırma 1–6 dakika arasındaydı, faturalanan ortalama ≈3 dakika. Push başına ≈0,06–0,19 $ ediyor,
yani ayda kabaca **60–190 push** ücretsiz kotaya sığar. `secret-scan` her seferinde yaklaşık 1 Linux
dakikası (≈0,006 $) ekler.

| | Public (şimdiki) | Özel |
|---|---|---|
| Kod, kelimeler, IPA'lar, loglar, run'lardaki e-posta | herkese açık | yalnızca sen |
| macOS derleme | sınırsız ücretsiz | ≈193 dk/ay, sonra durur (ya da ücretli) |
| Gizlilik politikası bağlantısı | çalışıyor | ayrı public sayfa gerekir (A-3) |
| Ruleset, Environment, secret scanning | ücretsiz | Free planda yok (ilk ikisi Pro ister) |

**Öneri:** App Store'a çıkmadan önce özel yap. Dakika yetmezse sırayla şunlar yapılabilir: aynı dala
art arda push'ları azalt (eski derleme zaten iptal ediliyor); yalnızca belge değişen push'larda
derlemeyi atla; derlemeyi yalnızca elle tetikle; ya da küçük bir bütçeyle ödeme yöntemi ekle.

## 6. Kalan riskler

- Şu ana kadar herkese açık olan her şey (kod, kelime listeleri, IPA'lar, e-posta) kopyalanmış ya da
  arşivlenmiş olabilir. Depoyu özel yapmak bunları geri almaz.
- Jailbreak'li bir cihazda App Group'taki bayraklar (Premium önbelleği, günlük haklar) elle
  değiştirilebilir. Uygulamada Premium her açılışta StoreKit'ten yeniden doğrulanıyor; widget da A-1
  düzeltmesinden beri zaman çizelgesini kurarken doğruluyor (yalnız StoreKit geç kalırsa önbelleğe düşer). Sunucu olmadığı için bundan ötesi yok.
- iloader / SideStore gibi araçlar Apple ID bilgisini işler. `docs/TELEFONDA_DENE.md` zaten ayrı bir
  yan Apple ID öneriyor; buna uy.
- Sabit SHA'lar ve XcodeGen sürümü güncellenmezse güvenlik düzeltmelerini kaçırırsın (Dependabot öner).
- macOS runner imajı ve Xcode sürümü GitHub tarafından değiştirilir; derleme ortamı tam sabit değil.

## 7. Dürüst not: dinamik test yapılamadı

Bu denetim bir **Linux** makinesinde yapıldı: Xcode, Swift derleyicisi, iOS simülatörü ya da bağlı
bir iPhone yok, Swift kodu yalnızca GitHub Actions'ta derleniyor. Bu yüzden **cihaz üzerinde dinamik
güvenlik testi (pentest) yapılamadı.** Şunlar gerçekte denenmedi:

- satın alma, iade, abonelik bitişi ve geri yükleme akışları (StoreKit sandbox / TestFlight);
- `eng://` bağlantısının başka uygulamalardan açılması;
- App Group kapsayıcısının ve UserDefaults dosyasının cihazdaki koruması;
- gerçek bir mağaza arşivi üzerinde sızıntı ve gizlilik bildirimi kapılarının sonucu (bu adımlar
  Linux'ta sahte dosyalarla sınandı; ilk gerçek TestFlight çalıştırması kesin sonucu verir);
- XcodeGen indirme adımının macOS runner'ında çalışması (ilk push'ta görülecek).

Önerilen sonraki adım: ilk TestFlight derlemesinde sandbox hesabıyla satın alma → iptal → süre dolumu
→ iade senaryolarını ve A-1 düzeltmesinden sonra widget'ın davranışını elle dene.

## 8. Taramayı yeniden çalıştırmak

```bash
python3 tools/security_scan.py
```

```bash
python3 tools/security_scan.py --history
```

İlki izlenen ve henüz eklenmemiş dosyaları tarar; push'tan önce çalıştır. İkincisi tüm git geçmişini
de tarar. Değerler hiçbir zaman yazdırılmaz: yalnızca kural, konum, uzunluk ve parmak izi (sha256'nın
ilk 8 hanesi) görünür. Bilerek bırakılan bir satırı dışarıda tutmak için satıra
`security-scan: ignore` yaz. Çıkış kodu YÜKSEK bulguda 1'dir; `--strict` ile ORTA bulgularda da 1
olur.
