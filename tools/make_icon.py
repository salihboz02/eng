#!/usr/bin/env python3
"""Polyglow uygulama simgesini ve tanıtım sayfasının görsellerini üretir.

Logo: gece plakasının üstünde, içinde parlayan dört köşeli bir yıldız olan konuşma balonu.
Ölçüler uygulamadaki vektör logoyla (ios/Shared/Brand.swift: PolyglowMark) aynıdır.

Çıktılar:
  ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png         normal (köşesiz, opak)
  ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024-dark.png    koyu ana ekran (iOS 18)
  ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024-tinted.png  renklendirilmiş (iOS 18, gri tonlu)
  site/icon-512.png, site/apple-touch-icon.png                      köşeleri yuvarlatılmış, şeffaf
  site/og.png                                                       bağlantı önizlemesi (1200×630)

Kullanım: python3 tools/make_icon.py
"""
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ICONSET = ROOT / "ios/App/Assets.xcassets/AppIcon.appiconset"
SITE = ROOT / "site"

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
    for path in [ICONSET / "icon-1024.png", ICONSET / "icon-1024-dark.png", ICONSET / "icon-1024-tinted.png",
                 SITE / "icon-512.png", SITE / "apple-touch-icon.png", SITE / "og.png"]:
        print("yazıldı:", path.relative_to(ROOT))


if __name__ == "__main__":
    main()
