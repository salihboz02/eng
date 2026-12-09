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
- Ad (28/30): LIDA: Word of the Day Widget ("Daily Word Widget" başkasında kayıtlı çıktı)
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

**Name** (28/30): LIDA: Word of the Day Widget ("LIDA: Daily Word Widget" başkasında kayıtlı)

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

## Diğer diller: tanıtım metni ve açıklama

Her açıklamanın sonuna `Terms/EULA` ve gizlilik bağlantısı eklendi. Sınav paketleri yalnız İngilizce–Türkçe olduğu için bu dillerde anılmaz.

### es — Español

**Promotional text:** Una palabra nueva cada día: widgets con 48 temas, misiones diarias, minijuegos y un cielo propio donde cada palabra aprendida se convierte en estrella.

**Description:**

LIDA te enseña una palabra nueva cada vez que miras el iPhone: en la pantalla de bloqueo, en la pantalla de inicio y en la app, con pronunciación, significado y una frase de ejemplo.

8 IDIOMAS, EN CUALQUIER DIRECCIÓN
Elige tu idioma y el que quieres aprender: inglés, español, alemán, francés, italiano, japonés, coreano o turco. El japonés y el coreano incluyen la lectura.

WIDGETS CON TEMAS
48 temas en Naturaleza, Noche, Tierno, Aventura y Minimalista; 35 de ellos son fotografías. En modo oscuro las escenas ilustradas pasan a su versión nocturna. Cada widget puede tener su propio tema.

MISIONES Y TU CIELO
Tres misiones nuevas cada día, rachas, niveles e insignias. Cada palabra que aprendes se convierte en una estrella de tu cielo; cada diez estrellas forman una constelación.

RUTA DE 50 DÍAS
Un paso al día con metas de lecciones y juegos. Los primeros 10 días son gratis.

JUEGOS DE PRÁCTICA
Nueve juegos: test rápido, escucha y elige, completa el hueco, deletrea, parejas contrarreloj, verdadero o falso, dictado, lluvia de palabras y cartas de memoria. La repetición espaciada te devuelve las palabras justo a tiempo.

CAZA DE PALABRAS CON LA CÁMARA
Apunta a un objeto y ve su nombre en el idioma que aprendes.

ENTRENADOR DE PRONUNCIACIÓN
Di la palabra, recibe una puntuación y escucha la pronunciación correcta.

COMPARTE
Comparte la palabra del día, un reto, tu cielo o una insignia con tarjetas para Instagram Stories y estados de WhatsApp.

TU PRIVACIDAD
Sin cuenta obligatoria, sin anuncios, sin rastreo. Tu progreso se queda en tu iPhone, o inicia sesión con Apple, Google o Facebook para guardar una copia.

LIDA PREMIUM
Todas las categorías y temas, los días 11–50 de la ruta, los widgets mediano y grande, el widget de racha, 6 iconos alternativos y lecciones, práctica, caza de palabras, entrenador y favoritos sin límite. Anual (1 semana de prueba gratis) o mensual. La suscripción se renueva automáticamente salvo que se cancele al menos 24 horas antes del final del periodo; gestiónala en los ajustes de tu cuenta del App Store.

Términos de uso: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacidad: https://lida.media/#privacy

### de — Deutsch

**Promotional text:** Jeden Tag ein neues Wort: Widgets in 48 Themes, tägliche Quests, Minispiele und ein eigener Himmel, in dem jedes gelernte Wort zum Stern wird.

**Description:**

LIDA bringt dir jedes Mal ein neues Wort bei, wenn du dein iPhone in die Hand nimmst: auf dem Sperrbildschirm, dem Home-Bildschirm und in der App, mit Aussprache, Bedeutung und Beispielsatz.

8 SPRACHEN, IN JEDE RICHTUNG
Wähle deine Muttersprache und die Sprache, die du lernen willst: Englisch, Spanisch, Deutsch, Französisch, Italienisch, Japanisch, Koreanisch oder Türkisch. Japanische und koreanische Wörter kommen mit Lesung.

WIDGETS MIT THEMES
48 Themes in Natur, Nacht, Niedlich, Abenteuer und Schlicht; 35 davon sind Fotos. Im Dunkelmodus wechseln die gezeichneten Szenen in ihre Nachtversion. Jedes Widget kann sein eigenes Theme haben.

QUESTS UND DEIN HIMMEL
Jeden Tag drei neue Quests, Serien, Level und Abzeichen. Jedes gelernte Wort wird ein Stern an deinem Himmel; je zehn Sterne bilden ein Sternbild.

