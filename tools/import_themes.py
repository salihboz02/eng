#!/usr/bin/env python3
"""Kullanıcının getirdiği fotoğraf temalarını asset kataloglarına yazar.

Liste: art-src/temalar/themes.json — her tema için
  id        ham değer (WordTheme ve WidgetThemeOption ile birebir aynı)
  file      art-src/temalar/ içindeki kaynak görsel (dikey 9:16, ör. 1530×2720)
  category  ThemeFamily ham değeri (nature, night, cute, adventure, minimal)
  title     Türkçe başlık (WordTheme.title ile aynı)
  focusY    kare kırpmanın dikey merkezi, 0 (üst) – 1 (alt); konu kadrajda kalsın diye
  source    kullanıcının klasöründeki özgün dosya adı (yalnız bilgi)
Kaynak görseller (jpg) commit edilmez; themes.json ve OKU.md commit edilir.

Çıktı (fotoğraf temalarında gece sürümü yok: Contents.json'da tek görsel):
  ios/Shared/Art.xcassets/<id>.imageset          640×640   widget ve uygulama (JPEG 84)
  ios/App/Scenes.xcassets/<id>-thumb.imageset    256×256   tema seçicideki küçük resim (JPEG 80)
  ios/App/Scenes.xcassets/<id>-tall.imageset    1080×1920  uygulama arka planı, hikaye kartı (JPEG 78)

Kullanım:
  python3 tools/import_themes.py                     # listedeki bütün temaları yaz
  python3 tools/import_themes.py kyoto drift         # sadece bu temalar
  python3 tools/import_themes.py --list              # liste ve dosya durumu
  python3 tools/import_themes.py --preview /tmp/p.png   # assetlere yazmadan kare kırpma paftası
"""
import argparse
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "art-src/temalar"
LIST = SRC / "themes.json"
ART = ROOT / "ios/Shared/Art.xcassets"
SCENES = ROOT / "ios/App/Scenes.xcassets"
WIDGET, THUMB, TALL = (640, 640), (256, 256), (1080, 1920)
QUALITY = {"art": 84, "thumb": 80, "tall": 78}
CATEGORIES = ("nature", "night", "cute", "adventure", "minimal")


def load_list():
    themes = json.loads(LIST.read_text())
    seen = set()
    for t in themes:
        assert t["id"] not in seen, f"tekrarlanan kimlik: {t['id']}"
        assert t["category"] in CATEGORIES, f"{t['id']}: bilinmeyen kategori {t['category']}"
        assert 0 <= t["focusY"] <= 1, f"{t['id']}: focusY 0–1 olmalı"
        seen.add(t["id"])
    return themes


def photo_ids():
    """Fotoğraf temalarının kimlikleri (make_backgrounds.py bunlara dokunmaz)."""
    return {t["id"] for t in load_list()}


def load(path):
    im = Image.open(path)
    im.load()
    return im.convert("RGB")


def square(im, focus_y):
    """Tam genişlikte kare; dikey merkezi focus_y (görselin dışına taşmaz)."""
    w, h = im.size
    side = min(w, h)
    x0 = (w - side) // 2
    cy = focus_y * h
    y0 = int(round(min(max(cy - side / 2, 0), h - side)))
    return im.crop((x0, y0, x0 + side, y0 + side))


