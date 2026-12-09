# Apple tarafı: adım adım kurulum

Bu dosya, ücretli Apple Developer hesabın açıldıktan sonra LIDA'yı **TestFlight**'ta denemek ve
sonra **App Store**'a göndermek için yapacağın her şeyi sırayla anlatır. Bu adımlar bitince:

- Premium satın alma telefonda gerçekten çalışır (TestFlight'ta para çekilmez),
- **Apple ile giriş** düğmesi görünür ve çalışır,
- uygulamayı TestFlight'tan kurup güncelleyebilirsin.

Sayfalar çoğunlukla İngilizce açılır; aşağıda düğme adlarını sayfada gördüğün gibi **İngilizce**
yazdım, parantez içinde Türkçesi var. Türkçe açılırsa parantezdekine bak.

> **Güvenlik kuralı:** Şifreni, kart ve banka bilgini, `.p8` dosyasının içeriğini ve Apple'ın
> sana verdiği gizli anahtarları **bana (sohbete) yazma**. Bunlar yalnızca Apple'ın kendi
> sayfalarına ve GitHub secret'larına girer.

Toplam süre: senin işin ~1–2 saat; Apple'ın onayları (sözleşme, banka) birkaç saat – birkaç gün.
3. adımı (sözleşme, banka, vergi) **erken başlat**, çünkü en uzun bekleyen o.

---

## 0. Başlamadan önce not alacağın şeyler

Bir metin dosyası aç (bilgisayarında, depoya **koyma**) ve şu başlıkları yaz; adımlarda doldur:

```
Team ID        : ..........   (10 karakter, 1. adım)
Önek           : ..........   (ör. com.salihboz, 2. adım)
Issuer ID      : ..........   (UUID, 5. adım)
Key ID         : ..........   (10 karakter, 5. adım)
.p8 dosyası    : nerede durduğu (5. adım)
Apple ile giriş anahtarının Key ID'si : .......... (7. adım)
```

---

## 1. Team ID'yi bul

1. <https://developer.apple.com/account> adresine Apple ID'nle gir.
2. Sayfayı aşağı kaydır → **Membership details** (Üyelik ayrıntıları) kutusu.
3. **Team ID** satırındaki 10 karakterlik kodu (ör. `AB12CD34EF`) not al.
4. Aynı kutuda **Entity type** "Individual" (Bireysel) görünmeli. Mağazada satıcı adı olarak
   adın soyadın görünür; bu normal.

---

## 2. Kimlikleri (Identifiers) oluştur

### 2.1 Önek seç

Kendine ait bir önek seç: küçük harf, Türkçe karakter yok, boşluk yok. Öneri: `com.salihboz`.
Aşağıda bu **ÖNEK** diye geçiyor. Bir kez seçtikten sonra **değiştirme**: mağazadaki uygulama
bu kimliğe bağlanır.

### 2.2 App Group (uygulama ile widget'ın ortak kutusu)

1. <https://developer.apple.com/account/resources/identifiers/list> adresini aç.
2. Sol üstteki **Identifiers** başlığının yanındaki mavi **+** düğmesine bas.
3. Listeden **App Groups**'u seç → **Continue**.
4. **Description**: `LIDA Group`
5. **Identifier**: `group.ÖNEK.eng` (ör. `group.com.salihboz.eng`) → **Continue** → **Register**.

### 2.3 Uygulamanın kimliği (App ID)

1. Yine **+** → **App IDs** → **Continue** → tür olarak **App** → **Continue**.
2. **Description**: `LIDA`
3. **Bundle ID**: **Explicit** seçili olsun, kutuya `ÖNEK.eng` yaz (ör. `com.salihboz.eng`).
4. Aşağıdaki **Capabilities** (Yetenekler) listesinde şunları işaretle:
   - **App Groups**
   - **Sign In with Apple** (yanında "Edit" çıkarsa dokunma; varsayılan "Enable as a primary App ID" doğru)
   - **In-App Purchase** (çoğunlukla zaten işaretli ve gri; öyleyse dokunma)
   - **Push Notifications** işaretleme; gerekmez.
5. **Continue** → **Register**.
6. Listede `LIDA` satırına tekrar tıkla → **App Groups** satırının yanındaki **Configure** (ya da
   **Edit**) → `group.ÖNEK.eng`'i işaretle → **Continue** → sağ üstteki **Save** → çıkan uyarıda
   **Confirm**.

### 2.4 Widget'ın kimliği

1. **+** → **App IDs** → **App** → **Continue**.
2. **Description**: `LIDA Widget`
3. **Bundle ID** (Explicit): `ÖNEK.eng.widget` (ör. `com.salihboz.eng.widget`)
4. Capabilities'te **yalnızca App Groups**'u işaretle → **Continue** → **Register**.
5. Listede `LIDA Widget`'a tıkla → App Groups → **Configure** → aynı `group.ÖNEK.eng` → **Continue**
   → **Save** → **Confirm**.

> Sertifika ve "profile" oluşturma: **yapma**. GitHub'daki derleme bunları API anahtarıyla
> (5. adım) kendisi oluşturur.

**Kontrol:** Identifiers listesinde üç satır olmalı: `group.ÖNEK.eng` (App Groups filtresinde),
`ÖNEK.eng` ve `ÖNEK.eng.widget`. Yazımlar birebir aynı olmalı; tek harf farkı derlemeyi
"No profiles for …" hatasıyla durdurur.

---

## 3. App Store Connect: sözleşme, banka, vergi (erken başlat)

Bu olmadan abonelikler TestFlight'ta bile **yüklenmez**; ödeme ekranında fiyat çıkmaz.

1. <https://appstoreconnect.apple.com> → aynı Apple ID ile gir.
2. Ana sayfada **Business** (İş) simgesi (eski adı "Agreements, Tax, and Banking").
3. **Agreements** bölümünde **Paid Apps** (Ücretli Uygulamalar) satırı → **View and Agree to Terms**
   → okuyup kabul et. (Free Apps sözleşmesi zaten kabul edilmiş olur.)
4. **Bank Accounts** → **Add** (+):
   - Ülke: Türkiye, para birimi: TRY (ya da USD/EUR hesabın varsa onu).
   - IBAN ve banka bilgilerini **sen** gir. Hesap sahibinin adı, Apple hesabındaki adınla
     aynı olmalı.
   - Vergi istisnası (20/B) kullanacaksan önce bankada bu iş için ayrı hesap açtırıp onun
     IBAN'ını gir (`docs/PREMIUM.md` sonundaki vergi notu; bir mali müşavire danış).
5. **Tax Forms** → **U.S. Form W-8BEN** → doldur:
   - "Are you a U.S. citizen?" → No.
   - Ülke: Turkey. Türkiye–ABD vergi anlaşması maddesi sorulursa: Article 12, oran %10 (Apple'ın
     formu bunu önerir; emin değilsen müşavire sor).
   - İsim, adres ve imza (adını yazarak) senin.
6. Bitince Agreements satırında durum **Pending** → birkaç saat/gün sonra **Active** olur.
   Active olmadan 4.3–4.6'yı yine de yapabilirsin; yalnızca satın alma o zamana kadar çalışmaz.

İsteğe bağlı ama önerilir: **Small Business Program** —
<https://developer.apple.com/app-store/small-business-program/> → **Enroll**. Apple'ın payı %30
yerine %15 olur. Sözleşme Active olduktan sonra başvurabilirsin.

---

## 4. App Store Connect'te uygulamayı kaydet ve abonelikleri aç

### 4.1 Uygulama kaydı

1. App Store Connect → **Apps** (Uygulamalar) → sol üstte mavi **+** → **New App**.
2. Doldur:
   - **Platforms**: iOS
   - **Name**: `LIDA: Kelime Öğren` (alınmışsa `docs/MAGAZA.md`'deki diğer adlardan birini dene;
     ad sonra değiştirilebilir)
   - **Primary Language**: Turkish
   - **Bundle ID**: listeden `LIDA - ÖNEK.eng`'i seç (2.3'te oluşturduğun). Listede yoksa birkaç
     dakika bekle, sayfayı yenile.
   - **SKU**: `lida`
   - **User Access**: Full Access
