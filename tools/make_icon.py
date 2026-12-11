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

# Logo aynı (yıldız, pencere, yedigen); zemin, ışıma, süs ve logo rengi farklı. Hepsinde aynı
# işçilik: logonun altında yumuşak gölge, çevresinde renkli hale, yıldızda iç gölge, sol üstte
# parlama ve ince kenar ışığı, pencerede iç gölge, yedigen logonun gradyanıyla dolu (beyaz değil).
# Ad; Assets.xcassets'teki AppIcon-<Ad>.appiconset ve IconPreview-<Ad>.imageset adlarında,
# ios/App/AppIconPicker.swift'teki AppIcon enum'unda ve ios/project.yml'deki
# ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES listesinde geçer: dördü aynı kalmalı.
#   plate: zemin gradyanı (konum, renk), angle: gradyan açısı (45° sol üstten sağ alta, 90° yukarıdan aşağı)
#   glow: (renk, güç, merkez (x, y) 0–1, erim) yumuşak ışıma
#   vignette: köşeleri koyulaştırma gücü (0–1)
#   logo: yıldız ve yedigenin gradyanı, logo_angle: gradyan açısı
#   halo: (renk, güç) yıldızın çevresindeki renkli hale
#   shade: iç gölgenin rengi, shine: parlamanın gücü
#   window: penceredeki zemin tonu
#   dust / waves / petals / sun / rays / aurora / sparkles: süs
SILVER = dict(
        plate=[(0, (30, 32, 38)), (0.55, (12, 13, 16)), (1, (3, 3, 5))], angle=90,
        glow=((200, 214, 235), 0.16, (0.5, 0.42), 0.62),
        vignette=0.55,
        logo=[(0, (255, 255, 255)), (0.22, (236, 240, 246)), (0.42, (146, 152, 166)), (0.5, (118, 124, 138)),
              (0.62, (222, 227, 236)), (0.8, (168, 174, 188)), (1, (92, 98, 112))], logo_angle=60,
        halo=((190, 205, 230), 0.32),
        shade=(40, 44, 56), shine=0.55,
        window=(8, 8, 11),
        dust=110,
    )

ALTERNATES = {
    "Night": dict(
        plate=[(0, (54, 57, 115)), (1, (10, 12, 38))], glow=((139, 148, 246), .24, (.25,.15),.7),
        logo=[(0,(251,248,255)),(.45,(186,190,255)),(.52,(107,113,196)),(1,(220,226,255))],
        halo=((149,157,237),.23), shade=(35,37,87), shine=.65, window=(29,30,69), dust=36,
    ),
    # Gün batımı: altından mora gökyüzü, logonun arkasında güneş, ufukta sıcak ışık, fildişi logo.
    "Sunset": dict(
        plate=[(0, (255, 200, 112)), (0.45, (248, 120, 104)), (0.8, (170, 56, 118)), (1, (92, 30, 104))],
        angle=90,
        glow=((255, 238, 190), 0.40, (0.5, 0.5), 0.6),
        vignette=0.25,
        sun=((255, 244, 214), 0.85),
        logo=[(0, (255, 253, 247)), (0.6, (255, 232, 210)), (1, (255, 204, 178))],
        halo=((255, 150, 110), 0.5),
        shade=(214, 112, 112), shine=0.5,
        window=(150, 46, 102),
    ),
    # Okyanus: lacivertten turkuaza, yukarıdan süzülen ışık, su pırıltıları ve dalgalar.
    "Ocean": dict(
        plate=[(0, (2, 22, 56)), (0.55, (0, 82, 120)), (1, (0, 138, 156))], angle=60,
        glow=((64, 232, 214), 0.30, (0.5, 1.0), 0.75),
        vignette=0.35,
        rays=((150, 240, 255), 0.10, (0.5, -0.15)),
        logo=[(0, (170, 255, 236)), (0.45, (40, 190, 228)), (1, (22, 86, 210))],
        halo=((70, 226, 236), 0.45),
        shade=(10, 50, 130), shine=0.5,
        window=(2, 26, 60),
        waves=4, sparkles=46,
    ),
    # Sakura: açık pembe zemin, uçuşan yapraklar, pembe logo.
    "Sakura": dict(
        plate=[(0, (255, 245, 248)), (0.55, (252, 214, 228)), (1, (240, 168, 196))], angle=45,
        glow=((255, 255, 255), 0.6, (0.22, 0.12), 0.7),
        vignette=0.0,
        logo=[(0, (255, 178, 208)), (0.5, (242, 100, 156)), (1, (200, 56, 126))],
        halo=((246, 120, 170), 0.32),
        shade=(150, 30, 90), shine=0.55,
        window=(255, 238, 244),
        petals=True,
    ),
    # Altın: sıcak siyah zemin, hafif ışın demeti, bantlı metalik altın logo.
    "Gold": dict(
        plate=[(0, (34, 27, 18)), (0.6, (16, 13, 9)), (1, (8, 6, 4))], angle=90,
        glow=((255, 200, 100), 0.22, (0.5, 0.5), 0.7),
        vignette=0.5,
        sunburst=((255, 214, 130), 0.07),
        logo=[(0, (255, 246, 210)), (0.3, (238, 190, 92)), (0.5, (255, 232, 160)), (0.72, (200, 140, 52)),
              (1, (150, 96, 30))], logo_angle=60,
        halo=((255, 190, 80), 0.36),
        shade=(110, 64, 14), shine=0.6,
        window=(22, 17, 11),
    ),
    # Kuzey ışıkları: koyu kutup gecesi, yeşilden mora dalgalanan perdeler, yıldız tozu.
    "Aurora": dict(
        plate=[(0, (22, 12, 50)), (0.45, (8, 18, 42)), (1, (4, 30, 40))], angle=90,
        glow=((40, 200, 150), 0.18, (0.5, 0.95), 0.7),
        vignette=0.45,
        aurora=True,
        logo=[(0, (190, 255, 214)), (0.4, (80, 232, 190)), (0.7, (110, 150, 255)), (1, (176, 100, 250))],
        logo_angle=60,
        halo=((90, 240, 190), 0.38),
        shade=(30, 40, 120), shine=0.5,
        window=(5, 14, 32),
        dust=70,
    ),
}

