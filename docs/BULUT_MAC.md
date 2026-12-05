# Bulutta Mac ile derleme ve iPhone'a yükleme

Bilgisayarın Linux olduğu için Xcode'u **GitHub Actions**'ın macOS sunucuları
çalıştıracak. Derlenen uygulama **TestFlight**'a yüklenir, sen de iPhone'daki
TestFlight uygulamasından kurarsın. Kendi bilgisayarına Mac kurman gerekmez.

```
Linux'ta kod yaz → git push → GitHub'daki Mac derler → TestFlight → iPhone
```

## Neye ihtiyacın var

| Ne | Ücret | Neden |
|---|---|---|
| GitHub hesabı | Ücretsiz | Kod burada durur, Mac sunucusu burada çalışır |
| Apple Developer Program | 99 $/yıl | Uygulamayı imzalamak ve TestFlight için şart |
| iPhone'da TestFlight uygulaması | Ücretsiz | Uygulamayı telefona kurmak için |

**GitHub dakikaları:** Depo **public** ise macOS dakikaları ücretsiz ve sınırsız.
**Private** ise ücretsiz pakette ayda 2000 dakika var ama macOS 10 kat sayılır,
yani yaklaşık 200 dakika (bir derleme ~8–12 dk → ayda ~15–20 derleme).

---

## 1. Apple Developer hesabı (bir kez)

1. <https://developer.apple.com/programs/enroll/> → Apple ID ile kaydol, 99 $ öde.
   Onay birkaç saat – 2 gün sürebilir.
2. Onaylanınca <https://developer.apple.com/account> → **Membership details** →
   **Team ID**'yi not al (10 karakter, örn. `AB12CD34EF`).

## 2. Kimlikleri oluştur (bir kez)

Kendine özel bir **önek** seç, örneğin `com.adinsoyadin` (küçük harf, Türkçe
karakter yok). Aşağıda bu `ÖNEK` diye geçiyor.

<https://developer.apple.com/account/resources/identifiers/list> adresinde:

1. **+** → **App Groups** → Identifier: `group.ÖNEK.eng`
2. **+** → **App IDs** → App → Bundle ID (Explicit): `ÖNEK.eng`
   → Capabilities'te **App Groups**'u işaretle → Kaydet → tekrar aç →
   App Groups → **Configure** → `group.ÖNEK.eng`'i seç.
3. Aynısını widget için yap: Bundle ID `ÖNEK.eng.widget`, App Groups açık,
   aynı grup seçili.

## 3. App Store Connect'te uygulama kaydı (bir kez)

1. <https://appstoreconnect.apple.com/apps> → **+** → **New App**
2. Platform: iOS · Name: `eng` (alınmışsa `eng kelime` gibi bir şey) ·
   Primary language: Turkish · Bundle ID: `ÖNEK.eng` · SKU: `eng`
3. Kaydet. (Mağazada yayınlamıyoruz; bu kayıt TestFlight için gerekli.)

## 4. App Store Connect API anahtarı (bir kez)

1. App Store Connect → **Users and Access** → **Integrations** →
   **App Store Connect API** → Team Keys → **+**
2. Name: `github`, Access: **Admin** (imza sertifikasını otomatik oluşturabilmesi için) → Generate
3. Şunları not al:
   - **Issuer ID** (sayfanın üstünde, UUID biçiminde)
   - **Key ID** (10 karakter)
   - **.p8 dosyasını indir** — sadece bir kez indirilebilir, sakla.

## 5. GitHub deposu ve secret'lar (bir kez)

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
   **New repository secret** ile şu 5 tanesini ekle:

| Secret adı | Değer |
|---|---|
| `APPLE_TEAM_ID` | 1. adımdaki Team ID |
| `BUNDLE_PREFIX` | Seçtiğin önek, örn. `com.adinsoyadin` |
| `ASC_KEY_ID` | API Key ID |
| `ASC_ISSUER_ID` | Issuer ID |
| `ASC_KEY_P8` | .p8 dosyasının **tüm içeriği** (`-----BEGIN PRIVATE KEY-----` dahil) |

## 6. Derle ve telefona kur

- Her `git push`'ta GitHub kodu imzasız derleyip **hata var mı** diye kontrol eder
  (depo → **Actions** sekmesi).
- Telefona göndermek için: **Actions** → **iOS** → **Run workflow** →
  "TestFlight'a yükle" işaretli → Run.
- ~10–15 dk sonra Apple e-postayla "build işlendi" der. App Store Connect →
  uygulaman → **TestFlight** → **Internal Testing** → grup oluştur → kendini ekle.
  (İlk seferde "Export Compliance" sorulursa: şifreleme yok → No.)
- iPhone'da **TestFlight** uygulamasını aç → **eng** → Yükle.

Sonraki güncellemelerde sadece 6. adım: push → Run workflow → TestFlight'tan güncelle.

---

## Sorun çıkarsa
- Actions'taki kırmızı adımın logunu bana yapıştır, birlikte düzeltiriz.
- "No profiles for ..." hatası: 2. adımdaki Bundle ID'ler ve App Group birebir
  `BUNDLE_PREFIX` ile uyuşmalı.
- TestFlight build'leri 90 gün geçerlidir; süresi dolunca yeniden Run workflow.

## Alternatif (99 $ ödemeden)
Ücretsiz Apple ID ile de olur ama zahmetli: imzasız `.ipa`'yı **SideStore/AltStore**
ile yüklersin ve uygulama **her 7 günde bir** yenilenmeli. İstersen bu yol için de
ayar yaparım.