50-TAGE-PLAN
Ein Schritt pro Tag mit Lektions- und Spielzielen. Die ersten 10 Tage sind kostenlos.

ÜBUNGSSPIELE
Neun Spiele: Schnelltest, Hören und Wählen, Lückentext, Buchstabieren, Zuordnen auf Zeit, Wahr oder falsch, Diktat, Wörterregen und Memory. Wiederholungsboxen bringen vergessene Wörter genau rechtzeitig zurück.

WÖRTERJAGD MIT DER KAMERA
Richte die Kamera auf einen Gegenstand und sieh seinen Namen in deiner Lernsprache.

AUSSPRACHE-COACH
Sprich das Wort, bekomme eine Bewertung und höre die richtige Aussprache.

TEILEN
Teile das Wort des Tages, ein Rätsel, deinen Himmel oder ein Abzeichen mit Karten für Instagram Stories und WhatsApp Status.

DEINE PRIVATSPHÄRE
Kein Konto nötig, keine Werbung, kein Tracking. Dein Fortschritt bleibt auf deinem iPhone, oder melde dich mit Apple, Google oder Facebook für ein Backup an.

LIDA PREMIUM
Alle Kategorien und Themes, Tag 11–50 des Plans, mittlere und große Widgets, das Serien-Widget, 6 alternative App-Symbole und unbegrenzte Lektionen, Übungen, Wörterjagd, Coach und Favoriten. Jährlich (1 Woche kostenlos testen) oder monatlich. Abos verlängern sich automatisch, wenn sie nicht spätestens 24 Stunden vor Ende des Zeitraums gekündigt werden; verwalte sie in deinen App-Store-Kontoeinstellungen.

Nutzungsbedingungen: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Datenschutz: https://lida.media/#privacy

### fr — Français

**Promotional text:** Un nouveau mot chaque jour : widgets en 48 thèmes, quêtes quotidiennes, mini-jeux et un ciel à vous où chaque mot appris devient une étoile.

**Description:**

LIDA vous apprend un nouveau mot chaque fois que vous prenez votre iPhone : sur l'écran verrouillé, l'écran d'accueil et dans l'app, avec la prononciation, le sens et une phrase d'exemple.

8 LANGUES, DANS TOUS LES SENS
Choisissez votre langue et celle que vous voulez apprendre : anglais, espagnol, allemand, français, italien, japonais, coréen ou turc. Les mots japonais et coréens sont accompagnés de leur lecture.

DES WIDGETS À THÈMES
48 thèmes : Nature, Nuit, Mignon, Aventure et Épuré ; 35 sont des photos. En mode sombre, les scènes dessinées passent en version nuit. Chaque widget peut avoir son propre thème.

QUÊTES ET VOTRE CIEL
Trois nouvelles quêtes par jour, séries, niveaux et badges. Chaque mot appris devient une étoile de votre ciel ; dix étoiles forment une constellation.

PARCOURS DE 50 JOURS
Une étape par jour avec des objectifs de leçons et de jeux. Les 10 premiers jours sont gratuits.

JEUX D'ENTRAÎNEMENT
Neuf jeux : quiz rapide, écouter et choisir, texte à trous, épeler, associations chronométrées, vrai ou faux, dictée, pluie de mots et memory. La répétition espacée ramène les mots oubliés au bon moment.

CHASSE AUX MOTS AVEC L'APPAREIL PHOTO
Visez un objet et voyez son nom dans la langue que vous apprenez.

COACH DE PRONONCIATION
Dites le mot, obtenez un score et écoutez la bonne prononciation.

PARTAGE
Partagez le mot du jour, une devinette, votre ciel ou un badge avec des cartes pour les Stories Instagram et les statuts WhatsApp.

VOTRE VIE PRIVÉE
Aucun compte requis, pas de publicité, pas de pistage. Votre progression reste sur votre iPhone, ou connectez-vous avec Apple, Google ou Facebook pour la sauvegarder.

LIDA PREMIUM
Toutes les catégories et tous les thèmes, les jours 11 à 50 du parcours, les widgets moyen et grand, le widget de série, 6 icônes d'app alternatives et leçons, entraînement, chasse aux mots, coach et favoris illimités. Annuel (1 semaine d'essai gratuit) ou mensuel. L'abonnement se renouvelle automatiquement sauf résiliation au moins 24 heures avant la fin de la période ; gérez-le dans les réglages de votre compte App Store.

Conditions d'utilisation : https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Confidentialité : https://lida.media/#privacy

### it — Italiano

