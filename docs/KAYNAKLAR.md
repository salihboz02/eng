# Görsel kaynakları ve lisanslar

Uygulamadaki ve widget'taki tema görsellerinin nereden geldiği. Mağaza incelemesinde ya da bir
hak sahibi sorduğunda bu tabloya bakılır; yeni görsel eklenince aynı gün güncellenir.

## 1. Kodla çizilen temalar (5 görselli + 8 renk teması)

Çizilen 5 temanın (lake, sakura, bosphorus, neon, kitten) bütün görselleri
`tools/make_backgrounds.py` ile prosedürel üretildi. Dış kaynak, fotoğraf, yazı tipi ya da hazır
çizim yok; karakter (Pamuk) özgündür. Önceki 17 çizim teması (seaside, cappadocia, desert, northern,
galaxy, storm, blossom, teddy, bunny, candy, nightdrive, paper, marble, mono, sand, sage, carbon)
kaldırıldı. Renk temaları (auto, violet, midnight, sunset, ocean, forest, rose, aurora) görsel
kullanmaz, gradyandır. Uygulama simgeleri `tools/make_icon.py` ile üretilir.

## 2. Kullanıcıdan gelen fotoğraf temaları (35 tema)

35 dikey görselin (1530×2720, 9:16) hepsini proje sahibi (kullanıcı) kendisi üretti; görseller
kullanıcıya aittir. Liste, kategori ve kare kırpma odağı `art-src/temalar/themes.json`'da;
`python3 tools/import_themes.py` küçültüp asset kataloglarına yazar (ayrıntı: `art-src/temalar/OKU.md`).
Görsellere çizim eklenmedi; yalnız kırpıldı ve küçültüldü (gece hali yok). İkisi (rainycar, mistlake)
ücretsiz, gerisi Premium.

