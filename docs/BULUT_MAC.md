# Bulutta Mac ile derleme, TestFlight ve App Store

Bilgisayarın Linux olduğu için Xcode'u **GitHub Actions**'ın macOS sunucuları
çalıştırır. Derlenen LIDA **TestFlight**'a yüklenir; sen iPhone'daki TestFlight
uygulamasından kurup denersin, hazır olunca aynı derlemeyi **App Store incelemesine**
gönderirsin. Kendi bilgisayarına Mac kurman gerekmez.

```
Linux'ta kod yaz → git push → GitHub'daki Mac derler → TestFlight → (deneme) → İncelemeye gönder → App Store
```

Klasör, Xcode hedefleri (Eng, EngWidget), paket kimliği (`ÖNEK.eng`) ve `Eng.ipa` adı eski
kaldı; kullanıcının gördüğü ad her yerde **LIDA**. Paket kimliğini değiştirme: App Store'a bir
kez çıkan uygulamanın kimliği değişmez.

## Neye ihtiyacın var

| Ne | Ücret | Neden |
|---|---|---|
| GitHub hesabı | Ücretsiz | Kod burada durur, Mac sunucusu burada çalışır |
| Apple Developer Program | 99 $/yıl | İmzalama, TestFlight ve App Store için şart |
| iPhone'da TestFlight uygulaması | Ücretsiz | Derlemeyi telefona kurmak için |

**GitHub dakikaları:** Depo **public** ise macOS dakikaları ücretsiz ve sınırsız.
**Private** ise ücretsiz pakette ayda yaklaşık 193 macOS dakikası var (ayrıntı: `docs/GUVENLIK.md` §5).

---

## 1. Apple Developer hesabı (bir kez)

1. <https://developer.apple.com/programs/enroll/> → Apple ID ile kaydol, 99 $ öde.
   Onay birkaç saat – 2 gün sürebilir.
2. Onaylanınca <https://developer.apple.com/account> → **Membership details** →
   **Team ID**'yi not al (10 karakter, örn. `AB12CD34EF`).

## 2. Kimlikleri ve yetenekleri oluştur (bir kez)

Kendine özel bir **önek** seç, örneğin `com.adinsoyadin` (küçük harf, Türkçe
karakter yok). Aşağıda bu `ÖNEK` diye geçiyor.

<https://developer.apple.com/account/resources/identifiers/list> adresinde:

1. **+** → **App Groups** → Identifier: `group.ÖNEK.eng` (uygulama ile widget ayarları buradan paylaşır).
2. **+** → **App IDs** → App → Bundle ID (Explicit): `ÖNEK.eng` (uygulama). Capabilities'te:
   - **App Groups** → Kaydet → tekrar aç → App Groups → **Configure** → `group.ÖNEK.eng`'i seç.
   - **Sign in with Apple** (Ayarlar → Hesap'taki "Apple ile giriş"; bkz. `docs/GIRIS.md`).
   - **In-App Purchase** (Premium abonelikleri; çoğu hesapta kendiliğinden işaretlidir, değilse işaretle).
3. **+** → **App IDs** → App → Bundle ID (Explicit): `ÖNEK.eng.widget` (widget eklentisi).
   Capabilities'te yalnızca **App Groups**, aynı `group.ÖNEK.eng` seçili. Widget Premium'u
   App Store'dan okur ama bunun için ayrı bir yetenek gerekmez.

Kimlikler ve grup birebir `BUNDLE_PREFIX` ile uyuşmalı; uyuşmazsa imzalama "No profiles for …" der.

## 3. App Store Connect: sözleşme, banka, vergi (bir kez)

Abonelik satabilmek için App Store Connect → **Business** (eski adıyla Agreements, Tax, and Banking):

1. **Paid Apps** (ücretli uygulamalar) sözleşmesini kabul et. Bu olmadan abonelikler sandbox'ta
   bile yüklenmeyebilir ve inceleme ödeme ekranını boş görür.
2. **Banka hesabı** ekle (IBAN; ödemeler buraya gelir).
3. **Vergi formları**: ABD vergi formu (bireysel geliştirici için W-8BEN) ve istenirse yerel vergi bilgileri.
4. Durum "Active" olana kadar bekle (birkaç saat – birkaç gün).

## 4. App Store Connect'te uygulama kaydı (bir kez)

1. <https://appstoreconnect.apple.com/apps> → **+** → **New App**
2. Platform: iOS · Name: `LIDA` (alınmışsa `LIDA: Learn It Daily` gibi; mağaza adı
   `docs/MAGAZA.md`'de) · Primary language: Turkish · Bundle ID: `ÖNEK.eng` · SKU: `lida`
3. Kaydet.
4. Abonelikleri aç: uygulama → **Monetization → Subscriptions** → abonelik grubu ve iki ürün
   (`lida.premium.yearly`, `lida.premium.monthly`). Adımlar ve fiyatlar `docs/PREMIUM.md`'de.
5. **Billing Grace Period** (fatura ek süresi): Subscriptions sayfasında **Billing Grace Period**
   → aç, süre 16 gün önerilir, "All renewals". Kartı reddedilen abone bu sürede Premium'u kaybetmez;
   uygulama ek süredeki aboneleri zaten Premium sayar (`docs/GUVENLIK.md` A-4).
6. **App Privacy** (gizlilik etiketleri) ve mağaza metinleri: `docs/MAGAZA.md`.

## 5. App Store Connect API anahtarı (bir kez)

1. App Store Connect → **Users and Access** → **Integrations** →
   **App Store Connect API** → Team Keys → **+**
2. Name: `github`, Access: önce **App Manager**'ı dene; otomatik imzalama sertifika
   oluşturamazsa **Admin** gerekir (`docs/GUVENLIK.md` §4) → Generate
3. Şunları not al:
   - **Issuer ID** (sayfanın üstünde, UUID biçiminde)
   - **Key ID** (10 karakter)
   - **.p8 dosyasını indir** — yalnızca bir kez indirilebilir; yalnızca GitHub secret'ı olarak sakla.

## 6. GitHub deposu ve secret'lar (bir kez)

1. <https://github.com/new> → isim `eng` → Private veya Public → Create.
2. Linux'ta proje klasöründe:
   ```bash
   cd ~/eng
   git add -A && git commit -m "İlk sürüm"
   git branch -M main
   git remote add origin https://github.com/KULLANICI_ADIN/eng.git
   git push -u origin main
   ```
3. GitHub'da depo → **Settings** → **Secrets and variables** → **Actions** →
   **New repository secret** ile şunları ekle:

| Secret adı | Değer |
|---|---|
| `APPLE_TEAM_ID` | 1. adımdaki Team ID |
| `BUNDLE_PREFIX` | Seçtiğin önek, örn. `com.adinsoyadin` |
| `ASC_KEY_ID` | API Key ID |
| `ASC_ISSUER_ID` | Issuer ID |
| `ASC_KEY_P8` | .p8 dosyasının **tüm içeriği** (`-----BEGIN PRIVATE KEY-----` dahil) |
| `FIREBASE_PLIST_B64` | `GoogleService-Info.plist`'in base64 hâli (isteğe bağlı; yoksa giriş kapalı derlenir, bkz. `docs/GIRIS.md`) |

## 7. Derle ve TestFlight'tan dene

- Her `git push`'ta GitHub kodu imzasız derleyip **hata var mı** diye kontrol eder
  (depo → **Actions** sekmesi).
- TestFlight'a göndermek için: **Actions** → **iOS** → **Run workflow** →
  "TestFlight'a yükle" işaretli → Run (yalnızca `main` dalından).
- ~10–15 dk sonra Apple e-postayla "build işlendi" der. App Store Connect →
  uygulaman → **TestFlight** → **Internal Testing** → grup oluştur → kendini ekle.
  (Şifreleme sorusu Info.plist'teki `ITSAppUsesNonExemptEncryption = false` ile cevaplı.)
- iPhone'da **TestFlight** uygulamasını aç → **LIDA** → Yükle.
- Satın almayı dene: TestFlight'ta abonelikler sandbox'ta, ücretsiz çalışır ve hızlı yenilenir.
  Satın al → iptal et → süre dolsun → geri yükle akışını ve widget'ın kilitlenmesini kontrol et.

Sonraki güncellemelerde: push → Run workflow → TestFlight'tan güncelle.

## 8. App Store incelemesine gönder

1. App Store Connect → uygulaman → **App Store** sekmesi → **iOS App 1.0** (ya da **+** ile yeni sürüm).
2. Metinler, anahtar kelimeler, ekran görüntüleri, destek ve gizlilik adresleri: `docs/MAGAZA.md`.
3. **Build** bölümünde **+** → TestFlight'ta denediğin derlemeyi seç.
4. **In-App Purchases and Subscriptions** bölümünde iki aboneliği bu sürüme ekle (ilk sürümde
   abonelikler uygulamayla birlikte incelenir; eklenmezse onaylanmazlar).
5. **App Review Information**: inceleme notu `docs/MAGAZA.md`'de. Giriş isteğe bağlı olduğu için
   demo hesap gerekmez.
6. **Add for Review** → **Submit for Review** (İncelemeye gönder). İnceleme genelde 1–2 gün sürer.
7. Onaylanınca "Manually release" seçtiysen **Release This Version** ile yayınla.

Reddedilirse App Store Connect'teki mesajı (Resolution Center) bana yapıştır, birlikte düzeltiriz.

---

## Sorun çıkarsa
- Actions'taki kırmızı adımın logunu bana yapıştır, birlikte düzeltiriz.
- "No profiles for ..." hatası: 2. adımdaki Bundle ID'ler ve App Group birebir
  `BUNDLE_PREFIX` ile uyuşmalı; uygulamanın App ID'sinde Sign in with Apple açık olmalı.
- Ödeme ekranında ürün görünmüyor: Paid Apps sözleşmesi "Active" mi, ürün kimlikleri
  `lida.premium.yearly` / `lida.premium.monthly` mi, ürünlerin durumu "Ready to Submit" mi?
- TestFlight build'leri 90 gün geçerlidir; süresi dolunca yeniden Run workflow.

## Alternatif (99 $ ödemeden)
Ücretsiz Apple ID ile de olur ama zahmetli: imzasız `.ipa`'yı **SideStore/AltStore/iloader**
ile yüklersin ve uygulama **her 7 günde bir** yenilenmeli. Adımlar: `docs/TELEFONDA_DENE.md`.
