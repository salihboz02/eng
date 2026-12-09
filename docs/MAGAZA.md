# LIDA — App Store sayfası

App Store Connect'te uygulama kaydını açarken ve ilk sürümü gönderirken buradaki metinleri kullan.
Karakter sınırları App Store Connect'inkiler; parantez içindeki sayılar metnin uzunluğu.

## Kimlikler

| | Değer | Not |
|---|---|---|
| Görünen ad | LIDA | Ana ekranda görünen ad (`CFBundleDisplayName`); açılımı Learn It Daily, Anywhere; eski adı Polyglow |
| Mağaza adı | dile göre | Aşağıdaki "Ad, alt başlık ve anahtar kelimeler" bölümü |
| Paket kimliği | `com.example.eng` → hesap açılınca `<senin-önekin>.eng` | CI'da `BUNDLE_PREFIX` secret'ı ile değişir; sonradan değiştirilemez |
| Ürünler | `lida.premium.yearly`, `lida.premium.monthly` (iki abonelik) | Adımlar: [PREMIUM.md](PREMIUM.md) |
| Bağlantı adresi | `lida://` (eski `polyglow://` ve `eng://` da çalışır) | Widget'lar kullanır |
| Kategori | Eğitim (birincil), Başvuru (ikincil) | |
| Yaş derecesi | 4+ | Reklam, sohbet, kullanıcılar arası içerik yok. YDT seçimi lise öğrencisi kullanıcıları ima eder; uygulama 4+ kalır ve veri toplamaz (yedek isteğe bağlı) |
| Fiyat | Ücretsiz, uygulama içi satın alma var | |
| Uygulama gizliliği | Giriş açıksa e-posta, ad, kullanıcı kimliği, ilerleme yedeği; takip yok | [Aşağıda](#uygulama-gizliliği-app-privacy) · [GIZLILIK.md](GIZLILIK.md) |

**Ad müsait mi?** App Store'da aynı ad başka uygulamadaysa kayıt açılmaz. Kayıt açarken
aşağıdaki "LIDA: Kelime Öğren" adını dene; olmazsa "LIDA – Kelime Widget'ı" ya da "LIDA Words".
LIDA, "Learn It Daily, Anywhere" sözünün baş harfleri.

**Sınav adları (marka):** YDS, YÖKDİL, YDT (ÖSYM), TOEFL (ETS), IELTS (British Council, IDP,
Cambridge) başkalarının markasıdır. Bu adlar mağaza **adında, alt başlıkta ve anahtar kelimelerde
kullanılmaz** (Apple 2.3.7: başkasının markası anahtar kelimede reddedilir). Yalnızca açıklamada,
paketin içeriğini anlatmak için ve aşağıdaki bağımsızlık uyarısıyla birlikte geçer. Bu yüzden
anahtar kelimelerdeki eski `yds` çıkarıldı, yerine `sınav` kondu.

## Bağlantılar

Tanıtım sayfası `site/` klasöründe (QR kodun açtığı sayfa); salihboz02/polyglow deposundan GitHub
Pages ile yayında. `site/` değişince `python3 tools/publish_site.py` ile güncellenir.

- **Destek URL'si:** `https://lida.media/`
- **Pazarlama URL'si:** aynı sayfa
- **Gizlilik politikası URL'si:** `https://lida.media/#privacy`

Site ayrı bir public depoda olduğu için eng deposu gizli yapılsa da bu bağlantılar açılır.

Uygulama yayınlanınca `ios/Shared/Brand.swift` içindeki `shareURL`, App Store bağlantısıyla
(`https://apps.apple.com/app/id<numara>`) değiştirilir. Kartlardaki QR kod o zaman doğrudan
mağazayı açar.

## Ad, alt başlık ve anahtar kelimeler (8 dil)

App Store Connect → uygulama bilgileri → her yerelleştirme. Ad ve alt başlık en çok 30, anahtar
kelimeler en çok 100 karakter (virgülle, boşluksuz). Ad ve alt başlıktaki kelimeler anahtar
kelimelerde tekrarlanmaz (Apple hepsini birlikte arar). Başka markalar (sınav adları, rakip
uygulamalar) bu üç alanda yok.

**Türkçe** (`tr`)
- Ad (18/30): LIDA: Kelime Öğren
- Alt başlık (28/30): Her gün yeni kelime, 8 dilde
- Anahtar kelimeler (97/100): `ingilizce,ispanyolca,almanca,fransızca,italyanca,japonca,korece,widget,sözlük,sınav,telaffuz,kart`

**İngilizce** (`en`)
- Ad (23/30): LIDA: Daily Word Widget
- Alt başlık (24/30): Learn It Daily, Anywhere
- Anahtar kelimeler (95/100): `vocabulary,spanish,german,french,italian,japanese,korean,turkish,flashcards,language,lockscreen`

**İspanyolca** (`es`)
- Ad (24/30): LIDA: Widget de palabras
- Alt başlık (24/30): Aprende idiomas cada día
- Anahtar kelimeler (99/100): `vocabulario,inglés,alemán,francés,italiano,japonés,coreano,turco,diccionario,tarjetas,pronunciación`

**Almanca** (`de`)
- Ad (20/30): LIDA: Vokabel-Widget
- Alt başlık (28/30): Jeden Tag neue Wörter lernen
- Anahtar kelimeler (96/100): `englisch,spanisch,französisch,italienisch,japanisch,koreanisch,türkisch,sprachen,wortschatz,quiz`

**Fransızca** (`fr`)
- Ad (28/30): LIDA : Widget de vocabulaire
- Alt başlık (24/30): Un mot par jour, partout
- Anahtar kelimeler (99/100): `anglais,espagnol,allemand,italien,japonais,coréen,turc,langues,apprendre,dictionnaire,prononciation`

**İtalyanca** (`it`)
- Ad (22/30): LIDA: Widget di parole
- Alt başlık (25/30): Impara parole ogni giorno
- Anahtar kelimeler (98/100): `inglese,spagnolo,tedesco,francese,giapponese,coreano,turco,lingue,vocabolario,dizionario,pronuncia`

**Japonca** (`ja`)
- Ad (13/30): LIDA：単語ウィジェット
- Alt başlık (13/30): 毎日どこでも単語を覚えよう
- Anahtar kelimeler (72/100): `英語,スペイン語,ドイツ語,フランス語,イタリア語,韓国語,トルコ語,外国語,語学,辞書,暗記,発音,フラッシュカード,ロック画面,クイズ,勉強`

**Korece** (`ko`)
- Ad (11/30): LIDA: 단어 위젯
- Alt başlık (13/30): 매일 어디서나 단어 학습
- Anahtar kelimeler (63/100): `영어,스페인어,독일어,프랑스어,이탈리아어,일본어,터키어,외국어,어휘,암기,발음,플래시카드,잠금화면,퀴즈,사전,공부`

## Türkçe

**Ad** (18/30): LIDA: Kelime Öğren

**Alt başlık** (28/30): Her gün yeni kelime, 8 dilde

**Anahtar kelimeler** (97/100):
`ingilizce,ispanyolca,almanca,fransızca,italyanca,japonca,korece,widget,sözlük,sınav,telaffuz,kart`

**Tanıtım metni** (135/170):
Her gün yeni bir kelime: 48 temalı widget'lar, günlük görevler, oyunlar ve her
öğrendiğin kelimenin bir yıldız olduğu kişisel gökyüzün.

**Açıklama:**

> LIDA, telefonu her açışında sana yeni bir kelime öğretir. Kilit ekranında, ana ekranda ve
> uygulamada; kelime, okunuşu, anlamı ve örnek cümlesiyle.
>
> 8 DİL, HER YÖNDE
> Ana dilini ve öğrenmek istediğin dili sen seç: İngilizce, İspanyolca, Almanca, Fransızca,
> İtalyanca, Japonca, Korece ve Türkçe. Japonca ve Korecede okunuşlar da yazılı.
>
> TEMALI WIDGET'LAR
> Doğa, Gece, Tatlı, Macera ve Sade kategorilerinde 48 tema: dağ gölü, Boğaz, Kyoto, sisli göl,
> İstanbul gecesi, bulutta kedi, yağmurda klasik araba, neon şehir… 35'i fotoğraf teması. Telefon
> koyu moddayken çizilen manzaraların gece hali gelir. Her widget'ın temasını ayrı seç.
>
> GÖREVLER VE GÖKYÜZÜN
> Her gün üç yeni görev, gün serisi, seviyeler ve rozetler. Öğrendiğin her kelime kişisel
> gökyüzünde bir yıldız olur; her on yıldız bir takımyıldız.
>
> 50 GÜNLÜK YOL HARİTASI
> Her gün ders ve oyun görevleriyle bir adım; yıldız topla, haftada bir sandık aç. İlk 10 gün
> ücretsiz.
>
> PRATİK OYUNLARI
> Dokuz oyun: hızlı test, dinle ve bul, boşluk doldur, harfleri diz, süreli eşleştirme, doğru mu
> yanlış mı, dikte, kelime yağmuru ve hafıza kartları. Aralıklı tekrar kutuları unuttuğun
> kelimeleri tam zamanında geri getirir.
>
> SINAV PAKETLERİ
> YDS/YÖKDİL, YDT ve IELTS/TOEFL için 1540 sınav kelimesi; ünitelere ve 20 kelimelik bölümlere
> ayrılmış. Her bölümde kelime kartları, bölüm testi ve eş anlamlı testi var. Hedefini ilk açılışta
> ya da Ayarlar'dan seç; paketler İngilizce–Türkçe çiftinde, Dersler sekmesindeki "Sınavım"
> kartında. Her paketin ilk bölümü ve testleri ücretsiz.
>
> KAMERAYLA KELİME AVI
> Kamerayı bir nesneye tut, öğrendiğin dildeki adını gör, koleksiyonuna ekle.
>
> TELAFFUZ KOÇU
> Kelimeyi söyle, telaffuzunu puanlasın; doğru söyleyişi dinleyip tekrar dene.
>
> PAYLAŞ
> Günün kelimesini, "bil bakalım" sorusunu, gökyüzünü ya da rozetini Instagram hikayesi ve
> WhatsApp durumu için hazır kartlarla paylaş.
>
> GİZLİLİĞİN SENİN
> Hesap gerekmez, reklam yok, takip yok. İlerlemen telefonunda durur; istersen Apple, Google ya da
> Facebook ile girip buluta yedeklersin.
>
> LIDA PREMIUM
> Bütün kategoriler (Duygular ve ilişkiler, İş, Seyahat, Sağlık, Mühendislik, Akademik/YDS), bütün
> temalar, sınav paketlerinin bütün bölümleri, yol haritasının 11–50. günleri, orta ve büyük
> Günün Kelimesi widget'ı, Seri ve görevler widget'ı, 6 farklı uygulama simgesi; sınırsız ders,
> pratik, kelime avı, telaffuz koçu ve favori. Yıllık (1 hafta ücretsiz deneme) ya da aylık. Abonelik, dönem bitmeden en az 24 saat
> önce iptal edilmezse kendiliğinden yenilenir; App Store hesap ayarlarından yönetilir.
>
> Sınav paketleri bağımsız olarak hazırlanmıştır; ÖSYM, ETS, British Council, IDP ve Cambridge ile
> bağlantılı değildir. Sınav adları sahiplerinin markasıdır.
>
> Kullanım koşulları: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

## English

**Name** (23/30): LIDA: Daily Word Widget

**Subtitle** (24/30): Learn It Daily, Anywhere

**Keywords** (95/100):
`vocabulary,spanish,german,french,italian,japanese,korean,turkish,flashcards,language,lockscreen`

**Promotional text** (130/170):
A new word every day: widgets in 48 themes, daily quests, mini games and a personal
sky where every word you learn becomes a star.

**Description:**

> LIDA teaches you a new word every time you pick up your phone: on your Lock Screen, Home
> Screen and in the app, with pronunciation, meaning and an example sentence.
>
> 8 LANGUAGES, ANY DIRECTION
> Choose your native language and the one you want to learn: English, Spanish, German, French,
> Italian, Japanese, Korean or Turkish. Japanese and Korean words come with readings.
>
> THEMED WIDGETS
> 48 themes across Nature, Night, Cute, Adventure and Minimal: mountain lake, the Bosphorus,
> Kyoto, a misty lake, Istanbul at night, a cat on a cloud, a classic car in the rain, neon city… 35 of them are
> photo themes. In Dark Mode the illustrated scenes switch to their night version. Theme every
> widget on its own.
>
> QUESTS AND YOUR SKY
> Three new quests every day, streaks, levels and badges. Every word you learn becomes a star in
> your own sky; every ten stars form a constellation.
>
> 50-DAY ROADMAP
> One step a day with lesson and game goals; collect stars and open a chest every week. The
> first 10 days are free.
>
> PRACTICE GAMES
> Nine games: quick quiz, listen and pick, fill the gap, spell it, timed matching, true or false,
> dictation, word rain and memory cards. Spaced-repetition boxes bring back the words you forget
> right on time.
>
> EXAM PACKS
> 1,540 exam words for YDS/YÖKDİL, YDT and IELTS/TOEFL, grouped into units and 20-word sections.
> Every section has word cards, a section test and a synonym test. Pick your goal when you first
> open the app or in Settings; the packs are for English–Turkish and live in the "My exam" card on
> the Lessons tab. The first section of every pack and its tests are free.
>
> CAMERA WORD HUNT
> Point your camera at an object and see its name in the language you are learning.
>
> PRONUNCIATION COACH
> Say the word and get a score; listen to the right pronunciation and try again.
>
> SHARE
> Share the word of the day, a "guess what" quiz, your sky or a badge with cards made for
> Instagram Stories and WhatsApp Status.
>
> YOUR PRIVACY
> No account needed, no ads, no tracking. Your progress stays on your iPhone, or sign in with
> Apple, Google or Facebook to back it up.
>
> LIDA PREMIUM
> All categories, all themes, every section of the exam packs, days 11–50 of the roadmap, medium
> and large Word of the Day widgets, the Streak & quests widget, 6 alternate app icons, and unlimited lessons, practice,
> word hunt, coach and favorites.
> Yearly (1-week free trial) or monthly. Subscriptions renew automatically unless cancelled at
> least 24 hours before the end of the period; manage them in your App Store account settings.
>
> The exam packs are prepared independently and are not affiliated with ÖSYM, ETS, the British
> Council, IDP or Cambridge. Exam names are trademarks of their respective owners.
>
> Terms of use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

## Ekran görüntüleri

iPhone için 6,9 inç (1320×2868) ekran görüntüleri yeterli; App Store küçük ekranlara kendisi
küçültür. Önerilen sıra (her birinin üstünde kısa bir başlık):

1. **"Kilit ekranında her gün yeni bir kelime"**: Dağ gölü teması, kilit ekranı widget'ları.
2. **"Gündüz ve gece manzaraları"**: çizilen bir temayla aynı ana ekran, açık ve koyu modda yan yana
   (fotoğraf temalarının gece hali yok).
3. **"Her widget'a ayrı tema"**: Doğa, Tatlı ve Macera gibi farklı kategorilerden üç widget.
4. **"8 dil, her yönde"**: açılış ekranının dil seçimi.
5. **"Görevler, seri ve gökyüzün"**: İlerleme sekmesi.
6. **"Dokuz oyunla pekiştir"**: Pratik sekmesi ve bir oyun (ör. kelime yağmuru).
7. **"Kamerayla kelime avı"**: kameranın bir nesneyi tanıdığı an.
8. **"Arkadaşlarınla paylaş"**: hikaye ve "bil bakalım" kartları.
9. **"50 günlük yol haritası"**: İlerleme sekmesinin üstündeki yol; tamamlanan günler, nabız atan
   aktif gün ve sandık düğümü.
10. **"Uygulamayı gezdiren tur"**: tanıtım turunun bir adımı (karartılmış ekranda vurgulanan kelime
    kartı ve balon).

App Store en çok 10 ekran görüntüsü kabul eder; ilk üçü aramada görünür, en güçlüleri başa koy.

Ekran görüntüleri için gerçek bir iPhone'da ekran görüntüsü al (yan tuş + ses açma). Başlıklar ve
çerçeve sonra eklenebilir.

## Uygulama gizliliği (App Privacy)

App Store Connect → Uygulama Gizliliği. Bu yanıtlar giriş açık derlemeye göre
(`FIREBASE_PLIST_B64` secret'ı var, [GIRIS.md](GIRIS.md)). Giriş kapalı derlenirse yanıt
"Veri toplanmıyor" olur.

| Veri türü | Ne için | Kimliğe bağlı | Takip |
|---|---|---|---|
| İletişim bilgisi → E-posta adresi | Uygulama işlevi (hesap) | Evet | Hayır |
| İletişim bilgisi → Ad | Uygulama işlevi (hesap) | Evet | Hayır |
| Tanımlayıcılar → Kullanıcı kimliği | Uygulama işlevi (hesap) | Evet | Hayır |
| Kullanıcı içeriği → Diğer kullanıcı içeriği | Uygulama işlevi (ilerleme yedeği) | Evet | Hayır |

Başka veri yok: konum, kişiler, fotoğraf, ses, kullanım verisi, tanılama toplanmaz. Geri bildirim
kullanıcının kendi Mail uygulamasından giden bir e-posta; Apple'ın isteğe bağlı bildirim koşullarına
uyduğu için ayrıca beyan gerekmez. Aynı bilgiler `ios/Shared/PrivacyInfo.xcprivacy` içinde de yazılı.

## İnceleme notu (App Review)

> LIDA hesap gerektirmez. Ayarlar → Hesap'taki Apple, Google ya da Facebook ile giriş isteğe bağlıdır
> ve yalnızca ilerlemeyi yedekler; hesap aynı yerden "Hesabı sil" ile uygulamanın içinde silinir.
> Premium özellikleri denemek için ödeme ekranındaki sandbox satın alma kullanılabilir.
> Ödeme ekranı her zaman kapatılabilir; ücretsiz sürüm tam kullanılabilir. Kamera kelime avı ve
> telaffuz koçu için izin istenir; görüntü ve ses telefon dışına gönderilmez (konuşma tanıma
> Apple'ın hizmetini kullanabilir).
