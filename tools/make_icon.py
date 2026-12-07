#!/usr/bin/env python3
"""Polyglow uygulama simgesini ve tanıtım sayfasının görsellerini üretir.

Logo: gece plakasının üstünde, içinde parlayan dört köşeli bir yıldız olan konuşma balonu.
Ölçüler uygulamadaki vektör logoyla (ios/Shared/Brand.swift: PolyglowMark) aynıdır.

Çıktılar:
  ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png         normal (köşesiz, opak)
  ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024-dark.png    koyu ana ekran (iOS 18)
  ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024-tinted.png  renklendirilmiş (iOS 18, gri tonlu)
  ios/App/Assets.xcassets/AppIcon-<Ad>.appiconset/icon-1024.png    Premium'a özel alternatif simgeler
                                                                    (ALTERNATES; tek boy, köşesiz, opak)
  ios/App/Assets.xcassets/IconPreview-<Ad>.imageset/*.png           simge seçicideki önizlemeler (Default
                                                                    dahil; alternatif simgeler UIImage ile
                                                                    okunamadığı için ayrı görsel)
  site/icon-512.png, site/apple-touch-icon.png                      köşeleri yuvarlatılmış, şeffaf
  site/og.png                                                       bağlantı önizlemesi (1200×630)

Kullanım:
  python3 tools/make_icon.py               # hepsi
  python3 tools/make_icon.py --alternates  # yalnızca alternatif simgeler ve önizlemeler
"""
import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "ios/App/Assets.xcassets"
ICONSET = ASSETS / "AppIcon.appiconset"
SITE = ROOT / "site"
PREVIEW_SIZE = 240  # simge seçicideki önizleme (76 pt × 3)

SS = 3  # süper örnekleme: kenarlar yumuşak olsun

GOLD = (255, 204, 97)       # Glow.gold
PINK = (250, 120, 184)      # Glow.pink
VIOLET = (143, 115, 255)    # Glow.violet
PLATE = [(15, 13, 51), (46, 20, 94)]         # Brand.plate
PLATE_DARK = [(9, 8, 20), (24, 16, 44)]      # koyu ana ekran için daha koyu plaka


# MARK: - Çizim yardımcıları

def linear(size, stops, angle_deg=45):
    """Açılı doğrusal gradyan (45°: sol üstten sağ alta)."""
    w, h = size
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    a = math.radians(angle_deg)
    dx, dy = math.cos(a), math.sin(a)
    proj = (x - w / 2) * dx + (y - h / 2) * dy
    half = abs(w / 2 * dx) + abs(h / 2 * dy)
    t = (proj + half) / (2 * half)
    out = np.zeros((h, w, 3), np.float32)
    for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
        m = (t >= p0) & (t <= p1)
        tt = ((t - p0) / max(p1 - p0, 1e-6))[m]
        for k in range(3):
            out[..., k][m] = c0[k] + (c1[k] - c0[k]) * tt
    return out


def quad(p0, c, p1, n=32):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * c[0] + t * t * p1[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * c[1] + t * t * p1[1])
            for t in (j / n for j in range(1, n + 1))]


def bubble(side):
    """Konuşma balonu: Brand.swift'teki SpeechBubble ile aynı geometri."""
    r = side * 0.33
    cx, cy = side / 2, side / 2 - side * 0.04

    def on_circle(deg):
        a = math.radians(deg)
        return (cx + r * math.cos(a), cy + r * math.sin(a))

    def local(x, y):
        return (cx + r * x, cy + r * y)

    pts = [on_circle(150 + 315 * i / 144) for i in range(145)]
    tip = local(-0.91, 1.27)
    pts += quad(pts[-1], local(-0.52, 1.03), tip)
    pts += quad(tip, local(-0.76, 0.88), pts[0])
    return pts


def sparkle(cx, cy, radius, pinch=0.78):
    """Dört köşeli parıltı: Brand.swift'teki Sparkle ile aynı."""
    k = 1 - pinch
    top, right, bottom, left = (cx, cy - radius), (cx + radius, cy), (cx, cy + radius), (cx - radius, cy)
    controls = [(cx + radius * k, cy - radius * k), (cx + radius * k, cy + radius * k),
                (cx - radius * k, cy + radius * k), (cx - radius * k, cy - radius * k)]
    seq = [top, right, bottom, left, top]
    pts = [top]
    for i in range(4):
        pts += quad(seq[i], controls[i], seq[i + 1])
    return pts


