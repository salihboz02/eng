# LIDA — iPhone'da her gün yeni bir kelime, 8 dilde

Kilit ekranında, ana ekranda ve uygulamada sürekli yeni bir kelime gösterir: kelime, okunuşu,
anlamı ve örnek cümlesi. İlk açılışta ana dilini, öğrenmek istediğin dili, seviyeni ve hedefini
seçersin; kelimeler buna göre gelir. (Projenin eski adları **Polyglow** ve **eng**; klasör ve hedef adları öyle kaldı.)

> iOS'ta uygulamalar duvar kağıdını kendileri değiştiremez ve "ekran açıldı" olayını
> yakalayamaz. Bu yüzden kelimeler **widget** ile gösterilir (kendini belirli aralıklarla yeniler).

## Uygulama (Swift + WidgetKit)

`ios/` klasöründe; iOS 17+, bağımlılık yok. Proje dosyası **XcodeGen** ile `ios/project.yml`'den
üretilir.

- **Diller:** İngilizce, İspanyolca, Almanca, Fransızca, İtalyanca, Japonca, Korece ve Türkçe;
  her ana dil / öğrenilecek dil çifti seçilebilir. Japonca ve Korecede okunuş da gösterilir.
- **Açılış:** gece manzaralı karşılama; ana dil → öğrenilecek dil → seviye → hedef → tema →
  hatırlatma → ilk kelime. Sonra **uygulama turu**: ekran kararır, gerçek yerler (kelime kartı,
  "Sonraki", telaffuz koçu, kamera, arama, günün dersi, sınav kartı, oyunlar, yol haritası) sırayla
  vurgulanır; Ayarlar → Destek ve hakkında'dan tekrar izlenebilir.
- **Sekmeler:** Bugün · Dersler · Pratik · İlerleme · Ayarlar.
  - **Bugün:** tam ekran manzara üstünde cam kelime kartı, sesli okunuş, "Biliyorum", "Sonraki".
  - **Pratik:** aralıklı tekrar (Leitner, 5 kutu) ve dokuz oyun: hızlı test, dinle ve bul,
    boşluk doldur, harfleri diz, süreli eşleştir, doğru mu yanlış mı (60 sn), dikte, kelime
    yağmuru ve hafıza kartları (son dördü `App/PracticeGames.swift`; skorlu oyunlarda en iyi skor).
  - **İlerleme:** en üstte 50 günlük **yol haritası** (her plan gününde ders ve oyun görevleri,
    yıldızlar, haftada bir sandık; 1–10. günler ücretsiz ve takvim gününde 1 plan günü, 11–50.
    günler ve "Hemen devam et" Premium),
    XP ve seviye, gün serisi, günde 3 görev, rozetler, her kelimenin bir yıldız olduğu kişisel
    gökyüzü, son haftaların etkinliği.
- **Temalar:** 65 tema, beş kategoride: Doğa, Gece, Tatlı, Macera, Sade (renk temaları Sade'de).
  10'u ücretsiz, gerisi Premium. Kodla çizilen 22 manzaranın gündüz ve gece hali var (telefon koyu
  moddayken gece hali gelir); kullanıcının ürettiği 35 fotoğraf temasında tek görsel var. Her widget'ın
  teması ayrı seçilebilir (widget'a basılı tut → Widget'ı Düzenle).
- **Widget'lar:** "Günün Kelimesi" (kilit ekranı: dikdörtgen, tek satır, yuvarlak; ana ekran:
  küçük, orta, büyük) ve "Seri ve görevler" (ana ekran küçük ve kilit ekranı).
- **Telaffuz koçu:** kelimeyi söylersin, telefon dinleyip 0–100 puanlar.
- **Kelime avı:** kamerayı bir nesneye tut, öğrendiğin dildeki adını gör; koleksiyona ekle
  (sözlükte yoksa iOS 18+ Apple çevirisi).
