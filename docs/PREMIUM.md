# Polyglow Premium — App Store'da satışa açmak

Kod hazır. App Store'dan para almak için App Store Connect'te aşağıdakileri **bir kez**
yapman gerekiyor. Önce [BULUT_MAC.md](BULUT_MAC.md)'deki geliştirici hesabı ve TestFlight
kurulumu bitmiş olmalı.

## Ücretsiz / Premium

| | Ücretsiz | Premium |
|---|---|---|
| Diller | 8 dilin hepsi, her yönde | aynı |
| Kategoriler | Günlük Konuşma | hepsi (Aşk & Duygular, İş, Mühendislik, Akademik/YDS, Seyahat, Sağlık) |
| Temalar | Dağ gölü, Çiçek bahçesi, Galaksi, Kağıt, Kategoriye göre, Mor, Gece | yaklaşık 30 temanın hepsi |
| Widget | Kilit ekranı, küçük, orta, "Seri ve görevler" | + büyük widget |
| Telaffuz koçu | Günde 3 deneme | Sınırsız |
| Kelime avı | Günde 3 av | Sınırsız |
| Pratik oyunları | Günde 3 tur (tekrar kutuları sınırsız) | Sınırsız |
| Görevler, seri, rozetler, gökyüzü | Var | Var |
| Paylaşım kartları | Var (Premium temalar kilitli) | Bütün temalarla |

Ödeme ekranı şuralarda açılır: karşılama ekranının sonunda (Premium kategori seçildiyse),
ana ekrandaki davet kartında, Ayarlar'daki kilitli kategori/temalarda, paylaşım stüdyosundaki
kilitli temalarda, günlük hak bitince ve kilitli büyük widget'a dokununca.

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

Kimlikler **birebir** aynı olmalı; kod bunları arıyor (`ios/App/PremiumStore.swift`).

**Abonelikler** (App Store Connect → uygulaman → Para Kazanma → Abonelikler):
1. Abonelik grubu oluştur: `Polyglow Premium`.
2. Gruba iki abonelik ekle:

| Referans adı | Ürün kimliği | Süre |
|---|---|---|
| Yıllık | `polyglow.premium.yearly` | 1 yıl |
| Aylık | `polyglow.premium.monthly` | 1 ay |

3. Her birine fiyat seç (bir ülke için girince diğer ülkeler otomatik hesaplanır) ve
   Türkçe görünen ad/açıklama ekle.
4. **Yıllık** → Abonelik Fiyatları → **Tanıtım Teklifi** → *Ücretsiz*, *1 hafta*,
   yeni aboneler. Uygulama "7 gün ücretsiz dene" yazısını buradan otomatik alır.

**Ömür boyu** (Uygulama İçi Satın Alımlar → **Tüketilemez** / Non-Consumable):

| Referans adı | Ürün kimliği |
|---|---|
| Ömür boyu | `polyglow.premium.lifetime` |

Her ürüne inceleme için ödeme ekranının bir ekran görüntüsünü ekle.

## 4. Uygulama sayfası

- **Gizlilik politikası URL'si:** <https://github.com/salihboz02/eng/blob/main/docs/GIZLILIK.md>
- **Kullanım koşulları:** Apple'ın standart EULA'sı yeterli. Uygulama açıklamasının sonuna
  şu bağlantıyı ekle: <https://www.apple.com/legal/internet-services/itunes/dev/stdeula/>
- **Uygulama Gizliliği:** "Veri toplanmıyor" (Data Not Collected).
- İlk sürümü incelemeye gönderirken ürünleri de **aynı sürüme ekle**
  (sürüm sayfası → Uygulama İçi Satın Alımlar ve Abonelikler).

## 5. Dene

TestFlight'taki sürümde satın alma gerçek gibi çalışır ama **ücret alınmaz** (sandbox);
abonelikler birkaç dakikada bir yenilenir.

iloader ile kurulan ücretsiz deneme sürümünde App Store'a bağlanılamadığı için satın alma
çalışmaz. Orada Premium, **Ayarlar → Geliştirici (deneme sürümü)** anahtarıyla açılıp
kapanır; kapatınca ücretsiz sürümü ve ödeme ekranını görebilirsin. Bu anahtar App Store
sürümünde yoktur.

## Vergi notu (Türkiye)

Bireysel mobil uygulama geliştiricileri için Gelir Vergisi Kanunu **20/B** istisnası var:
bu iş için bankada açtırdığın özel hesaba gelen ödemelerden banka %15 stopaj keser ve
şirket kurmak gerekmez (yıllık üst sınırı var). Başlamadan önce bir mali müşavire teyit
ettir.