def mask(points, size):
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).polygon(points, fill=255)
    return np.asarray(m, np.float32) / 255


def blur(m, radius):
    img = Image.fromarray((m * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(radius))
    return np.asarray(img, np.float32) / 255


def over(base, color, alpha):
    """base (H×W×3) üstüne renk (sabit ya da H×W×3) alfa ile."""
    a = alpha[..., None]
    return base * (1 - a) + np.asarray(color, np.float32) * a


# MARK: - Simge

def draw(size, variant="normal"):
    """variant: normal | dark | tinted | clear (şeffaf zeminli, web için)."""
    big = size * SS
    y, x = np.mgrid[0:big, 0:big].astype(np.float32)

    if variant == "tinted":
        img = np.zeros((big, big, 3), np.float32)  # siyah zemin; sistem açık tonları renklendirir
    else:
        img = linear((big, big), [(0, (PLATE_DARK if variant == "dark" else PLATE)[0]),
                                  (1, (PLATE_DARK if variant == "dark" else PLATE)[1])])
        # Altta pembe ışıma
        d = np.sqrt((x - big / 2) ** 2 + (y - big) ** 2) / (big * 0.75)
        img = over(img, PINK, np.clip(1 - d, 0, 1) * (0.18 if variant == "dark" else 0.32))

    bubble_m = mask([(px * SS, py * SS) for px, py in bubble(size)], big)
    star_m = mask(sparkle(big / 2, big / 2 - big * 0.04, big * 0.17), big)
    small_m = mask(sparkle(big / 2 + big * 0.31, big / 2 - big * 0.31, big * 0.06), big)

    if variant == "tinted":
        # Gri tonlu: balon açık (renklenir), içindeki yıldız oyuk, küçük parıltı beyaz.
        shade = linear((big, big), [(0, (255, 255, 255)), (1, (170, 170, 170))])
        img = over(img, shade, bubble_m)
        img = over(img, (0, 0, 0), star_m)
        img = over(img, (255, 255, 255), small_m)
    else:
        img = over(img, PINK, blur(bubble_m, big * 0.025) * 0.5)          # balonun ışıltısı
        img = over(img, linear((big, big), [(0, GOLD), (0.5, PINK), (1, VIOLET)]), bubble_m)
        img = over(img, (255, 255, 255), blur(star_m, big * 0.012) * 0.7)  # yıldızın halesi
        img = over(img, (255, 255, 255), star_m)
        img = over(img, (255, 255, 255), small_m * 0.92)

    rgb = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")
    if variant == "clear":
        # Web: köşeleri yuvarlatılmış, şeffaf zemin.
        corner = Image.new("L", (big, big), 0)
        ImageDraw.Draw(corner).rounded_rectangle([0, 0, big - 1, big - 1], radius=int(big * 0.235), fill=255)
        out = Image.new("RGBA", (big, big), (0, 0, 0, 0))
        out.paste(rgb, (0, 0), corner)
        return out.resize((size, size), Image.LANCZOS)
    return rgb.resize((size, size), Image.LANCZOS)


# MARK: - Alternatif simgeler (Premium)

# Logo aynı (balon, içinde parıltı, sağ üstte küçük parıltı); plaka, ışıma ve renkler farklı.
# Ad; Assets.xcassets'teki AppIcon-<Ad>.appiconset ve IconPreview-<Ad>.imageset adlarında,
# ios/App/AppIconPicker.swift'teki AppIcon enum'unda ve ios/project.yml'deki
# ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES listesinde geçer: dördü aynı kalmalı.
#   plate: plaka gradyanı (konum, renk), angle: gradyan açısı (45° sol üstten sağ alta, 90° yukarıdan aşağı)
#   glow: (renk, güç, merkez (x, y) 0–1, erim) yumuşak ışıma
#   bubble: balon gradyanı, bubble_glow: (renk, güç) balonun çevresindeki ışıltı
#   star / star_halo: balondaki parıltının rengi ve halesi, small: sağ üstteki küçük parıltı
#   dust / waves / petals: süs (yıldız tozu, dalga, sakura yaprağı)
ALTERNATES = {
    # Gece: kömür lacivert gökyüzü, yıldız tozu, buz mavisinden mora balon.
    "Night": dict(
        plate=[(0, (3, 5, 16)), (0.6, (10, 15, 40)), (1, (26, 32, 76))], angle=60,
        glow=((86, 128, 255), 0.26, (0.5, 1.0), 0.75),
        bubble=[(0, (168, 238, 255)), (0.3, (118, 186, 255)), (0.55, (100, 118, 255)), (0.8, (156, 96, 244)),
                (1, (176, 92, 236))],
        bubble_glow=((110, 150, 255), 0.5),
        star=(255, 255, 255), star_halo=0.7, small=(255, 255, 255),
        dust=80,
    ),
    # Gün batımı: altından mora gökyüzü, balonun arkasında güneş ışıltısı, fildişi balon.
    "Sunset": dict(
        plate=[(0, (255, 196, 108)), (0.5, (245, 112, 102)), (1, (116, 38, 112))], angle=90,
        glow=((255, 236, 186), 0.42, (0.5, 0.5), 0.6),
        bubble=[(0, (255, 252, 244)), (1, (255, 218, 190))],
        bubble_glow=((255, 140, 100), 0.45),
        star=(214, 64, 104), star_halo=0.0, small=(255, 255, 255),
    ),
    # Okyanus: lacivertten turkuaza, alttan su ışıltısı ve dalgalar.
    "Ocean": dict(
        plate=[(0, (3, 28, 64)), (1, (0, 124, 148))], angle=45,
        glow=((64, 232, 214), 0.30, (0.5, 1.0), 0.75),
        bubble=[(0, (140, 252, 226)), (0.5, (30, 172, 222)), (1, (26, 92, 212))],
        bubble_glow=((60, 220, 230), 0.5),
        star=(255, 255, 255), star_halo=0.7, small=(255, 255, 255),
        waves=3,
    ),
    # Sakura: açık pembe zemin, uçuşan yapraklar, pembe balon.
    "Sakura": dict(
        plate=[(0, (255, 243, 247)), (0.55, (252, 212, 226)), (1, (243, 174, 200))], angle=45,
        glow=((255, 255, 255), 0.55, (0.2, 0.1), 0.7),
        bubble=[(0, (255, 166, 200)), (0.5, (241, 98, 154)), (1, (204, 62, 132))],
        bubble_glow=((240, 110, 160), 0.35),
        star=(255, 255, 255), star_halo=0.6, small=(230, 86, 146),
        petals=True,
    ),
    # Altın: sıcak siyah plaka, metalik altın balon, koyu parıltı.
    "Gold": dict(
        plate=[(0, (24, 20, 14)), (1, (46, 36, 23))], angle=45,
        glow=((255, 200, 100), 0.22, (0.5, 1.0), 0.75),
        bubble=[(0, (255, 244, 206)), (0.38, (236, 188, 90)), (0.62, (255, 226, 150)), (1, (174, 116, 40))],
        bubble_glow=((255, 196, 90), 0.35),
        star=(44, 32, 18), star_halo=0.0, small=(255, 222, 140),
    ),
}

# Sakura yaprakları: (x, y, boy, açı°); balonun ve küçük parıltının çevresinde.
PETALS = [(0.14, 0.17, 1.0, 35), (0.09, 0.50, 0.8, -20), (0.19, 0.87, 1.1, 60), (0.52, 0.94, 0.7, 10),
          (0.85, 0.86, 0.95, -40), (0.92, 0.55, 0.75, 75), (0.60, 0.07, 0.7, -65), (0.36, 0.06, 0.6, 20)]


def star_dust(big, count, seed=11):
    """Gökyüzüne serpiştirilmiş küçük yıldızlar (alfa maskesi)."""
    layer = Image.new("L", (big, big), 0)
    dots = ImageDraw.Draw(layer)
    rng = np.random.default_rng(seed)
    for _ in range(count):
        px, py = rng.uniform(0, big), rng.uniform(0, big)
        r = rng.uniform(0.0011, 0.0032) * big
        dots.ellipse([px - r, py - r, px + r, py + r], fill=int(rng.uniform(70, 230)))
    return np.asarray(layer, np.float32) / 255


def wave_bands(x, y, big, count):
    """Altta yumuşak dalga çizgileri (alfa maskesi)."""
    out = np.zeros((big, big), np.float32)
    for i in range(count):
        line = big * (0.80 + 0.06 * i) + big * (0.010 + 0.003 * i) * np.sin(
            2 * np.pi * x / (big * (0.30 + 0.06 * i)) + i * 1.7)
        d = np.abs(y - line) / (big * 0.0045)
        out = np.maximum(out, np.clip(1 - d, 0, 1) * (0.16 - 0.035 * i))
    return blur(out, big * 0.002)


def petal(cx, cy, scale, angle_deg, big):
    """Sakura yaprağı: bir ucu daha dolgun küçük bir damla."""
    rx, ry = big * 0.034 * scale, big * 0.021 * scale
    a = math.radians(angle_deg)
    pts = []
    for i in range(48):
        t = 2 * math.pi * i / 48
        px = rx * math.cos(t)
        py = ry * math.sin(t) * (0.75 + 0.25 * math.cos(t))
        pts.append((cx * big + px * math.cos(a) - py * math.sin(a),
                    cy * big + px * math.sin(a) + py * math.cos(a)))
    return pts


def draw_alternate(size, style):
    """ALTERNATES'teki bir stille simge: köşesiz, opak (iOS köşeleri kendisi yuvarlar)."""
    big = size * SS
    y, x = np.mgrid[0:big, 0:big].astype(np.float32)
    img = linear((big, big), style["plate"], angle_deg=style.get("angle", 45))
    color, strength, (gx, gy), reach = style["glow"]
    d = np.sqrt((x - big * gx) ** 2 + (y - big * gy) ** 2) / (big * reach)
    img = over(img, color, np.clip(1 - d, 0, 1) * strength)

    if style.get("dust"):
        img = over(img, (255, 255, 255), star_dust(big, style["dust"]))
    if style.get("waves"):
        img = over(img, (255, 255, 255), wave_bands(x, y, big, style["waves"]))
    if style.get("petals"):
        for i, (px, py, scale, angle) in enumerate(PETALS):
            tone, alpha = ((255, 255, 255), 0.85) if i % 2 == 0 else ((250, 160, 192), 0.9)
            img = over(img, tone, blur(mask(petal(px, py, scale, angle, big), big), big * 0.0015) * alpha)

    bubble_m = mask([(px * SS, py * SS) for px, py in bubble(size)], big)
    star_m = mask(sparkle(big / 2, big / 2 - big * 0.04, big * 0.17), big)
    small_m = mask(sparkle(big / 2 + big * 0.31, big / 2 - big * 0.31, big * 0.06), big)
    glow_color, glow_alpha = style["bubble_glow"]
    img = over(img, glow_color, blur(bubble_m, big * 0.025) * glow_alpha)  # balonun ışıltısı
    img = over(img, linear((big, big), style["bubble"]), bubble_m)
    if style.get("star_halo", 0) > 0:
        img = over(img, style["star"], blur(star_m, big * 0.012) * style["star_halo"])
    img = over(img, style["star"], star_m)
    img = over(img, style["small"], small_m * 0.92)
    rgb = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")
    return rgb.resize((size, size), Image.LANCZOS)


def write_contents(folder, images):
    folder.mkdir(parents=True, exist_ok=True)
    contents = {"images": images, "info": {"author": "xcode", "version": 1}}
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


def write_alternates():
    """Alternatif simge setleri (tek boy 1024) ve seçicideki önizlemeler. Yazılan dosyaları döndürür."""
    written = []
    main_icon = ICONSET / "icon-1024.png"
    previews = {"Default": Image.open(main_icon).convert("RGB") if main_icon.exists() else draw(1024, "normal")}
    for name, style in ALTERNATES.items():
        icon = draw_alternate(1024, style)
        folder = ASSETS / f"AppIcon-{name}.appiconset"
        write_contents(folder, [{"filename": "icon-1024.png", "idiom": "universal", "platform": "ios",
                                 "size": "1024x1024"}])
        icon.save(folder / "icon-1024.png", optimize=True)
        written.append(folder / "icon-1024.png")
        previews[name] = icon
    for name, icon in previews.items():
        folder = ASSETS / f"IconPreview-{name}.imageset"
        filename = f"IconPreview-{name}.png"
        write_contents(folder, [{"filename": filename, "idiom": "universal"}])
        icon.resize((PREVIEW_SIZE, PREVIEW_SIZE), Image.LANCZOS).save(folder / filename, optimize=True)
        written.append(folder / filename)
    return written


def og_image():
    """Bağlantı önizlemesi: gece gradyanı, logo, ad ve slogan."""
    w, h = 1200, 630
    base = linear((w, h), [(0, (10, 12, 40)), (0.6, (23, 18, 66)), (1, (44, 22, 80))], angle_deg=30)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    glow = np.clip(1 - np.sqrt((xx - 1000) ** 2 + (yy - 80) ** 2) / 520, 0, 1) * 0.35
    base = over(base, VIOLET, glow)
    img = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    rng = np.random.default_rng(7)
    dots = ImageDraw.Draw(img)
    for _ in range(90):
        px, py = rng.uniform(0, w), rng.uniform(0, h)
        rr = rng.uniform(0.6, 1.8)
        a = int(rng.uniform(60, 200))
        dots.ellipse([px - rr, py - rr, px + rr, py + rr], fill=(255, 255, 255, a))
    icon = draw(300, "clear")
    img.alpha_composite(icon, (110, (h - 300) // 2))
    text = ImageDraw.Draw(img)

    def font(size, bold=True):
        names = (["DejaVuSans-Bold.ttf"] if bold else ["DejaVuSans.ttf"])
        for name in names:
            for folder in ["/usr/share/fonts/truetype/dejavu", "/usr/share/fonts/TTF", "/Library/Fonts"]:
                try:
                    return ImageFont.truetype(f"{folder}/{name}", size)
                except OSError:
                    continue
        return ImageFont.load_default()

    text.text((470, 200), "Polyglow", font=font(96), fill=(255, 255, 255, 255))
    text.text((474, 322), "Her gün yeni bir kelime, 8 dilde.", font=font(38, False), fill=(235, 228, 255, 235))
    text.text((474, 378), "Kilit ekranında öğren, yıldızlarını topla.",
              font=font(28, False), fill=(210, 200, 245, 200))
    return img.convert("RGB")


def main():
    ap = argparse.ArgumentParser(description="Polyglow simgeleri ve site görselleri")
    ap.add_argument("--alternates", action="store_true",
                    help="yalnızca alternatif simgeleri ve önizlemeleri üret (ana simge ve site değişmez)")
    args = ap.parse_args()
    if args.alternates:
        for path in write_alternates():
            print("yazıldı:", path.relative_to(ROOT))
        return

    ICONSET.mkdir(parents=True, exist_ok=True)
    draw(1024, "normal").save(ICONSET / "icon-1024.png", optimize=True)
    draw(1024, "dark").save(ICONSET / "icon-1024-dark.png", optimize=True)
    draw(1024, "tinted").convert("L").save(ICONSET / "icon-1024-tinted.png", optimize=True)
    contents = {
        "images": [
            {"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"},
            {"appearances": [{"appearance": "luminosity", "value": "dark"}],
             "filename": "icon-1024-dark.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"},
            {"appearances": [{"appearance": "luminosity", "value": "tinted"}],
             "filename": "icon-1024-tinted.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"},
        ],
        "info": {"author": "xcode", "version": 1},
    }
    (ICONSET / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")

    SITE.mkdir(exist_ok=True)
    draw(512, "clear").save(SITE / "icon-512.png", optimize=True)
    draw(180, "normal").save(SITE / "apple-touch-icon.png", optimize=True)
    og_image().save(SITE / "og.png", optimize=True)
    alternates = write_alternates()
    for path in [ICONSET / "icon-1024.png", ICONSET / "icon-1024-dark.png", ICONSET / "icon-1024-tinted.png",
                 SITE / "icon-512.png", SITE / "apple-touch-icon.png", SITE / "og.png", *alternates]:
        print("yazıldı:", path.relative_to(ROOT))


if __name__ == "__main__":
    main()