- **Paylaşım stüdyosu:** günün kelimesi, "bil bakalım" sorusu, gökyüzü, rozet ve av fotoğrafı
  kartları; hikaye (9:16) ya da kare, gündüz/gece, tema seçimi. Kartlarda logo ve QR kod var.
- **Hatırlatma:** seçilen saatte günün kelimesiyle yerel bildirim; hatırlatma açıkken gün içinde de
  kısa dürtmeler gelir (ayrı düğmesi yok; hatırlatmayı kapatınca ikisi de durur).
- **LIDA Premium:** bütün kategoriler ve temalar, sınav paketlerinin bütün bölümleri (her paketin
  ilk bölümü ve testleri ücretsiz), orta ve büyük Günün Kelimesi widget'ı,
  "Seri ve görevler" widget'ı (ana ekran ve kilit ekranı), 6 alternatif uygulama simgesi, sınırsız
  ders, pratik, av, koç ve favori (ücretsizde 20). Ücretsizde küçük Günün Kelimesi widget'ı ve kilit
  ekranı aksesuarları var. Yıllık (1 hafta ücretsiz deneme) ya da aylık abonelik; ödeme ekranı
  turun sonunda, kurulum gününde en çok 3, sonra günde en çok 2 kez kendiliğinden de çıkar (hemen
  kapatılabilir). Diller ve paylaşım herkese ücretsiz.
  → **[docs/PREMIUM.md](docs/PREMIUM.md)**

Linux'ta derlenemez; **GitHub Actions'taki macOS** derler.
- **Ücretsiz deneme (99 $ gerekmez):** her push'ta imzasız `Eng.ipa` üretilir; ücretsiz Apple ID
  ve iloader ile telefona kurulur (7 günde bir yenilenir) → **[docs/TELEFONDA_DENE.md](docs/TELEFONDA_DENE.md)**
- **TestFlight ve App Store (ücretli hesap):** → **[docs/BULUT_MAC.md](docs/BULUT_MAC.md)**
- **Giriş ve bulut yedeği (isteğe bağlı, Firebase):** → [docs/GIRIS.md](docs/GIRIS.md)
- **Mağaza sayfası metinleri:** → [docs/MAGAZA.md](docs/MAGAZA.md) ·
  gizlilik → [docs/GIZLILIK.md](docs/GIZLILIK.md) · güvenlik → [docs/GUVENLIK.md](docs/GUVENLIK.md)

## Kelimeler

İki kaynak var:

**1. İngilizce → Türkçe zengin liste:** 7 kategori × 3 seviye, **~6300 kelime**.

| Kategori | Klasör |
|---|---|
| Günlük Konuşma | `words/daily/` |
| İş & Ofis | `words/business/` |
| Mühendislik & Teknoloji | `words/engineering/` |
| Akademik & Sınav (YDS/YÖKDİL/IELTS) | `words/academic/` |
| Seyahat | `words/travel/` |
| Sağlık & Tıp | `words/health/` |
| Duygular ve ilişkiler (~275 seçme, şiirsel kelime) | `words/love/` |
| Sınav paketleri: YDS/YÖKDİL 580, YDT 380, IELTS/TOEFL 580 (1540 kelime; kategori değil, Dersler → Sınavım) | `words/exam/<yds\|ydt\|ielts>/` |

Her satır: `kelime|tür|türkçe|örnek cümle`. Dosya adı (`1.txt`, `2.txt`, `3.txt`) seviyeyi
belirler; `extra.txt` gibi dosyalarda `@1` / `@2` / `@3` satırları seviyeyi değiştirir.
Sınav paketlerinde dosya adı `<sıra>-<ünite>.txt`, satır `kelime|tür|türkçe|örnek|eşanlamlılar`;
yalnızca İngilizce–Türkçe çiftinde açılır.

**2. Çok dilli sözlük** (`words/lang/`): diğer bütün dil çiftleri için.
- `concepts.txt`: kavramlar, satır `kimlik|kategori|seviye|tür|İngilizce`;
- `<dil>.txt` (en, tr, es, de, fr, it, ja, ko): satır `kimlik|kelime|anlam|okunuş|örnek`.

