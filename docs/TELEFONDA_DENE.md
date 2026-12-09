# Uygulamayı iPhone'da ücretsiz denemek

App Store, TestFlight ve 99 $'lık geliştirici hesabı gerekmez. Ücretsiz bir
Apple ID yeterli.

```
git push → GitHub'daki Mac imzasız Eng.ipa üretir → indir →
Linux'ta iloader ücretsiz Apple ID ile imzalar → USB ile iPhone'a kurar
```

**Ücretsiz yolun sınırları**
- Uygulama **7 gün** çalışır, sonra açılmaz. Aynı kurulumu tekrarlayınca yine 7 gün
  çalışır; ayarların ve "bildiğin" kelimeler kaybolmaz.
- Aynı anda en fazla **3** böyle uygulama kurulu olabilir.
- Bir Apple ID haftada en fazla 10 "uygulama kimliği" oluşturabilir; LIDA 2 tane kullanır
  (uygulama + widget).

---

## 1. Kodu GitHub'a gönder (bir kez)

1. <https://github.com> → hesap aç (ücretsiz).
2. <https://github.com/new> → isim `eng` → **Public** seç → **Create repository**.
   (Public depoda GitHub'ın Mac'i ücretsiz ve sınırsız. Private'ta ayda ~15–20 derleme
   hakkın olur.)
3. Linux'ta (`KULLANICI_ADIN` yerine GitHub kullanıcı adını yaz):
   ```bash
   cd ~/eng
   git branch -M main
   git remote add origin https://github.com/KULLANICI_ADIN/eng.git
   git push -u origin main
   ```
   Şifre sorulursa GitHub şifresi değil, **token** gerekir (GitHub şifreyle girişi
   kabul etmiyor): <https://github.com/settings/tokens/new> → Note: `eng` →
   **`repo`** ve **`workflow`** kutularını işaretle → Generate token → oluşan
   `ghp_...` token'ı kopyala (bir kez gösterilir) ve `Password` sorusuna yapıştır.
   `workflow` işaretli değilse GitHub `.github/workflows` dosyasını reddeder.

## 2. Eng.ipa'yı indir

1. GitHub'da depon → **Actions** sekmesi → en üstteki **iOS** çalışması.
2. ~10 dakika bekle. Yeşil tik ✅ olunca sayfanın altındaki **Artifacts** bölümünden
   **Eng-ipa**'yı indir.
3. İnen zip'i aç, içinden `Eng.ipa` çıkar.

Kırmızı ❌ olursa: çalışmaya tıkla, kırmızı adımı aç, logu bana yapıştır.

Sonraki her `git push`'ta yeni bir Eng.ipa otomatik oluşur.

## 3. Linux'u hazırla (bir kez)

1. iPhone'un USB bağlantısı için:
   ```bash
   sudo apt install usbmuxd
   ```
2. **iloader**'ı indir: <https://github.com/nab138/iloader/releases> → en son sürümün
   Linux dosyası. Sadece bu GitHub sayfasından ya da iloader.app'ten indir; başka siteler
   sahte olabilir.

## 4. iPhone'u hazırla (bir kez)

1. iPhone 15'i USB-C kabloyla bilgisayara tak, kilidini aç.
2. "Bu bilgisayara güvenilsin mi?" → **Güven** → telefon şifreni gir.

## 5. Kur

1. iloader'ı aç, Apple ID ile giriş yap.
   - Şifreni aracın kendisi Apple'a gönderir. Yine de **ayrı, yan bir Apple ID**
     kullanmak daha güvenlidir.
   - İki aşamalı doğrulama kodu gelirse telefonundan gir.
2. Özel IPA kurma seçeneğiyle **Eng.ipa**'yı seç ve kur.
3. iPhone'da: **Ayarlar → Gizlilik ve Güvenlik → Geliştirici Modu** → aç → telefon yeniden
   başlar → açılınca **Aç**'a dokun.
   (Bu seçenek, ilk geliştirici uygulaması kurulduktan sonra görünür.)
4. **Ayarlar → Genel → VPN ve Aygıt Yönetimi** → Apple ID'ne dokun → **Güven**.
5. **LIDA**'yı aç (eski adlarıyla Polyglow ve eng): ana dilini, öğrenmek istediğin dili ve seviyeni seç.
6. Widget: kilit ekranına basılı tut → **Özelleştir** → saatin altındaki alana dokun →
   **LIDA**.

## 7 gün dolunca

