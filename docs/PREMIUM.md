# LIDA Premium — App Store'da satışa açmak

Kod hazır. App Store'dan para almak için App Store Connect'te aşağıdakileri **bir kez**
yapman gerekiyor. Önce [BULUT_MAC.md](BULUT_MAC.md)'deki geliştirici hesabı ve TestFlight
kurulumu bitmiş olmalı.

## Ücretsiz / Premium

| | Ücretsiz | Premium |
|---|---|---|
| Diller | 8 dilin hepsi, her yönde | aynı |
| Kategoriler | Günlük Konuşma, Duygular ve ilişkiler, Seyahat, İş & Ofis | Ücretsiz kategorilere ek olarak Sağlık, Mühendislik & Teknoloji ve Akademik/YDS |
| Sınav paketleri (YDS/YÖKDİL, YDT, IELTS/TOEFL; İngilizce–Türkçe) | Her paketin ilk bölümü ve testleri | hepsi |
| Temalar | 8 tema: Dağ gölü, Sakura, Boğaz, Neon şehir, Pamuk (kedi), Yağmurda klasik, Sisli göl, Kategoriye göre | 48 temanın hepsi (5 çizim + 35 fotoğraf + 8 renk) |
| Günün Kelimesi widget'ı | Küçük boy ve kilit ekranı aksesuarları | + orta ve büyük boy |
| "Seri ve görevler" widget'ı | Kilitli önizleme | Ana ekran ve kilit ekranı |
| Uygulama simgesi | Klasik | 7 simgenin hepsi: Klasik + Gece, Gün batımı, Okyanus, Sakura, Altın, Kutup ışığı (Aurora) |
| Dersler | Günde 1 ders | Sınırsız |
| Yol haritası (İlerleme sekmesi, 50 gün) | 1–10. günler; takvim gününde 1 yeni plan günü (ertesi gün kendiliğinden açılır) | 50 günün hepsi (11–50. günler Premium); gün bitince "Hemen devam et" ile sıradaki gün. Premium biterse süren gün yine bitirilebilir, yenisi açılmaz |
| Telaffuz koçu | Günde 3 deneme | Sınırsız |
| Kelime avı | Günde 3 av | Sınırsız |
| Pratik oyunları | Günde 3 tur (tekrar kutuları sınırsız) | Sınırsız |
| Favoriler | En çok 20 kelime | Sınırsız |
| Gün içi hatırlatmalar | Günlük hatırlatma açıkken gelir (ayrı düğmesi yok) | aynı |
| Görevler, seri, rozetler, gökyüzü | Var | Var |
| Paylaşım kartları | Var (Premium temalar kilitli) | Bütün temalarla |

