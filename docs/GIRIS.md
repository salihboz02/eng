# Giriş ve bulut yedeği (Firebase) kurulumu

Ayarlar → Hesap'taki Apple ve Google ile giriş Firebase'i kullanır. Kurulum yapılmazsa uygulama
girişsiz derlenir ve geri kalan her şey aynen çalışır. Bütün adımlar ücretsiz (Firebase Spark planı).

## 1. Firebase projesi

1. <https://console.firebase.google.com> → **Proje ekle** → ad: `Polyglow`.
2. Google Analytics'i **kapat**. Gerek yok, veri toplamayalım.

## 2. Giriş yöntemleri

Authentication → **Başlayın** → **Oturum açma yöntemi**:
- **Google**: Etkinleştir, listeden bir destek e-postası seç, Kaydet.
- **Apple**: Etkinleştir, Kaydet. Diğer alanları şimdilik boş bırak (7. adım).

Authentication → **Ayarlar** → **Kullanıcı hesabı bağlama** → "Her kimlik sağlayıcı için birden
fazla hesap oluştur" seç. Böylece aynı e-postayla Apple ve Google ayrı hesap olur, giriş takılmaz.

## 3. iOS uygulaması ve ayar dosyası

1. Proje ayarları → **Uygulamalarınız** → iOS simgesi.
2. Apple paket kimliği: `com.example.eng`. Geliştirici hesabı açılınca `<BUNDLE_PREFIX>.eng` ile bir
   iOS uygulaması daha ekle.
3. **GoogleService-Info.plist**'i indir. Google'ı 2. adımda açtıktan **sonra** indir, yoksa içinde
   Google girişi için gereken `CLIENT_ID` olmaz.
4. "Firebase SDK ekle" adımlarını atla. SDK kullanmıyoruz.

## 4. Firestore (yedeklerin durduğu yer)

1. Firestore Database → **Veritabanı oluştur** → konum `eur3 (Europe)` → **üretim modu**.
2. **Kurallar** sekmesine şunu yapıştır → **Yayınla**:

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{uid} {
      allow read, delete: if request.auth != null && request.auth.uid == uid;
      allow create, update: if request.auth != null && request.auth.uid == uid
        && request.resource.data.keys().hasOnly(['backup', 'updatedAt', 'app'])
        && request.resource.data.backup is string
        && request.resource.data.backup.size() < 1000000;
    }
  }
}
```

Bu kurallarla herkes yalnızca kendi yedeğini okur ve yazar.

## 5. GitHub secret'ı

Dosyayı repoya koyma. CI onu secret'tan yazar. Secret'ın değeri iki türlü olabilir:

- **En kolayı:** `GoogleService-Info.plist`'i bir metin düzenleyicide aç, içeriğin tamamını kopyala.
- **Ya da** base64 hali (sondaki `echo`, zsh'in satır sonuna `%` koymasını önler):

```bash
base64 -w0 ~/İndirilenler/GoogleService-Info.plist; echo
```

Sonra:
1. github.com/salihboz02/eng → **Settings** → **Secrets and variables** → **Actions** →
   **New repository secret** (varsa `FIREBASE_PLIST_B64`'ün yanındaki kalemle güncelle).
2. Name: `FIREBASE_PLIST_B64`, Secret: kopyaladığın metin.

Linux'ta dosyanın tamamını tek komutla panoya alıp secret alanına yapıştırabilirsin (ekrana yazmaz):

```bash
xclip -selection clipboard < ~/İndirilenler/GoogleService-Info.plist
```

CI kopyalarken araya giren boşlukları ve `%` işaretini kendisi temizler. Değer bozuksa deneme
derlemesi girişsiz sürer ve "Firebase ayarını yaz" adımı sarı bir uyarıyla değerin neye benzediğini
(JSON, web ayarı, tek anahtar…) söyler; TestFlight derlemesi aynı durumda durur.

Sonraki push'ta CI logunda "Firebase ayarı yazıldı (giriş açık)" görünür.

## 6. Telefonda dene

- İmzasız deneme derlemesinde (iloader) yalnızca **Google ile giriş** var. Ücretsiz Apple hesabı
  "Apple ile giriş" iznini veremediği için o düğme gizli.
- Ayarlar → Hesap → Google ile giriş yap → Şimdi yedekle. Firestore'da `users/<kimlik>` belgesi
  görünmeli.

## 7. Mağaza öncesi (geliştirici hesabı açılınca)

1. **Apple ile giriş**: Apple Developer → Identifiers → uygulamanın kimliğinde "Sign in with Apple"
   işaretli olmalı. Otomatik imzalama genelde kendisi açar.
2. **Hesap silmede Apple yetkisini geri alma** (App Store bunu ister):
   1. Apple Developer → Keys → "Sign in with Apple" işaretli bir anahtar (.p8) oluştur.
   2. Firebase → Authentication → Apple → "OAuth kod akışı yapılandırması" alanına Apple ekip
      kimliğini, anahtar kimliğini ve özel anahtarı gir.
3. **API anahtarını kısıtla**:
   1. Google Cloud Console → APIs & Services → Credentials → "iOS key (auto created by Firebase)".
   2. Application restrictions: iOS apps, paket kimliğini ekle.
   3. API restrictions: Identity Toolkit API, Token Service API, Cloud Firestore API.

   Deneme derlemesinde iloader paket kimliğini değiştirdiği için bu kısıtlamayı mağaza
   sürümünden önce yap.
