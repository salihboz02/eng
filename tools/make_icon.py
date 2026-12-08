#!/usr/bin/env python3
"""LIDA uygulama simgesini ve tanıtım sayfasının görsellerini üretir.

Logo: dört köşeli yıldız, ortasında daire pencere ve içinde köşeleri yuvarlatılmış yedigen.
Geometri uygulamadaki vektör logoyla (ios/Shared/Brand.swift: LidaMarkShape, LidaMark, LidaAppIcon)
birebir aynıdır; birini değiştirirsen ötekini de değiştir. Simgede yıldız ve yedigen ışıltı
renkleriyle dolu, pencere koyu zemin renginde (yedigen beyaz değil); site görsellerinde sade,
tek renkli logo kullanılır.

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
PLATE = [(22, 30, 62), (10, 14, 32)]         # Brand.plate: gece gradyanı (yukarıdan aşağı)
PLATE_DARK = [(8, 9, 16), (2, 3, 8)]         # koyu ana ekran (iOS 18): neredeyse siyah
HALO = (88, 70, 160)                         # ortadaki mor-pembe hale
WINDOW = PLATE[1]                            # pencere: zeminin koyu tonu
LOGO_SCALE = 0.355                           # yıldızın boyu simgenin %71'i (birim × 0.355 × boy)
INTER = Path.home() / ".local/share/fonts/Inter/InterVariable.ttf"
LATO = Path("/usr/share/fonts/truetype/lato")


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


# Logo geometrisi (Brand.swift LidaMarkShape ile aynı). Birim koordinatlar: merkez 0,0, y aşağı,
# yıldızın boyu 2 birim. Uçlar (0,-1), (0.84,0), (0,1), (-0.84,0); her kenar ikinci dereceden
# Bézier, kontrol noktası 0.27 × (uçA + uçB). Pencere 0.335 yarıçaplı daire. Çekirdek çevrel
# yarıçapı 0.235 düzgün yedigen (bir köşesi yukarıda), köşeleri kenarın %20'si kadar yuvarlatılmış.

def star_points(cx, cy, unit, n=64):
    tips = [(0, -1), (0.84, 0), (0, 1), (-0.84, 0)]
    pts = []
    for a, b in zip(tips, tips[1:] + tips[:1]):
        c = (0.27 * (a[0] + b[0]), 0.27 * (a[1] + b[1]))
        pts += quad(a, c, b, n)
    return [(cx + x * unit, cy + y * unit) for x, y in pts]


def window_points(cx, cy, unit, n=240):
    r = 0.335 * unit
    return [(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def core_points(cx, cy, unit, sides=7, radius=0.235, corner=0.2, n=12):
    v = [(radius * math.cos(-math.pi / 2 + 2 * math.pi * i / sides),
          radius * math.sin(-math.pi / 2 + 2 * math.pi * i / sides)) for i in range(sides)]
    pts = []
    for i in range(sides):
        prev, p, nxt = v[i - 1], v[i], v[(i + 1) % sides]
        a = (p[0] + (prev[0] - p[0]) * corner, p[1] + (prev[1] - p[1]) * corner)
        b = (p[0] + (nxt[0] - p[0]) * corner, p[1] + (nxt[1] - p[1]) * corner)
        pts.append(a)
        pts += quad(a, p, b, n)
    return [(cx + x * unit, cy + y * unit) for x, y in pts]


def logo_masks(big, cx=None, cy=None, scale=LOGO_SCALE):
    """(yıldız, pencere, yedigen) alfa maskeleri; yıldız maskesinde pencere oyuk değildir."""
    cx = big / 2 if cx is None else cx
    cy = big / 2 if cy is None else cy
    unit = big * scale
    return (mask(star_points(cx, cy, unit), big), mask(window_points(cx, cy, unit), big),
            mask(core_points(cx, cy, unit), big))


def mask(points, size):
    m = Image.new("L", size if isinstance(size, tuple) else (size, size), 0)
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
        plate = PLATE_DARK if variant == "dark" else PLATE
        img = linear((big, big), [(0, plate[0]), (1, plate[1])], angle_deg=90)
        # Ortada yumuşak mor-pembe hale
        d = np.sqrt((x - big / 2) ** 2 + (y - big / 2) ** 2) / (big * 0.48)
        img = over(img, HALO, np.clip(1 - d, 0, 1) ** 1.6 * (0.35 if variant == "dark" else 0.55))

    star_m, window_m, core_m = logo_masks(big)

    if variant == "tinted":
        # Gri tonlu: yıldız ve yedigen açık (renklenir), pencere siyah.
        shade = linear((big, big), [(0, (255, 255, 255)), (1, (176, 176, 176))])
        img = over(img, shade, star_m)
        img = over(img, (0, 0, 0), window_m)
        img = over(img, shade, core_m)
    else:
        glow = linear((big, big), [(0, GOLD), (0.5, PINK), (1, VIOLET)], angle_deg=60)
        img = over(img, glow, star_m)
        img = over(img, PLATE_DARK[1] if variant == "dark" else WINDOW, window_m)
        img = over(img, glow, core_m)

    rgb = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")
    if variant == "clear":
        # Web: köşeleri yuvarlatılmış, şeffaf zemin.
        corner = Image.new("L", (big, big), 0)
        ImageDraw.Draw(corner).rounded_rectangle([0, 0, big - 1, big - 1], radius=int(big * 0.225), fill=255)
        out = Image.new("RGBA", (big, big), (0, 0, 0, 0))
        out.paste(rgb, (0, 0), corner)
        return out.resize((size, size), Image.LANCZOS)
    return rgb.resize((size, size), Image.LANCZOS)


# MARK: - Alternatif simgeler (Premium)

# Logo aynı (yıldız, pencere, yedigen); zemin, ışıma, süs ve logo rengi farklı.
# Ad; Assets.xcassets'teki AppIcon-<Ad>.appiconset ve IconPreview-<Ad>.imageset adlarında,
# ios/App/AppIconPicker.swift'teki AppIcon enum'unda ve ios/project.yml'deki
# ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES listesinde geçer: dördü aynı kalmalı.
#   plate: zemin gradyanı (konum, renk), angle: gradyan açısı (45° sol üstten sağ alta, 90° yukarıdan aşağı)
#   glow: (renk, güç, merkez (x, y) 0–1, erim) yumuşak ışıma
#   logo: yıldız ve yedigenin gradyanı, logo_glow: (renk, güç) yıldızın çevresindeki ışıltı
#   window: penceredeki zemin tonu
#   dust / waves / petals: süs (yıldız tozu, dalga, sakura yaprağı)
ALTERNATES = {
    # Gece: kömür lacivert gökyüzü, yıldız tozu, buz mavisinden mora logo.
    "Night": dict(
        plate=[(0, (3, 5, 16)), (0.6, (10, 15, 40)), (1, (26, 32, 76))], angle=60,
        glow=((86, 128, 255), 0.26, (0.5, 1.0), 0.75),
        logo=[(0, (168, 238, 255)), (0.3, (118, 186, 255)), (0.55, (100, 118, 255)), (0.8, (156, 96, 244)),
              (1, (176, 92, 236))],
        logo_glow=((110, 150, 255), 0.45),
        window=(6, 9, 26),
        dust=80,
    ),
    # Gün batımı: altından mora gökyüzü, logonun arkasında güneş ışıltısı, fildişi logo.
    "Sunset": dict(
        plate=[(0, (255, 196, 108)), (0.5, (245, 112, 102)), (1, (116, 38, 112))], angle=90,
        glow=((255, 236, 186), 0.42, (0.5, 0.5), 0.6),
        logo=[(0, (255, 252, 244)), (1, (255, 218, 190))],
        logo_glow=((255, 140, 100), 0.45),
        window=(176, 58, 108),
    ),
    # Okyanus: lacivertten turkuaza, alttan su ışıltısı ve dalgalar.
    "Ocean": dict(
        plate=[(0, (3, 28, 64)), (1, (0, 124, 148))], angle=45,
        glow=((64, 232, 214), 0.30, (0.5, 1.0), 0.75),
        logo=[(0, (140, 252, 226)), (0.5, (30, 172, 222)), (1, (26, 92, 212))],
        logo_glow=((60, 220, 230), 0.45),
        window=(3, 34, 70),
        waves=3,
    ),
    # Sakura: açık pembe zemin, uçuşan yapraklar, pembe logo.
    "Sakura": dict(
        plate=[(0, (255, 243, 247)), (0.55, (252, 212, 226)), (1, (243, 174, 200))], angle=45,
        glow=((255, 255, 255), 0.55, (0.2, 0.1), 0.7),
        logo=[(0, (255, 166, 200)), (0.5, (241, 98, 154)), (1, (204, 62, 132))],
        logo_glow=((240, 110, 160), 0.3),
        window=(255, 240, 245),
        petals=True,
    ),
    # Altın: sıcak siyah zemin, metalik altın logo.
    "Gold": dict(
        plate=[(0, (24, 20, 14)), (1, (46, 36, 23))], angle=45,
        glow=((255, 200, 100), 0.22, (0.5, 1.0), 0.75),
        logo=[(0, (255, 244, 206)), (0.38, (236, 188, 90)), (0.62, (255, 226, 150)), (1, (174, 116, 40))],
        logo_glow=((255, 196, 90), 0.3),
        window=(30, 25, 17),
    ),
}

# Sakura yaprakları: (x, y, boy, açı°); yıldızın çevresinde.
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

    star_m, window_m, core_m = logo_masks(big)
    glow_color, glow_alpha = style["logo_glow"]
    img = over(img, glow_color, blur(star_m, big * 0.025) * glow_alpha)  # yıldızın ışıltısı
    logo = linear((big, big), style["logo"])
    img = over(img, logo, star_m)
    img = over(img, style["window"], window_m)
    img = over(img, logo, core_m)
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


def font(size, weight="Bold"):
    """Inter (değişken) ya da Lato; ikisi de yoksa DejaVu. Araç yalnızca yerelde çalışır."""
    if INTER.exists():
        f = ImageFont.truetype(str(INTER), size)
        try:
            f.set_variation_by_name(weight)
        except Exception:
            pass
        return f
    lato = LATO / ("Lato-Bold.ttf" if weight == "Bold" else "Lato-Medium.ttf")
    for path in [lato, Path("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf")]:
        if path.exists():
            return ImageFont.truetype(str(path), size)
    return ImageFont.load_default()


def tracked(draw_, center, text, f, fill, tracking):
    """Harf aralıklı, yatayda ortalanmış yazı (center: ortası, dikeyde orta çizgi)."""
    widths = [draw_.textlength(ch, font=f) for ch in text]
    x = center[0] - (sum(widths) + tracking * (len(text) - 1)) / 2
    for ch, w in zip(text, widths):
        draw_.text((x, center[1]), ch, font=f, fill=fill, anchor="lm")
        x += w + tracking


def og_image():
    """Bağlantı önizlemesi: gece gradyanı, ortada sade beyaz logo, altında ad ve açılımı."""
    w, h = 1200, 630
    base = linear((w, h), [(0, PLATE[0]), (1, PLATE[1])], angle_deg=90)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    halo = np.clip(1 - np.sqrt((xx - w / 2) ** 2 + (yy - 215) ** 2) / 420, 0, 1) ** 1.6 * 0.45
    base = over(base, HALO, halo)
    img = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    rng = np.random.default_rng(7)
    dots = ImageDraw.Draw(img)
    for _ in range(90):
        px, py = rng.uniform(0, w), rng.uniform(0, h)
        rr = rng.uniform(0.6, 1.8)
        a = int(rng.uniform(60, 200))
        dots.ellipse([px - rr, py - rr, px + rr, py + rr], fill=(255, 255, 255, a))

    # Sade logo: yıldız dolu, pencere boş (zemin görünür), yedigen dolu.
    S = SS
    star_m, window_m, core_m = (mask([(x * S, y * S) for x, y in pts], (w * S, h * S)) for pts in (
        star_points(w / 2, 215, 125), window_points(w / 2, 215, 125), core_points(w / 2, 215, 125)))
    alpha = np.clip(star_m - window_m + core_m, 0, 1)
    logo = Image.fromarray((alpha * 255).astype(np.uint8), "L").resize((w, h), Image.LANCZOS)
    img.paste(Image.new("RGBA", (w, h), (255, 255, 255, 255)), (0, 0), logo)

    text = ImageDraw.Draw(img)
    tracked(text, (w / 2, 432), "LIDA", font(92, "Bold"), (255, 255, 255, 255), 10)
    tracked(text, (w / 2, 516), "LEARN IT DAILY, ANYWHERE", font(26, "Medium"), (214, 210, 240, 255), 7)
    return img.convert("RGB")


def main():
    ap = argparse.ArgumentParser(description="LIDA simgeleri ve site görselleri")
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