def tall(im):
    """9:16'ya ortadan kırpar (kaynak zaten 9:16 ise yalnız küçültür)."""
    w, h = im.size
    aspect = TALL[0] / TALL[1]
    if abs(w / h - aspect) > 0.002:
        if w / h > aspect:
            nw = round(h * aspect)
            im = im.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
        else:
            nh = round(w / aspect)
            im = im.crop((0, (h - nh) // 2, w, (h - nh) // 2 + nh))
    return im.resize(TALL, Image.LANCZOS)


def write_single(folder, name, im, quality):
    """Tek görselli imageset (koyu görünüm girdisi yok)."""
    d = folder / f"{name}.imageset"
    if d.exists():
        for p in d.iterdir():
            p.unlink()
    d.mkdir(parents=True, exist_ok=True)
    im.save(d / f"{name}.jpg", quality=quality, optimize=True, progressive=False)
    contents = {
        "images": [{"filename": f"{name}.jpg", "idiom": "universal"}],
        "info": {"author": "xcode", "version": 1},
    }
    (d / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


def ensure_catalog(folder):
    folder.mkdir(parents=True, exist_ok=True)
    c = folder / "Contents.json"
    if not c.exists():
        c.write_text(json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n")


def import_theme(t):
    src = SRC / t["file"]
    if not src.exists():
        print(f"atlandı: {t['id']} ({src.relative_to(ROOT)} yok)")
        return False
    im = load(src)
    if im.size[0] < TALL[0] or im.size[1] < TALL[1]:
        print(f"  uyarı: {src.name} {im.size[0]}×{im.size[1]}, en az {TALL[0]}×{TALL[1]} önerilir")
    sq = square(im, t["focusY"])
    write_single(ART, t["id"], sq.resize(WIDGET, Image.LANCZOS), QUALITY["art"])
    write_single(SCENES, f"{t['id']}-thumb", sq.resize(THUMB, Image.LANCZOS), QUALITY["thumb"])
    write_single(SCENES, f"{t['id']}-tall", tall(im), QUALITY["tall"])
    print(f"yazıldı: {t['id']}")
    return True


def preview(themes, out, cell=300):
    """Her tema: kaynak (kırpma çerçevesiyle) + kare kırpma, üstte kimlik ve focusY."""
    cols = 4
    tw = round(cell * 9 / 16)
    unit = tw + 6 + cell
    rows = (len(themes) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * (unit + 16) + 10, rows * (cell + 26) + 10), (30, 30, 34))
    d = ImageDraw.Draw(sheet)
    for i, t in enumerate(themes):
        src = SRC / t["file"]
        if not src.exists():
            continue
        im = load(src)
        x = 10 + (i % cols) * (unit + 16)
        y = 10 + (i // cols) * (cell + 26)
        small = im.resize((tw, cell), Image.LANCZOS)
        sd = ImageDraw.Draw(small)
        side = min(im.size)
        y0 = min(max(t["focusY"] * im.size[1] - side / 2, 0), im.size[1] - side)
        k = cell / im.size[1]
        sd.rectangle([0, y0 * k, tw - 1, (y0 + side) * k], outline=(255, 210, 0), width=2)
        sheet.paste(small, (x, y + 20))
        sheet.paste(square(im, t["focusY"]).resize((cell, cell), Image.LANCZOS), (x + tw + 6, y + 20))
        d.text((x, y + 4), f"{t['id']}  focusY={t['focusY']}  ({t['category']})", fill=(230, 230, 230))
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out)
    print("önizleme:", out)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("themes", nargs="*", help="sadece bu temalar (boşsa listedeki hepsi)")
    ap.add_argument("--list", action="store_true", help="temaları ve dosya durumunu göster")
    ap.add_argument("--preview", metavar="PNG", help="assetlere yazmadan kırpma paftası üret")
    args = ap.parse_args()

    themes = load_list()
    by_id = {t["id"]: t for t in themes}
    unknown = [t for t in args.themes if t not in by_id]
    if unknown:
        sys.exit(f"bilinmeyen tema kimliği: {', '.join(unknown)}")
    chosen = [by_id[t] for t in args.themes] if args.themes else themes

    if args.list:
        for t in chosen:
            state = "dosya var" if (SRC / t["file"]).exists() else "dosya yok"
            in_assets = "  [assette var]" if (ART / f"{t['id']}.imageset").exists() else ""
            print(f"{t['id']:<12} {t['category']:<10} {t['title']:<20} {state}{in_assets}")
        return
    if args.preview:
        preview(chosen, Path(args.preview))
        return

    ensure_catalog(ART)
    ensure_catalog(SCENES)
    done = sum(import_theme(t) for t in chosen)
    size = sum(p.stat().st_size for t in chosen
               for p in [ART / f"{t['id']}.imageset" / f"{t['id']}.jpg",
                         SCENES / f"{t['id']}-thumb.imageset" / f"{t['id']}-thumb.jpg",
                         SCENES / f"{t['id']}-tall.imageset" / f"{t['id']}-tall.jpg"] if p.exists())
    print(f"{done} tema yazıldı, toplam {size / 1e6:.1f} MB.")


if __name__ == "__main__":
    main()