3. **Create**.

### 4.2 Abonelik grubu

1. Uygulamanın sayfasında sol menü → **Monetization** (Para Kazanma) → **Subscriptions**
   (Abonelikler).
2. **Subscription Groups** yanında **Create** (+) → **Reference Name**: `LIDA Premium` → **Create**.

### 4.3 Yıllık abonelik

1. Grubun içinde **Subscriptions** yanındaki **Create** (+).
2. **Reference Name**: `Yıllık` · **Product ID**: `lida.premium.yearly` (birebir böyle; kod bunu arar)
   → **Create**.
3. Açılan sayfada:
   - **Subscription Duration**: 1 Year.
   - **Subscription Prices** → **Add Subscription Price** → ülke olarak **Turkey**'yi seç →
     fiyat listesinden **359,99 TL**'yi (yoksa ona en yakını) seç → **Next** → diğer ülkeler
     için Apple'ın önerdiği fiyatları olduğu gibi bırak → **Next** → **Confirm**.
   - **Introductory Offers** (Tanıtım teklifleri) → **Set Up Introductory Offer** → bütün ülkeler →
     başlangıç tarihi bugün, bitiş yok → tür **Free** (Ücretsiz) → süre **1 Week** → **Confirm**.
   - **App Store Localization** (Yerelleştirme) → **Add Localization**: önce Türkçe:
     görünen ad `LIDA Premium · Yıllık`, açıklama `Tüm kategoriler, temalar, sınırsız pratik`.
     Diğer 7 dil için `docs/PREMIUM.md` 3.5'teki tablodaki metinleri aynı şekilde ekle.
   - **Review Information** → **Screenshot**: ödeme ekranının bir ekran görüntüsü (TestFlight'tan
     kurunca alırsın; şimdilik boş kalabilir, incelemeye göndermeden önce eklenir).
   - Sağ üstte **Save**.