Düzenledikten sonra:

```bash
python3 tools/build_words.py
```

Bu komut kelimeleri doğrular, `ios/Resources/words/*.json` (uygulama) ve `scriptable/eng.js`
(Scriptable) dosyalarını üretir; ikisi de üretilmiş dosyadır. `--check` sadece sayar.

## Arayüz çevirileri

Uygulama telefonun diline göre 8 dilde açılır (en, tr, es, de, fr, it, ja, ko); telefonun dili
bunlardan biri değilse İngilizce açılır. Swift kodundaki Türkçe metinler anahtardır, çevirileri
`strings/*.json` dosyalarında durur:

```json
"Bugün": {"en": "Today", "es": "Hoy", "de": "Heute", "fr": "Aujourd'hui", ...}
```

```bash
python3 tools/build_strings.py             # denetle, .lproj dosyalarını üret
python3 tools/build_strings.py --missing   # çevirisi eksik metinler
```

Betik Swift dosyalarındaki arayüz metinlerini bulur, her birinin 8 dilde çevirisi olduğunu ve
`%lld` / `%@` belirteçlerinin uyduğunu denetler. Ürettiği `ios/Shared/<dil>.lproj` ve
`ios/App/<dil>.lproj` dosyaları commit edilmez; CI derlemeden önce üretir.

## Görseller

```bash
python3 tools/make_backgrounds.py   # çizilen 22 temanın manzaraları (gündüz/gece; fotoğraf temalarını atlar)
python3 tools/import_themes.py      # art-src/temalar/themes.json'daki 35 fotoğraf temasını assetlere al
python3 tools/make_icon.py          # uygulama simgesi (normal, koyu, tinted) ve site görselleri
```

`site/` klasörü paylaşım kartlarındaki QR kodun açtığı tanıtım sayfası ve gizlilik politikasıdır.
Yeni tanıtım sitesi <https://lida.media/> (gizlilik `#privacy`, koşullar `#terms`; Cloudflare Worker `lida-site`, statik tek `index.html`, kaynağı depo dışında). Eski sayfa <https://salihboz02.github.io/polyglow/> (ayrı depo salihboz02/polyglow, GitHub Pages) yedek olarak duruyor.
Değiştirince:

```bash
python3 tools/publish_site.py
```

## Scriptable (Mac gerektirmeyen eski sürüm)

Mac gerekmez. iPhone'daki ücretsiz **Scriptable** uygulamasında çalışır; yalnızca İngilizce–Türkçe.

### Kurulum
1. App Store'dan **Scriptable**'ı yükle.
2. `scriptable/eng.js` dosyasının tamamını telefona aktar (iCloud Drive, Notlar, mail…).
3. Scriptable → sağ üstte **+** → kodu yapıştır → başlığı **eng** yap.
4. Bir kez ▶ ile çalıştır; büyük önizleme açılmalı.

### Kilit ekranı widget'ı
Kilit ekranına basılı tut → **Özelleştir** → Kilit Ekranı → widget alanı →
**Scriptable** → dikdörtgen widget → widget'a dokun → Script: **eng**.

### Ana ekran widget'ı
Ana ekrana basılı tut → **+** → Scriptable → küçük/orta/büyük → widget'a basılı tut →
Widget'ı Düzenle → Script: **eng**.

Kelime `CHANGE_EVERY_MINUTES` (varsayılan 15 dk) aralıkla değişir. iOS widget'ları
bazen biraz geç yeniler; bu normal.

### Duvar kağıdı modu (isteğe bağlı)
Script Kestirmeler'den çalıştırılınca kelimenin yazılı olduğu tam ekran bir resim
üretir; her çalıştırmada yeni kelime.
1. **Kestirmeler** → yeni kestirme: `Run Script` (Scriptable, Script: eng) →
   `Set Wallpaper` (Kilit Ekranı; "Önizlemeyi Göster" kapalı).