**Promotional text:** Una parola nuova ogni giorno: widget in 48 temi, missioni quotidiane, minigiochi e un cielo tutto tuo dove ogni parola imparata diventa una stella.

**Description:**

LIDA ti insegna una parola nuova ogni volta che prendi l'iPhone: nella schermata di blocco, nella schermata Home e nell'app, con pronuncia, significato e una frase di esempio.

8 LINGUE, IN OGNI DIREZIONE
Scegli la tua lingua e quella che vuoi imparare: inglese, spagnolo, tedesco, francese, italiano, giapponese, coreano o turco. Le parole giapponesi e coreane hanno la lettura.

WIDGET A TEMA
48 temi tra Natura, Notte, Tenero, Avventura e Minimal; 35 sono fotografie. In modalità scura le scene disegnate passano alla versione notturna. Ogni widget può avere il suo tema.

MISSIONI E IL TUO CIELO
Tre nuove missioni ogni giorno, serie, livelli e badge. Ogni parola imparata diventa una stella nel tuo cielo; ogni dieci stelle nasce una costellazione.

PERCORSO DI 50 GIORNI
Un passo al giorno con obiettivi di lezioni e giochi. I primi 10 giorni sono gratuiti.

GIOCHI DI PRATICA
Nove giochi: quiz veloce, ascolta e scegli, completa la frase, scrivi la parola, abbinamenti a tempo, vero o falso, dettato, pioggia di parole e memory. Il ripasso a intervalli riporta le parole dimenticate al momento giusto.

CACCIA ALLE PAROLE CON LA FOTOCAMERA
Inquadra un oggetto e scopri il suo nome nella lingua che stai imparando.

COACH DI PRONUNCIA
Pronuncia la parola, ricevi un punteggio e ascolta la pronuncia corretta.

CONDIVIDI
Condividi la parola del giorno, un indovinello, il tuo cielo o un badge con schede per le Storie di Instagram e lo stato di WhatsApp.

LA TUA PRIVACY
Nessun account obbligatorio, niente pubblicità, nessun tracciamento. I tuoi progressi restano sull'iPhone, oppure accedi con Apple, Google o Facebook per salvarne una copia.

LIDA PREMIUM
Tutte le categorie e i temi, i giorni 11–50 del percorso, i widget medio e grande, il widget della serie, 6 icone alternative e lezioni, pratica, caccia alle parole, coach e preferiti illimitati. Annuale (1 settimana di prova gratuita) o mensile. L'abbonamento si rinnova automaticamente se non viene disdetto almeno 24 ore prima della fine del periodo; gestiscilo nelle impostazioni del tuo account App Store.

Termini di utilizzo: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy: https://lida.media/#privacy

### ja — 日本語

**Promotional text:** 毎日ひとつ新しい単語を。48テーマのウィジェット、デイリークエスト、ミニゲーム、そして覚えた単語が星になるあなただけの夜空。

**Description:**

LIDAは、iPhoneを手に取るたびに新しい単語を届けます。ロック画面、ホーム画面、アプリで、発音・意味・例文と一緒に覚えられます。

8言語、どの組み合わせでも
母語と学びたい言語を選べます：英語、スペイン語、ドイツ語、フランス語、イタリア語、日本語、韓国語、トルコ語。日本語と韓国語には読みが付きます。

テーマ付きウィジェット
自然・夜・かわいい・冒険・シンプルの48テーマ（うち35は写真）。ダークモードではイラストの風景が夜バージョンに変わります。ウィジェットごとにテーマを選べます。

クエストとあなたの夜空
毎日3つの新しいクエスト、連続記録、レベル、バッジ。覚えた単語はあなたの夜空の星になり、10個で星座ができます。

50日間ロードマップ
レッスンとゲームの目標で1日1ステップ。最初の10日間は無料です。

練習ゲーム
クイック問題、聞いて選ぶ、穴埋め、つづり、タイムアタック組み合わせ、正誤問題、ディクテーション、単語の雨、神経衰弱の9種類。間隔反復で忘れかけた単語がちょうどいい時に戻ってきます。

カメラで単語探し
カメラを物に向けると、学習中の言語での名前が表示されます。

発音コーチ
単語を声に出すとスコアが出て、正しい発音を聞けます。

シェア
今日の単語、クイズ、あなたの夜空やバッジを、InstagramストーリーズやWhatsAppステータス用のカードで共有できます。

プライバシー
アカウント不要、広告なし、トラッキングなし。進捗はiPhoneに保存されます。Apple、Google、Facebookでサインインしてバックアップすることもできます。