### 4.4 Aylık abonelik

Aynı grupta tekrar **Create** (+):
- **Reference Name**: `Aylık` · **Product ID**: `lida.premium.monthly`
- Süre **1 Month**, Türkiye fiyatı **59,99 TL**.
- **Tanıtım teklifi ekleme** (deneme yalnızca yıllıkta).
- Yerelleştirmeler: `LIDA Premium · Aylık` ve tablodaki diğer diller → **Save**.

### 4.5 Grubun görünen adı

Abonelik grubu sayfasında **App Store Localization** → **Add**: her dilde görünen ad
`LIDA Premium` (Türkçe, İngilizce, İspanyolca, Almanca, Fransızca, İtalyanca, Japonca, Korece).

### 4.6 Fatura ek süresi (Billing Grace Period)

**Subscriptions** sayfasında **Billing Grace Period** → **Turn On** → süre **16 days** →
**All Renewals** → **Confirm**.

**Kontrol:** iki ürünün durumu **Missing Metadata** ya da **Ready to Submit** görünür. TestFlight'ta
denemek için "Ready to Submit" olması **gerekmez**; sözleşmenin Active olması yeter.

---

## 5. App Store Connect API anahtarı (GitHub'ın Apple'a bağlanması için)

1. App Store Connect → **Users and Access** (Kullanıcılar ve Erişim) → üstte **Integrations** sekmesi
   → solda **App Store Connect API** → **Team Keys**.