2. **Otomasyon** sekmesi → örn. "Her gün saat X'te" veya "Uygulama açıldığında" →
   bu kestirmeyi çalıştır, "Hemen çalıştır" seçili.

### Scriptable'da seviye ve kategori
`scriptable/eng.js`'in başındaki `LEVEL` değeriyle seviyeyi seç (1/2/3). Varsayılan olarak
Günlük Konuşma kelimeleri gömülür; başka kategori için:

```bash
python3 tools/build_words.py --scriptable daily travel
```

## Yol haritası
- [x] Seviye ve kategori seçimi, ~6300 İngilizce kelime
- [x] Swift/WidgetKit uygulaması, sesli okunuş, "Biliyorum" işaretleme
- [x] Renk temaları, büyük widget, telaffuz koçu, kamerayla kelime avı
- [x] LIDA Premium (StoreKit 2): ücretsiz/Premium ayrımı, ödeme ekranı
- [x] Manzaralı temalar, gündüz/gece görünümü, widget başına tema
- [x] 8 dil, ana dil ve öğrenilecek dil seçimi (çok dilli sözlük: 1015 kavram)
- [x] Görevler, seri, seviye, rozetler, gökyüzü, "Seri ve görevler" widget'ı, hatırlatma
- [x] Pratik: aralıklı tekrar ve dokuz oyun; 50 günlük yol haritası (ilk 10 gün ücretsiz)
- [x] Paylaşım stüdyosu, LIDA adı ve logosu (dört köşeli yıldız, ortasında daire pencere ve yedigen)
- [x] Ayarlar: Apple/Google ile giriş ve bulut yedeği, geri bildirim, abonelik yönetimi
- [x] "Seviyemi bul": 12 soruluk uyarlanır seviye testi (açılışta ve Ayarlar'da)
- [x] Dersler sekmesi: her gün 5 kelimelik ders (kartlar ve mini test), haftalık ders takvimi
- [x] Widget'larda emoji çıkartmaları ve "Sonraki" düğmesi, widget ekleme rehberi
- [x] Kelime avı: asıl nesneye odaklı tarama, kesinliğe göre ağırlık, makro, "buldum" işareti
- [x] Her kategoride duygusal, paylaşılası kelimeler (159 İngilizce–Türkçe, 29 kavram × 8 dil)
- [x] Arayüz çevirileri: 8 dil, telefonun diline göre (izin metinleri dahil)
- [x] Çok dilli sözlüğe Seyahat (186), Duygular ve ilişkiler (135), İş (115), Sağlık (105) kavramları
- [x] Kelime arama ve favoriler (ücretsizde 20 favori)
- [x] Liquid Glass görünümü (Xcode 26), yeni ödeme ekranı (yıllık + aylık, yıllıkta 1 hafta deneme)
- [x] İlk açılış turu, Premium widget'lar (orta/büyük Günün Kelimesi, "Seri ve görevler")
- [x] 5 alternatif uygulama simgesi, gün içi hatırlatmalar, telaffuz koçu düzeltmesi
- [x] Sınav paketleri: YDS/YÖKDİL, YDT, IELTS/TOEFL (1540 kelime)
- [x] Gerçek yerleri gösteren animasyonlu uygulama turu, daha güçlü ve sık titreşim
- [x] Gün gün yol haritası (İlerleme sekmesi): plan günleri, yıldızlar, sandıklar
- [x] 35 fotoğraf teması, 5 tema kategorisi (Doğa, Gece, Tatlı, Macera, Sade), 7 uygulama simgesi, sadeleşen Ayarlar
- [x] 35 fotoğraf teması (kullanıcının görselleri), temalar beş kategoride (Doğa, Gece, Tatlı, Macera, Sade)
- [x] Widget Premium'u App Store'dan doğruluyor; App Store'a gönderim hazırlığı
