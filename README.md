# eng — iPhone'da her gün yeni İngilizce kelime

Kilit ekranında ve ana ekranda sürekli yeni bir İngilizce kelime (tür, Türkçe anlam,
örnek cümle) gösterir. İlk açılışta seviyeni (Başlangıç / Orta / İleri) ve neden
öğrendiğini (6 kategori) seçersin; kelimeler buna göre gelir.

> iOS'ta uygulamalar duvar kağıdını kendileri değiştiremez ve "ekran açıldı"
> olayını yakalayamaz. Bu yüzden kelimeler **widget** ile gösterilir (kendini
> belirli aralıklarla yeniler).

## Kelimeler

7 kategori × 3 seviye, toplam **~6300 kelime**:

| Kategori | Klasör |
|---|---|
| Günlük Konuşma | `words/daily/` |
| İş & Ofis | `words/business/` |
| Mühendislik & Teknoloji | `words/engineering/` |
| Akademik & Sınav (YDS/YÖKDİL/IELTS) | `words/academic/` |
| Seyahat | `words/travel/` |
| Sağlık & Tıp | `words/health/` |
| Aşk & Duygular (~275 seçme, şiirsel kelime) | `words/love/` |

Her satır: `kelime|tür|türkçe|örnek cümle`. Dosya adı (`1.txt`, `2.txt`, `3.txt`) seviyeyi
belirler; `extra.txt` gibi dosyalarda `@1` / `@2` / `@3` satırları seviyeyi değiştirir.
Düzenledikten sonra:

```bash
python3 tools/build_words.py
```

Bu komut kelimeleri doğrular, `ios/Resources/words/*.json` (uygulama) ve
`scriptable/eng.js` (Scriptable) dosyalarını üretir.

## Aşama 2 — iOS uygulaması (Swift + WidgetKit)

`ios/` klasöründe. Proje dosyası **XcodeGen** ile `ios/project.yml`'den üretilir.

- **İlk açılış:** hoş geldin → seviye → kategoriler (birden fazla seçilebilir)
- **Ana ekran:** o anki kelime, sesli okunuş, "Biliyorum" (bir daha gösterme), "Sonraki"
  (widget da değişir)
- **Telaffuz koçu:** kelimeyi söylersin, telefon (internetsiz) dinleyip 0–100 puanlar
- **Kelime avı:** kamerayı bir nesneye tut, İngilizcesi + Türkçesi; koleksiyona ekle
  (sözlükte yoksa iOS 18+ Apple çevirisi)
- **Hikaye kartı:** kelimeyi 1080×1920 görsel olarak Instagram/WhatsApp'ta paylaş
- **Temalar:** 7 renk + "kategoriye göre" (Aşk → gül kurusu); widget, kart ve paylaşımda
- **Ayarlar:** seviye, kategoriler, tema, widget'ın kelime değiştirme sıklığı, ilerleme
- **Widget'lar:** kilit ekranı (dikdörtgen, tek satır, yuvarlak), ana ekran (küçük, orta, büyük)
- **eng Premium:** ücretsiz sürümde Günlük Konuşma, 3 tema, günde 3 telaffuz denemesi ve
  3 kelime avı; Premium'da hepsi sınırsız (yıllık abonelik + 7 gün deneme, aylık, ömür boyu).
  App Store Connect kurulumu → **[docs/PREMIUM.md](docs/PREMIUM.md)**,
  gizlilik politikası → [docs/GIZLILIK.md](docs/GIZLILIK.md)

Linux'ta derlenemez; **GitHub Actions'taki macOS** derler ve TestFlight'a yükler.
- **Ücretsiz deneme (99 $ gerekmez):** her push'ta imzasız `Eng.ipa` üretilir; ücretsiz Apple ID
  ve iloader ile telefona kurulur (7 günde bir yenilenir) → **[docs/TELEFONDA_DENE.md](docs/TELEFONDA_DENE.md)**
- **TestFlight (ücretli hesap):** → **[docs/BULUT_MAC.md](docs/BULUT_MAC.md)**

## Aşama 1 — Scriptable (Mac gerektirmeyen sürüm)

Mac gerekmez. iPhone'daki ücretsiz **Scriptable** uygulamasında çalışır.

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
- [x] Seviye ve kategori seçimi, ~6000 kelime
- [x] Swift/WidgetKit uygulaması, sesli okunuş, "Biliyorum" işaretleme
- [ ] Aralıklı tekrar (bilinmeyen kelimeler daha sık gelsin)
- [ ] Kelime arama ve favoriler
- [x] Renk temaları, büyük widget
- [x] Aşk & Duygular kategorisi, telaffuz koçu, kamerayla kelime avı, hikaye kartı
- [x] eng Premium (StoreKit 2): ücretsiz/Premium ayrımı, ödeme ekranı
- [ ] Sınav paketleri (YDS, YÖKDİL, YDT, LGS)
