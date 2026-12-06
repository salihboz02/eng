# eng — proje notları

iPhone için İngilizce kelime öğreten widget uygulaması. Kullanıcıyla Türkçe konuşulur;
proje adım adım büyütülüyor (README'deki yol haritası). Android sürümü kullanıcının isteğiyle silindi.

- Kelimeler: `words/<kategori>/*.txt`, satır `kelime|tür|türkçe|örnek`. Seviye dosya adından
  (1/2/3) ya da `@1/@2/@3` satırından. `python3 tools/build_words.py` doğrular ve
  `ios/Resources/words/*.json` + `scriptable/eng.js` üretir (ikisi de üretilmiş dosya, elle düzenleme).
  `--check` sadece sayar. Kategori anahtarları Swift'teki `Topic` enum'u ile aynı olmalı.
- iOS: `ios/` — SwiftUI + WidgetKit, iOS 17+, bağımlılık yok. Proje XcodeGen ile `ios/project.yml`'den
  üretilir; `.xcodeproj`, Info.plist ve entitlements commit edilmez. App ↔ widget ayarları App Group
  UserDefaults ile paylaşılır (`AppSettings`); grup adı Info.plist'teki `AppGroup` anahtarından okunur.
- Derleme: bu makine Linux (Xcode, Swift, node yok). Swift kodu yalnızca GitHub Actions'ta
  (`.github/workflows/ios.yml`) derlenir — dikkatli yaz, CI loguna göre düzelt.
  Her push'ta imzasız Eng.ipa artifact'i üretilir (ücretsiz deneme: `docs/TELEFONDA_DENE.md`);
  TestFlight sadece elle tetiklenir (`docs/BULUT_MAC.md`). Kullanıcı şimdilik ücretsiz yolu seçti.
- Premium: StoreKit 2 (`ios/App/PremiumStore.swift`, ödeme ekranı `PaywallView.swift`); ürün
  kimlikleri `polyglow.premium.yearly/monthly/lifetime` (App Store Connect adımları: `docs/PREMIUM.md`).
  Ücretsiz/Premium kuralı `AppSettings.activeTopics/activeTheme` + `premium` bayrağında (widget da
  okur). İmzasız CI derlemesi `SIDELOAD` derleme bayrağıyla gelir: satın alma çalışmadığı için
  Premium Ayarlar → Geliştirici'den açılır/kapanır; TestFlight/App Store derlemesinde bu kod yok.
- Scriptable sürümü (`scriptable/eng.template.js`) Mac'siz alternatif; JS'i Browser pane'de yerel
  http.server üzerinden sahte Scriptable API ile test et.
- İkon: `python3 tools/make_icon.py`.