**Temalar beş kategoride:** Doğa, Gece, Tatlı, Macera, Sade (renk temaları Sade'de). Kullanıcının
ürettiği **35 fotoğraf teması** (`art-src/temalar/themes.json`); gece hali yok, ikisi (rainycar, mistlake)
ücretsiz, gerisi Premium. Ücretsiz 8 tema (`WordTheme.isFree`: lake, sakura, bosphorus, neon, kitten,
rainycar, mistlake, auto) yukarıdaki tabloda; Mor (`violet`) ve Gece mavisi dahil geri kalan her şey Premium.

**Ödeme ekranı ne sıklıkla kendiliğinden açılır** (Premium olmayanlara; açılış soruları bitince turdan
önce, uygulama öne gelince ve bir ders ya da oyun turu bitip ekranı kapanınca denenir):
kurulum gününde en çok 3 kez (ilki açılış soruları bitince, sonrakiler en az 60 dakika
arayla), sonraki günlerde en çok 2 kez (en az 4 saat arayla). Ders ya da oyun içinde günlük hak
bitince açılan ödeme ekranı da bu sayaca sayılır. Bu sürümden önce
kurmuş olanlar doğrudan günde en çok 2 kuralına girer. Satın alma durumu App Store'dan öğrenilmeden,
açılış ya da tur sürerken veya başka bir pencere açıkken açılmaz. Kapat düğmesi hemen görünür;
ücretsiz sürüm tam kullanılabilir.

Ödeme ekranı ayrıca şuralarda açılır: ana ekrandaki davet kartında, Kişiselleştir sekmesindeki
kilitli tema, kategori ve uygulama simgelerinde, paylaşım stüdyosundaki kilitli temalarda, sınav
ekranındaki kilitli bölümlerde, günlük hak (ders, pratik, av, koç) bitince, favori sınırı dolunca,
yol haritasında ücretsizken "Hemen devam et"e basınca ve kilitli orta/büyük Günün Kelimesi ya da
"Seri ve görevler" widget'ına dokununca.

## 1. Sözleşme, banka, vergi

App Store Connect → **İş** (Business):
1. **Ücretli Uygulamalar Sözleşmesi**'ni (Paid Apps Agreement) kabul et.
2. **Banka hesabını** ekle.
3. **Vergi formunu** doldur (Türkiye'de yaşayan bireysel geliştirici için W-8BEN).

Sözleşme "Etkin" olmadan ürünler uygulamada görünmez.

## 2. Small Business Program

<https://developer.apple.com/app-store/small-business-program/> → başvur.
Yılda 1 milyon $'ın altında kazanıyorsan Apple'ın payı %30 yerine **%15** olur.

## 3. Ürünleri oluştur

Kimlikler **birebir** aynı olmalı; kod bunları arıyor (`ios/Shared/PremiumEntitlement.swift`;
uygulama ve widget aynı kimlikleri kullanır).
Yalnızca iki abonelik var: yıllık ve aylık. Başka ürün açma.

**Abonelikler** (App Store Connect → uygulaman → Para Kazanma → Abonelikler):
1. Abonelik grubu oluştur: `LIDA Premium`. İki abonelik **aynı grupta** olmalı; böylece
   aylıktan yıllığa geçen kullanıcının eski aboneliğini Apple kendisi bitirir.
2. Gruba iki abonelik ekle:

| Referans adı | Ürün kimliği | Süre | Fiyat (Türkiye) |
|---|---|---|---|
| Yıllık | `lida.premium.yearly` | 1 yıl | 359,99 TL (ya da 359 TL'ye en yakın basamak) |
| Aylık | `lida.premium.monthly` | 1 ay | 59,99 TL |

3. **Fiyat:** Abonelik Fiyatları → temel ülke/bölge olarak **Türkiye**'yi seç ve fiyatı TL
   olarak seç; diğer ülkelerin fiyatını Apple kendisi hesaplar. Apple yalnızca hazır fiyat
   basamakları sunar: aylık için 59,99 TL, yıllık için listede 359 TL'ye en yakın basamak
   (359,99 TL varsa o). Yıllık, aylığa vurunca ~30 TL eder; aylık plana göre ~%50 ucuz.
   Kodda fiyat yazılı değil; ödeme ekranı fiyatları App Store'dan, telefonun bölgesine göre alır.
4. **1 hafta ücretsiz deneme:** Yıllık → Abonelik Fiyatları → **Tanıtım Teklifi**
   (Introductory Offer) → tür *Ücretsiz* (Free), süre *1 hafta*, bütün ülkeler, yeni aboneler.
   Apple bir abonelik grubunda her kullanıcıya tanıtım teklifini bir kez verir. Uygulama deneme
   süresini ve kullanıcının hakkı olup olmadığını StoreKit'ten kendisi öğrenir
   (`PremiumStore.trialEligible`); kod yalnızca **yıllık** planın teklifine bakar, aylığa
   deneme ekleme.
5. **Ürün adlarını 8 dilde yerelleştir:** her abonelikte Yerelleştirmeler (Localizations) →
   Türkçe, İngilizce (ABD), İspanyolca (İspanya), Almanca, Fransızca, İtalyanca, Japonca,
   Korece. İstersen İngilizce (BK) ve İspanyolca (Meksika) da aynı metinle eklenir. Abonelik
   grubunun görünen adı da her dilde `LIDA Premium`. Bu adlar satın alma onay penceresinde
   ve iPhone'daki abonelik yönetiminde görünür. Önerilen metinler (görünen ad en çok 30,
   açıklama en çok 45 karakter):

| Dil | Yıllık görünen ad | Aylık görünen ad | Açıklama (ikisinde de) |
|---|---|---|---|
| Türkçe | LIDA Premium · Yıllık | LIDA Premium · Aylık | Tüm kategoriler, temalar, sınırsız pratik |
| İngilizce | LIDA Premium · Yearly | LIDA Premium · Monthly | All categories, themes, unlimited practice |
| İspanyolca | LIDA Premium · Anual | LIDA Premium · Mensual | Categorías, temas y práctica ilimitada |
| Almanca | LIDA Premium · Jährlich | LIDA Premium · Monatlich | Alle Kategorien, Designs, unbegrenztes Üben |
| Fransızca | LIDA Premium · Annuel | LIDA Premium · Mensuel | Catégories, thèmes et pratique illimitée |
| İtalyanca | LIDA Premium · Annuale | LIDA Premium · Mensile | Categorie, temi e pratica illimitata |
| Japonca | LIDA Premium（年額） | LIDA Premium（月額） | 全カテゴリー・全テーマ・練習し放題 |
| Korece | LIDA Premium 연간 | LIDA Premium 월간 | 모든 카테고리·테마, 무제한 연습 |

Her ürüne inceleme için ödeme ekranının bir ekran görüntüsünü ekle.

6. **Billing Grace Period (fatura ek süresi):** Abonelikler sayfasında aç (16 gün, bütün
   yenilemeler). Kartı reddedilen abone ek sürede Premium'u kaybetmez; uygulama ve widget bu
   aboneleri Premium sayar (`docs/GUVENLIK.md` A-4).

## 4. Uygulama sayfası

- **Gizlilik politikası URL'si:** <https://lida.media/#privacy>
- **Kullanım koşulları:** Apple'ın standart EULA'sı yeterli. Uygulama açıklamasının sonuna
  şu bağlantıyı ekle: <https://www.apple.com/legal/internet-services/itunes/dev/stdeula/>
- **Uygulama Gizliliği:** [MAGAZA.md](MAGAZA.md#uygulama-gizliliği-app-privacy)'deki tabloya göre
  (giriş kapalı derlenirse "Veri toplanmıyor" / Data Not Collected).
- İlk sürümü incelemeye gönderirken ürünleri de **aynı sürüme ekle**
  (sürüm sayfası → Uygulama İçi Satın Alımlar ve Abonelikler).

## 5. Dene

TestFlight'taki sürümde satın alma gerçek gibi çalışır ama **ücret alınmaz** (sandbox);
abonelikler birkaç dakikada bir yenilenir.

iloader ile kurulan ücretsiz deneme sürümünde App Store'a bağlanılamadığı için satın alma
çalışmaz. Orada Premium, **Kişiselleştir → Ayarlar (dişli) → Destek ve hakkında → Geliştirici (deneme sürümü)** anahtarıyla açılıp
kapanır; kapatınca ücretsiz sürümü ve ödeme ekranını görebilirsin. Bu anahtar App Store
sürümünde yoktur.

## Vergi notu (Türkiye)

Bireysel mobil uygulama geliştiricileri için Gelir Vergisi Kanunu **20/B** istisnası var:
bu iş için bankada açtırdığın özel hesaba gelen ödemelerden banka %15 stopaj keser ve
şirket kurmak gerekmez (yıllık üst sınırı var). Başlamadan önce bir mali müşavire teyit
ettir.