# Sakura yaprakları: (x, y, boy, açı°); yıldızın çevresinde.
PETALS = [(0.14, 0.17, 1.0, 35), (0.09, 0.50, 0.8, -20), (0.19, 0.87, 1.1, 60), (0.52, 0.94, 0.7, 10),
          (0.85, 0.86, 0.95, -40), (0.92, 0.55, 0.75, 75), (0.60, 0.07, 0.7, -65), (0.36, 0.06, 0.6, 20),
          (0.80, 0.16, 0.55, 15), (0.07, 0.75, 0.5, -55)]


def star_dust(big, count, seed=11):
    """Gökyüzüne serpiştirilmiş küçük yıldızlar (alfa maskesi); birkaçı ışıltılı."""
    layer = Image.new("L", (big, big), 0)
    dots = ImageDraw.Draw(layer)
    rng = np.random.default_rng(seed)
    for _ in range(count):
        px, py = rng.uniform(0, big), rng.uniform(0, big)
        r = rng.uniform(0.0011, 0.0032) * big
        dots.ellipse([px - r, py - r, px + r, py + r], fill=int(rng.uniform(70, 230)))
    out = np.asarray(layer, np.float32) / 255
    return np.maximum(out, blur(out, big * 0.004) * 1.6).clip(0, 1)


def wave_bands(x, y, big, count):
    """Altta yumuşak dalga çizgileri (alfa maskesi)."""
    out = np.zeros((big, big), np.float32)
    for i in range(count):
        line = big * (0.78 + 0.055 * i) + big * (0.010 + 0.003 * i) * np.sin(
            2 * np.pi * x / (big * (0.30 + 0.06 * i)) + i * 1.7)
        d = np.abs(y - line) / (big * 0.0045)
        out = np.maximum(out, np.clip(1 - d, 0, 1) * (0.20 - 0.035 * i))
    return blur(out, big * 0.002)


def sparkles(big, count, seed=5, top=0.62):
    """Su yüzeyindeki küçük pırıltılar: yatay, ince parıltılar (alfa maskesi), alt bölgede."""
    layer = Image.new("L", (big, big), 0)
    dots = ImageDraw.Draw(layer)
    rng = np.random.default_rng(seed)
    for _ in range(count):
        px, py = rng.uniform(0, big), rng.uniform(top, 1) * big
        w, h = rng.uniform(0.006, 0.016) * big, rng.uniform(0.0012, 0.0025) * big
        dots.ellipse([px - w, py - h, px + w, py + h], fill=int(rng.uniform(80, 200)))
    return blur(np.asarray(layer, np.float32) / 255, big * 0.0012)