LIDA PREMIUM
すべてのカテゴリとテーマ、ロードマップ11〜50日目、中・大サイズのウィジェット、連続記録ウィジェット、6種類の代替アプリアイコン、レッスン・練習・単語探し・コーチ・お気に入りが無制限に。年額（1週間無料トライアル付き）または月額。期間終了の24時間前までに解約しない限り自動更新されます。App Storeのアカウント設定で管理できます。

利用規約：https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
プライバシー：https://lida.media/#privacy

### ko — 한국어

**Promotional text:** 매일 새로운 단어 하나: 48가지 테마 위젯, 일일 퀘스트, 미니게임, 그리고 배운 단어가 별이 되는 나만의 밤하늘.

**Description:**

LIDA는 iPhone을 들 때마다 새로운 단어를 알려 줍니다. 잠금 화면, 홈 화면, 앱에서 발음, 뜻, 예문과 함께 배우세요.

8개 언어, 어떤 방향으로든
모국어와 배우고 싶은 언어를 고르세요: 영어, 스페인어, 독일어, 프랑스어, 이탈리아어, 일본어, 한국어, 터키어. 일본어와 한국어 단어에는 읽는 법이 함께 나옵니다.

테마 위젯
자연, 밤, 귀여움, 모험, 심플의 48가지 테마(그중 35개는 사진). 다크 모드에서는 일러스트 풍경이 밤 버전으로 바뀝니다. 위젯마다 다른 테마를 고를 수 있습니다.

퀘스트와 나의 밤하늘
매일 새로운 퀘스트 3개, 연속 기록, 레벨, 배지. 배운 단어는 나의 밤하늘의 별이 되고, 별 10개가 모이면 별자리가 됩니다.

50일 로드맵
레슨과 게임 목표로 하루 한 걸음. 처음 10일은 무료입니다.

연습 게임
빠른 퀴즈, 듣고 고르기, 빈칸 채우기, 철자 쓰기, 시간제 짝 맞추기, 참 거짓, 받아쓰기, 단어 비, 기억력 카드 등 9가지 게임. 간격 반복으로 잊은 단어를 딱 맞는 때에 다시 보여 줍니다.

카메라 단어 찾기
카메라를 물건에 비추면 배우는 언어로 된 이름을 보여 줍니다.

발음 코치
단어를 말하면 점수를 받고 올바른 발음을 들을 수 있습니다.

공유
오늘의 단어, 퀴즈, 나의 밤하늘이나 배지를 Instagram 스토리와 WhatsApp 상태용 카드로 공유하세요.

개인정보 보호
계정 필요 없음, 광고 없음, 추적 없음. 진행 상황은 iPhone에 저장되며, Apple, Google, Facebook으로 로그인해 백업할 수도 있습니다.

LIDA PREMIUM
모든 카테고리와 테마, 로드맵 11~50일차, 중형·대형 위젯, 연속 기록 위젯, 6가지 대체 앱 아이콘, 무제한 레슨·연습·단어 찾기·코치·즐겨찾기. 연간(1주 무료 체험) 또는 월간. 기간 종료 최소 24시간 전에 해지하지 않으면 구독이 자동 갱신됩니다. App Store 계정 설정에서 관리하세요.

이용 약관: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
개인정보 처리방침: https://lida.media/#privacy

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

**Notes (İngilizce, App Store Connect → sürüm → App Review Information'a girilecek):**

```text
LIDA does not require an account. Sign-in (Sign in with Apple or Google) is optional and only backs up learning progress. It is in Settings > Account (gear icon at the top right of the Personalize tab). The account can be deleted inside the app from the same screen with "Delete account".

In-app purchases: LIDA Premium auto-renewable subscriptions (yearly with a 1-week free trial, and monthly). The paywall appears after onboarding and can always be closed; it is also available from Settings > Premium. "Restore purchases" is on the paywall. The free version remains fully usable.

Widgets: add the "Word of the Day" widget from the Home Screen widget gallery (search "LIDA"). The medium/large sizes and the Streak widget are Premium. The widget's "Next" button works without opening the app.

Live Activity: a daily two-choice quiz in the Dynamic Island. It can be tested from Settings with the "Try it in 3 seconds" button.

Permissions: the camera (word hunt: point at an object to learn its name) and microphone/speech recognition (pronunciation coach) are requested only when those features are opened. We do not send images or audio off the device (speech recognition may use Apple's service). Notifications are used only for an optional daily reminder.

Privacy policy: https://lida.media/#privacy
Terms of use: https://lida.media/#terms
```