2. İlk kez açıyorsan **Request Access** çıkar → kabul et (hemen açılır).
3. **Generate API Key** (ya da **+**):
   - **Name**: `github`
   - **Access**: **App Manager**. (İlk TestFlight derlemesi "sertifika oluşturulamadı" hatası
     verirse bu anahtarı silip **Admin** ile yenisini oluşturursun.)
   → **Generate**.
4. Sayfanın üstündeki **Issuer ID**'yi (uzun UUID, `69a6de…` gibi) **Copy** ile kopyala, not al.
5. Yeni satırdaki **Key ID**'yi not al.
6. Satırdaki **Download** ile `AuthKey_<KEY_ID>.p8` dosyasını indir. **Yalnızca bir kez**
   indirilebilir. Güvenli bir yerde sakla, kimseye gönderme.

---

## 6. GitHub secret'ları

1. <https://github.com/salihboz02/eng/settings/secrets/actions> adresini aç
   (Settings → Secrets and variables → Actions).
2. Her biri için **New repository secret** → **Name** ve **Secret** → **Add secret**:

| Name | Secret (değer) |
|---|---|
| `APPLE_TEAM_ID` | 1. adımdaki Team ID |
| `BUNDLE_PREFIX` | Önek, ör. `com.salihboz` (sonuna `.eng` **ekleme**) |
| `ASC_KEY_ID` | 5. adımdaki Key ID |
| `ASC_ISSUER_ID` | 5. adımdaki Issuer ID |
| `ASC_KEY_P8` | `.p8` dosyasının **tüm içeriği** |

`.p8` içeriğini ekrana basmadan panoya almak için (Linux):

```bash
xclip -selection clipboard < ~/İndirilenler/AuthKey_<KEY_ID>.p8
```

Sonra secret kutusuna yapıştır. İçerik `-----BEGIN PRIVATE KEY-----` ile başlayıp
`-----END PRIVATE KEY-----` ile bitmeli; ikisi de dahil.

`FIREBASE_PLIST_B64` zaten var; **değiştirme**.

**Kontrol:** Secrets listesinde bu beş ad + `FIREBASE_PLIST_B64` (ve Facebook'u kurduysan
`FACEBOOK_APP_ID`) görünür. Değerler bir daha gösterilmez; bu normal.

---

## 7. Apple ile giriş: hesap silmede yetkiyi geri alma

App Store, "Apple ile giriş yapan kullanıcı hesabını silince Apple yetkisi de geri alınsın" ister.
Bunun için Firebase'e bir anahtar verilir.

1. <https://developer.apple.com/account/resources/authkeys/list> → **Keys** yanındaki **+**.
2. **Key Name**: `LIDA Sign in with Apple`.
3. **Sign in with Apple**'ı işaretle → yanındaki **Configure** → **Primary App ID** olarak
   `LIDA (ÖNEK.eng)`'i seç → **Save**.
4. **Continue** → **Register** → **Download** ile `.p8` dosyasını indir (yine **bir kez**).
   **Key ID**'yi not al.
5. <https://console.firebase.google.com> → LIDA projesi → **Authentication** → **Sign-in method**
   (Oturum açma yöntemi) → **Apple** satırındaki kalem:
   - **Enable** açık olsun.
   - **Services ID**: paket kimliği (`ÖNEK.eng`, ör. `com.salihboz02.eng`). Firebase OAuth bölümü doluyken bunu boş bırakmaya izin vermiyor; yerel uygulamanın yetki kodu da bu kimlikle geri alınır.
   - **OAuth code flow configuration** bölümü:
     - **Apple team ID**: 1. adımdaki Team ID
     - **Key ID**: bu adımdaki Key ID
     - **Private key**: indirdiğin `.p8` dosyasının tüm içeriği (yukarıdaki `xclip` komutuyla
       panoya alıp yapıştır)
   - **Save**.

---

## 8. Firebase'e yeni paket kimliğini tanıt