def light_rays(x, y, big, origin, count=7, seed=3):
    """Bir noktadan yayılan yumuşak ışık hüzmeleri (alfa maskesi)."""
    ox, oy = origin[0] * big, origin[1] * big
    ang = np.arctan2(y - oy, x - ox)
    rng = np.random.default_rng(seed)
    out = np.zeros((big, big), np.float32)
    for _ in range(count):
        a0 = math.radians(rng.uniform(60, 120))
        width = math.radians(rng.uniform(2.5, 6))
        out = np.maximum(out, np.clip(1 - np.abs(ang - a0) / width, 0, 1) * rng.uniform(0.5, 1))
    dist = np.sqrt((x - ox) ** 2 + (y - oy) ** 2) / big
    return blur(out * np.clip(1.25 - dist, 0, 1), big * 0.01)


def sunburst(x, y, big, rays=24):
    """Merkezden yayılan ince, sönük ışınlar (alfa maskesi)."""
    ang = np.arctan2(y - big / 2, x - big / 2)
    band = (0.5 + 0.5 * np.cos(ang * rays)) ** 10
    dist = np.sqrt((x - big / 2) ** 2 + (y - big / 2) ** 2) / (big * 0.75)
    return blur(band * np.clip(1 - dist, 0, 1), big * 0.004)


def aurora_layer(x, y, big):
    """Kuzey ışıkları: dalgalı alt kenardan yukarı sönen, dikey çizgili perdeler. (renk, alfa) döndürür."""
    green, teal, violet = np.array([70, 255, 170.0]), np.array([60, 220, 230.0]), np.array([180, 100, 255.0])
    color = np.zeros((big, big, 3), np.float32)
    alpha = np.zeros((big, big), np.float32)
    # (alt kenar yüksekliği, genlik, dalga boyu, faz, perde boyu, güç)
    ribbons = [(0.56, 0.10, 1.10, 0.3, 0.46, 0.9), (0.32, 0.06, 0.75, 2.1, 0.30, 0.55)]
    for base, amp, wl, phase, height, power in ribbons:
        edge = big * (base + amp * np.sin(2 * np.pi * x / (big * wl) + phase)
                      + 0.02 * np.sin(2 * np.pi * x / (big * 0.23) + phase * 2))
        up = (edge - y) / (big * height)            # 0: alt kenar, 1: perdenin tepesi
        below = (y - edge) / (big * 0.045)
        a = np.where(up >= 0, np.exp(-up * 1.4), np.exp(-below ** 2))
        wobble = sum(np.sin(2 * np.pi * x / (big * wl_) + phase * k) for k, wl_ in enumerate((0.031, 0.047, 0.083), 1))
        streak = 0.62 + 0.38 * (wobble / 3 + 1) / 2
        a = a * streak * power
        t = np.clip(up, 0, 1)[..., None]
        c = np.where(t < 0.3, green + (teal - green) * (t / 0.3), teal + (violet - teal) * np.clip((t - 0.3) / 0.4, 0, 1))
        color = color * (alpha / np.maximum(alpha + a, 1e-6))[..., None] + c * (a / np.maximum(alpha + a, 1e-6))[..., None]
        alpha = 1 - (1 - alpha) * (1 - np.clip(a, 0, 1))
    return color, blur(alpha, big * 0.006)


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


def shift(m, dx, dy):
    """Maskeyi (dx, dy) piksel kaydırır; açılan kenar boş kalır."""
    out = np.zeros_like(m)
    h, w = m.shape
    xs, xd = (slice(0, w - dx), slice(dx, w)) if dx >= 0 else (slice(-dx, w), slice(0, w + dx))
    ys, yd = (slice(0, h - dy), slice(dy, h)) if dy >= 0 else (slice(-dy, h), slice(0, h + dy))
    out[yd, xd] = m[ys, xs]
    return out


