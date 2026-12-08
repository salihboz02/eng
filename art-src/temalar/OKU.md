# Fotoğraf temaları (kullanıcıdan gelir)

Bu klasördeki görseller `python3 tools/import_themes.py` ile uygulamaya alınır. Liste ve ayarlar
`themes.json`'da; kaynak görseller (`<kimlik>.jpg`) commit edilmez (.gitignore), `themes.json` ve
bu dosya commit edilir. 35 görselin hepsini proje sahibi üretti (kaynak tablosu: `docs/KAYNAKLAR.md`).

## themes.json

Her tema için:

| Alan | Anlamı |
|---|---|
| `id` | Ham değer; `WordTheme` ve `WidgetThemeOption` ile birebir aynı olmalı |
| `file` | Bu klasördeki kaynak görsel (dikey 9:16, ör. 1530×2720) |
| `category` | `ThemeFamily` ham değeri: `nature`, `night`, `cute`, `adventure`, `minimal` |
| `title` | Türkçe başlık (`WordTheme.title` ile aynı) |
| `focusY` | Kare kırpmanın dikey merkezi, 0 (üst) – 1 (alt): konu (araba, kedi…) widget'ta kadrajda kalsın |
| `source` | Kullanıcının klasöründeki özgün dosya adı (yalnız bilgi) |

## Çıktı

- `ios/Shared/Art.xcassets/<id>` 640×640 (widget ve uygulama, JPEG 84)
- `ios/App/Scenes.xcassets/<id>-thumb` 256×256 (tema seçici, JPEG 80)
- `ios/App/Scenes.xcassets/<id>-tall` 1080×1920 (uygulama arka planı, hikaye kartı, JPEG 78)

Fotoğraf temalarının gece hali yok (Contents.json'da tek görsel); yazı rengi görünümden bağımsız
(`WordTheme.isLightPhoto`).

## Komutlar

```bash
python3 tools/import_themes.py --list                  # liste ve dosya durumu
python3 tools/import_themes.py --preview /tmp/p.png    # kırpma paftası (assetlere yazmaz)
python3 tools/import_themes.py                         # hepsini yaz
python3 tools/import_themes.py kyoto drift             # yalnız bunları yaz
```

## Yeni tema eklerken

1. Görseli `art-src/temalar/<id>.jpg` olarak koy, `themes.json`'a satır ekle; paftayla `focusY`'yi ayarla.
2. `WordTheme` (case, `family`, `isPhoto`, `title`, `colors`, `accentRGB`; açık renkliyse `isLightPhoto`)
   ve `Widget/EngWidget.swift` → `WidgetThemeOption` (case + başlık) güncellenir.
3. Başlığın çevirileri `strings/themes.json`'a; `python3 tools/build_strings.py --check`.
4. `docs/KAYNAKLAR.md` tablosuna kaynak satırı.
