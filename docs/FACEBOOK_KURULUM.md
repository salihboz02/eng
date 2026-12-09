# Facebook tarafı: adım adım kurulum

Bu dosya, LIDA'da **"Facebook ile giriş yap"** düğmesinin çalışması için senin yapacağın her şeyi
sırayla anlatır. Hepsi **ücretsiz**: Facebook geliştirici hesabı ve Facebook Girişi para istemez,
Firebase de ücretsiz plan (Spark) ile yeter.

Kod hazır. Bu ayarlar yapılmadıkça düğme uygulamada **hiç görünmez**, yani yarım kalırsa bir şey
bozulmaz.

Facebook'un geliştirici paneli sık değişir; düğme adları biraz farklı olabilir. Aşağıda adları
panelde gördüğün gibi **İngilizce** yazdım, parantez içinde Türkçesi var. Bir yerde takılırsan
ekranda ne gördüğünü bana yaz.

> **Güvenlik kuralı:** Facebook şifreni ve **Uygulama Gizli Anahtarı**'nı (App Secret) **bana
> (sohbete) yazma**. Gizli anahtar yalnızca Firebase'deki kutuya girer; GitHub'a da konmaz.
> Uygulama Kimliği (App ID) gizli değildir, onu yazabilirsin.

Toplam süre: ~30–45 dakika.

---

## 0. Not alacakların

Bilgisayarında bir metin dosyası aç (depoya **koyma**):

```
Facebook Uygulama Kimliği (App ID) : ................  (yalnızca rakam, 2. adım)
Firebase yönlendirme adresi         : https://........firebaseapp.com/__/auth/handler  (5. adım)
```

Uygulama Gizli Anahtarı'nı (App Secret) bir yere yazman gerekmez: 5. adımda Facebook'tan kopyalayıp
doğrudan Firebase'e yapıştıracaksın.

---

## 1. Facebook geliştirici hesabı (bir kez)

1. <https://developers.facebook.com> adresini aç → sağ üstte **Log In** (Giriş yap) → kendi
   Facebook hesabınla gir.
2. İlk kez giriyorsan sağ üstte **Get Started** (Başlayın) çıkar → tıkla:
   - Koşulları kabul et → **Continue**.
   - Telefon numaranı ya da e-postanı doğrula (Facebook kod gönderir; kodu **sen** girersin).
   - "Which of the following best describes you?" sorusunda **Developer** (Geliştirici) → **Complete
     Registration**.
3. Hesabında iki aşamalı doğrulama kapalıysa Facebook açmanı isteyebilir; ister.

---

## 2. Uygulamayı oluştur

1. Sağ üstte **My Apps** (Uygulamalarım) → **Create App** (Uygulama oluştur).
2. **App details** (Uygulama ayrıntıları):
   - **App name**: `LIDA`
   - **App contact email**: geri bildirim adresin ya da kendi e-postan (Facebook önemli
     duyuruları buraya yollar).
   → **Next**.
3. **Use cases** (Kullanım durumları): **Authenticate and request data from users with Facebook
   Login** (Facebook Girişi ile kimlik doğrulama ve kullanıcılardan veri isteme) → **Next**.
   (Eski panelde önce "uygulama türü" sorulursa **Consumer** / Tüketici seç.)
4. **Business** (İşletme) sorulursa: **I don't want to connect a business portfolio yet**
   (Henüz bir işletme portföyü bağlamak istemiyorum) → **Next**.
5. **Requirements** sayfası bilgi verir → **Next**.
6. **Overview** (Özet) → **Go to dashboard** (Panele git). Facebook şifreni yeniden sorabilir.
7. Sol üstteki uygulama adının altında ya da **App settings → Basic** sayfasının en üstünde
   **App ID** (Uygulama Kimliği) yazar: 15–16 haneli bir sayı. **Not al.**

---

## 3. Facebook Girişi ayarları

### 3.1 İzinler

1. Sol menü → **Use cases** (Kullanım durumları) → "Authenticate and request data from users with
   Facebook Login" satırında **Customize** (Özelleştir).
2. **Permissions** (İzinler) sekmesi:
   - `public_profile`: zaten eklidir (her zaman eklidir).
   - `email`: yanındaki **Add** (Ekle) düğmesine bas. Durumu "Ready for testing" olur.
   - Başka izin **ekleme** (arkadaş listesi, paylaşımlar vb. gerekmez).

Bu iki izin için **App Review** (Uygulama İncelemesi) ya da işletme doğrulaması gerekmez.

### 3.2 Giriş ayarları

Aynı sayfada **Settings** (Ayarlar) sekmesi (ya da sol menü → **Facebook Login → Settings**).
**Client OAuth settings** bölümünde şunları ayarla:

| Ayar | Değer |
|---|---|
| Client OAuth login (İstemci OAuth Girişi) | **Yes** (Açık) |
| Web OAuth login (Web OAuth Girişi) | **Yes** (Açık) |
| Enforce HTTPS (HTTPS'yi zorunlu kıl) | **Yes** |
| Force Web OAuth reauthentication | No |
| Embedded browser OAuth login (Gömülü tarayıcı girişi) | No |
| Use Strict Mode for redirect URIs (Sıkı mod) | **Yes** |
| Login from devices (Cihazdan giriş) | No |
| Login with the JavaScript SDK | No |

**Valid OAuth Redirect URIs** (Geçerli OAuth Yönlendirme URI'leri) kutusunu şimdilik boş bırak;
5. adımda dolduracağız. Sayfanın altındaki **Save changes** (Değişiklikleri kaydet).

---

## 4. Uygulama bilgileri (App settings → Basic)

Sol menü → **App settings** (Uygulama ayarları) → **Basic** (Temel). Şunları doldur:

| Alan | Değer |
|---|---|
| Display name | `LIDA` |
| App domains | `lida.media` |
| Contact email | 2. adımdaki e-posta |
| Privacy policy URL (Gizlilik politikası) | `https://lida.media/#privacy` |
| Terms of Service URL (Hizmet koşulları) | `https://lida.media/#terms` |
| User data deletion (Kullanıcı verisi silme) | açılır listeden **Data deletion instructions URL** (Veri silme talimatları URL'si) → `https://lida.media/#privacy` |
| App icon (1024 × 1024) | uygulama simgesi: `ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png` |
| Category (Kategori) | **Education** (Eğitim) |

**App Secret** (Uygulama Gizli Anahtarı) satırı da bu sayfada; **Show** (Göster) ile görünür.
Şimdilik dokunma, 5. adımda kullanacaksın.

### 4.1 iOS platformu

Aynı sayfanın en altında **+ Add platform** (Platform ekle) → **iOS** → **Next**:

| Alan | Değer |
|---|---|
| Bundle ID | `com.example.eng`; Apple kurulumunda (docs/APPLE_KURULUM.md) önek seçtiysen `ÖNEK.eng`'i de **ikinci satır** olarak ekle, ör. `com.salihboz.eng`. (LIDA'nın tarayıcıyla girişinde Facebook bu alanı denetlemez; mağaza için doldurulur, deneme sürümlerinin değişen kimliği sorun olmaz.) |
| iPhone Store ID | şimdilik boş (uygulama mağazaya çıkınca App Store kimliği girilir) |
| Single Sign On | **No** |

Sayfanın altındaki **Save changes**.

---

## 5. Firebase'de Facebook'u aç

1. <https://console.firebase.google.com> → **LIDA** projesi.
2. Sol menü → **Build** → **Authentication** → üstte **Sign-in method** (Oturum açma yöntemi).
3. **Add new provider** (Yeni sağlayıcı ekle) → **Facebook**.
4. **Enable** (Etkinleştir) anahtarını aç.
5. **App ID**: 2. adımdaki Uygulama Kimliği.
6. **App secret**: Facebook'ta **App settings → Basic → App Secret → Show** → Facebook şifreni
   sorar → çıkan anahtarı **Copy** ile kopyala → buraya yapıştır.
7. Kutunun altında **OAuth redirect URI** (OAuth yönlendirme URI'si) yazar:
   `https://<proje-adı>.firebaseapp.com/__/auth/handler`. Yanındaki kopyala simgesiyle kopyala,
   not al.
8. **Save** (Kaydet). Listede Facebook satırı **Enabled** görünmeli.
9. Facebook'a dön → **Facebook Login → Settings** → **Valid OAuth Redirect URIs** kutusuna 7.
   maddede kopyaladığın adresi yapıştır (Enter'a bas, kutucuk olarak eklenir) → **Save changes**.

> Firebase'de **Authentication → Settings → User account linking** "Create multiple accounts for
> each identity provider" (Her kimlik sağlayıcı için ayrı hesap) seçili olmalı (`docs/GIRIS.md`
> 2. adımda yapıldı). Böylece aynı e-postayla Google ve Facebook ile girmek çakışmaz.

---

## 6. GitHub'a Uygulama Kimliğini ekle

1. <https://github.com/salihboz02/eng/settings/secrets/actions> adresini aç.
2. **New repository secret**:
   - **Name**: `FACEBOOK_APP_ID`
   - **Secret**: yalnızca Uygulama Kimliği'nin rakamları (boşluk ya da tırnak yok).
3. **Add secret**.

App Secret buraya **konmaz**.

---

## 7. Telefonda dene (Geliştirme modunda)

Facebook uygulaması şu an **Development** (Geliştirme) modunda. Bu modda yalnızca uygulamada rolü
olanlar giriş yapabilir: sen (yönetici) ve eklediğin test kişileri. Önce kendin dene:

1. Bana "Facebook secret'ını ekledim" de. Ben bir derleme başlatırım (push); ~25 dakika sonra yeni
   Eng.ipa / LIDA-Test-ipa hazır olur, kurarsın. (Apple kurulumu bittiyse TestFlight sürümünde de
   olur.)
2. LIDA → Kişiselleştir → sağ üstte dişli → **Hesap** → **Facebook ile giriş yap**.
3. Safari penceresinde Facebook açılır → "LIDA olarak devam et" (Continue as …) → onayla.
4. Pencere kapanır ve Hesap bölümünde Facebook ile giriş yapıldığı görünür.
5. **Şimdi yedekle** → Firebase → Firestore → `users/<kimlik>` belgesi oluşmalı.
6. Firebase → Authentication → **Users** sekmesinde sağlayıcısı Facebook olan bir kullanıcı görünür.

### Çıkabilecek hatalar

- **"URL Blocked" / "URL engellendi" ya da "Invalid redirect_uri"**: Facebook, uygulamanın kullandığı
  `fb<UygulamaKimliği>://authorize/` dönüş adresini kabul etmedi. Bana ekran görüntüsünü at.
  Önce 3.2'deki **Web OAuth login**'in açık olduğuna bak. Sonra iki çözüm var; hangisini seçeceğimize birlikte karar veririz:
  1. Hızlısı: **Valid OAuth Redirect URIs** kutusuna `fb<UygulamaKimliği>://authorize/`'u da eklemek
     (ör. `fb1234567890123456://authorize/`). Küçük bir güvenlik ödünü var: başka bir uygulamanın
     LIDA adına giriş penceresi açmasını kolaylaştırır.
  2. Daha güvenlisi: lida.media'ya küçük bir yönlendirme sayfası koyup orayı kullanmak (kodu ben
     değiştiririm, sayfayı Cloudflare'e sen yüklersin).
- **"App not active" / "Uygulama aktif değil"**: Facebook'a, rolü olmayan bir hesapla giriyorsun.
  Ya kendi hesabınla dene ya da 8. adımla test kişisi ekle ya da 9. adımla Canlı moda al.
- **"Can't load URL: The domain of this URL isn't included in the app's domains"**: 4. adımda
  App domains'e `lida.media` yazılmamış ya da 5.9'daki Firebase adresi eklenmemiş.
- Facebook'ta "İptal"e basınca hiçbir şey olmaz; bu doğru davranış.
- Düğme hiç görünmüyorsa: 6. adımdaki secret eksik ya da yeni derleme kurulmadı.

---

## 8. (İsteğe bağlı) Test kişisi ekle

Canlıya almadan başkası da denesin istersen:

1. Sol menü → **App roles** (Uygulama rolleri) → **Roles**.
2. **Add People** (Kişi ekle) → **Testers** (Test kullanıcıları) → kişinin Facebook adı ya da
   kullanıcı adı → **Add**.
3. Kişi <https://developers.facebook.com/requests> sayfasından daveti kabul eder (geliştirici
   hesabı açması gerekebilir).

---

## 9. Herkese aç (Live / Canlı mod)

Uygulama mağazaya çıkmadan önce ya da herkesin Facebook ile girebilmesini istediğinde:

1. 4. adımdaki alanların hepsi dolu olmalı: gizlilik politikası, veri silme talimatları, simge,
   kategori.
2. Sol menü → **Publish** (Yayınla) ya da panelin üstündeki **App Mode: Development** anahtarı.
3. Facebook bir kontrol listesi gösterir (eksik alan varsa kırmızıyla); hepsi yeşilse
   **Publish** / **Switch Mode** → **Live**.
4. Facebook "Data Use Checkup" (Veri Kullanımı Kontrolü) isterse: `public_profile` ve `email`
   için "Uygulamada hesap oluşturma ve giriş için" seç, Facebook verisini başka yerle
   paylaşmadığını onayla. Bu kontrol yılda bir kez tekrar istenir; Facebook e-postayla haber verir.

Canlı mod için **App Review** ve **Business Verification** (işletme doğrulaması) gerekmez; yalnızca
`public_profile` ve `email` kullanıyoruz.

---

## 10. Mağaza öncesi hatırlatmalar

- Uygulama App Store'a çıkınca: Facebook → App settings → Basic → iOS → **iPhone Store ID**'ye App
  Store kimliğini yaz.
- Apple önekiyle (`ÖNEK.eng`) bundle ID'yi iOS platformuna eklemeyi unutma (4.1).
- App Store gizlilik etiketinde Facebook'tan gelen **ad** bilgisi de beyan edilir
  (`docs/MAGAZA.md`'de yapıldı).
- Kullanıcı LIDA'da hesabını silince Facebook ayarlarındaki "Uygulamalar ve web siteleri"
  listesinden de LIDA kaldırılır (kodda yapıldı).

---

## Kısa kontrol listesi

- [ ] 1. developers.facebook.com'da geliştirici hesabı
- [ ] 2. `LIDA` uygulaması oluşturuldu, App ID not alındı
- [ ] 3. İzinler: `public_profile` + `email`; Client OAuth ve Web OAuth açık, Strict Mode açık
- [ ] 4. Basic: alan adı, gizlilik ve koşullar adresleri, veri silme adresi, simge, kategori; iOS platformu (`com.example.eng` ve `ÖNEK.eng`)
- [ ] 5. Firebase'de Facebook etkin (App ID + App Secret); Firebase yönlendirme adresi Facebook'a eklendi
- [ ] 6. GitHub secret'ı `FACEBOOK_APP_ID`
- [ ] 7. Telefonda kendi hesabınla giriş ve yedekleme denendi
- [ ] 9. Canlı moda alındı (mağazadan önce)
