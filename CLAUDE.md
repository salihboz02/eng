# Yönetici kuralları (Orchestrator)

Bu bölüm ana oturum içindir; `.claude/agents/` altındaki bir alt ajansan bu bölümü atla ve kendi talimatına uy.

- Sen baş yöneticisin (Orchestrator). Büyük kod bloklarını doğrudan yazma; işi alt ajanlara dağıt.
- Kalite token tasarrufundan önce gelir: işin gerektirdiği her uzmanı kullan. Kod değiştiren her işten sonra `tester` ve `reviewer` çalışır.
- Büyük işte sıra: `researcher` → `architect` (plan) → `db-specialist` / `backend-dev` / `frontend-dev` → `tester` → `reviewer`. Hesap, satın alma, gizlilik ya da CI değiştiyse `security-auditor`; hata çıkarsa `debugger`.
- Ajana eksiksiz iş ver: hedef, ilgili dosyalar, kısıtlar, bitti ölçütü.

# LIDA (eski adları Polyglow, eng) — proje notları

iPhone için 8 dilde kelime öğreten widget uygulaması. Kullanıcıyla Türkçe konuşulur;
proje adım adım büyütülüyor (README'deki yol haritası). Android sürümü kullanıcının isteğiyle silindi.
Görünen ad LIDA (Learn It Daily, Anywhere; mağaza: tr "LIDA: Kelime Öğren", diğer diller docs/MAGAZA.md);
klasör, Xcode hedefleri (Eng, EngWidget), paket kimliği, Keychain servisi (`polyglow.account`), eski site adresi
(`salihboz02.github.io/polyglow`) ve Eng.ipa adı eski kaldı.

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
    + motor `Practice.swift`), İlerleme (`JourneyView`, `StarSkyView`), Kişiselleştir
    (`SettingsPersonalizeView`, `AppTab.personalize`). Ayarlar sekme değil: Kişiselleştir'in sağ üstündeki dişli.
    Dersler ve Pratik ana ekranları da Bugün'ün tema arka planını kullanır (`ThemedScreenBackdrop`, `.themedScreen`,
    `.themedNavigationBar`, kartlar `.screenGlass`; hepsi `HomeView.swift` sonunda).
  - İlerleme verisi `Shared/Journey.swift`: XP, seviye, seri, görevler, rozetler, yıldızlar, tekrar
    kutuları, ders günleri (`lessons`); App Group'ta "journey" anahtarında JSON. Olaylar `AppModel.record(_:)` ile işlenir.
  - Seviye testi "Seviyemi bul": `App/PlacementView.swift` (12 soruluk uyarlanır test; Ayarlar → Seviye
    ve açılıştaki seviye sorusu). Şıklar `PracticeBuilder.choice` ile üretilir.
  - Widget'lar: `Widget/EngWidget.swift` (Günün Kelimesi, widget başına tema), `StreakWidget.swift`.
    Ana ekran boylarında kategoriye göre emoji çıkartması (`Word.sticker`, `Shared/Models.swift`) ve
    uygulamayı açmadan "Sonraki" düğmesi (`NextWordIntent`; sırayı `shift`'te ilerletir, uygulama
    açılınca `AppModel.syncFromWidget()` alır). iOS widget'ı tek dokunuşla ekletmez: rehber
    `App/WidgetGuideView.swift`; widget ana ekranda yoksa Bugün ekranında hatırlatma çıkar.
  - Kişiselleştir sekmesi `SettingsPersonalizeView` (kendi `NavigationStack(path:)`'i; tema, görünüm, simge,
    kelime aralığı, kategoriler, bildiklerim). Sağ üstteki dişli Ayarlar'ı aynı yığına iter (`SettingsRoute`:
    `.settings` → `SettingsView`: Premium · Hesap · Öğrenme · Hatırlatma (+ Günün sorusu) · Widget ekle ·
    Destek ve hakkında →; `.about` → `SettingsAboutView`: geri bildirim, gizlilik, sürüm, turu tekrar izle).
    Tur başlayınca yığın köke döner. Uygulama simgesi 7 seçenek (Klasik ücretsiz + 6 Premium, Aurora dahil).
  - Uygulama turu: ayrı ekran değil, uygulamanın içinde gerçek yerleri vurgular (`CoachMarks.swift`:
    `CoachMarkID`, `CoachTour`, `.coachMark(_:)`; görünüm `CoachTourView.swift`). Adımlar: kelime kartı,
    Sonraki, telaffuz koçu, kamera, arama, günün dersi, (sınav kartı), oyunlar, yol haritası, son adım
    Kişiselleştir'deki tema seçici (`.personalize`). İşaretler UIKit ölçerle (`CoachProbeView`) pencere koordinatında
    okunur, adım görünürken canlı izlenir; balon ölçülen boyuyla güvenli alana sığdırılır. Onboarding bitince bir kez (`coachTourDone`). Açılış soruları bitince önce ödeme ekranı açılır
    (`PaywallGate`, `.onboarding`; `AppModel.paywallAfterOnboarding`), sonra widget yoksa widget rehberi
    (`WidgetGuideView(onboarding: true)`), kapanınca tur başlar; tur sonunda ödeme ekranı yok.
    Uygulama içinde ders ya da oyun turu bitip ekranı kapanınca da denenir (`.milestone`, `AppModel.notePaywallMoment`),
    öne gelince `.launch`. Sıklık `PaywallGate.swift`: açılıştaki bir kez (kurulum günü), onun dışında `.launch`/`.milestone`
    takvim gününde en çok 1 (o gün gösterildiyse, açılıştaki dahil, açılmaz); tur sürerken ya da başka sayfa açıkken açılmaz.
    Başarılı satın almadan sonra ödeme ekranı içinde teşekkür ekranı (`App/PremiumWelcomeView.swift`; simge Klasik ise Aurora'ya geçer).
  - İlk kelime: açılışın bittiği dilim boyunca (en az ~15 dk; bu sürede başlayan dilimler de) Bugün'de ve widget'ta
    ilk kelime "welcome" (`travel:welcome` / `<dil>:d0377`); "Sonraki"ye basınca normal sıra
    (`AppSettings.pinWelcome`/`showsWelcome`, `WordStore.welcomeWord`).
  - Paylaşım: `ShareStudio.swift` (stüdyo, paylaşım penceresi), `ShareCards.swift` (kartlar, QR).
  - Pratik oyunları: motor `Practice.swift`, ekranlar `PracticeView.swift` + `PracticeGames.swift` (Doğru mu yanlış mı,
    Dikte, Kelime yağmuru, Hafıza kartları); en iyi skor `journey.counters["best.<mode>"]` (`AppModel.noteBest`).
  - Giriş daveti `App/AccountPrompt.swift`: yalnız Premium satın alma (teşekkür ekranından sonra) ya da geri yüklemeden
    hemen sonra, ödeme ekranının içinde bir kez (kapatma yok, küçük "Sonra"); açılışlarda tekrar sorulmaz, giriş Ayarlar → Hesap'tan
    (giriş mümkün değilse hiç açılmaz; hesap silinince bir daha sormaz: `AccountPromptSchedule.optOut`). `PaywallView` hesap deposunu `\.accountStore` ortam değerinden okur; `PresentationProbe`.
  - Marka: `Shared/Brand.swift` (ad, QR bağlantısı `shareURL`, `appStoreID`). Logo: dört köşeli yıldız, ortada
    daire pencere ve yedigen; uygulama içinde sade tek renk `LidaMark`, simge taklidi `LidaAppIcon`.
    Uygulama simgesi ve Premium alternatif simgeler (`AppIconPicker.swift`, `AppIconManager.enforce`)
    `tools/make_icon.py` ile üretilir; simgede yıldız ve yedigen ışıltı renginde (beyaz değil).
  - Bağlantı adresi `lida://journey|premium`; eski `polyglow://` ve `eng://` da kabul edilir.
  - Sınav paketleri: `words/exam/{yds,ydt,ielts}/*.txt` → `exam-*.json`; `Shared/Exam.swift`, `ExamPlan.swift`,
    `App/ExamView.swift` (Dersler → Sınavım; her paketin ilk bölümü ücretsiz). Hedef `AppSettings.exam`.
  - Bildirimler `Reminders.swift`: günlük hatırlatma; hatırlatma açıkken (`reminderOn`) gün içi kısa dürtmeler de
    kurulur (ayrı düğme yok; eski `dayNudges` anahtarı yalnızca temizlenir).
  - Live Activity "Günün sorusu" (Dinamik Ada'da iki şıklı test): model ve cevap niyeti
    `Shared/QuizActivity.swift` (`QuizActivityAttributes`, `AnswerQuizIntent`, `LiveQuizStore`),
    başlatma `App/LiveQuiz.swift`, görünüm `Widget/QuizLiveActivity.swift`. Otomatik akış
    (`AppSettings.liveQuiz`, varsayılan açık): uygulama öne gelince günde bir kez başlar, arka plana
    geçince günde bir kez uyarıyla Ada'da açılır; cevap App Group'a yazılır, `AppModel.syncLiveQuiz()`
    aynı günün ilk cevabı tekrar kutusunu günceller ve XP verir (`claimReward`), sonrakiler yok sayılır. Ayarlar → "3 saniye sonra dene" herkese açık test düğmesi.
- Derleme: bu makine Linux (Xcode, Swift, node yok). Swift kodu yalnızca GitHub Actions'ta
  (`.github/workflows/ios.yml`, macos-26, en yeni kararlı Xcode ≥ 26) derlenir — dikkatli yaz, CI loguna göre düzelt.
  Her push'ta imzasız Eng.ipa artifact'i üretilir (ücretsiz deneme: `docs/TELEFONDA_DENE.md`);
  Aynı işte ayrı deneme uygulaması LIDA-Test-ipa da çıkar (`SIDELOAD DRIVER`, önek `com.example.test`, ayrı App Group,
  ad "LIDA Test"): telefonu USB'den komutla gezmek için `App/DebugDriver.swift` yalnız bunda (komutlar `docs/TELEFONDA_DENE.md`).
  TestFlight sadece elle tetiklenir (`docs/BULUT_MAC.md`). Kullanıcı şimdilik ücretsiz yolu seçti.
- Premium: StoreKit 2 (`ios/App/PremiumStore.swift`, ödeme ekranı `PaywallView.swift`); ürün
  kimlikleri `lida.premium.yearly/monthly` (yalnızca iki abonelik, yıllıkta 1 hafta deneme) (App Store Connect adımları: `docs/PREMIUM.md`).
  Ücretsiz/Premium kuralı `AppSettings.activeTopics/activeTheme` + `premium` bayrağında (widget da
  okur); orta/büyük Günün Kelimesi ve Seri widget'ı Premium; günlük haklar `DailyUsage` (koç, av, pratik).
  Diller ve paylaşım herkese ücretsiz. Yol haritası 50 gün (`PathPlan.totalDays`): 1–10 ücretsiz (`PathPlan.freeDays`),
  11–50 Premium; Premium biterse süren gün bitirilebilir, yenisi başlamaz.
  İmzasız CI derlemesi `SIDELOAD` derleme bayrağıyla gelir: satın alma çalışmadığı için Premium
  Ayarlar → Destek ve hakkında → Geliştirici'den açılır/kapanır; TestFlight/App Store derlemesinde bu kod yok.
- Hesap (isteğe bağlı): `App/Account.swift` (Firebase Auth + Firestore REST, SDK yok; Apple, Google ve
  Facebook ile giriş (Google/Facebook ASWebAuthenticationSession ile; Facebook yalnızca isteğe bağlı
  `FACEBOOK_APP_ID` secret'ı → Info.plist `FacebookAppID` varsa görünür), yedek `users/{uid}` belgesinde), arayüz `App/AccountSection.swift` (Ayarlar → Hesap; geri
  bildirim penceresi Ayarlar → Destek ve hakkında'da). Firebase ayarı `ios/App/GoogleService-Info.plist` commit edilmez; CI
  `FIREBASE_PLIST_B64` secret'ından yazar, yoksa giriş kapalı derlenir. SIDELOAD'da Apple ile giriş
  gizli. Kurulum: `docs/GIRIS.md` (adım adım: `docs/APPLE_KURULUM.md`, `docs/FACEBOOK_KURULUM.md`). Geri bildirim adresi `Brand.feedbackEmail`.
- Mağaza: metinler `docs/MAGAZA.md`, gizlilik `docs/GIZLILIK.md` (kopyası `site/gizlilik.html`,
  birlikte güncellenir), güvenlik denetimi `docs/GUVENLIK.md`. Asıl site https://lida.media/ (QR kod
  `Brand.shareURL`, uygulamadaki gizlilik bağlantısı `Links.privacy` = `#privacy`, koşullar `#terms`):
  Cloudflare Worker `lida-site` (yalnızca statik `index.html`, panelden "New deployment" ile yüklenir);
  kaynağı depo dışında `~/Masaüstü/lida-site-gemini/yayin/index.html`. Gizlilik metni değişince o
  sayfa da güncellenir. Eski `site/` https://salihboz02.github.io/polyglow/ adresinde yedek (ayrı public
  depo salihboz02/polyglow, GitHub Pages); değişince `python3 tools/publish_site.py` ile gönderilir
  (tek commit, noreply kimliğiyle; force push yok).
- Scriptable sürümü (`scriptable/eng.template.js`) Mac'siz eski alternatif; JS'i Browser pane'de yerel
  http.server üzerinden sahte Scriptable API ile test et.
- Görseller: `python3 tools/make_backgrounds.py` (tema manzaraları), `python3 tools/make_icon.py`
  (simge: normal, koyu, tinted; site görselleri).
  35 fotoğraf teması kullanıcıdan gelir (Claude tema görseli üretmez): `art-src/temalar/themes.json` (+ commit
  edilmeyen jpg'ler) → `python3 tools/import_themes.py` (tek görsel, gece hali yok; `WordTheme.isPhoto/isLightPhoto`,
  kare kırpma `focusY`); make_backgrounds.py bunlara dokunmaz. Temalar 5 kategoride (`ThemeFamily`: Doğa, Gece,
  Tatlı, Macera, Sade; renk temaları `isColor`, Sade'de). Eski çizim temalarından yalnız 5'i kaldı (lake, sakura,
  bosphorus, neon, kitten; gündüz/gece görselli, make_backgrounds.py yalnız bunları çizer). Ücretsiz 8 tema: lake,
  sakura, bosphorus, neon, kitten, rainycar, mistlake, auto; geri kalan her şey (violet dahil) Premium.
  Kayıtta artık olmayan tema adı `.fallback`'e (lake) düşer.