Telefonu tak, iloader'ı aç, aynı Eng.ipa'yı tekrar kur (5. adımın 1–2'si).

---

## Olası sorunlar

- **iloader telefonu görmüyor:** önce telefonu tak, sonra iloader'ı aç. Olmazsa:
  ```bash
  sudo systemctl restart usbmuxd
  ```
- **"Maximum number of apps" hatası:** 3 uygulama sınırı doldu; telefondan başka bir
  yan yüklenmiş uygulamayı sil.
- **Widget, uygulamada seçtiğin kategoriyi göstermiyor:** ücretsiz imzada App Group
  çalışmamış demektir. Widget yine çalışır ama varsayılan ayarlarla (Günlük Konuşma, Orta)
  kelime gösterir. Bana haber ver, düzeltelim.

## Alternatifler

- **Impactor** (<https://github.com/khcrysalis/impactor>): aynı işi yapan, Linux'ta
  çalışan başka bir araç. Geliştiricisi 4 Aralık 2026'da güncellemeyi bıraktı; iloader
  çalışmazsa denenebilir.
- **Hiç kurulum istemezsen:** Scriptable sürümü (README'de) bugün, 7 gün sınırı olmadan
  çalışır; ama uygulama değil, sadece widget'tır.

## Komutla gezme (geliştirici)

Yalnız ayrı deneme uygulaması **LIDA Test**'te var (Actions → Artifacts → **LIDA-Test-ipa**;
`DRIVER` bayrağı, kod `ios/App/DebugDriver.swift`). Eng.ipa'da, TestFlight'ta ve App Store'da yok.
LIDA Test'in paket kimliği ve App Group'u farklıdır (`com.example.test.eng`), asıl LIDA'nın
yanına ayrı uygulama olarak kurulur, verileri karışmaz (ücretsiz hesapta 2 uygulama kimliği daha
kullanır; aynı anda en çok 3 yan yüklenmiş uygulama, haftada 10 kimlik sınırı geçerli). Telefona dokunmadan (USB + pymobiledevice3) sekme, sayfa, tema, görünüm, yazı boyu
ve tur değiştirip ekran görüntüsü almak içindir. Aşağıda paket kimliği örnek olarak
`com.example.test.eng.J88H8WCTC5`; kendi kimliğin için `pymobiledevice3 apps list | grep test`.

**Komutlar** (boşluk yerine `:` de olur, ör. `tab:lessons`):

| Komut | Ne yapar |
| --- | --- |
| `tab today\|lessons\|practice\|journey\|personalize` | Sekme seçer |
| `sheet paywall\|widgetguide\|widgetguide-onboarding\|placement` | Sayfayı açar (başka sayfa açıksa hata) |
| `sheet settings\|about` | Kişiselleştir → Ayarlar / Destek ve hakkında |
| `sheet close` | Açık sayfaları ve Ayarlar yığınını kapatır |
| `theme <ad>` | Tema (`WordTheme` adı, ör. `pastelsky`); Premium kapalıysa kilitli tema etkin olmaz |
| `premium on\|off` | Geliştirici bölümündeki "Premium açık" düğmesi |
| `scheme light\|dark\|system\|app` | Görünüm (yalnız bu oturum; `app`: uygulamanın ayarı) |
| `type xsmall…xxxlarge\|ax1…ax5\|system` | Yazı boyu (yalnız uygulama içinde, bu oturum) |
| `tour start\|next\|stop`, `tour step <n>` | Uygulama turu (adım 1'den) |
| `next [n]` | Bugün'de n kez "Sonraki" |
| `scroll top\|bottom\|down\|up` | Ekrandaki (açık sayfa varsa onun) ana listeyi kaydırır (liste yoksa ~1,5 sn yeniden dener) |
| `onboarding` | Açılışı yeniden gösterir (veri silinmez; bitince ödeme ekranı → widget rehberi → tur) |
| `onboarding-step <n>` | Açılışta n. adıma atlar (1'den) |
| `onboarding finish` | Açılışı son "Başla" düğmesiyle bitirir (şu anki seçimlerle; kategori seçilmediyse Günlük Konuşma); sonrası normal akış: ödeme ekranı → widget rehberi → tur |
| `lesson start` | Günün dersini açar (günlük kural atlanır) |
| `game <mod>` | Oyunu açar: quiz, listen, blank, letters, match, truefalse, dictation, rain, memory, review |
| `celebrate [toast\|path]` | Kutlama bildirimi ya da yol günü kutlama ekranı |
| `wait <sn>` | Sıradaki komuttan önce bekler |
| `state` | Sekme, tema, görünüm, açık sayfa, tur adımı (tek satır JSON) |
| `help` | Komut adları |

Her komuttan sonra çıktıya `LIDA-DRIVER ok <komut>` ya da `LIDA-DRIVER err <komut>: <neden>`
yazılır ve uygulamanın `Documents/lida-driver.log` dosyasına eklenir.

**Açılışta** (`-lida` birden çok kez verilebilir, sırayla uygulanır):

```bash
pymobiledevice3 developer dvt launch \
  'com.example.test.eng.J88H8WCTC5 -lida "tab lessons" -lida "theme pastelsky" -lida "scheme dark"' \
  --kill-existing --stream | grep LIDA-DRIVER
```

**Çalışırken** (uygulama öndeyken yarım saniyede bir okunur, okununca silinir; her satır bir komut):

```bash
printf 'tab journey\nscroll down\nstate\n' > /tmp/lida-cmd.txt
pymobiledevice3 apps push com.example.test.eng.J88H8WCTC5 /tmp/lida-cmd.txt Documents/lida-cmd.txt
# Kayıt:
pymobiledevice3 apps pull com.example.test.eng.J88H8WCTC5 Documents/lida-driver.log /tmp/
# Ekran görüntüsü:
pymobiledevice3 developer dvt screenshot /tmp/ekran.png
```

Not: dosya satır sonuyla bitmeli (`printf '…\n'`); bitmiyorsa bir yoklama beklenip öyle alınır.