| Tema | Dosya | Hazırlayan | Lisans | Kaynak | Tarih |
|---|---|---|---|---|---|
| Sisli göl (`mistlake`) | `art-src/temalar/mistlake.jpg` (özgün adı `01_sisli_dag_golu_gun_dogumu.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Kyoto (`kyoto`) | `art-src/temalar/kyoto.jpg` (özgün adı `02_kyoto_kiraz_cicekleri.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Tropikal sahil (`tropical`) | `art-src/temalar/tropical.jpg` (özgün adı `11_tropikal_sahil_gun_batimi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Sonbahar ormanı (`autumnwood`) | `art-src/temalar/autumnwood.jpg` (özgün adı `12_sonbahar_ormani_ahsap_kopru.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Karlı kulübe (`cabin`) | `art-src/temalar/cabin.jpg` (özgün adı `20_karli_dag_kulubesi_ve_yildizlar.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Pastel bulutlar (`pastelsky`) | `art-src/temalar/pastelsky.jpg` (özgün adı `06_pastel_pamuk_bulutlar_hilal.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Güneş tutulması (`eclipse`) | `art-src/temalar/eclipse.jpg` (özgün adı `15_okyanus_uzerinde_gunes_tutulmasi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Kutup gecesi (`polar`) | `art-src/temalar/polar.jpg` (özgün adı `05_kuzey_isiklari_samanyolu.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Nebula (`nebula`) | `art-src/temalar/nebula.jpg` (özgün adı `10_yildiz_tozu_nebulasi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Deniz feneri (`lighthouse`) | `art-src/temalar/lighthouse.jpg` (özgün adı `16_dolunay_ve_deniz_feneri.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| İstanbul gecesi (`istanbul`) | `art-src/temalar/istanbul.jpg` (özgün adı `09_istanbul_bogazi_gece_silueti.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Neon sokak (`neonstreet`) | `art-src/temalar/neonstreet.jpg` (özgün adı `19_yagmurlu_neon_sokak.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Bulutta kedi (`cloudcat`) | `art-src/temalar/cloudcat.jpg` (özgün adı `07_bulut_ustunde_uyuyan_kedi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Kelebekler (`butterflies`) | `art-src/temalar/butterflies.jpg` (özgün adı `08_parlayan_kristal_kelebekler.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Çayırda tavşan (`meadowbunny`) | `art-src/temalar/meadowbunny.jpg` (özgün adı `17_cicekli_cayirda_sevimli_tavsan.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Kavanozda galaksi (`galaxyjar`) | `art-src/temalar/galaxyjar.jpg` (özgün adı `18_kavanozda_galaksi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Yağmurda klasik (`rainycar`) | `art-src/temalar/rainycar.jpg` (özgün adı `03_gece_yagmurda_klasik_spor_araba.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Bulutların üstünde (`flight`) | `art-src/temalar/flight.jpg` (özgün adı `04_bulutlarin_ustunde_gun_batimi_ucusu.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Buharlı tren (`steamtrain`) | `art-src/temalar/steamtrain.jpg` (özgün adı `13_ormanda_buharli_tren.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Çöl yolu (`desertbike`) | `art-src/temalar/desertbike.jpg` (özgün adı `14_col_yolunda_klasik_motosiklet.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Formula (`formula`) | `art-src/temalar/formula.jpg` (özgün adı `21_klasik_formula_yaris_arabasi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Drift (`drift`) | `art-src/temalar/drift.jpg` (özgün adı `22_gece_dag_yolunda_jdm_drift.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Hiper araba (`hypercar`) | `art-src/temalar/hypercar.jpg` (özgün adı `23_gece_kopru_alti_hiper_araba.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Muscle (`musclecar`) | `art-src/temalar/musclecar.jpg` (özgün adı `24_garajda_klasik_amerikan_muscle.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Off-road (`offroad`) | `art-src/temalar/offroad.jpg` (özgün adı `25_dag_yolunda_offroad_4x4.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Süper araba (`supercar`) | `art-src/temalar/supercar.jpg` (özgün adı `26_neon_sehirde_super_araba.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Cafe racer (`caferacer`) | `art-src/temalar/caferacer.jpg` (özgün adı `27_tugla_sokakta_cafe_racer_motosiklet.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Savaş uçağı (`jet`) | `art-src/temalar/jet.jpg` (özgün adı `28_firtina_bulutlarinda_savas_ucagi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Sürat teknesi (`speedboat`) | `art-src/temalar/speedboat.jpg` (özgün adı `29_gun_batiminda_surat_teknesi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Yıldızlı kamp (`campsite`) | `art-src/temalar/campsite.jpg` (özgün adı `30_samanyolu_altinda_kamp_ve_4x4.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Zirve (`summit`) | `art-src/temalar/summit.jpg` (özgün adı `31_karli_zirvede_dagci.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Fırtınada gemi (`stormship`) | `art-src/temalar/stormship.jpg` (özgün adı `32_firtinali_denizde_acik_deniz_gemisi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Mekanik saat (`watch`) | `art-src/temalar/watch.jpg` (özgün adı `33_mekanik_saat_mekanizmasi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Boks salonu (`boxing`) | `art-src/temalar/boxing.jpg` (özgün adı `34_klasik_boks_salonu.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |
| Oyun masası (`setup`) | `art-src/temalar/setup.jpg` (özgün adı `35_oyun_ve_yazilim_masasi.jpg`) | kullanıcı (proje sahibi) | kullanıcıya ait | kullanıcı | 2026-12-08 |

Marka denetimi (2026-12-08, büyütülerek bakıldı): okunabilir logo ya da marka yazısı yok. Bazı araç
tasarımları gerçek modellere benziyor (ör. `hypercar` kaputunda okunmayan küçük bir arma, `jet`
kanadında ulusal nişan yıldızı); mağaza incelemesinden önce bu not akılda tutulsun.

## 3. Dış kaynaklı fotoğraflar (ileride)

Dış kaynaktan (telifsiz arşiv vb.) alınmış fotoğraf henüz yok. Eklenince her fotoğraf için:

| Fotoğraf | Fotoğrafçı | Lisans | Kaynak | Tarih |
|---|---|---|---|---|
| | | | | |

Lisans, ticari kullanıma ve değiştirmeye (kırpma, renk düzeltme, gece hali) izin vermeli;
atıf isteniyorsa atıf Ayarlar → Destek ve hakkında'ya da eklenir.