1. Firebase → ⚙️ **Project settings** (Proje ayarları) → **General** → aşağıda **Your apps**.
2. **Add app** → iOS simgesi.
3. **Apple bundle ID**: `ÖNEK.eng` · **App nickname**: `LIDA App Store` → **Register app**.
4. Sonraki adımlarda plist dosyasını indirmen **gerekmez** (GitHub'daki mevcut ayar yeterli);
   "Next" ile geç, SDK adımlarını atla → **Continue to console**.

---

## 9. İlk TestFlight derlemesi

1. Bana "secret'ları ekledim" de; ben gerekirse son kodu gönderirim (push).
2. Sonra <https://github.com/salihboz02/eng/actions> → soldan **iOS** → sağda **Run workflow** →
   dal `main` → **TestFlight'a yükle** kutusunu işaretle → yeşil **Run workflow**.
   (İstersen bu tetiklemeyi ben de söyleyerek yaptırırım; düğmeye sen basarsın.)
3. ~20–30 dakika sürer. Yeşil tik gelirse yükleme tamam. Kırmızı çarpı gelirse bana söyle,
   logdan düzeltirim. En sık hatalar:
   - "No profiles for 'ÖNEK.eng'" → 2. adımdaki kimliklerden birinin yazımı `BUNDLE_PREFIX` ile
     uyuşmuyor ya da App Group seçilmemiş.
   - "Cloud signing permission error" / sertifika oluşturulamadı → 5. adımdaki anahtarı **Admin**
     erişimiyle yeniden oluştur, `ASC_KEY_ID` ve `ASC_KEY_P8`'i güncelle.
   - "Invalid Pre-Release Train" ya da "bundle version must be higher" → bana söyle, sürüm
     numarasını ben artırırım.
4. Yüklemeden ~10–15 dakika sonra Apple "The following build has completed processing" diye
   e-posta atar.

---

## 10. TestFlight'a kendini ekle ve telefona kur

1. App Store Connect → **Apps** → LIDA → üstte **TestFlight** sekmesi.
2. Derleme listede görünür. Yanında sarı **Missing Compliance** varsa → **Manage** → "None of the
   algorithms mentioned above" → **Save**. (Normalde Info.plist bunu cevapladığı için çıkmaz.)
3. Sol menüde **Internal Testing** yanındaki **+** → grup adı `Ben` → **Create**.
4. Grubun içinde **Testers** yanındaki **+** → kendi adını işaretle → **Add**.
5. Gruba derlemeyi ekle: **Builds** → **+** → son derlemeyi seç → **Add**.
6. iPhone'da App Store'dan **TestFlight** uygulamasını kur (Apple'ın resmî uygulaması), aç.
   Gelen davet e-postasındaki **View in TestFlight** bağlantısına dokun ya da TestFlight'ta LIDA
   görünür → **Install** (Yükle).

> Telefonda zaten "LIDA" (iloader ile kurulmuş deneme sürümü) var. TestFlight sürümünün paket
> kimliği farklı (`ÖNEK.eng`), yani **yan yana** iki LIDA görebilirsin. Karışmasın diye
> denemeye başlamadan eski deneme LIDA'sını silebilirsin (LIDA Test kalabilir). Verilerin ayrı
> tutulur; birinden diğerine geçmez.

---

## 11. Satın almayı ve Apple ile girişi dene

TestFlight'ta satın alma **sandbox**'tadır: kendi Apple ID'nle "satın alırsın" ama **para
çekilmez**. Abonelikler hızlandırılmış yenilenir (yıllık ≈ 1 saat, aylık ≈ 5 dakika; yaklaşık
12 yenilemeden sonra kendiliğinden biter).

Sırayla dene (ben de seninle bakarım):

1. **Ödeme ekranı:** iki planın fiyatı TL olarak görünüyor mu? Yıllıkta "1 hafta ücretsiz"
   yazıyor mu? (Fiyat çıkmıyorsa: 3. adımdaki sözleşme henüz Active değil ya da ürün kimliği
   yanlış.)
2. **Yıllık satın al** → Apple penceresinde "[Sandbox]" ya da "TestFlight" ibaresi çıkar → onayla.
   Premium açıldı mı (kilitli temalar açık, orta widget kullanılabilir)?
3. **Giriş daveti:** satın almadan hemen sonra "Giriş yap" penceresi çıkmalı.
4. **Apple ile giriş:** Ayarlar → Hesap → **Apple ile giriş yap** → Face ID → giriş oldu mu?
   "E-postamı gizle" seçeneğini istediğin gibi seç.
5. **Şimdi yedekle** → Firebase → Firestore → `users/<kimlik>` belgesi oluştu mu?
6. **Aboneliği iptal et:** iPhone Ayarlar → üstte adın → **Abonelikler** → LIDA Premium →
   **Aboneliği İptal Et**. Süre dolunca (≈1 saat) uygulama ücretsize dönüyor mu, widget
   kilitleniyor mu?
7. **Geri yükle:** Uygulamayı silip TestFlight'tan yeniden kur → ödeme ekranı → **Satın alımları
   geri yükle** → (abonelik hâlâ sürüyorsa) Premium geri geldi mi?
8. **Hesabı sil:** Ayarlar → Hesap → **Hesabı sil** → Apple yeniden Face ID ister → hesap ve
   Firestore belgesi silindi mi? (iPhone Ayarlar → adın → **Oturum Açma ve Güvenlik** (iOS 17'de **Parola ve Güvenlik**) → **Apple ile giriş** listesinden LIDA
   kalkmış olmalı; 7. adım bunu sağlar.)

Bir şey beklenenden farklıysa ekran görüntüsünü bana at ya da ne gördüğünü yaz.

---

## 12. Mağazaya göndermeden önce (sonra yapılacak)

Bunlar TestFlight denemesi için gerekmez; App Store incelemesine göndermeden önce yapılır:

- **API anahtarını kısıtla:** `docs/GIRIS.md` 7.3 (Google Cloud Console'da iOS anahtarını
  `ÖNEK.eng` paketine ve üç API'ye kısıtla).
- **App Privacy** (Uygulama Gizliliği) etiketleri: `docs/MAGAZA.md` → "Uygulama gizliliği".
- **Mağaza sayfası:** ad, alt başlık, açıklama, anahtar kelimeler, ekran görüntüleri
  (`docs/MAGAZA.md`), gizlilik politikası adresi `https://lida.media/#privacy`.
- İlk sürümde iki aboneliği **aynı sürüme ekle** (sürüm sayfası → In-App Purchases and
  Subscriptions) ve her aboneliğe ödeme ekranı görüntüsünü yükle.
- `docs/GUVENLIK.md` §4'teki ertelenen maddeler.
- Gönderme adımları: `docs/BULUT_MAC.md` 8. bölüm.

---

## Kısa kontrol listesi

- [ ] 1. Team ID not alındı
- [ ] 2. App Group + `ÖNEK.eng` (App Groups, Sign In with Apple, In-App Purchase) + `ÖNEK.eng.widget` (App Groups)
- [ ] 3. Paid Apps sözleşmesi, banka, W-8BEN → Active
- [ ] 4. Uygulama kaydı, `LIDA Premium` grubu, `lida.premium.yearly` (1 hafta deneme), `lida.premium.monthly`, yerelleştirmeler, ek süre
- [ ] 5. API anahtarı: Issuer ID, Key ID, .p8
- [ ] 6. GitHub secret'ları: `APPLE_TEAM_ID`, `BUNDLE_PREFIX`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`
- [ ] 7. Apple ile giriş anahtarı Firebase'e girildi
- [ ] 8. Firebase'e `ÖNEK.eng` iOS uygulaması eklendi
- [ ] 9. TestFlight derlemesi yeşil
- [ ] 10. TestFlight'tan kuruldu
- [ ] 11. Satın alma, geri yükleme, Apple ile giriş, hesap silme denendi
