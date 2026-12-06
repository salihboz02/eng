# Polyglow (eski adı eng) — proje notları

iPhone için 8 dilde kelime öğreten widget uygulaması. Kullanıcıyla Türkçe konuşulur;
proje adım adım büyütülüyor (README'deki yol haritası). Android sürümü kullanıcının isteğiyle silindi.
Görünen ad Polyglow; klasör, Xcode hedefleri (Eng, EngWidget), paket kimliği ve Eng.ipa adı eski kaldı.

- Kelimeler iki kaynaktan gelir:
  - İngilizce→Türkçe: `words/<kategori>/*.txt`, satır `kelime|tür|türkçe|örnek`. Seviye dosya adından
    (1/2/3) ya da `@1/@2/@3` satırından. Kategori anahtarları Swift'teki `Topic` enum'u ile aynı olmalı.
    `feel.txt`: duygusal, paylaşılası kelimeler (`Word.feel`, widget'ta kalp çıkartması); kategoride
    zaten olan kelime tekrar eklenmez, yalnızca işaretlenir.
  - Diğer bütün dil çiftleri: `words/lang/concepts.txt` (`kimlik|kategori|seviye|tür|İngilizce[|feel]`) ve
    `words/lang/<dil>.txt` (`kimlik|kelime|anlam|okunuş|örnek`); diller en, tr, es, de, fr, it, ja, ko.
    Kelime kimliği klasik listede `kategori:kelime`, çok dilli sözlükte `dil:kavram` (ör. `es:d0001`).
  - `python3 tools/build_words.py` doğrular ve `ios/Resources/words/*.json` + `scriptable/eng.js`
    üretir (ikisi de üretilmiş dosya, elle düzenlenmez; JSON'lar commit edilmez, CI üretir).
    `--check` sadece sayar.
- Arayüz çevirileri (8 dil, telefonun dilini izler; desteklenmeyen dilde İngilizce): kaynak dil Türkçe,
  Swift'teki Türkçe metin anahtardır. Çeviriler `strings/*.json` (dosya grubuna göre; `InfoPlist.json`
  izin metinleri). `python3 tools/build_strings.py` denetler ve `ios/{Shared,App}/<dil>.lproj` üretir
  (commit edilmez, CI üretir); `--missing` eksikleri listeler, `--check` yalnızca denetler.
  `Text("…")` gibi SwiftUI yerleri kendiliğinden çevrilir; `String` türündeki arayüz metni
  `String(localized:)` ile sarılır, arayüz dışı satıra `// l10n-ignore`, hiç değişmeyecek metne
  `Text(verbatim:)`. Sayının yanındaki etiketler `" (birim)"` ile biten anahtarlar (çoğulda sayı
  yazılmaz, `tr` çoğulu da verilir). Cümle içinde dil adı `Language.nameInSentence`, başlıkta `title`.
- iOS: `ios/` — SwiftUI + WidgetKit, iOS 17+, bağımlılık yok. Proje XcodeGen ile `ios/project.yml`'den
  üretilir; `.xcodeproj`, Info.plist ve entitlements commit edilmez. App ↔ widget ayarları App Group
  UserDefaults ile paylaşılır (`AppSettings`); grup adı Info.plist'teki `AppGroup` anahtarından okunur.
  `ios/Shared/` iki hedefe de girer (Swift, `Art.xcassets`, `PrivacyInfo.xcprivacy`).
- Uygulamanın parçaları:
  - Sekmeler (`EngApp.swift`): Bugün (`HomeView`), Dersler (`LessonsView`: günlük ders, 5 kelime →
    kartlar → mini test; kelimeleri `LessonPlan` seçer, ücretsizde günde bir ders), Pratik (`PracticeView`
    + motor `Practice.swift`), İlerleme (`JourneyView`, `StarSkyView`), Ayarlar.
  - İlerleme verisi `Shared/Journey.swift`: XP, seviye, seri, görevler, rozetler, yıldızlar, tekrar
    kutuları, ders günleri (`lessons`); App Group'ta "journey" anahtarında JSON. Olaylar `AppModel.record(_:)` ile işlenir.
  - Seviye testi "Seviyemi bul": `App/PlacementView.swift` (12 soruluk uyarlanır test; Ayarlar → Seviye
    ve açılıştaki seviye sorusu). Şıklar `PracticeBuilder.choice` ile üretilir.
  - Widget'lar: `Widget/EngWidget.swift` (Günün Kelimesi, widget başına tema), `StreakWidget.swift`.
    Ana ekran boylarında kategoriye göre emoji çıkartması (`Word.sticker`, `Shared/Models.swift`) ve
    uygulamayı açmadan "Sonraki" düğmesi (`NextWordIntent`; sırayı `shift`'te ilerletir, uygulama
    açılınca `AppModel.syncFromWidget()` alır). iOS widget'ı tek dokunuşla ekletmez: rehber
    `App/WidgetGuideView.swift`; widget ana ekranda yoksa Bugün ekranında hatırlatma çıkar.
  - Paylaşım: `ShareStudio.swift` (stüdyo, paylaşım penceresi), `ShareCards.swift` (kartlar, QR).
  - Marka: `Shared/Brand.swift` (ad, vektör logo, QR bağlantısı `shareURL`, `appStoreID`).
  - Bağlantı adresi `polyglow://journey|premium`; eski `eng://` da kabul edilir.
- Derleme: bu makine Linux (Xcode, Swift, node yok). Swift kodu yalnızca GitHub Actions'ta
  (`.github/workflows/ios.yml`, Xcode 16) derlenir — dikkatli yaz, CI loguna göre düzelt.
  Her push'ta imzasız Eng.ipa artifact'i üretilir (ücretsiz deneme: `docs/TELEFONDA_DENE.md`);
  TestFlight sadece elle tetiklenir (`docs/BULUT_MAC.md`). Kullanıcı şimdilik ücretsiz yolu seçti.
- Premium: StoreKit 2 (`ios/App/PremiumStore.swift`, ödeme ekranı `PaywallView.swift`); ürün
  kimlikleri `polyglow.premium.yearly/monthly/lifetime` (App Store Connect adımları: `docs/PREMIUM.md`).
  Ücretsiz/Premium kuralı `AppSettings.activeTopics/activeTheme` + `premium` bayrağında (widget da
  okur); günlük haklar `DailyUsage` (koç, av, pratik). Diller ve paylaşım herkese ücretsiz.
  İmzasız CI derlemesi `SIDELOAD` derleme bayrağıyla gelir: satın alma çalışmadığı için Premium
  Ayarlar → Geliştirici'den açılır/kapanır; TestFlight/App Store derlemesinde bu kod yok.
- Hesap (isteğe bağlı): `App/Account.swift` (Firebase Auth + Firestore REST, SDK yok; Apple ve Google
  ile giriş, yedek `users/{uid}` belgesinde), arayüz `App/AccountSection.swift` (Ayarlar → Hesap; geri
  bildirim penceresi de orada). Firebase ayarı `ios/App/GoogleService-Info.plist` commit edilmez; CI
  `FIREBASE_PLIST_B64` secret'ından yazar, yoksa giriş kapalı derlenir. SIDELOAD'da Apple ile giriş
  gizli. Kurulum: `docs/GIRIS.md`. Geri bildirim adresi `Brand.feedbackEmail`.
- Mağaza: metinler `docs/MAGAZA.md`, gizlilik `docs/GIZLILIK.md` (kopyası `site/gizlilik.html`,
  birlikte güncellenir), güvenlik denetimi `docs/GUVENLIK.md`. `site/` QR kodun açtığı tanıtım
  ve gizlilik sayfası; https://salihboz02.github.io/polyglow/ adresinde yayında (ayrı public depo
  salihboz02/polyglow, GitHub Pages, main kökü). `site/` değişince `python3 tools/publish_site.py`
  ile gönderilir (tek commit, noreply kimliğiyle; force push yok).
- Scriptable sürümü (`scriptable/eng.template.js`) Mac'siz eski alternatif; JS'i Browser pane'de yerel
  http.server üzerinden sahte Scriptable API ile test et.
- Görseller: `python3 tools/make_backgrounds.py` (tema manzaraları), `python3 tools/make_icon.py`
  (simge: normal, koyu, tinted; site görselleri).