def bevel(img, m, big, shade, shine, depth=0.012):
    """Şekle iç gölge (sağ alt kenar), sol üstte parlama ve ince kenar ışığı verir."""
    d = int(big * depth)
    inner = m * blur(1 - shift(m, -d, -d), big * depth * 1.4)             # sağ alt kenar içte koyu
    img = over(img, shade, np.clip(inner, 0, 1) * 0.42)
    rim = m * blur(1 - shift(m, d // 3, d // 3), big * 0.0025)              # sol üst kenar ışığı
    img = over(img, (255, 255, 255), np.clip(rim, 0, 1) * 0.65 * shine)
    sheen = linear((big, big), [(0, (1, 1, 1)), (0.42, (0.25, 0.25, 0.25)), (0.55, (0, 0, 0)), (1, (0, 0, 0))])
    img = over(img, (255, 255, 255), m * sheen[..., 0] * shine * 0.45)     # sol üst yarıda parlama
    return img


def draw_alternate(size, style):
    """ALTERNATES'teki bir stille simge: köşesiz, opak (iOS köşeleri kendisi yuvarlar)."""
    big = size * SS
    y, x = np.mgrid[0:big, 0:big].astype(np.float32)
    img = linear((big, big), style["plate"], angle_deg=style.get("angle", 45))
    color, strength, (gx, gy), reach = style["glow"]
    d = np.sqrt((x - big * gx) ** 2 + (y - big * gy) ** 2) / (big * reach)
    img = over(img, color, np.clip(1 - d, 0, 1) ** 1.4 * strength)

    # Süsler (logonun arkasında).
    if style.get("aurora"):
        tone, alpha = aurora_layer(x, y, big)
        img = over(img, tone, alpha * 0.75)
    if style.get("sunburst"):
        tone, alpha = style["sunburst"]
        img = over(img, tone, sunburst(x, y, big) * alpha * 1.5)
    if style.get("rays"):
        tone, alpha, origin = style["rays"]
        img = over(img, tone, light_rays(x, y, big, origin) * alpha * 2.5)
    if style.get("sun"):
        tone, alpha = style["sun"]
        r = np.sqrt((x - big / 2) ** 2 + (y - big * 0.5) ** 2) / big
        img = over(img, tone, np.clip(1 - r / 0.36, 0, 1) ** 2.2 * alpha)
        # Ufuk: ortanın biraz altında ince, sıcak bir ışık çizgisi.
        line = np.exp(-((y - big * 0.70) / (big * 0.012)) ** 2) * np.clip(1 - np.abs(x - big / 2) / (big * 0.6), 0, 1)
        img = over(img, (255, 226, 180), line * 0.35)
    if style.get("dust"):
        img = over(img, (255, 255, 255), star_dust(big, style["dust"]))
    if style.get("waves"):
        img = over(img, (255, 255, 255), wave_bands(x, y, big, style["waves"]))
    if style.get("sparkles"):
        img = over(img, (230, 255, 255), sparkles(big, style["sparkles"]))
    if style.get("petals"):
        for i, (px, py, scale, angle) in enumerate(PETALS):
            pm = mask(petal(px, py, scale, angle, big), big)
            img = over(img, (200, 90, 130), blur(shift(pm, 0, int(big * 0.006)), big * 0.005) * 0.18)
            tone, alpha = ((255, 255, 255), 0.88) if i % 2 == 0 else ((250, 160, 192), 0.92)
            img = over(img, tone, blur(pm, big * 0.0015) * alpha)
    if style.get("vignette"):
        r = np.sqrt((x - big / 2) ** 2 + (y - big / 2) ** 2) / (big * 0.72)
        img = over(img, (0, 0, 0), np.clip(r - 0.55, 0, 1) ** 1.5 * style["vignette"] * 1.6)

    star_m, window_m, core_m = logo_masks(big)
    halo_color, halo_alpha = style["halo"]
    # Renkli hale: geniş ve yakın iki katman.
    img = over(img, halo_color, blur(star_m, big * 0.07) * halo_alpha)
    img = over(img, halo_color, blur(star_m, big * 0.02) * halo_alpha * 0.9)
    # Yumuşak gölge (biraz aşağıda).
    img = over(img, (0, 0, 0), blur(shift(star_m, 0, int(big * 0.018)), big * 0.02) * 0.32)

    logo = linear((big, big), style["logo"], angle_deg=style.get("logo_angle", 45))
    # İnce metal yüzeyler dört uçta yön değiştirir.
    dx, dy = x - big / 2, y - big / 2
    facet = np.where(dx * dy >= 0, 1.10, 0.84)
    logo = np.clip(logo * facet[..., None], 0, 255)
    img = over(img, logo, star_m)
    img = bevel(img, star_m, big, style["shade"], style["shine"])

    # Pencere: zemin tonu, üst kenarda iç gölge.
    img = over(img, style["window"], window_m)
    w_in = window_m * blur(1 - shift(window_m, 0, int(big * 0.012)), big * 0.012)
    img = over(img, (0, 0, 0), np.clip(w_in, 0, 1) * 0.45)

    # Yedigen: pencereye düşen gölgesi, logonun gradyanı ve kendi ışığı.
    img = over(img, (0, 0, 0), window_m * blur(shift(core_m, 0, int(big * 0.008)), big * 0.008) * 0.4)
    img = over(img, logo, core_m)
    img = bevel(img, core_m, big, style["shade"], style["shine"], depth=0.006)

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
    draw_alternate(1024, SILVER).save(ICONSET / "icon-1024.png", optimize=True)
    draw_alternate(1024, dict(SILVER, plate=[(0,(15,16,20)),(1,(3,3,5))])).save(ICONSET / "icon-1024-dark.png", optimize=True)
    draw_alternate(1024, SILVER).convert("L").save(ICONSET / "icon-1024-tinted.png", optimize=True)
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
