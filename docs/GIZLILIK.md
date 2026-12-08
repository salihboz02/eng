# LIDA — Gizlilik Politikası

*Son güncelleme: 8 Aralık 2026*

LIDA, kilit ekranında, ana ekranda ve uygulamada her gün yeni bir kelime gösteren bir iPhone
uygulamasıdır (eski adları: Polyglow, eng). LIDA'yı hesap açmadan kullanabilirsin; **giriş yapmazsan LIDA
hiçbir kişisel veri toplamaz.** Reklam göstermez, analiz veya takip aracı kullanmaz. İstersen Apple
ya da Google ile giriş yapıp ilerlemeni yedekleyebilirsin; o zaman "Hesap ve yedekleme" bölümü geçerlidir.

Bu metnin tanıtım sayfasındaki kopyası: `site/gizlilik.html`. İkisi birlikte güncellenir.

## Telefonunda saklananlar

Şunlar yalnızca telefonunda saklanır:
- seçtiğin diller, seviye, kategoriler, sınav hedefi, tema ve hatırlatma saati;
- "biliyorum" dediğin kelimeler ve kelime avı koleksiyonun;
- ilerlemen: deneyim puanı (XP), seviye, gün serisi, son 120 günün etkinliği, günlük görevler,
  rozetler, gökyüzündeki yıldızlar, tekrar kutuları, yol haritası ilerlemesi ve oyun rekorları;
- ücretsiz sürümün günlük kullanım sayaçları.

Uygulama ile widget'lar bu bilgileri telefonun içindeki ortak bir alanda (App Group) paylaşır.
Uygulamayı silince bunlar da silinir.

## Bildirimler

Hatırlatmayı açarsan, seçtiğin saatte günün kelimesiyle bir bildirim gelir; gün içinde de kısa
hatırlatmalar gelebilir (hepsi hatırlatmayla birlikte Ayarlar'dan kapanır). Bildirimler telefonun kendisinde
zamanlanır; bir sunucudan gönderilmez.

## Kamera (kelime avı)

Kamera görüntüsü, nesneyi tanımak için telefonun içinde Apple'ın Vision özelliğiyle işlenir.
Görüntü kaydedilmez ve hiçbir yere gönderilmez. Bir avı paylaşmak istersen, o anki kare yalnızca
paylaşım kartını hazırlamak için telefonda kullanılır.

## Paylaşım kartları ve Fotoğraflar

Paylaşım kartları telefonunda çizilir. Kartta yalnızca ekranda gördüklerin bulunur (kelime,
yıldız sayısı, seviye, seri, rozet ya da paylaşmayı seçtiğin av fotoğrafı); konum veya başka bir
bilgi eklenmez. Kartı nereye göndereceğine sen karar verirsin. "Görseli Kaydet"i seçersen
LIDA yalnızca fotoğraflarına ekleme izni ister; fotoğraflarını göremez.

## Mikrofon ve konuşma tanıma (telaffuz koçu)

Söylediğin kelime, Apple'ın konuşma tanıma özelliğiyle yazıya çevrilir. Telefon destekliyorsa bu
işlem önce telefonda yapılır. Telefonda yapılamazsa (telefon desteklemiyorsa ya da tanıma
başarısız olursa) ses, Apple'ın konuşma tanıma hizmetine gönderilebilir (Apple'ın gizlilik
politikası geçerlidir). LIDA sesi kaydetmez ve saklamaz.

## Çeviri

Kelime avında sözlükte olmayan bir kelime, iOS 18 ve sonrasında Apple'ın Çeviri (Translation)
özelliğiyle ana diline çevrilir. LIDA bu metni kendi sunucusuna göndermez.

## Hesap ve yedekleme (isteğe bağlı)

Ayarlar'dan Apple ya da Google ile giriş yaparsan:
- giriş, Google'ın Firebase Authentication hizmetiyle yapılır. Firebase'e bir kullanıcı kimliği ve
  e-posta adresin kaydedilir (Apple ile girişte "E-postamı Gizle"yi seçersen Apple'ın verdiği gizli
  adres kullanılır);
- ilerlemen (ayarların, bildiğin kelimeler, XP, seri, görevler, rozetler, yıldızlar, tekrar kutuları,
  yol haritası ilerlemesi, oyun rekorları, kelime avı koleksiyonu) başka bir telefonda geri
  gelebilmesi için Google Cloud Firestore'da hesabına bağlı olarak saklanır.
  Bu kayda yalnızca senin hesabın erişebilir;
- bu bilgiler reklam, analiz ya da takip için kullanılmaz, satılmaz, kimseyle paylaşılmaz. Firebase
  Google'ın hizmetidir; Google'ın gizlilik koşulları da geçerlidir;
- Ayarlar → Hesap → "Hesabı sil" ile hesabını ve buluttaki bütün kayıtlarını istediğin zaman
  silebilirsin. Çıkış yaparsan telefonundaki ilerleme yerinde kalır.

## Satın alımlar

LIDA Premium satın alımları tamamen Apple tarafından işlenir. Ödeme bilgilerine erişimimiz
yoktur; uygulama yalnızca Premium'un açık olup olmadığını Apple'dan öğrenir.

## Çocuklar

LIDA çocuklardan bilerek veri toplamaz. Hesap açmak isteğe bağlıdır; giriş yapılmadıkça hiçbir
kişisel veri toplanmaz.

## İletişim

Soru, istek ve geri bildirim için: <eng.feedback@gmail.com>

---

## Privacy Policy (English summary)

LIDA (formerly Polyglow, eng) can be used without an account; if you don't sign in, it does not collect any
personal data. There are no ads, analytics or tracking. Your settings (including your exam goal)
and progress (XP, streak, quests, badges, stars, review boxes) stay on your device and are
shared only with the app's own widgets. Reminders (a daily one and, while it is on, short ones
during the day; turning off the reminder in Settings stops both) are local notifications
scheduled on your iPhone.
Camera frames are processed on-device with Apple's Vision framework and are never stored or sent;
if you share a hunt, that frame is used on-device only to draw the share card. Share cards are
drawn on your iPhone and contain only what you see; saving one asks for add-only access to Photos.
Speech for the pronunciation coach is transcribed with Apple's Speech framework, on your iPhone
first when supported. If that can't be done on the device (not supported, or recognition fails),
the audio may be sent to Apple's speech recognition service (Apple's privacy policy applies).
LIDA does not record or store audio. Translations use Apple's Translation framework. Purchases
are processed entirely by Apple. Optional account: if you sign in with Apple or Google, sign-in is
handled by Google Firebase Authentication (a user ID and your email address, or Apple's private
relay address), and your progress is backed up to Google Cloud Firestore under your account so it
can be restored on another device. It is never used for ads, analytics or tracking, never sold or
shared, and you can delete the account and all cloud data in Settings → Account → Delete account.
Contact: <eng.feedback@gmail.com>
