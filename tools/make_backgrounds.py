#!/usr/bin/env python3
"""LIDA tema görselleri: kodla çizilen, özgün gündüz/gece arka planları.

Her tema için gündüz ve gece görünümü üretir:
  ios/Shared/Art.xcassets/<id>.imageset          640×640   widget'lar (WidgetKit ~0,7 MP üstünü çizmiyor)
  ios/App/Scenes.xcassets/<id>-thumb.imageset    256×256   tema seçicideki küçük resim (yalnız uygulama)
  ios/App/Scenes.xcassets/<id>-tall.imageset    1080×1920  uygulama arka planı, hikaye kartı
Gece görseli asset catalog'a "dark" görünüm olarak yazılır; telefon koyu moddayken
iOS onu kendisi seçer. Gündüz ve gece aynı tohumla çizilir, yani aynı manzaradır.

Kullanım:
  python3 tools/make_backgrounds.py                    # hepsini üret, assetlere yaz
  python3 tools/make_backgrounds.py lake seaside       # sadece bu temalar
  python3 tools/make_backgrounds.py --preview /tmp/p.png --fast   # tek pafta önizleme
  python3 tools/make_backgrounds.py --list             # tema listesini yaz
"""
import argparse
import json
import math
import random
import shutil
import sys
import zlib
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "ios/Shared/Art.xcassets"
SCENES = ROOT / "ios/App/Scenes.xcassets"
SS = 2  # kenarlar yumuşak olsun diye iki kat büyük çizilip küçültülür
SQUARE, TALL, THUMB = (1024, 1024), (1080, 1920), (256, 256)
# Widget'a giden kare görsel. WidgetKit büyük görselleri arşivleyemiyor ("image being too
# large", 1024×1024 bir cihazda 718.080 piksel sınırını aştı) ve widget boş kalıyor. Kare
# 1024'te çizilir, widget için 640'a küçültülür: sınırın çok altında, büyük widget'ta da net.
WIDGET = (640, 640)


def rgb(h):
    if not isinstance(h, str):
        return np.asarray(h, np.float32)
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255.0


def mix(a, b, t):
    a, b = (rgb(a) if isinstance(a, str) else a), (rgb(b) if isinstance(b, str) else b)
    return a + (b - a) * t


def hexcol(h, a=255):
    """PIL için (r, g, b, a) demeti."""
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (int(a),)


def ellipse_pts(cx, cy, rx, ry, ang=0.0, n=18):
    """Döndürülmüş elips çokgeni."""
    ca, sa = math.cos(ang), math.sin(ang)
    pts = []
    for i in range(n):
        t = i * math.tau / n
        x, y = math.cos(t) * rx, math.sin(t) * ry
        pts.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    return pts


# ---------------------------------------------------------------------------
# Tuval
# ---------------------------------------------------------------------------

class Canvas:
    """Kayan noktalı RGB tuval. Uzunluklar genişliğe göre (u), konumlar px cinsindendir."""

    def __init__(self, w, h, seed, night):
        self.W, self.H = w * SS, h * SS
        self.tall = h > w * 1.3
        self.night = night
        # Şekiller (dağ, ağaç, balon yerleri) gündüz ve gecede aynı olsun diye ayrı üreteç.
        self.geo = random.Random(seed)
        self.ngeo = np.random.default_rng(seed)
        # Işık, yıldız, dalga gibi süsler görünüme göre değişebilir.
        self.fx = random.Random(seed * 7 + (1 if night else 0))
        self.nfx = np.random.default_rng(seed * 7 + (1 if night else 0))
        self.px = np.zeros((self.H, self.W, 3), np.float32)
        self.ys = np.arange(self.H, dtype=np.float32)[:, None]
        self.xs = np.arange(self.W, dtype=np.float32)[None, :]

    # Birimler
    def u(self, v):
        return v * self.W

    def x(self, v):
        return v * self.W

    def y(self, v):
        return v * self.H

    def pick(self, square, tall):
        """Kare ve dikey kadrajda farklı değer."""
        return tall if self.tall else square

    @property
    def area(self):
        """Kare tuvale göre alan oranı (yıldız sayısı vb. için)."""
        return (self.W * self.H) / float((SQUARE[0] * SS) ** 2)

    # Renk
    def vcolor(self, stops, y0=0.0, y1=None):
        """Dikey gradyan, (H,1,3). y0..y1 piksel aralığına yayılır."""
        y1 = self.H if y1 is None else y1
        ts = np.array([y0 + s[0] * (y1 - y0) for s in stops], np.float32)
        cols = np.stack([rgb(s[1]) for s in stops])
        t = np.arange(self.H, dtype=np.float32)
        return np.stack([np.interp(t, ts, cols[:, i]) for i in range(3)], -1)[:, None, :]

    def hcolor(self, stops):
        """Yatay gradyan, (1,W,3)."""
        ts = np.array([s[0] * self.W for s in stops], np.float32)
        cols = np.stack([rgb(s[1]) for s in stops])
        t = np.arange(self.W, dtype=np.float32)
        return np.stack([np.interp(t, ts, cols[:, i]) for i in range(3)], -1)[None, :, :]

    def fill(self, color):
        self.px[:] = color

    def paint(self, mask, color, alpha=1.0):
        color = rgb(color) if isinstance(color, str) else color
        a = np.clip(mask * alpha, 0, 1)[..., None]
        self.px *= 1 - a
        self.px += color * a

    def screen(self, mask, color, strength=1.0):
        color = rgb(color) if isinstance(color, str) else color
        c = np.clip(mask[..., None] * strength * color, 0, 1)
        self.px = 1 - (1 - self.px) * (1 - c)

    def multiply(self, mask, color, alpha=1.0):
        color = rgb(color) if isinstance(color, str) else color
        a = np.clip(mask * alpha, 0, 1)[..., None]
        self.px *= (1 - a) + a * color

    def glow(self, cx, cy, r, color, strength=1.0):
        """Gauss biçimli ışık halesi (ekran karışımı), sadece çevresinde hesaplanır."""
        color = rgb(color) if isinstance(color, str) else color
        x0, x1 = int(max(0, cx - 4 * r)), int(min(self.W, cx + 4 * r))
        y0, y1 = int(max(0, cy - 4 * r)), int(min(self.H, cy + 4 * r))
        if x0 >= x1 or y0 >= y1:
            return
        xs = np.arange(x0, x1, dtype=np.float32)[None, :]
        ys = np.arange(y0, y1, dtype=np.float32)[:, None]
        m = np.exp(-((xs - cx) ** 2 + (ys - cy) ** 2) / (2 * r * r)) * strength
        sub = self.px[y0:y1, x0:x1]
        self.px[y0:y1, x0:x1] = 1 - (1 - sub) * (1 - np.clip(m[..., None] * color, 0, 1))

    def sparkle(self, cx, cy, r, color="#ffffff", strength=1.0):
        """Parlak yıldız: hale + dört ışın."""
        color = rgb(color) if isinstance(color, str) else color
        self.glow(cx, cy, r * 0.55, color, strength)
        L, t = r * 5, max(SS * 0.6, r * 0.07)
        x0, x1 = int(max(0, cx - L)), int(min(self.W, cx + L))
        y0, y1 = int(max(0, cy - L)), int(min(self.H, cy + L))
        if x0 >= x1 or y0 >= y1:
            return
        dx = np.arange(x0, x1, dtype=np.float32)[None, :] - cx
        dy = np.arange(y0, y1, dtype=np.float32)[:, None] - cy
        m = (np.exp(-np.abs(dx) / (L * 0.22)) * np.exp(-(dy / t) ** 2)
             + np.exp(-np.abs(dy) / (L * 0.22)) * np.exp(-(dx / t) ** 2)) * strength * 0.85
        sub = self.px[y0:y1, x0:x1]
        self.px[y0:y1, x0:x1] = 1 - (1 - sub) * (1 - np.clip(m[..., None] * color, 0, 1))

    # Maskeler
    def layer(self):
        img = Image.new("L", (self.W, self.H), 0)
        return img, ImageDraw.Draw(img)

    @staticmethod
    def arr(img, blur=0.0):
        if blur > 0:
            img = img.filter(ImageFilter.GaussianBlur(blur))
        return np.asarray(img, np.float32) / 255.0

    def rgba(self):
        img = Image.new("RGBA", (self.W, self.H), (0, 0, 0, 0))
        return img, ImageDraw.Draw(img)

    def composite(self, img, blur=0.0, opacity=1.0):
        if blur:
            img = img.filter(ImageFilter.GaussianBlur(blur))
        a = np.asarray(img, np.float32) / 255.0
        al = a[..., 3:4] * opacity
        self.px = self.px * (1 - al) + a[..., :3] * al

    def glow_layer(self, img, blur, strength=1.0):
        """RGBA katmanın bulanık kopyasını ışık gibi ekler."""
        g = img.filter(ImageFilter.GaussianBlur(blur))
        a = np.asarray(g, np.float32) / 255.0
        self.px = 1 - (1 - self.px) * (1 - np.clip(a[..., :3] * a[..., 3:4] * strength, 0, 1))

    def below(self, ridge):
        """Sırt çizgisinin (W,) altında kalan bölge."""
        return (self.ys >= ridge[None, :]).astype(np.float32)

    def band(self, y_top, y_bottom):
        """y_top'tan y_bottom'a 0'dan 1'e çıkan yumuşak geçiş."""
        return np.clip((self.ys - y_top) / max(1.0, y_bottom - y_top), 0, 1) * np.ones((1, self.W), np.float32)

    # Gürültü
    def fbm1(self, freq=4.0, octaves=5, pers=0.5, ridged=False, rng=None):
        rng = rng or self.ngeo
        n = self.W
        x = np.arange(n, dtype=np.float32) / n
        total = np.zeros(n, np.float32)
        amp, norm, f = 1.0, 0.0, freq
        for _ in range(octaves):
            pts = rng.random(int(f) + 3).astype(np.float32)
            t = x * f
            i = np.floor(t).astype(np.int64)
            fr = t - i
            fr = fr * fr * (3 - 2 * fr)
            v = pts[i] * (1 - fr) + pts[i + 1] * fr
            if ridged:
                v = 1 - np.abs(2 * v - 1)
            total += amp * v
            norm += amp
            amp *= pers
            f *= 2
        return total / norm

    def fbm2(self, base=3.0, octaves=6, pers=0.5, rng=None, size=None):
        rng = rng or self.ngeo
        W, H = size or (self.W, self.H)
        total = np.zeros((H, W), np.float32)
        amp, norm = 1.0, 0.0
        for o in range(octaves):
            f = base * 2 ** o
            gw = max(2, int(f * W / max(W, H)) + 2)
            gh = max(2, int(f * H / max(W, H)) + 2)
            g = Image.fromarray((rng.random((gh, gw)) * 255).astype(np.uint8))
            total += amp * np.asarray(g.resize((W, H), Image.BICUBIC), np.float32) / 255.0
            norm += amp
            amp *= pers
        return total / norm

    def ridge(self, base, amp, freq=3.0, octaves=6, pers=0.5, sharp=0.5):
        """Dağ sırtı: her sütun için tepe çizgisinin y'si (px). Alçak noktalar base'te."""
        smooth = self.fbm1(freq, octaves, pers)
        peaks = self.fbm1(freq, octaves, pers, ridged=True)
        h = smooth * (1 - sharp) + peaks * sharp
        h = (h - h.min()) / (h.max() - h.min() + 1e-6)
        return base - amp * h

    # Doğa parçaları
    def mountain(self, ridge, stops, alpha=1.0, blur=0.0):
        """Sırtın altını boyar; renk sırtın tepesinden tabanına gradyan."""
        m = self.below(ridge)
        if blur:
            m = self.arr(Image.fromarray((m * 255).astype(np.uint8)), blur)
        top = float(ridge.min())
        col = self.vcolor(stops, top, top + (self.H - top) * 0.6)
        self.paint(m, col, alpha)
        return m

    def snowcap(self, ridge, depth, color, alpha=1.0, thresh=0.4, shade=None):
        lo, hi = float(ridge.max()), float(ridge.min())
        h = (lo - ridge) / max(1.0, lo - hi)
        d = depth * np.clip((h - thresh) / (1 - thresh), 0, 1) ** 0.7
        d *= 0.55 + 0.9 * self.fbm1(30, 3)
        m = self.below(ridge) * (1 - self.below(ridge + d))
        self.paint(m, color, alpha)
        if shade is not None:
            # Gölge yüzü: sırtın eğimi aşağı inen tarafı biraz koyu.
            slope = np.gradient(ridge)
            side = (slope > 0).astype(np.float32)[None, :]
            self.paint(m * side, shade, alpha * 0.55)

    def haze(self, y_top, y_bottom, color, alpha):
        self.paint(self.band(y_top, y_bottom), color, alpha)

    def pine_points(self, x, base, h, w):
        tiers = 4
        right = []
        for k in range(1, tiers + 1):
            yk = base - h + h * k / tiers * 0.92
            wk = w * (0.35 + 0.65 * k / tiers)
            right.append((x + wk / 2, yk))
            if k < tiers:
                right.append((x + wk * 0.18, yk - h * 0.03))
        trunk = [(x + w * 0.05, base), (x - w * 0.05, base)]
        left = [(2 * x - px_, py) for px_, py in reversed(right)]
        return [(x, base - h)] + right + trunk + left

    def pines(self, ridge, color, spacing, hmin, hmax, wscale=0.34, alpha=1.0, sink=0.01):
        img, d = self.layer()
        x = -self.u(0.03)
        while x < self.W + self.u(0.03):
            xi = int(np.clip(x, 0, self.W - 1))
            base = ridge[xi] + self.u(sink)
            h = self.geo.uniform(hmin, hmax)
            d.polygon(self.pine_points(x, base, h, h * wscale), fill=255)
            x += self.geo.uniform(spacing * 0.45, spacing * 1.35)
        m = self.arr(img)
        self.paint(np.maximum(m, self.below(ridge + self.u(sink))), color, alpha)
        return m

    def cloud(self, cx, cy, size, color, alpha=0.9, shade=None, puffs=6, rng=None):
        rng = rng or self.geo
        img, d = self.layer()
        w, h = size, size * 0.26
        d.ellipse([cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2], fill=255)
        for _ in range(puffs):
            r = size * rng.uniform(0.11, 0.23)
            px_ = cx + rng.uniform(-0.33, 0.33) * size
            py = cy - h * 0.15 - rng.uniform(0, 0.12) * size
            d.ellipse([px_ - r, py - r, px_ + r, py + r], fill=255)
        m = self.arr(img, blur=size * 0.035)
        if shade is not None:
            self.paint(m, shade, alpha)
            hi = np.roll(m, -int(size * 0.05), axis=0) * m
            self.paint(hi, color, alpha)
        else:
            self.paint(m, color, alpha)

    def stars(self, n, y0=0.0, y1=0.65, bright=1.0, big=6, color="#ffffff", maxr=1.2):
        n = int(n * self.area)
        img, d = self.layer()
        for _ in range(n):
            x = self.fx.random() * self.W
            y = (y0 + (y1 - y0) * self.fx.random() ** 1.4) * self.H
            r = SS * (0.35 + maxr * self.fx.random() ** 5)
            b = int(255 * min(1.0, (0.25 + 0.75 * self.fx.random() ** 2) * bright))
            d.ellipse([x - r, y - r, x + r, y + r], fill=b)
        self.screen(self.arr(img), color)
        for _ in range(int(big * max(1.0, self.area))):
            x = self.fx.random() * self.W
            y = (y0 + (y1 - y0) * self.fx.random() ** 1.6) * self.H
            self.sparkle(x, y, self.u(self.fx.uniform(0.006, 0.012)), color, 0.8 * bright)

    def moon(self, cx, cy, r, color="#fff3da", halo="#a9bcff", crescent=0.0, halo_strength=0.5):
        self.glow(cx, cy, r * 4.0, halo, 0.22 * halo_strength * 2)
        self.glow(cx, cy, r * 1.7, halo, 0.30 * halo_strength * 2)
        img, d = self.layer()
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
        m = self.arr(img)
        if crescent:
            img2, d2 = self.layer()
            off = r * crescent
            d2.ellipse([cx - r + off, cy - r - off * 0.35, cx + r + off, cy + r - off * 0.35], fill=255)
            m = m * (1 - self.arr(img2, blur=SS * 0.8))
        self.paint(m, color)
        if not crescent:
            # Hafif kraterler
            img3, d3 = self.layer()
            for _ in range(6):
                a, rr = self.geo.uniform(0, 2 * math.pi), self.geo.uniform(0.0, 0.6) * r
                cr = r * self.geo.uniform(0.08, 0.22)
                x, y = cx + math.cos(a) * rr, cy + math.sin(a) * rr
                d3.ellipse([x - cr, y - cr, x + cr, y + cr], fill=255)
            self.paint(self.arr(img3, blur=r * 0.08) * m, "#d9cdb6", 0.35)

    def sun(self, cx, cy, r, color="#fffaf0", halo="#ffd79a", strength=1.0):
        self.glow(cx, cy, r * 7, halo, 0.35 * strength)
        self.glow(cx, cy, r * 2.6, halo, 0.55 * strength)
        img, d = self.layer()
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
        self.paint(self.arr(img, blur=r * 0.06), color)

    def reflect(self, yw, tint, strength=0.4, darken=0.25):
        """Su çizgisinin üstündeki görüntüyü aşağıya aynalar (dikey bulanık)."""
        yw = int(yw)
        hh = self.H - yw
        top = max(0, yw - hh)
        src = self.px[top:yw][::-1].copy()
        if src.shape[0] < hh:
            src = np.concatenate([src, np.repeat(src[-1:], hh - src.shape[0], axis=0)], 0)
        im = Image.fromarray((np.clip(src, 0, 1) * 255).astype(np.uint8))
        im = im.resize((self.W, max(1, hh // 6)), Image.BILINEAR).resize((self.W, hh), Image.BICUBIC)
        im = im.filter(ImageFilter.GaussianBlur(SS * 1.5))
        r = np.asarray(im, np.float32) / 255.0
        t = np.linspace(0, 1, hh, dtype=np.float32)[:, None, None]
        tint = rgb(tint) if isinstance(tint, str) else tint
        out = r * (1 - strength) + tint * strength
        out *= 1 - darken * t
        self.px[yw:] = out

    def ripples(self, y0, y1, n, color, alpha, length=(0.02, 0.12), thick=1.0):
        img, d = self.layer()
        for _ in range(int(n * self.area)):
            t = self.fx.random() ** 0.8
            y = y0 + (y1 - y0) * t
            L = self.u(self.fx.uniform(*length)) * (0.3 + t)
            x = self.fx.random() * self.W
            w = max(1, int(SS * thick * (0.6 + t)))
            d.line([(x - L / 2, y), (x + L / 2, y)], fill=int(255 * self.fx.uniform(0.35, 1)), width=w)
        self.paint(self.arr(img, blur=SS * 0.5), color, alpha)

    def light_path(self, cx, y0, y1, color, spread=0.035, n=700, strength=1.0):
        """Ay ya da güneşin sudaki parıltı yolu."""
        img, d = self.layer()
        for _ in range(int(n * self.area)):
            t = self.fx.random() ** 0.85
            y = y0 + (y1 - y0) * t
            w = self.u(spread) * (0.25 + 2.4 * t)
            x = cx + self.fx.gauss(0, 1) * w
            L = self.u(self.fx.uniform(0.004, 0.028)) * (0.5 + 1.6 * t)
            th = max(1, int(SS * (0.5 + 1.3 * t)))
            b = int(255 * self.fx.uniform(0.35, 1.0) * (1 - 0.45 * t))
            d.line([(x - L / 2, y), (x + L / 2, y)], fill=b, width=th)
        self.screen(self.arr(img, blur=SS * 0.6), color, strength)

    # Çıktı
    def image(self, size, grain=0.7):
        arr = np.clip(self.px, 0, 1)
        im = Image.fromarray((arr * 255 + 0.5).astype(np.uint8))
        im = im.resize(size, Image.LANCZOS)
        if grain:
            a = np.asarray(im, np.float32)
            a += self.nfx.normal(0, grain, a.shape[:2]).astype(np.float32)[..., None]
            im = Image.fromarray(np.clip(a + 0.5, 0, 255).astype(np.uint8))
        return im


# ---------------------------------------------------------------------------
# Temalar
# ---------------------------------------------------------------------------

THEMES = {}


def theme(theme_id, family):
    def deco(fn):
        THEMES[theme_id] = (family, fn)
        return fn
    return deco


# ---- Manzara ---------------------------------------------------------------

@theme("lake", "nature")
def lake(c):
    n = c.night
    hz = c.y(c.pick(0.60, 0.64))
    if n:
        c.fill(c.vcolor([(0, "#040817"), (0.55, "#0f1d45"), (1, "#2a3f72")], 0, hz))
        c.stars(1400, 0, 0.55, big=7)
        c.moon(c.x(0.76), c.y(c.pick(0.17, 0.13)), c.u(0.045), halo="#8fa7ff")
    else:
        c.fill(c.vcolor([(0, "#2c6cc2"), (0.55, "#7db6e6"), (1, "#dcf0f9")], 0, hz))
        c.sun(c.x(0.8), c.y(c.pick(0.15, 0.11)), c.u(0.035), halo="#fff0c4", strength=0.9)
        for cx, cy, s in [(0.2, 0.17, 0.30), (0.52, 0.10, 0.22), (0.9, 0.30, 0.26), (0.36, 0.30, 0.16)]:
            c.cloud(c.x(cx), c.y(cy) * c.pick(1, 0.8), c.u(s), "#ffffff", 0.9, shade="#d6e6f5")

    far = c.ridge(hz - c.u(0.07), c.u(0.23), freq=2.3, sharp=0.75)
    mid = c.ridge(hz - c.u(0.02), c.u(0.13), freq=3.6, sharp=0.55)
    near = c.ridge(hz + c.u(0.004), c.u(0.045), freq=6, sharp=0.15)

    if n:
        c.mountain(far, [(0, "#33467a"), (1, "#22305a")])
        c.snowcap(far, c.u(0.06), "#9fb3dc", thresh=0.42, shade="#6f84b5")
        c.haze(far.min() + c.u(0.12), hz, "#24386a", 0.35)
        c.mountain(mid, [(0, "#1f2d55"), (1, "#16213f")])
        c.snowcap(mid, c.u(0.03), "#7c90c2", thresh=0.6, shade="#56699a")
        c.haze(mid.min() + c.u(0.08), hz, "#1a2a55", 0.3)
        c.pines(near, "#0b1428", c.u(0.012), c.u(0.035), c.u(0.075))
        c.reflect(hz, "#0b1838", 0.45, 0.35)
        c.light_path(c.x(0.76), hz + c.u(0.004), c.H, "#fff1cf", spread=0.02, n=900, strength=0.9)
        c.ripples(hz, c.H, 260, "#9fb3e6", 0.18)
    else:
        c.mountain(far, [(0, "#a7bfdc"), (1, "#8aa6c8")])
        c.snowcap(far, c.u(0.06), "#f6f9fc", thresh=0.42, shade="#c9d8ea")
        c.haze(far.min() + c.u(0.12), hz, "#d8eaf6", 0.4)
        c.mountain(mid, [(0, "#6f93b5"), (1, "#557a9c")])
        c.snowcap(mid, c.u(0.03), "#eef4fa", thresh=0.6, shade="#bcd0e4")
        c.haze(mid.min() + c.u(0.08), hz, "#cfe3f1", 0.28)
        c.pines(near, "#24463d", c.u(0.012), c.u(0.035), c.u(0.075))
        c.reflect(hz, "#3f7fb8", 0.32, 0.25)
        c.light_path(c.x(0.8), hz + c.u(0.004), c.H, "#fff6dc", spread=0.025, n=500, strength=0.55)
        c.ripples(hz, c.H, 320, "#ffffff", 0.22)
    # Kıyıdaki ince parıltı
    img, d = c.layer()
    d.line([(0, hz), (c.W, hz)], fill=255, width=max(1, int(SS * 1.2)))
    c.screen(c.arr(img, blur=SS), "#ffffff", 0.25 if not n else 0.12)


@theme("seaside", "nature")
def seaside(c):
    n = c.night
    hz = c.y(c.pick(0.53, 0.58))
    shore = c.y(c.pick(0.80, 0.83))
    if n:
        c.fill(c.vcolor([(0, "#03081a"), (0.6, "#0c1b42"), (1, "#22386a")], 0, hz))
        c.stars(1300, 0, 0.5, big=6)
        c.moon(c.x(0.68), c.y(c.pick(0.2, 0.16)), c.u(0.05), halo="#94acff")
    else:
        c.fill(c.vcolor([(0, "#1f7fd6"), (0.6, "#7cc7f2"), (1, "#e6f7fd")], 0, hz))
        c.sun(c.x(0.25), c.y(c.pick(0.2, 0.15)), c.u(0.045), halo="#fff2c9")
        for cx, cy, s in [(0.62, 0.16, 0.28), (0.9, 0.28, 0.2), (0.1, 0.36, 0.18)]:
            c.cloud(c.x(cx), c.y(cy) * c.pick(1, 0.85), c.u(s), "#ffffff", 0.92, shade="#dceaf6")

    # Uzaktaki ada
    island = c.ridge(hz + c.u(0.002), c.u(0.07), freq=2.5, sharp=0.2)
    xs = np.arange(c.W)
    mask_x = (xs > c.x(0.58)) & (xs < c.x(1.02))
    edge = np.clip(np.minimum(xs - c.x(0.58), c.x(1.02) - xs) / c.u(0.12), 0, 1)
    island = np.where(mask_x, hz - (hz - island) * edge, c.H + 1)
    c.mountain(island, [(0, "#16294f" if n else "#5d8fb0"), (1, "#0f1d3a" if n else "#4b7a99")])

    # Deniz
    sea = c.vcolor([(0, "#0b1a3d" if n else "#1667a6"), (0.45, "#10295a" if n else "#1d93c2"),
                    (1, "#1a3d6b" if n else "#4fd2cf")], hz, shore)
    c.paint(c.band(hz, hz + 1), sea)
    if n:
        c.light_path(c.x(0.68), hz + c.u(0.003), shore, "#fff0cc", spread=0.025, n=1100)
        c.ripples(hz, shore, 300, "#7f9bd6", 0.2, length=(0.01, 0.07))
    else:
        c.light_path(c.x(0.25), hz + c.u(0.003), shore, "#ffffff", spread=0.03, n=700, strength=0.8)
        c.ripples(hz, shore, 420, "#ffffff", 0.35, length=(0.01, 0.08))
        # Yelkenli
        bx, by, s = c.x(0.42), hz + c.u(0.03), c.u(0.05)
        img, d = c.layer()
        d.polygon([(bx, by - s * 1.2), (bx + s * 0.55, by - s * 0.05), (bx, by - s * 0.05)], fill=255)
        d.polygon([(bx - s * 0.06, by - s * 1.0), (bx - s * 0.06, by - s * 0.08), (bx - s * 0.45, by - s * 0.08)], fill=255)
        c.paint(c.arr(img), "#ffffff")
        img, d = c.layer()
        d.polygon([(bx - s * 0.55, by), (bx + s * 0.62, by), (bx + s * 0.45, by + s * 0.16), (bx - s * 0.4, by + s * 0.16)], fill=255)
        c.paint(c.arr(img), "#24425e")

    # Kıyı çizgisi: dalgalı
    wave = shore + c.u(0.018) * np.sin(np.arange(c.W) / c.u(0.09) + 1.3) + c.u(0.012) * (c.fbm1(9, 3) - 0.5)
    sand = c.vcolor([(0, "#262a46" if n else "#f3dcae"), (1, "#16182b" if n else "#e3bf86")], shore, c.H)
    wet = c.below(wave) * (1 - c.below(wave + c.u(0.03)))
    c.paint(c.below(wave), sand)
    c.paint(wet, "#1d2038" if n else "#d4b585", 0.75)
    foam = c.below(wave - c.u(0.004)) * (1 - c.below(wave + c.u(0.004)))
    c.paint(c.arr(Image.fromarray((foam * 255).astype(np.uint8)), SS * 1.2), "#8fa3d8" if n else "#ffffff", 0.55 if n else 0.95)
    lace = c.fbm2(14, 3, rng=c.nfx)
    zone = c.below(wave - c.u(0.04)) * (1 - c.below(wave - c.u(0.004)))
    c.paint(zone * np.clip((lace - 0.55) * 6, 0, 1), "#7f95cc" if n else "#ffffff", 0.35 if n else 0.6)


@theme("cappadocia", "nature")
def cappadocia(c):
    n = c.night
    hz = c.y(c.pick(0.70, 0.74))
    if n:
        c.fill(c.vcolor([(0, "#050821"), (0.55, "#1a2156"), (1, "#4a3b73")], 0, hz))
        c.stars(1200, 0, 0.6, big=6)
        c.moon(c.x(0.82), c.y(c.pick(0.12, 0.09)), c.u(0.035), crescent=0.45, halo="#b2a8ff")
    else:
        c.fill(c.vcolor([(0, "#86ade0"), (0.45, "#f1c4b8"), (0.8, "#fbd7a5"), (1, "#fde8c4")], 0, hz))
        c.sun(c.x(0.24), hz - c.u(0.04), c.u(0.06), color="#fff4dc", halo="#ffc98a", strength=1.1)

    # Uzak düzlükler (mesa)
    far = c.ridge(hz - c.u(0.02), c.u(0.09), freq=2.2, sharp=0.1)
    far = np.maximum(far, far.min() + c.u(0.03))
    c.mountain(far, [(0, "#3a2f5e" if n else "#e2b29b"), (1, "#2c244a" if n else "#d39e86")])
    c.haze(far.min(), hz, "#3d3366" if n else "#f6d2b2", 0.35)

    # Peri bacaları: arkada puslu bir sıra, önde büyük sıra
    windows = []

    def chimney(x, h, w, base_y, lit, shade, cap, alpha=1.0, wins=True, capped=True):
        top = base_y - h
        pts = []
        for i in range(25):
            t = i / 24
            half = w * (0.18 + 0.82 * t ** 1.6) / 2
            pts.append((x + half, top + h * t))
        img, d = c.layer()
        d.polygon(pts + [(2 * x - px_, py) for px_, py in reversed(pts)], fill=255)
        c.paint(c.arr(img), shade, alpha)
        img, d = c.layer()
        d.polygon([(x, top)] + [(2 * x - px_, py) for px_, py in pts] + [(x, base_y)], fill=255)
        c.paint(c.arr(img), lit, alpha)
        if capped:
            img, d = c.layer()
            cw = w * 0.32
            d.ellipse([x - cw, top - cw * 0.55, x + cw, top + cw * 0.25], fill=255)
            c.paint(c.arr(img), cap, alpha)
        if wins:
            for _ in range(c.geo.randint(1, 3)):
                windows.append((x + c.geo.uniform(-0.18, 0.18) * w, top + h * c.geo.uniform(0.35, 0.8), w * 0.07))

    back_y = hz + c.u(0.005)
    for i in range(11):
        x0 = (i + c.geo.uniform(-0.3, 0.3)) / 10
        chimney(c.x(x0), c.u(c.geo.uniform(0.06, 0.12)), c.u(c.geo.uniform(0.035, 0.055)), back_y,
                "#33294f" if n else "#ecc0a0", "#2a2244" if n else "#d9a684", "#221b38" if n else "#a87a62",
                alpha=0.9, wins=False, capped=c.geo.random() < 0.6)
    c.haze(back_y - c.u(0.12), back_y, "#3d3366" if n else "#f6d2b2", 0.3)
    lit = "#3b3058" if n else "#f0c79d"
    shade = "#271f40" if n else "#c58c63"
    cap = "#191428" if n else "#7a5640"
    plan = [(0.06, 0.20, 0.085), (0.16, 0.13, 0.07), (0.30, 0.24, 0.10), (0.44, 0.15, 0.075),
            (0.56, 0.28, 0.11), (0.70, 0.17, 0.08), (0.83, 0.25, 0.10), (0.96, 0.18, 0.08)]
    base_y = hz + c.u(0.04)
    for x0, hgt, wid in plan:
        chimney(c.x(x0), c.u(hgt), c.u(wid), base_y, lit, shade, cap, capped=c.geo.random() < 0.7)
    ground = c.ridge(base_y + c.u(0.01), c.u(0.03), freq=4, sharp=0.1)
    c.mountain(ground, [(0, "#1f1830" if n else "#b97b50"), (1, "#120e1d" if n else "#8a5636")])
    tex = c.fbm2(30, 3, rng=c.nfx)
    c.paint(c.below(ground) * np.clip((tex - 0.5) * 3, 0, 1), "#0b0814" if n else "#7a4a2c", 0.35)
    img, d = c.layer()
    for _ in range(int(90 * c.area)):
        bx = c.geo.uniform(0, c.W)
        by = ground[int(np.clip(bx, 0, c.W - 1))] + c.u(c.geo.uniform(0.005, 0.25))
        br = c.u(c.geo.uniform(0.006, 0.016))
        d.ellipse([bx - br * 1.4, by - br, bx + br * 1.4, by + br * 0.4], fill=255)
    c.paint(c.arr(img, SS * 0.5) * c.below(ground), "#0f1a12" if n else "#6f7a3c", 0.85)
    if n:
        for wx, wy, s in windows:
            img, d = c.layer()
            d.rounded_rectangle([wx - s, wy - s * 1.3, wx + s, wy + s], radius=s * 0.9, fill=255)
            c.paint(c.arr(img), "#ffc874")
            c.glow(wx, wy, s * 2.2, "#ffb04a", 0.5)
    else:
        for wx, wy, s in windows:
            img, d = c.layer()
            d.rounded_rectangle([wx - s, wy - s * 1.3, wx + s, wy + s], radius=s * 0.9, fill=255)
            c.paint(c.arr(img), "#6e4a35", 0.8)

    # Balonlar
    palettes = [("#e8453c", "#ffd04a"), ("#2a9d8f", "#f4f1de"), ("#f4a261", "#6d4c9f"),
                ("#3d6fd1", "#ffd166"), ("#ef6f9a", "#fff1f5"), ("#57b06a", "#ffe08a"), ("#9b5de5", "#00bbf9")]
    balloons = [(0.62, 0.20, 0.075), (0.33, 0.12, 0.05), (0.84, 0.36, 0.055), (0.15, 0.33, 0.04),
                (0.50, 0.40, 0.03), (0.73, 0.08, 0.035), (0.92, 0.18, 0.025), (0.24, 0.48, 0.022)]
    for i, (bx0, by0, r0) in enumerate(balloons):
        bx, by, r = c.x(bx0), c.y(by0 * c.pick(1, 0.85)), c.u(r0)
        a, b = palettes[i % len(palettes)]
        depth = 1 - r0 / 0.075
        sky_col = rgb("#2c2a5c") if n else rgb("#f6d3bd")
        ca = mix(a, sky_col, 0.45 * depth + (0.55 if n else 0))
        cb = mix(b, sky_col, 0.45 * depth + (0.55 if n else 0))
        pts = []
        for k in range(40):
            ang = math.pi * (1 + k / 39)       # üst yarım daire
            pts.append((bx + math.cos(ang) * r, by + math.sin(ang) * r))
        pts += [(bx + r * 0.98, by + r * 0.15), (bx + r * 0.55, by + r * 0.95), (bx + r * 0.22, by + r * 1.22),
                (bx - r * 0.22, by + r * 1.22), (bx - r * 0.55, by + r * 0.95), (bx - r * 0.98, by + r * 0.15)]
        img, d = c.layer()
        d.polygon(pts, fill=255)
        env = c.arr(img)
        stripes = ((np.floor((c.xs - bx) / (r * 0.36)) % 2) == 0).astype(np.float32)
        col = np.where(stripes[..., None] > 0, ca, cb)
        c.paint(env, col)
        # küre gölgesi
        shade_m = np.clip(((c.xs - bx) / r) ** 2, 0, 1) * env
        c.paint(shade_m, "#1a1030" if n else "#5a2e2e", 0.35)
        if n:
            glow = np.exp(-(((c.xs - bx) / (r * 0.6)) ** 2 + ((c.ys - (by + r * 0.95)) / (r * 0.7)) ** 2)) * env
            c.screen(glow, "#ff9a3c", 0.85)
        # sepet ve ipler
        img, d = c.layer()
        bw, bt = r * 0.16, by + r * 1.42
        d.line([(bx - r * 0.2, by + r * 1.2), (bx - bw, bt)], fill=255, width=max(1, int(r * 0.03)))
        d.line([(bx + r * 0.2, by + r * 1.2), (bx + bw, bt)], fill=255, width=max(1, int(r * 0.03)))
        d.rectangle([bx - bw, bt, bx + bw, bt + r * 0.22], fill=255)
        c.paint(c.arr(img), "#1b1424" if n else "#6b4630")
        if n:
            c.glow(bx, by + r * 1.25, r * 0.25, "#ffcf6b", 0.9)


@theme("bosphorus", "night")
def bosphorus(c):
    n = c.night
    hz = c.y(c.pick(0.64, 0.68))
    if n:
        c.fill(c.vcolor([(0, "#040819"), (0.6, "#131d46"), (1, "#30305f")], 0, hz))
        c.stars(900, 0, 0.5, big=5)
        c.moon(c.x(0.16), c.y(c.pick(0.16, 0.12)), c.u(0.04), halo="#9aa9ff")
    else:
        c.fill(c.vcolor([(0, "#5579cf"), (0.45, "#e59da1"), (0.8, "#f7bd86"), (1, "#ffd79c")], 0, hz))
        c.sun(c.x(0.64), hz - c.u(0.13), c.u(0.05), color="#fff6e0", halo="#ffbf75", strength=1.2)
        img, d = c.layer()
        for gx, gy, s in [(0.22, 0.18, 0.02), (0.27, 0.22, 0.014), (0.8, 0.12, 0.018), (0.34, 0.15, 0.012)]:
            x, y, s = c.x(gx), c.y(gy), c.u(s)
            d.line([(x - s, y - s * 0.4), (x, y), (x + s, y - s * 0.4)], fill=255, width=max(1, int(SS * 1.6)), joint="curve")
        c.paint(c.arr(img), "#4a3050", 0.85)

    # Uzak tepeler (Asya yakası)
    far = c.ridge(hz - c.u(0.01), c.u(0.05), freq=2.5, sharp=0.1)
    c.mountain(far, [(0, "#232552" if n else "#b98aa0"), (1, "#1c1d44" if n else "#a87c94")])
    c.haze(far.min(), hz, "#262a58" if n else "#f2b7a3", 0.4)

    sil = "#080a18" if n else "#3a2b4b"
    img, d = c.layer()
    lights = []
    land_top = hz - c.u(0.035)
    # Avrupa yakası: alçak tepe
    hill = [(0, hz)] + [(c.x(t / 40 * 0.62), land_top - c.u(0.025) * math.sin(math.pi * t / 40) - c.u(0.012) * math.sin(t * 0.9))
                        for t in range(41)] + [(c.x(0.62), hz)]
    d.polygon(hill, fill=255)
    # Binalar
    xg = 0.0
    while xg < 0.6:
        bw = c.geo.uniform(0.012, 0.03)
        bh = c.geo.uniform(0.01, 0.05)
        x0, x1 = c.x(xg), c.x(xg + bw)
        yb = land_top - c.u(0.018) * math.sin(math.pi * (xg + bw / 2) / 0.62)
        d.rectangle([x0, yb - c.u(bh), x1, hz], fill=255)
        for _ in range(int(bh * 140)):
            lights.append((c.geo.uniform(x0, x1), c.geo.uniform(yb - c.u(bh) + c.u(0.004), hz - c.u(0.004))))
        xg += bw + c.geo.uniform(0.0, 0.01)
    # Cami
    mx, mb = c.x(0.25), land_top - c.u(0.03)
    R = c.u(0.075)
    d.rectangle([mx - R * 1.3, mb - R * 0.25, mx + R * 1.3, hz], fill=255)
    d.pieslice([mx - R, mb - R * 1.0, mx + R, mb + R * 0.9], 180, 360, fill=255)
    d.rectangle([mx - R * 0.08, mb - R * 1.18, mx + R * 0.08, mb - R * 0.9], fill=255)
    for side in (-1, 1):
        for k, rr in enumerate((0.45, 0.3)):
            sx = mx + side * R * (0.95 + k * 0.55)
            sr = R * rr
            d.pieslice([sx - sr, mb - sr * 0.6 - R * 0.05, sx + sr, mb + sr * 1.1], 180, 360, fill=255)
        for k, off in enumerate((1.6, 2.15)):
            tx = mx + side * R * off
            th = R * (2.6 - k * 0.25)
            tw = R * 0.07
            d.rectangle([tx - tw, mb - th, tx + tw, hz], fill=255)
            d.polygon([(tx - tw * 1.2, mb - th), (tx + tw * 1.2, mb - th), (tx, mb - th - R * 0.45)], fill=255)
            d.rectangle([tx - tw * 1.7, mb - th * 0.72, tx + tw * 1.7, mb - th * 0.68], fill=255)
            lights.append((tx, mb - th * 0.7))
    # Kule
    gx, gb = c.x(0.48), land_top - c.u(0.012)
    gw, gh = c.u(0.022), c.u(0.14)
    d.rectangle([gx - gw, gb - gh, gx + gw, hz], fill=255)
    d.polygon([(gx - gw * 1.25, gb - gh), (gx + gw * 1.25, gb - gh), (gx, gb - gh - c.u(0.065))], fill=255)
    d.rectangle([gx - gw * 1.3, gb - gh * 0.86, gx + gw * 1.3, gb - gh * 0.8], fill=255)
    lights += [(gx + c.geo.uniform(-gw, gw) * 0.6, gb - gh * c.geo.uniform(0.3, 0.75)) for _ in range(6)]
    # Asya yakası kıyısı
    d.polygon([(c.x(0.82), hz), (c.x(0.9), hz - c.u(0.025)), (c.x(1.0), hz - c.u(0.035)), (c.x(1.0), hz)], fill=255)
    for k in range(10):
        x0 = c.x(0.86 + k * 0.015)
        bh = c.u(c.geo.uniform(0.01, 0.03))
        d.rectangle([x0, hz - c.u(0.02) - bh, x0 + c.u(0.011), hz], fill=255)
        lights.append((x0 + c.u(0.005), hz - c.u(0.02) - bh * 0.5))
    sil_m = c.arr(img)
    if n:
        c.glow(mx, mb - R * 0.4, R * 1.6, "#ffcf87", 0.35)
    c.paint(sil_m, sil)

    # Köprü
    img, d = c.layer()
    deck = hz - c.u(0.045)
    t1, t2 = c.x(0.66), c.x(0.93)
    top_y = deck - c.u(0.13)
    d.rectangle([c.x(0.56), deck, c.x(1.02), deck + c.u(0.006)], fill=255)
    for tx in (t1, t2):
        d.rectangle([tx - c.u(0.005), top_y, tx + c.u(0.005), hz], fill=255)
    cable = []
    for k in range(41):
        t = k / 40
        x = t1 + (t2 - t1) * t
        cable.append((x, top_y + (deck - top_y - c.u(0.01)) * (1 - (2 * t - 1) ** 2)))
    w = max(1, int(SS * 1.5))
    d.line(cable, fill=255, width=w)
    d.line([(t1, top_y), (c.x(0.56), deck)], fill=255, width=w)
    d.line([(t2, top_y), (c.x(1.02), deck - c.u(0.01))], fill=255, width=w)
    for x, y in cable[2:-2:2]:
        d.line([(x, y), (x, deck)], fill=255, width=max(1, int(SS * 0.6)))
    bridge = c.arr(img)
    c.paint(bridge, sil)
    if n:
        c.screen(c.arr(Image.fromarray((bridge * 255).astype(np.uint8)), SS * 3), "#8f7dff", 0.9)
        img, d = c.layer()
        for x, y in cable[::2]:
            d.ellipse([x - SS * 1.5, y - SS * 1.5, x + SS * 1.5, y + SS * 1.5], fill=255)
        c.screen(c.arr(img, SS), "#c9b8ff", 1.0)
        img, d = c.layer()
        for lx, ly in lights:
            s = SS * c.fx.uniform(0.8, 1.6)
            d.rectangle([lx - s, ly - s, lx + s, ly + s], fill=int(255 * c.fx.uniform(0.5, 1)))
        c.screen(c.arr(img, SS * 0.5), "#ffd07a", 1.0)
        c.screen(c.arr(img, SS * 4), "#ffb347", 0.6)

    # Su ve yansımalar
    c.reflect(hz, "#0a0f27" if n else "#5d6aa3", 0.45 if n else 0.35, 0.3)
    if n:
        img, d = c.layer()
        for lx, ly in lights[::2]:
            L = c.u(c.fx.uniform(0.02, 0.08))
            for k in range(6):
                yy = hz + c.u(0.004) + k * L / 6
                d.line([(lx - SS * 2, yy), (lx + SS * 2, yy)], fill=int(200 * (1 - k / 6)), width=SS)
        c.screen(c.arr(img, SS * 0.8), "#ffc66b", 0.9)
        c.light_path(c.x(0.16), hz + c.u(0.004), c.H, "#e8e4ff", spread=0.02, n=500, strength=0.7)
    else:
        c.light_path(c.x(0.64), hz + c.u(0.004), c.H, "#ffe2a8", spread=0.035, n=900, strength=0.9)
    c.ripples(hz, c.H, 300, "#ffffff" if not n else "#8c9be0", 0.18)


@theme("northern", "night")
def northern(c):
    n = c.night
    hz = c.y(c.pick(0.70, 0.74))
    if n:
        c.fill(c.vcolor([(0, "#01030b"), (0.55, "#041427"), (1, "#0b2a3b")], 0, hz))
        c.stars(1300, 0, 0.62, big=6)
        for k, (base, amp, cols) in enumerate([(0.36, 0.08, ("#3dffb0", "#8b5cff")),
                                              (0.27, 0.06, ("#1de9b6", "#5ab0ff"))]):
            xsn = np.arange(c.W, dtype=np.float32) / c.W
            curve = c.y(base * c.pick(1, 0.85)) + c.u(amp) * np.sin(xsn * 5.5 + k * 2.1) + c.u(0.05) * (c.fbm1(3, 3) - 0.5)
            rays = c.fbm1(60, 3, rng=c.ngeo)
            env = np.clip(c.fbm1(2.5, 3, rng=c.ngeo) * 1.8 - 0.35, 0, 1)
            dist = (curve[None, :] - c.ys) / c.u(0.28)
            m = np.where(dist > 0, np.exp(-dist * 2.6), np.exp(dist * 18)) * (0.35 + 0.95 * rays[None, :]) * env[None, :]
            col = mix(cols[0], cols[1], np.clip(dist, 0, 1)[..., None])
            m = c.arr(Image.fromarray((np.clip(m, 0, 1) * 255).astype(np.uint8)), SS * 2)
            c.px = 1 - (1 - c.px) * (1 - np.clip(m[..., None] * col * 0.95, 0, 1))
    else:
        c.fill(c.vcolor([(0, "#5d97d6"), (0.6, "#b7d6ef"), (1, "#eef6fc")], 0, hz))
        c.sun(c.x(0.78), c.y(c.pick(0.3, 0.26)), c.u(0.04), color="#fffdf6", halo="#fff1d6", strength=0.8)
        for cx, cy, s in [(0.25, 0.14, 0.32), (0.6, 0.22, 0.2)]:
            c.cloud(c.x(cx), c.y(cy), c.u(s), "#ffffff", 0.75, shade="#dde9f4")

    far = c.ridge(hz - c.u(0.05), c.u(0.2), freq=2.4, sharp=0.7)
    if n:
        c.mountain(far, [(0, "#16283f"), (1, "#0d1a2b")])
        c.snowcap(far, c.u(0.08), "#7f9abb", thresh=0.25, shade="#4f6a8c")
    else:
        c.mountain(far, [(0, "#b7c9de"), (1, "#9db3cc")])
        c.snowcap(far, c.u(0.08), "#f7fafd", thresh=0.25, shade="#d3e0ee")
    c.haze(far.min() + c.u(0.1), hz, "#0d2436" if n else "#e8f1f9", 0.35)
    snow = c.vcolor([(0, "#2b4258" if n else "#f6f9fc"), (1, "#18283a" if n else "#d8e5f1")], hz, c.H)
    ground = c.ridge(hz + c.u(0.01), c.u(0.03), freq=3, sharp=0.0)
    c.paint(c.below(ground), snow)
    trees = c.ridge(hz + c.u(0.02), c.u(0.03), freq=5, sharp=0.2)
    img, d = c.layer()
    x = -c.u(0.03)
    while x < c.W + c.u(0.03):
        xi = int(np.clip(x, 0, c.W - 1))
        h = c.geo.uniform(c.u(0.04), c.u(0.1))
        d.polygon(c.pine_points(x, trees[xi], h, h * 0.36), fill=255)
        x += c.geo.uniform(c.u(0.006), c.u(0.03))
    tm = c.arr(img)
    c.paint(tm, "#03100f" if n else "#2c4a40")
    # kar tümsekleri: üst kenarı parlak, altına doğru gölgelenen dalgalı bantlar
    for k in range(4):
        yb = hz + c.u(0.06) + k * c.u(c.pick(0.075, 0.12))
        dr = c.ridge(yb, c.u(0.02 + 0.012 * k), freq=1.6 + k * 0.7, sharp=0.0)
        m = c.below(dr)
        top_c, bot_c = ("#36506b", "#1b2d42") if n else ("#ffffff", "#d3e1ee")
        c.paint(m, c.vcolor([(0, top_c), (1, bot_c)], float(dr.min()), float(dr.max()) + c.u(0.1)))
        c.screen(m * (1 - c.below(dr + c.u(0.005))), "#ffffff", 0.12 if n else 0.5)
    if not n:
        # dallardaki kar
        snowy = tm * np.clip((c.fbm2(40, 2, rng=c.nfx) - 0.52) * 5, 0, 1)
        c.paint(snowy, "#f2f7fb", 0.8)
    else:
        c.paint(c.band(hz, c.H) * c.below(ground), "#1de9b6", 0.06)
    sparkle = (c.nfx.random((c.H, c.W)) > 0.9993).astype(np.float32) * c.below(ground + c.u(0.02))
    c.screen(c.arr(Image.fromarray((sparkle * 255).astype(np.uint8)), SS * 0.7), "#ffffff", 0.9)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def dune(c, base, amp, freq, lit_stops, shadow, phase):
    """Kumul: aydınlık gövde; tepeden sola-aşağı inen keskin sırt çizgisinin solu gölgede (ışık sağdan)."""
    xsn = np.arange(c.W, dtype=np.float32) / c.W
    th = xsn * 2 * math.pi * freq + phase
    wave = np.sin(th) + 0.3 * np.sin(2 * th + 0.8)
    wave = (wave - wave.min()) / (wave.max() - wave.min())
    r = base - amp * wave - c.u(0.012) * (c.fbm1(3, 2) - 0.5)
    body = c.below(r)
    c.paint(body, c.vcolor(lit_stops, float(r.min()), float(r.max()) + c.u(0.3)))
    k = max(3, int(c.u(0.03)))
    sm = np.convolve(np.pad(r, k, mode="edge"), np.ones(k) / k, mode="same")[k:-k]
    crests = [i for i in range(1, c.W - 1) if sm[i] <= sm[i - 1] and sm[i] < sm[i + 1]]
    valleys = [i for i in range(1, c.W - 1) if sm[i] >= sm[i - 1] and sm[i] > sm[i + 1]]
    half = c.W / freq / 2
    X, Y = c.xs, c.ys
    shade = np.zeros((c.H, c.W), np.float32)
    hi = np.zeros((c.H, c.W), np.float32)
    for p in crests:
        prev = [v for v in valleys if v < p]
        v = prev[-1] if prev else p - half
        rp = float(r[p])
        rv = float(r[int(max(v, 0))])
        xc = p - (Y - rp) * 1.15          # keskin sırt çizgisi
        xv = v - (Y - rv) * 0.35          # vadi çizgisi (yumuşak)
        t = (X - xv) / np.maximum(xc - xv, 1.0)
        a = smoothstep(0.0, 0.35, t) * (0.6 + 0.4 * np.clip(t, 0, 1))
        a = np.where((X <= xc) & (Y >= rp), a, 0.0)
        shade = np.maximum(shade, a)
        d = (X - xc) / c.u(0.012)
        hl = np.exp(-d * d) * (X > xc) * np.exp(-np.maximum(Y - rp, 0) / c.u(0.12)) * (Y >= rp)
        hi = np.maximum(hi, hl)
    c.paint(shade * body, shadow, 0.85)
    c.screen(hi * body, "#ffffff", 0.22)
    edge = body * (1 - c.below(r + c.u(0.004)))
    c.screen(edge, "#ffffff", 0.18)
    return r


@theme("desert", "nature")
def desert(c):
    n = c.night
    hz = c.y(c.pick(0.62, 0.66))
    if n:
        c.fill(c.vcolor([(0, "#020208"), (0.6, "#0a0a1f"), (1, "#211a3d")], 0, hz))
        # Samanyolu
        x0, y0, x1, y1 = c.x(0.05), c.y(0.62), c.x(0.95), c.y(0.0)
        dx, dy = x1 - x0, y1 - y0
        L = math.hypot(dx, dy)
        dist = ((c.xs - x0) * dy - (c.ys - y0) * dx) / L
        width = c.u(0.13)
        noise = c.fbm2(6, 5, rng=c.ngeo)
        band = np.exp(-(dist / width) ** 2) * (0.35 + 0.9 * noise)
        lane = np.exp(-((dist + c.u(0.012) * (noise - 0.5) * 4) / (width * 0.18)) ** 2)
        band = np.clip(band - lane * 0.55, 0, 1)
        col = mix("#b9a6ff", "#ffcfb8", np.clip(noise[..., None] * 1.4 - 0.2, 0, 1))
        c.screen(band, col, 0.55)
        dense = (c.nfx.random((c.H, c.W)) < band * 0.012).astype(np.float32)
        c.screen(c.arr(Image.fromarray((dense * 255).astype(np.uint8)), SS * 0.45), "#ffffff", 1.0)
        c.stars(1200, 0, 0.62, big=7)
        c.moon(c.x(0.84), c.y(c.pick(0.13, 0.1)), c.u(0.03), crescent=0.5, halo="#c8b8ff")
    else:
        c.fill(c.vcolor([(0, "#3a86d0"), (0.6, "#9acbea"), (1, "#f8dfb0")], 0, hz))
        c.sun(c.x(0.76), c.y(c.pick(0.17, 0.12)), c.u(0.05), color="#ffffff", halo="#fff1c0", strength=1.2)

    layers = [
        (hz - c.u(0.01), c.u(0.07), 1.7, ("#45417a", "#363266"), "#26234a") if n else
        (hz - c.u(0.01), c.u(0.07), 1.7, ("#f6d29c", "#e9b57f"), "#d39a66"),
        (hz + c.u(0.07), c.u(0.10), 1.25, ("#3d3a70", "#2d2a58"), "#1f1c3c") if n else
        (hz + c.u(0.07), c.u(0.10), 1.25, ("#f3c588", "#e2a46a"), "#c07b45"),
        (hz + c.u(0.19), c.u(0.13), 0.95, ("#38346a", "#26234b"), "#17152d") if n else
        (hz + c.u(0.19), c.u(0.13), 0.95, ("#f7c98a", "#e6a463"), "#b86f3b"),
    ]
    for base, amp, freq, (lit_top, lit_bottom), shadow in layers:
        dune(c, base, amp, freq, [(0, lit_top), (1, lit_bottom)], shadow, c.geo.uniform(0, 6))
    # rüzgar izleri
    img, d = c.layer()
    for k in range(int(60 * c.area)):
        y = c.geo.uniform(hz + c.u(0.22), c.H)
        x = c.geo.uniform(0, c.W)
        L = c.u(c.geo.uniform(0.05, 0.16))
        pts = [(x + L * t, y + c.u(0.006) * math.sin(t * 6)) for t in np.linspace(0, 1, 12)]
        d.line(pts, fill=255, width=max(1, int(SS * 1.2)))
    c.paint(c.arr(img, SS * 0.6), "#3d3a66" if n else "#ffe2b8", 0.35)


@theme("sakura", "nature")
def sakura(c):
    n = c.night
    hz = c.y(c.pick(0.70, 0.74))
    if n:
        c.fill(c.vcolor([(0, "#0a0b26"), (0.6, "#25214d"), (1, "#4e3b6a")], 0, hz))
        c.stars(800, 0, 0.5, big=4)
        c.moon(c.x(0.30), c.y(c.pick(0.22, 0.17)), c.u(0.09), color="#fff1e0", halo="#f1b8ff", halo_strength=0.6)
    else:
        c.fill(c.vcolor([(0, "#93c2ec"), (0.6, "#e6d6ef"), (1, "#ffe1ea")], 0, hz))
        c.glow(c.x(0.3), c.y(0.2), c.u(0.25), "#fff6ef", 0.6)

    # Koni biçimli dağ
    px_, peak = c.x(0.36), hz - c.u(0.36)
    pts = []
    for i in range(61):
        t = i / 60
        x = px_ + (t - 0.5) * c.u(1.3)
        k = abs(2 * t - 1)
        y = peak + (hz - peak) * (k ** 0.75)
        pts.append((x, min(y, hz)))
    pts[30] = (px_, peak)
    flat = c.u(0.035)
    pts = [(x if abs(x - px_) > flat else x, max(y, peak + c.u(0.008)) if abs(x - px_) < flat else y) for x, y in pts]
    img, d = c.layer()
    d.polygon(pts + [(pts[-1][0], c.H), (pts[0][0], c.H)], fill=255)
    m = c.arr(img)
    c.paint(m, c.vcolor([(0, "#2c2c55" if n else "#7f91bf"), (1, "#3a335f" if n else "#b4bfdc")], peak, hz))
    snow_line = peak + c.u(0.11)
    zig = snow_line + c.u(0.025) * np.sin(np.arange(c.W) / c.u(0.012)) * (0.6 + 0.4 * c.fbm1(20, 2))
    c.paint(m * (1 - c.below(zig)), "#a4a2d4" if n else "#ffffff")
    c.haze(peak + c.u(0.18), hz, "#4a3a6a" if n else "#f4dbe8", 0.45)
    hills = c.ridge(hz + c.u(0.01), c.u(0.05), freq=3, sharp=0.1)
    c.mountain(hills, [(0, "#2b2450" if n else "#c4a7c8"), (1, "#1c1838" if n else "#a98aae")])
    # uzak çiçekli ağaçlar
    img, d = c.layer()
    for _ in range(int(160 * c.area)):
        x = c.geo.uniform(0, c.W)
        y = hills[int(np.clip(x, 0, c.W - 1))] + c.u(c.geo.uniform(0.0, 0.06))
        r = c.u(c.geo.uniform(0.008, 0.02))
        d.ellipse([x - r, y - r, x + r, y + r * 0.8], fill=255)
    c.paint(c.arr(img, SS), "#b86e9a" if n else "#ffbfd3", 0.9)
    c.paint(c.band(hz + c.u(0.1), c.H), "#151230" if n else "#d79bb8", 0.35)

    # Dallar (sağ üst köşeden)
    branches = []

    def grow(x, y, ang, length, width, depth):
        if depth == 0 or length < c.u(0.01):
            return
        x2, y2 = x + math.cos(ang) * length, y + math.sin(ang) * length
        branches.append((x, y, x2, y2, width, depth))
        for _ in range(2 if c.geo.random() < 0.75 else 3):
            grow(x2, y2, ang + c.geo.uniform(-0.55, 0.55), length * c.geo.uniform(0.62, 0.8), width * 0.62, depth - 1)

    grow(c.x(1.03), c.y(c.pick(0.03, 0.02)), math.radians(162), c.u(0.26), c.u(0.034), 6)
    img, d = c.layer()
    for x, y, x2, y2, w, _ in branches:
        d.line([(x, y), (x2, y2)], fill=255, width=max(1, int(w)))
        r = w / 2
        d.ellipse([x2 - r, y2 - r, x2 + r, y2 + r], fill=255)
    c.paint(c.arr(img), "#2a1823" if n else "#5a383f")
    petals = ["#e9a0c0", "#d985ab", "#f4bdd3", "#c97aa0"] if n else ["#ffd3e1", "#ffb3c9", "#ff9cbb", "#fff3f7", "#ffc2d4"]
    centre = "#b04a77" if n else "#e0577f"
    img, d = c.rgba()
    for x, y, x2, y2, w, depth in branches:
        if depth > 4:
            continue
        count = {1: 9, 2: 7, 3: 5, 4: 2}[depth]
        for _ in range(count):
            t = c.geo.random()
            bx = x + (x2 - x) * t + c.geo.gauss(0, 1) * c.u(0.012)
            by = y + (y2 - y) * t + c.geo.gauss(0, 1) * c.u(0.012)
            rr = c.u(c.geo.uniform(0.008, 0.014))
            col = hexcol(petals[c.geo.randrange(len(petals))])
            rot = c.geo.random() * math.tau
            for p in range(5):
                a = rot + p * math.tau / 5
                d.polygon(ellipse_pts(bx + math.cos(a) * rr * 0.55, by + math.sin(a) * rr * 0.55,
                                      rr * 0.5, rr * 0.38, a), fill=col)
            d.ellipse([bx - rr * 0.18, by - rr * 0.18, bx + rr * 0.18, by + rr * 0.18], fill=hexcol(centre))
    if n:
        c.glow_layer(img, SS * 6, 0.35)
    c.composite(img)
    if n:
        mx, my, mr = c.x(0.30), c.y(c.pick(0.22, 0.17)), c.u(0.09)
        spots = [b for b in branches if b[5] in (2, 3)
                 and math.hypot(b[2] - mx, b[3] + c.u(0.055) - my) > mr + c.u(0.12)][:2]
        for x, y, x2, y2, w, depth in spots:
            lx, ly = x2, y2 + c.u(0.055)
            img, d = c.layer()
            d.line([(x2, y2), (lx, ly - c.u(0.025))], fill=255, width=max(1, SS))
            d.ellipse([lx - c.u(0.018), ly - c.u(0.026), lx + c.u(0.018), ly + c.u(0.026)], fill=255)
            c.paint(c.arr(img), "#ff6a3d")
            c.glow(lx, ly, c.u(0.045), "#ffb36b", 0.8)
    # Düşen yapraklar
    img, d = c.layer()
    for _ in range(int(70 * c.area)):
        x, y = c.fx.uniform(0, c.W), c.fx.uniform(0, c.H)
        r = c.u(c.fx.uniform(0.004, 0.009))
        d.ellipse([x - r, y - r * 0.6, x + r, y + r * 0.6], fill=int(255 * c.fx.uniform(0.5, 1)))
    c.paint(c.arr(img, SS * 0.4), "#f7b6d0" if n else "#ffc4d8", 0.9)


# ---- Ortak çizim yardımcıları ------------------------------------------------

def under(c, y):
    """y'nin altı tamamen 1 olan keskin maske."""
    return (c.ys >= y).astype(np.float32) * np.ones((1, c.W), np.float32)


def norm01(a):
    lo, hi = float(a.min()), float(a.max())
    return (a - lo) / max(hi - lo, 1e-6)


def heart_pts(cx, cy, s, rot=0.0, n=48):
    """Kalp çokgeni; s ≈ genişlik."""
    k = s / 32.0
    ca, sa = math.cos(rot), math.sin(rot)
    pts = []
    for i in range(n):
        t = i * math.tau / n
        x = 16 * math.sin(t) ** 3
        y = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) - 2.6
        x, y = x * k, y * k
        pts.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    return pts


def star_pts(cx, cy, r, points=5, inner=0.48, rot=-math.pi / 2):
    pts = []
    for i in range(points * 2):
        rr = r if i % 2 == 0 else r * inner
        a = rot + i * math.pi / points
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    return pts


def bezier(p0, p1, p2, p3, k=32):
    out = []
    for i in range(k + 1):
        t = i / k
        a, b, cc, dd = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
        out.append((a * p0[0] + b * p1[0] + cc * p2[0] + dd * p3[0],
                    a * p0[1] + b * p1[1] + cc * p2[1] + dd * p3[1]))
    return out


def outlined(d, pts, fill, line, lw):
    d.polygon(pts, fill=fill)
    d.line(pts + [pts[0], pts[1]], fill=line, width=lw, joint="curve")


def oval(d, cx, cy, rx, ry, fill, line=None, lw=0):
    if line is not None:
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=fill, outline=line, width=lw)
    else:
        d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=fill)


def blend(a, b, t):
    """İki (r,g,b,a) demetini karıştır (opak sonuç)."""
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3)) + (255,)


def draw_flower(d, cx, cy, r, petal, centre, n=5, rot=0.0, thin=0.72):
    for p in range(n):
        a = rot + p * math.tau / n
        d.polygon(ellipse_pts(cx + math.cos(a) * r * 0.5, cy + math.sin(a) * r * 0.5,
                              r * 0.5, r * 0.5 * thin, a), fill=petal)
    oval(d, cx, cy, r * 0.27, r * 0.27, centre)


def draw_paw(d, cx, cy, s, col, rot=0.0):
    ca, sa = math.cos(rot), math.sin(rot)

    def at(dx, dy):
        return cx + dx * ca - dy * sa, cy + dx * sa + dy * ca
    px_, py = at(0, s * 0.16)
    d.polygon(ellipse_pts(px_, py, s * 0.3, s * 0.24, rot), fill=col)
    for ang in (-64, -22, 22, 64):
        a = math.radians(ang - 90)
        tx, ty = at(math.cos(a) * s * 0.4, math.sin(a) * s * 0.4 + s * 0.06)
        d.polygon(ellipse_pts(tx, ty, s * 0.11, s * 0.135, rot + math.radians(ang)), fill=col)


def draw_candy(d, cx, cy, s, col, rot=0.0):
    ca, sa = math.cos(rot), math.sin(rot)

    def at(dx, dy):
        return (cx + dx * ca - dy * sa, cy + dx * sa + dy * ca)
    for side in (-1, 1):
        d.polygon([at(side * s * 0.26, 0), at(side * s * 0.52, -s * 0.2), at(side * s * 0.52, s * 0.2)], fill=col)
    d.polygon(ellipse_pts(cx, cy, s * 0.3, s * 0.22, rot), fill=col)
    white = (255, 255, 255, col[3])
    d.line([at(-s * 0.08, -s * 0.2), at(s * 0.02, s * 0.2)], fill=white, width=max(1, int(s * 0.07)))
    d.line([at(s * 0.1, -s * 0.18), at(s * 0.18, s * 0.12)], fill=white, width=max(1, int(s * 0.06)))


def draw_lollipop(d, cx, cy, s, col, rot=0.0):
    white = (255, 255, 255, col[3])
    d.line([(cx, cy), (cx + math.sin(rot) * s * 0.9, cy + math.cos(rot) * s * 0.9)], fill=white, width=max(1, int(s * 0.08)))
    oval(d, cx, cy, s * 0.36, s * 0.36, col)
    pts = [(cx + math.cos(t) * s * 0.03 * t, cy + math.sin(t) * s * 0.03 * t) for t in np.linspace(0.5, 11, 50)]
    d.line(pts, fill=white, width=max(1, int(s * 0.06)), joint="curve")


def scatter(c, kinds, cell, colors, size, alpha=255, density=1.0, avoid=None, rng=None, centre="#fff2b8"):
    """Titreşimli ızgaraya küçük süsler serper; RGBA katman döner."""
    rng = rng or c.geo
    img, d = c.rgba()
    step = c.u(cell)
    rows, cols = int(c.H / step) + 2, int(c.W / step) + 2
    for j in range(-1, rows):
        for i in range(-1, cols):
            if rng.random() > density:
                continue
            x = (i + 0.5 * (j % 2) + rng.uniform(-0.28, 0.28)) * step
            y = (j + rng.uniform(-0.28, 0.28)) * step
            kind = kinds[rng.randrange(len(kinds))]
            col = hexcol(colors[rng.randrange(len(colors))], alpha)
            s = c.u(rng.uniform(*size))
            rot = rng.uniform(-0.45, 0.45)
            if avoid is not None and avoid(x, y):
                continue
            if kind == "heart":
                d.polygon(heart_pts(x, y, s, rot), fill=col)
            elif kind == "star":
                d.polygon(star_pts(x, y, s / 2, 5, 0.5, -math.pi / 2 + rot), fill=col)
            elif kind == "sparkle":
                d.polygon(star_pts(x, y, s / 2, 4, 0.22), fill=col)
            elif kind == "dot":
                oval(d, x, y, s * 0.16, s * 0.16, col)
            elif kind == "paw":
                draw_paw(d, x, y, s, col, rot)
            elif kind == "flower":
                draw_flower(d, x, y, s / 2, col, hexcol(centre, alpha), rot=rot)
            elif kind == "candy":
                draw_candy(d, x, y, s, col, rot)
            elif kind == "lollipop":
                draw_lollipop(d, x, y, s * 0.8, col, rot * 0.5)
    return img


def drop_shadow(c, img, dx, dy, blur, color="#000000", alpha=0.25):
    a = Image.fromarray(np.asarray(img, np.uint8)[..., 3]).filter(ImageFilter.GaussianBlur(blur))
    m = np.asarray(a, np.float32) / 255.0
    m = np.roll(np.roll(m, int(dy), axis=0), int(dx), axis=1)
    c.paint(m, color, alpha)


def char_spot(c):
    """Karakter yeri: sağ üst (orta boy widget üstten hizalanınca da görünür)."""
    if c.tall:
        return c.x(0.64), c.u(0.62), c.u(0.2)
    return c.x(0.70), c.u(0.30), c.u(0.165)


def zzz(d, x, y, R, col, lw):
    for zx, zy, zs in ((0.0, 0.0, 0.22), (-0.3, -0.36, 0.16), (-0.52, -0.66, 0.11)):
        x0, y0, s = x + zx * R, y + zy * R, zs * R
        d.line([(x0, y0), (x0 + s, y0), (x0, y0 + s), (x0 + s, y0 + s)], fill=col, width=max(2, int(lw)), joint="curve")


# ---- Tatlı -------------------------------------------------------------------

def draw_kitten(c, cx, cy, R):
    """Pamuk: özgün beyaz kedicik; sol kulağı şeftali rengi. Gece uyur."""
    n = c.night
    line = hexcol("#54404c" if not n else "#3a3150")
    fur = hexcol("#ffffff" if not n else "#ebe5f6")
    peach = hexcol("#ffc9a6" if not n else "#dcae9f")
    pink = hexcol("#ff9cb6" if not n else "#e295b2")
    lw = max(2, int(R * 0.05))
    img, d = c.rgba()
    tail = [(cx + R * x, cy + R * y) for x, y in bezier((0.5, 1.9), (1.65, 2.05), (1.7, 0.95), (1.22, 0.74))]
    tw = R * 0.26
    d.line(tail, fill=line, width=int(tw + 2 * lw), joint="curve")
    for x, y in (tail[-1],):
        oval(d, x, y, tw / 2 + lw, tw / 2 + lw, line)
    d.line(tail, fill=fur, width=int(tw), joint="curve")
    oval(d, tail[-1][0], tail[-1][1], tw / 2, tw / 2, peach)
    oval(d, cx, cy + R * 1.35, R * 0.86, R * 0.8, fur, line, lw)
    for sx in (-0.34, 0.34):
        px_, py = cx + R * sx, cy + R * 2.08
        oval(d, px_, py, R * 0.25, R * 0.16, fur, line, lw)
        for k in (-1, 1):
            d.line([(px_ + k * R * 0.07, py - R * 0.01), (px_ + k * R * 0.07, py + R * 0.11)], fill=line, width=max(1, lw // 2))
    for side in (-1, 1):
        tip = (cx + side * R * 0.82, cy - R * 1.14)
        b1, b2 = (cx + side * R * 1.06, cy - R * 0.18), (cx + side * R * 0.16, cy - R * 0.8)
        outlined(d, [b1, tip, b2], peach if side < 0 else fur, line, lw)
        g = ((b1[0] + tip[0] + b2[0]) / 3, (b1[1] + tip[1] + b2[1]) / 3 + R * 0.06)
        inner = [(g[0] + (p[0] - g[0]) * 0.55, g[1] + (p[1] - g[1]) * 0.55) for p in (b1, tip, b2)]
        d.polygon(inner, fill=pink)
    oval(d, cx, cy, R * 1.1, R * 0.92, fur, line, lw)
    oval(d, cx - R * 0.52, cy - R * 0.46, R * 0.3, R * 0.21, peach)
    ey = cy + R * 0.06
    for side in (-1, 1):
        ex = cx + side * R * 0.42
        if n:
            d.arc([ex - R * 0.15, ey - R * 0.12, ex + R * 0.15, ey + R * 0.12], 15, 165, fill=line, width=lw)
        else:
            oval(d, ex, ey, R * 0.13, R * 0.17, hexcol("#3a2a36"))
            oval(d, ex - R * 0.04, ey - R * 0.07, R * 0.048, R * 0.048, hexcol("#ffffff"))
            oval(d, ex + R * 0.05, ey + R * 0.07, R * 0.022, R * 0.022, hexcol("#ffffff"))
        bl = blend(fur, pink, 0.45)
        oval(d, cx + side * R * 0.7, cy + R * 0.32, R * 0.17, R * 0.1, bl)
        for k, (y0, y1) in enumerate(((0.2, 0.1), (0.31, 0.36))):
            d.line([(cx + side * R * 0.8, cy + R * y0), (cx + side * R * 1.34, cy + R * y1)], fill=line, width=max(1, int(lw * 0.7)))
    ny = cy + R * 0.3
    d.polygon([(cx - R * 0.085, ny - R * 0.045), (cx + R * 0.085, ny - R * 0.045), (cx, ny + R * 0.05)], fill=pink)
    for side in (-1, 1):
        mx = cx + side * R * 0.075
        d.arc([mx - R * 0.075, ny - R * 0.03, mx + R * 0.075, ny + R * 0.12], 0, 180, fill=line, width=max(1, int(lw * 0.8)))
    if n:
        zzz(d, cx - R * 1.3, cy - R * 0.75, R, hexcol("#fff1b8"), lw * 0.9)
    return img


def draw_teddy(c, cx, cy, R):
    """Ayıcık: kalp tutan özgün oyuncak ayı. Gece başlığıyla uyur."""
    n = c.night
    line = hexcol("#5b3a28" if not n else "#3a2a30")
    fur = hexcol("#cf9665" if not n else "#a07a69")
    light = hexcol("#f5d6b1" if not n else "#d2b8aa")
    dark = hexcol("#3b2418" if not n else "#2a1d22")
    pink = hexcol("#ff8fa8" if not n else "#d88aa0")
    red = hexcol("#ff5c7c" if not n else "#d9607f")
    lw = max(2, int(R * 0.05))
    img, d = c.rgba()
    oval(d, cx, cy + R * 1.35, R * 0.9, R * 0.82, fur, line, lw)
    oval(d, cx, cy + R * 1.5, R * 0.52, R * 0.52, light)
    for side in (-1, 1):
        fx_, fy = cx + side * R * 0.52, cy + R * 2.08
        oval(d, fx_, fy, R * 0.3, R * 0.2, fur, line, lw)
        oval(d, fx_, fy + R * 0.02, R * 0.16, R * 0.1, light)
    outlined(d, heart_pts(cx, cy + R * 1.28, R * 0.72), red, line, lw)
    d.line([(cx - R * 0.16, cy + R * 1.08), (cx - R * 0.08, cy + R * 1.02)], fill=hexcol("#ffffff"), width=max(1, lw))
    for side in (-1, 1):
        outlined(d, ellipse_pts(cx + side * R * 0.44, cy + R * 1.3, R * 0.17, R * 0.27, side * 0.5), fur, line, lw)
    for side in (-1, 1):
        oval(d, cx + side * R * 0.8, cy - R * 0.7, R * 0.34, R * 0.34, fur, line, lw)
        oval(d, cx + side * R * 0.8, cy - R * 0.68, R * 0.19, R * 0.19, light)
    oval(d, cx, cy, R * 1.05, R * 0.92, fur, line, lw)
    oval(d, cx, cy + R * 0.36, R * 0.42, R * 0.28, light)
    oval(d, cx, cy + R * 0.26, R * 0.13, R * 0.09, dark)
    d.line([(cx, cy + R * 0.33), (cx, cy + R * 0.43)], fill=dark, width=max(1, int(lw * 0.8)))
    for side in (-1, 1):
        mx = cx + side * R * 0.08
        d.arc([mx - R * 0.08, cy + R * 0.34, mx + R * 0.08, cy + R * 0.5], 0, 180, fill=dark, width=max(1, int(lw * 0.8)))
    ey = cy - R * 0.06
    for side in (-1, 1):
        ex = cx + side * R * 0.42
        if n:
            d.arc([ex - R * 0.13, ey - R * 0.1, ex + R * 0.13, ey + R * 0.1], 15, 165, fill=dark, width=lw)
        else:
            oval(d, ex, ey, R * 0.1, R * 0.11, dark)
            oval(d, ex - R * 0.03, ey - R * 0.04, R * 0.035, R * 0.035, hexcol("#ffffff"))
        oval(d, cx + side * R * 0.7, cy + R * 0.24, R * 0.15, R * 0.09, blend(fur, pink, 0.5))
    if n:
        cap = hexcol("#5f6fe0")
        base_l, base_r = (cx - R * 0.95, cy - R * 0.42), (cx + R * 0.5, cy - R * 0.9)
        tip = (cx + R * 1.25, cy - R * 1.55)
        outlined(d, [base_l, (cx - R * 0.35, cy - R * 1.45), tip, base_r], cap, line, lw)
        d.line([base_l, base_r], fill=hexcol("#ffffff"), width=int(R * 0.2), joint="curve")
        oval(d, tip[0], tip[1], R * 0.16, R * 0.16, hexcol("#ffffff"), line, lw)
        zzz(d, cx - R * 1.35, cy - R * 0.55, R, hexcol("#fff1b8"), lw * 0.9)
    return img


def draw_bunny(c, cx, cy, R):
    """Tavşan: bulutun üstünden bakan özgün tavşan. Gece uyur."""
    n = c.night
    line = hexcol("#5b4b60" if not n else "#3b3352")
    fur = hexcol("#ffffff" if not n else "#e9e5f7")
    pink = hexcol("#ffadc4" if not n else "#e29ab6")
    lw = max(2, int(R * 0.05))
    img, d = c.rgba()
    oval(d, cx, cy + R * 1.2, R * 0.78, R * 0.62, fur, line, lw)
    left = (cx - R * 0.42, cy - R * 1.25, -0.16)
    right = (cx + R * 0.58, cy - R * 1.1, 0.5)
    for ex, ey_, rot in (left, right):
        outlined(d, ellipse_pts(ex, ey_, R * 0.25, R * 0.64, rot, 28), fur, line, lw)
        d.polygon(ellipse_pts(ex + math.sin(rot) * R * 0.05, ey_ + R * 0.06, R * 0.12, R * 0.46, rot, 24), fill=pink)
    oval(d, cx, cy, R * 1.0, R * 0.86, fur, line, lw)
    ey = cy + R * 0.04
    for side in (-1, 1):
        ex = cx + side * R * 0.4
        if n:
            d.arc([ex - R * 0.13, ey - R * 0.1, ex + R * 0.13, ey + R * 0.1], 15, 165, fill=line, width=lw)
        else:
            oval(d, ex, ey, R * 0.09, R * 0.12, hexcol("#3a2a3a"))
            oval(d, ex - R * 0.03, ey - R * 0.05, R * 0.035, R * 0.035, hexcol("#ffffff"))
        oval(d, cx + side * R * 0.64, cy + R * 0.3, R * 0.15, R * 0.09, blend(fur, pink, 0.5))
    oval(d, cx, cy + R * 0.26, R * 0.075, R * 0.055, pink)
    for side in (-1, 1):
        mx = cx + side * R * 0.07
        d.arc([mx - R * 0.07, cy + R * 0.27, mx + R * 0.07, cy + R * 0.4], 0, 180, fill=line, width=max(1, int(lw * 0.8)))
    if n:
        zzz(d, cx - R * 1.25, cy - R * 0.55, R, hexcol("#fff1b8"), lw * 0.9)
    return img


def cute_sky(c, day_stops, night_stops, kinds_day, kinds_night, cols_day, cols_night):
    n = c.night
    c.fill(c.vcolor(night_stops if n else day_stops))
    if n:
        c.stars(500, 0, 1.0, big=3, maxr=1.0)
    img = scatter(c, kinds_night if n else kinds_day, 0.13, cols_night if n else cols_day,
                  (0.03, 0.06), alpha=150 if n else 170, density=0.75, rng=c.fx)
    if n:
        c.glow_layer(img, SS * 5, 0.6)
    c.composite(img)


def place_character(c, draw, halo):
    cx, cy, R = char_spot(c)
    c.glow(cx, cy + R * 0.4, R * 1.4, halo, 0.35 if c.night else 0.25)
    img = draw(c, cx, cy, R)
    drop_shadow(c, img, R * 0.03, R * 0.07, R * 0.1, "#000000", 0.16 if c.night else 0.1)
    c.composite(img)
    return cx, cy, R


@theme("blossom", "cute")
def blossom(c):
    n = c.night
    hz = c.y(c.pick(0.62, 0.66))
    if n:
        c.fill(c.vcolor([(0, "#17183a"), (0.7, "#3a2f66"), (1, "#5a4277")], 0, hz))
        c.stars(700, 0, 0.6, big=4)
        c.moon(c.x(0.78), c.y(c.pick(0.17, 0.12)), c.u(0.05), color="#fff4dc", halo="#c9b4ff", halo_strength=0.5)
    else:
        c.fill(c.vcolor([(0, "#ffd9e6"), (0.65, "#ffeef0"), (1, "#fff6e4")], 0, hz))
        c.glow(c.x(0.8), c.y(0.14), c.u(0.22), "#fff3c9", 0.7)
        for cx_, cy_, s in ((0.22, 0.16, 0.28), (0.62, 0.3, 0.18)):
            c.cloud(c.x(cx_), c.y(cy_), c.u(s), "#ffffff", 0.8, rng=c.fx)
    hills = [(hz, 0.05, 2.0, ("#9fd9b0", "#86c99b") if not n else ("#2c4a52", "#223c45")),
             (hz + c.u(0.08), 0.06, 1.4, ("#b7e6bf", "#97d3a4") if not n else ("#284450", "#1b313c"))]
    ridges = []
    for base, amp, freq, (top, bot) in hills:
        r = c.ridge(base, c.u(amp), freq=freq, sharp=0.0, octaves=3)
        c.paint(c.below(r), c.vcolor([(0, top), (1, bot)], float(r.min()), c.H))
        ridges.append(r)
    petals = (["#ff9fbf", "#ffd166", "#c8a2ff", "#ffffff", "#ff7f9f", "#8ed1ff"] if not n
              else ["#d57fa6", "#d9b45e", "#9f86d9", "#d9d4f0", "#c86d8b", "#6fa8d1"])
    img, d = c.rgba()
    for ridge_i, r in enumerate(ridges):
        count = int((90 if ridge_i == 0 else 140) * c.area)
        for _ in range(count):
            x = c.geo.uniform(0, c.W)
            top = float(r[int(np.clip(x, 0, c.W - 1))])
            y = top + c.geo.uniform(0.01, 1.0) ** 1.6 * (c.H - top)
            depth = (y - hz) / max(c.H - hz, 1)
            rr = c.u(0.006 + 0.022 * depth) * c.geo.uniform(0.8, 1.2)
            col = hexcol(petals[c.geo.randrange(len(petals))])
            d.line([(x, y), (x + c.geo.uniform(-0.2, 0.2) * rr, y + rr * 2.2)], fill=hexcol("#5f9e6e" if not n else "#20403a"), width=max(1, int(rr * 0.25)))
            if c.geo.random() < 0.3:
                d.polygon(ellipse_pts(x, y + rr * 0.15, rr * 0.42, rr * 0.6, 0), fill=col)
                d.polygon([(x - rr * 0.42, y), (x - rr * 0.2, y - rr * 0.62), (x, y - rr * 0.1),
                           (x + rr * 0.2, y - rr * 0.62), (x + rr * 0.42, y)], fill=col)
            else:
                draw_flower(d, x, y, rr, col, hexcol("#ffe08a" if not n else "#c9a54f"),
                            n=5 if c.geo.random() < 0.6 else 8, rot=c.geo.random() * math.tau)
    c.composite(img)
    # Ön planda büyük çiçekler
    img, d = c.rgba()
    for i in range(7):
        x = c.x((i + c.geo.uniform(-0.3, 0.3)) / 6)
        y = c.H - c.u(c.geo.uniform(0.04, 0.16))
        rr = c.u(c.geo.uniform(0.045, 0.07))
        stem = hexcol("#4f8d5d" if not n else "#1d3b34")
        d.line([(x, y), (x + c.geo.uniform(-0.1, 0.1) * rr, c.H + rr)], fill=stem, width=max(2, int(rr * 0.14)))
        d.polygon(ellipse_pts(x + rr * 0.45, y + rr * 1.1, rr * 0.45, rr * 0.18, -0.6), fill=stem)
        col = hexcol(petals[c.geo.randrange(len(petals))])
        draw_flower(d, x, y, rr, col, hexcol("#ffcf5a" if not n else "#c9a54f"), n=6, rot=c.geo.random())
    drop_shadow(c, img, 0, c.u(0.006), c.u(0.008), "#000000", 0.12)
    c.composite(img)
    if n:
        img, d = c.layer()
        for _ in range(int(45 * c.area)):
            x, y = c.fx.uniform(0, c.W), c.fx.uniform(hz - c.u(0.12), c.H)
            rr = SS * c.fx.uniform(1.2, 2.6)
            d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=255)
        m = c.arr(img)
        c.screen(c.arr(img, SS * 6), "#ffe66d", 1.6)
        c.screen(m, "#fffbd0", 1.0)
    else:
        img, d = c.rgba()
        for bx, by, s, col in ((0.3, 0.42, 0.035, "#ff8fb1"), (0.55, 0.5, 0.028, "#8fc9ff"), (0.12, 0.55, 0.025, "#ffd166")):
            x, y, s = c.x(bx), c.y(by * c.pick(1, 0.95)), c.u(s)
            for side in (-1, 1):
                d.polygon(ellipse_pts(x + side * s * 0.55, y - s * 0.2, s * 0.55, s * 0.4, side * 0.5), fill=hexcol(col))
                d.polygon(ellipse_pts(x + side * s * 0.4, y + s * 0.35, s * 0.35, s * 0.25, -side * 0.4), fill=hexcol(col))
            d.line([(x, y - s * 0.4), (x, y + s * 0.5)], fill=hexcol("#5a3d50"), width=max(1, int(s * 0.12)))
        c.composite(img)


@theme("kitten", "cute")
def kitten(c):
    cute_sky(c, [(0, "#ffe3ef"), (0.6, "#fdeff6"), (1, "#e9f6ff")],
             [(0, "#1d1a3d"), (0.6, "#2f2858"), (1, "#433468")],
             ["paw", "heart", "dot", "sparkle"], ["star", "sparkle", "dot"],
             ["#ffffff", "#ffb7cc", "#ffd3a8", "#c8e7ff"], ["#fff1b8", "#d9cfff", "#ffd0e4"])
    if c.night:
        c.moon(c.x(0.16), c.y(c.pick(0.12, 0.08)), c.u(0.045), crescent=0.55, halo="#c9b4ff")
    # yastık
    cx, cy, R = char_spot(c)
    img, d = c.rgba()
    cush = hexcol("#ffb3c9" if not c.night else "#8a6fc4")
    d.rounded_rectangle([cx - R * 1.7, cy + R * 1.95, cx + R * 1.9, cy + R * 2.45], radius=R * 0.25, fill=cush)
    d.line([(cx - R * 1.5, cy + R * 2.2), (cx + R * 1.7, cy + R * 2.2)], fill=blend(cush, hexcol("#ffffff"), 0.35), width=max(1, int(R * 0.04)))
    drop_shadow(c, img, 0, R * 0.06, R * 0.1, "#000000", 0.12)
    c.composite(img)
    place_character(c, draw_kitten, "#ffd0e4" if not c.night else "#9d86ff")


@theme("teddy", "cute")
def teddy(c):
    cute_sky(c, [(0, "#ffe2cf"), (0.6, "#ffeede"), (1, "#ffe1ea")],
             [(0, "#141b36"), (0.6, "#26294f"), (1, "#3a3260")],
             ["heart", "dot", "star"], ["star", "sparkle", "dot", "heart"],
             ["#ffffff", "#ffb2a6", "#ffc98f", "#ff9fbf"], ["#fff1b8", "#ffd0e4", "#c9d7ff"])
    if c.night:
        c.moon(c.x(0.16), c.y(c.pick(0.12, 0.08)), c.u(0.045), crescent=0.55, halo="#b9c4ff")
    place_character(c, draw_teddy, "#ffd9b0" if not c.night else "#8fa0ff")


@theme("bunny", "cute")
def bunny(c):
    n = c.night
    if n:
        c.fill(c.vcolor([(0, "#121838"), (0.6, "#26285a"), (1, "#41376e")]))
        c.stars(900, 0, 0.9, big=5)
        c.moon(c.x(0.18), c.y(c.pick(0.13, 0.09)), c.u(0.05), crescent=0.5, halo="#c3b6ff")
    else:
        c.fill(c.vcolor([(0, "#9fd3ff"), (0.55, "#d9ecff"), (1, "#ffe6f1")]))
        # gökkuşağı
        rcx, rcy = c.x(0.18), c.y(c.pick(1.0, 0.9))
        dist = np.sqrt((c.xs - rcx) ** 2 + (c.ys - rcy) ** 2)
        bands = ["#ff9aa2", "#ffcf8a", "#fff3a0", "#b8f2b0", "#a7d8ff", "#cbb6ff"]
        r0, w = c.u(0.62), c.u(0.045)
        for k, col in enumerate(reversed(bands)):
            lo = r0 + k * w
            m = smoothstep(lo - SS, lo + SS, dist) * (1 - smoothstep(lo + w - SS, lo + w + SS, dist))
            c.paint(m, col, 0.55)
    img = scatter(c, ["sparkle", "dot", "star"] if n else ["sparkle", "heart", "dot"], 0.15,
                  ["#fff1b8", "#d9cfff"] if n else ["#ffffff", "#ffd1e3"], (0.025, 0.05),
                  alpha=150, density=0.6, rng=c.fx)
    c.composite(img)
    # Uzak bulutlar
    for cx_, cy_, s in ((0.15, c.pick(0.62, 0.7), 0.4), (0.55, c.pick(0.8, 0.86), 0.5), (0.95, c.pick(0.7, 0.78), 0.35)):
        c.cloud(c.x(cx_), c.y(cy_), c.u(s), "#ffffff" if not n else "#5a5390", 0.85,
                shade="#e3eefc" if not n else "#433d77")
    cx, cy, R = char_spot(c)
    R *= 0.9
    cy += R * 0.35
    c.glow(cx, cy + R * 0.4, R * 1.4, "#ffffff" if not n else "#9d86ff", 0.3)
    img = draw_bunny(c, cx, cy, R)
    drop_shadow(c, img, R * 0.03, R * 0.07, R * 0.1, "#000000", 0.1)
    c.composite(img)
    # Bulut: tavşanın gövdesini örter
    img, d = c.layer()
    base_y = cy + R * 1.55
    for k in range(-3, 4):
        rr = R * (0.62 - 0.06 * abs(k)) * c.geo.uniform(0.9, 1.1)
        x = cx + k * R * 0.5
        d.ellipse([x - rr, base_y - rr, x + rr, base_y + rr], fill=255)
    d.rounded_rectangle([cx - R * 1.8, base_y - R * 0.1, cx + R * 1.8, base_y + R * 0.62], radius=R * 0.3, fill=255)
    m = c.arr(img, SS)
    c.paint(m, c.vcolor([(0, "#ffffff" if not n else "#cfc8f0"), (1, "#dfe9f9" if not n else "#8f86c4")],
                        base_y - R * 0.6, base_y + R * 0.7))


@theme("candy", "cute")
def candy(c):
    n = c.night
    if n:
        c.fill(c.vcolor([(0, "#22102f"), (1, "#3b1546")]))
    else:
        c.fill(c.vcolor([(0, "#ffd3e6"), (1, "#ffe8d6")]))
    # şeker çubuğu çizgileri
    s = (c.xs + c.ys) / c.u(0.09)
    stripe = smoothstep(0.42, 0.5, np.abs((s % 1.0) - 0.5))
    c.paint(stripe, "#ffffff" if not n else "#4a1d58", 0.22 if not n else 0.35)
    cols = (["#ff7fa8", "#7fd6c2", "#ffd166", "#b39bff", "#7fc4ff", "#ffffff"] if not n
            else ["#ff6fb5", "#4ef0d0", "#ffd84d", "#a98bff", "#59c7ff", "#ffe6f5"])
    img = scatter(c, ["heart", "star", "candy", "lollipop", "dot", "sparkle"], 0.12, cols, (0.04, 0.075),
                  alpha=255, density=0.9, rng=c.geo)
    drop_shadow(c, img, c.u(0.003), c.u(0.006), c.u(0.006), "#7a2a55" if not n else "#000000", 0.18 if not n else 0.4)
    if n:
        c.glow_layer(img, SS * 7, 0.7)
    c.composite(img)


# ---- Havalı ------------------------------------------------------------------

@theme("neon", "night")
def neon(c):
    n = c.night
    hz = c.y(c.pick(0.60, 0.62))
    vx = c.x(0.5)
    if n:
        c.fill(c.vcolor([(0, "#04010d"), (0.6, "#1b0736"), (1, "#5a0f5e")], 0, hz))
        c.stars(900, 0, 0.55, big=4)
    else:
        c.fill(c.vcolor([(0, "#25104f"), (0.45, "#a2307f"), (0.82, "#f3606a"), (1, "#ffb36b")], 0, hz))
    # Çizgili retro güneş
    sr, sy = c.u(0.24), hz - c.u(0.07)
    dist = np.sqrt((c.xs - vx) ** 2 + (c.ys - sy) ** 2)
    disk = 1 - smoothstep(sr - SS, sr + SS, dist)
    rel = (c.ys - sy) / sr
    gaps = np.zeros_like(rel)
    for k in range(7):
        yc, hh = -0.05 + 0.15 * k, 0.018 + 0.016 * k
        gaps = np.maximum(gaps, (1 - smoothstep(hh - 0.01, hh + 0.01, np.abs(rel - yc))))
    disk = disk * (1 - gaps)
    top, bot = ("#ffe76d", "#ff3d8b") if not n else ("#ff8ad8", "#8a2cff")
    c.glow(vx, sy, sr * 1.3, "#ff6aa8" if not n else "#c03cff", 0.55)
    c.paint(disk, c.vcolor([(0, top), (1, bot)], sy - sr, sy + sr))
    # Dağlar (ortası alçak ki güneş görünsün)
    xsn = np.arange(c.W, dtype=np.float32)
    env = 0.25 + 0.75 * np.abs(xsn - vx) / (c.W / 2)
    r = hz - c.u(0.16) * env * (0.35 + 0.65 * c.fbm1(5, 4, ridged=True))
    m = c.below(r)
    c.paint(m, c.vcolor([(0, "#2a0d4a" if not n else "#12052a"), (1, "#3d1157" if not n else "#1d0838")], float(r.min()), hz))
    edge = m * (1 - c.below(r + SS * 1.5))
    neon_col = "#ff4fd8" if not n else "#29e7ff"
    c.screen(c.arr(Image.fromarray((edge * 255).astype(np.uint8)), SS * 3), neon_col, 0.7)
    c.screen(edge, neon_col, 0.9)
    if n:
        # şehir silueti
        img, d = c.layer()
        win, wd = c.rgba()
        x = 0.0
        while x < c.W:
            w = c.u(c.geo.uniform(0.03, 0.08))
            if abs(x + w / 2 - vx) < c.u(0.1):
                h = c.u(c.geo.uniform(0.03, 0.07))
            else:
                h = c.u(c.geo.uniform(0.05, 0.2))
            d.rectangle([x, hz - h, x + w, hz], fill=255)
            for wy in np.arange(hz - h + c.u(0.012), hz - c.u(0.008), c.u(0.016)):
                for wx in np.arange(x + c.u(0.008), x + w - c.u(0.008), c.u(0.014)):
                    if c.geo.random() < 0.35:
                        col = ["#29e7ff", "#ff4fd8", "#ffe66d"][c.geo.randrange(3)]
                        wd.rectangle([wx, wy, wx + c.u(0.006), wy + c.u(0.007)], fill=hexcol(col))
            x += w + c.u(c.geo.uniform(0.0, 0.01))
        sky_m = c.arr(img)
        c.paint(sky_m, "#0a0318")
        top_edge = sky_m * (1 - np.roll(sky_m, -int(SS * 2), axis=0))
        c.screen(c.arr(Image.fromarray((np.clip(top_edge, 0, 1) * 255).astype(np.uint8)), SS * 3), "#ff4fd8", 0.8)
        c.glow_layer(win, SS * 3, 0.8)
        c.composite(win)
    # Zemin ve ızgara
    c.paint(under(c, hz), c.vcolor([(0, "#1a0630" if n else "#2c0b46"), (1, "#070112" if n else "#14052a")], hz, c.H))
    img, d = c.layer()
    lw = max(1, int(SS * 1.4))
    K = 18
    for k in range(1, K + 1):
        t = (k / K) ** 2.3
        y = hz + (c.H - hz) * t
        d.line([(0, y), (c.W, y)], fill=255, width=max(1, int(lw * (0.6 + 1.2 * t))))
    for i in range(-30, 31):
        d.line([(vx + i * c.u(0.004), hz), (vx + i * c.u(0.15), c.H)], fill=255, width=lw)
    fade = smoothstep(hz, hz + c.u(0.3), c.ys)
    grid = c.arr(img) * (0.25 + 0.75 * fade)
    grid_col = "#ff3df2" if not n else "#21e6ff"
    c.screen(c.arr(img, SS * 5) * fade, grid_col, 0.9)
    c.screen(grid, grid_col, 1.0)
    hline = np.exp(-((c.ys - hz) / c.u(0.006)) ** 2) * np.ones((1, c.W), np.float32)
    c.screen(hline, "#ffb3f5" if not n else "#9ff6ff", 0.8)


@theme("carbon", "minimal")
def carbon(c):
    n = c.night
    cell = c.u(0.022)
    X, Y = c.xs / cell, c.ys / cell
    i, j = np.floor(X), np.floor(Y)
    fu, fv = X - i, Y - j
    horiz = np.mod(i - j, 4) < 2
    tube_h = np.sin(np.pi * fv) ** 0.6 * (0.9 + 0.1 * np.sin(fv * math.tau * 6))
    tube_v = np.sin(np.pi * fu) ** 0.6 * (0.9 + 0.1 * np.sin(fu * math.tau * 6))
    B = np.where(horiz, 0.78 * tube_h, 0.45 * tube_v)
    s = c.xs / c.W * 0.55 + c.ys / c.H * 0.45
    sheen = np.exp(-((s - 0.42) / 0.2) ** 2)
    B = np.clip(B * (0.55 + 0.75 * sheen), 0, 1)
    dark, light = ("#1d1f24", "#727885") if not n else ("#060709", "#2f3239")
    c.px[:] = mix(dark, light, B[..., None])
    # yarış şeritleri
    x0 = c.x(0.74)
    parts = [(0.0, 0.085, "#e10600" if not n else "#ff1f4b"), (0.1, 0.032, "#f5f5f5" if not n else "#d9f6ff"),
             (0.147, 0.012, "#e10600" if not n else "#ff1f4b")]
    for off, w, col in parts:
        a, b = x0 + c.u(off), x0 + c.u(off + w)
        m = (smoothstep(a - SS, a + SS, c.xs) * (1 - smoothstep(b - SS, b + SS, c.xs))) * np.ones((c.H, 1), np.float32)
        if n:
            c.screen(c.arr(Image.fromarray((m * 255).astype(np.uint8)), SS * 10), col, 0.6)
        c.paint(m, rgb(col) * (0.78 + 0.35 * B[..., None]), 0.95)
    vign = (((c.xs / c.W - 0.5) ** 2 + (c.ys / c.H - 0.5) ** 2) * 1.6)
    c.paint(np.clip(vign, 0, 1), "#000000", 0.45)


@theme("galaxy", "night")
def galaxy(c):
    n = c.night
    if n:
        c.fill(c.vcolor([(0, "#03020c"), (0.5, "#0a0726"), (1, "#140a33")]))
    else:
        c.fill(c.vcolor([(0, "#7d6bd9"), (0.5, "#b79be8"), (1, "#f2c4dc")]))
    n1 = norm01(c.fbm2(2.2, 6, rng=c.ngeo))
    n2 = norm01(c.fbm2(4.5, 5, rng=c.ngeo))
    n3 = norm01(c.fbm2(7.0, 4, rng=c.ngeo))
    neb = smoothstep(0.35, 0.9, n1) * (0.55 + 0.6 * n2)
    lanes = 1 - 0.65 * smoothstep(0.6, 0.85, n3) * smoothstep(0.4, 0.7, n1)
    if n:
        col = mix("#5b2bd9", "#2f8cff", np.clip(n2, 0, 1)[..., None])
        col = mix(col, rgb("#ff4fb3"), np.clip((n1 - 0.6) * 2.5, 0, 1)[..., None])
        c.screen(neb * lanes, col, 0.95)
    else:
        col = mix("#ffffff", "#ffd2ef", np.clip(n2, 0, 1)[..., None])
        c.screen(neb * lanes, col, 0.7)
    c.stars(2200 if n else 900, 0, 1.0, big=10 if n else 6, maxr=1.3)
    for _ in range(4 if n else 3):
        c.sparkle(c.fx.uniform(0, c.W), c.fx.uniform(0, c.H), c.u(c.fx.uniform(0.006, 0.012)), "#ffffff", 0.9)
    # Halkalı gezegen
    if c.tall:
        px_, py, pr = c.x(0.66), c.u(0.62), c.u(0.17)
    else:
        px_, py, pr = c.x(0.70), c.u(0.3), c.u(0.15)
    dx, dy = c.xs - px_, c.ys - py
    tilt = -0.38
    ca, sa = math.cos(tilt), math.sin(tilt)
    u_, v_ = dx * ca + dy * sa, -dx * sa + dy * ca
    rr = np.sqrt((u_ / (pr * 2.1)) ** 2 + (v_ / (pr * 0.62)) ** 2)
    ring = smoothstep(0.62, 0.66, rr) * (1 - smoothstep(0.96, 1.0, rr))
    ring *= 0.55 + 0.45 * np.sin(rr * 70) ** 2
    ring *= 1 - 0.8 * (1 - smoothstep(0.78, 0.8, rr)) * smoothstep(0.75, 0.77, rr)
    front = (v_ > 0).astype(np.float32)
    ring_col = "#e9d6ff" if n else "#fff3e6"
    c.paint(ring * (1 - front), ring_col, 0.75)
    d2 = (dx ** 2 + dy ** 2) / pr ** 2
    disk = 1 - smoothstep(1 - 4 * SS / pr, 1.0, d2)
    nz = np.sqrt(np.clip(1 - d2, 0, 1))
    lx, ly, lz = -0.55, -0.45, 0.7
    lam = np.clip((dx / pr) * lx + (dy / pr) * ly + nz * lz, 0, 1)
    band_t = (v_ / pr) * 4.5 + 0.6 * c.fbm2(10, 3, rng=c.ngeo)
    bands = 0.5 + 0.5 * np.sin(band_t * 3.1)
    if n:
        pc = mix("#ff8fb0", "#8c6cff", bands[..., None])
        shade = 0.12 + 0.95 * lam
    else:
        pc = mix("#ffd7a8", "#ff9fb4", bands[..., None])
        shade = 0.45 + 0.6 * lam
    c.glow(px_, py, pr * 1.2, "#b48cff" if n else "#ffffff", 0.35)
    c.paint(disk, pc * shade[..., None])
    c.paint(ring * front, ring_col, 0.8)


@theme("nightdrive", "adventure")
def nightdrive(c):
    n = c.night
    hz = c.y(c.pick(0.5, 0.55))
    vx = c.x(0.5)
    if n:
        c.fill(c.vcolor([(0, "#040714"), (0.7, "#14193f"), (1, "#3b2a5e")], 0, hz))
        c.stars(800, 0, 0.45, big=4)
        c.moon(c.x(0.8), c.y(c.pick(0.14, 0.1)), c.u(0.04), crescent=0.4, halo="#a9b8ff")
    else:
        c.fill(c.vcolor([(0, "#33246b"), (0.55, "#c55f93"), (1, "#ffb072")], 0, hz))
        c.sun(vx, hz - c.u(0.02), c.u(0.07), color="#fff0d0", halo="#ffb070", strength=1.1)
    hills = c.ridge(hz - c.u(0.02), c.u(0.06), freq=2.5, sharp=0.2)
    c.mountain(hills, [(0, "#2b2150" if not n else "#0e1027"), (1, "#3b2a5e" if not n else "#131536")])
    # Uzak şehir
    img, d = c.layer()
    win, wd = c.rgba()
    x = c.x(0.18)
    while x < c.x(0.82):
        w = c.u(c.geo.uniform(0.012, 0.03))
        h = c.u(c.geo.uniform(0.015, 0.07)) * (1.2 - abs(x - vx) / c.W)
        d.rectangle([x, hz - h, x + w, hz + SS], fill=255)
        if n:
            for wy in np.arange(hz - h + c.u(0.005), hz - c.u(0.003), c.u(0.007)):
                for wx in np.arange(x + c.u(0.003), x + w - c.u(0.003), c.u(0.006)):
                    if c.fx.random() < 0.4:
                        wd.rectangle([wx, wy, wx + c.u(0.0025), wy + c.u(0.003)], fill=hexcol("#ffd98a"))
        x += w
    c.paint(c.arr(img), "#241a46" if not n else "#090a1c")
    if n:
        c.glow_layer(win, SS * 2, 0.8)
        c.composite(win)
        c.glow(vx, hz, c.u(0.25), "#ff9a5a", 0.25)
    # Yol
    half_bottom = c.u(0.85)
    t = np.clip((c.ys - hz) / (c.H - hz), 0, 1)
    half = c.u(0.012) + (half_bottom - c.u(0.012)) * t
    road = ((np.abs(c.xs - vx) < half) & (c.ys > hz)).astype(np.float32)
    ground = (c.ys > hz).astype(np.float32) * np.ones((1, c.W), np.float32)
    c.paint(ground, c.vcolor([(0, "#2b2346" if not n else "#07080f"), (1, "#1a1530" if not n else "#030306")], hz, c.H))
    c.paint(road, c.vcolor([(0, "#4a4560" if not n else "#151522"), (1, "#2a2738" if not n else "#0a0a12")], hz, c.H))
    # kenar çizgileri ve kesik orta şerit
    img, d = c.layer()
    for side in (-1, 1):
        d.line([(vx + side * c.u(0.011), hz), (vx + side * half_bottom * 0.96, c.H)], fill=255, width=max(1, int(SS * 2)))
    z = 1.0
    while z < 40:
        y0 = hz + (c.H - hz) / z
        y1 = hz + (c.H - hz) / (z + 0.6)
        w0 = c.u(0.026) / z
        d.polygon([(vx - w0, y0), (vx + w0, y0), (vx + w0 * 0.6, y1), (vx - w0 * 0.6, y1)], fill=255)
        z += 1.3
    lines = c.arr(img) * (0.3 + 0.7 * t)
    c.paint(lines, "#f4e7c8" if not n else "#ffe9b0", 0.85)
    # sokak lambaları
    for side in (-1, 1):
        z = 1.15
        while z < 14:
            yb = hz + (c.H - hz) / z
            xb = vx + side * ((c.u(0.012) + (half_bottom - c.u(0.012)) / z) + c.u(0.05) / z)
            h = c.u(0.55) / z
            img, d = c.layer()
            d.line([(xb, yb), (xb, yb - h)], fill=255, width=max(1, int(SS * 3 / z ** 0.5)))
            d.line([(xb, yb - h), (xb - side * h * 0.18, yb - h)], fill=255, width=max(1, int(SS * 3 / z ** 0.5)))
            c.paint(c.arr(img), "#1d1830" if not n else "#05050a")
            lx, ly = xb - side * h * 0.18, yb - h
            if n:
                c.glow(lx, ly, c.u(0.06) / z ** 0.8, "#ffcf7a", 0.9)
                c.glow(lx, ly, c.u(0.015) / z ** 0.6, "#ffffff", 1.0)
                # yola düşen ışık havuzu
                pool = np.exp(-(((c.xs - lx) / (c.u(0.25) / z)) ** 2 + ((c.ys - yb) / (c.u(0.06) / z)) ** 2))
                c.screen(pool * road, "#ffb35a", 0.45)
            else:
                c.glow(lx, ly, c.u(0.012) / z ** 0.6, "#fff2d8", 0.6)
            z *= 1.55
    # öndeki araba
    cyb = hz + (c.H - hz) / 5.5
    cw = c.u(0.11)
    cx_ = vx + c.u(0.03)
    img, d = c.layer()
    d.rounded_rectangle([cx_ - cw / 2, cyb - cw * 0.42, cx_ + cw / 2, cyb], radius=cw * 0.12, fill=255)
    d.rounded_rectangle([cx_ - cw * 0.36, cyb - cw * 0.68, cx_ + cw * 0.36, cyb - cw * 0.38], radius=cw * 0.1, fill=255)
    c.paint(c.arr(img), "#1c1528" if not n else "#06060c")
    for side in (-1, 1):
        lx = cx_ + side * cw * 0.36
        ly = cyb - cw * 0.24
        img, d = c.layer()
        d.rounded_rectangle([lx - cw * 0.09, ly - cw * 0.04, lx + cw * 0.09, ly + cw * 0.04], radius=cw * 0.03, fill=255)
        c.paint(c.arr(img), "#ff2e4d")
        c.glow(lx, ly, c.u(0.03), "#ff2244", 0.9 if n else 0.5)
        if n:
            refl = np.exp(-(((c.xs - lx) / c.u(0.012)) ** 2)) * smoothstep(cyb, cyb + c.u(0.02), c.ys) * \
                np.exp(-np.maximum(c.ys - cyb, 0) / c.u(0.25))
            c.screen(refl * road, "#ff2e4d", 0.6)


def lightning(c, x0, y0, x1, y1, rough, depth, d, width, rng):
    if depth == 0:
        d.line([(x0, y0), (x1, y1)], fill=255, width=max(1, int(width)))
        return
    mx = (x0 + x1) / 2 + rng.gauss(0, 1) * rough
    my = (y0 + y1) / 2 + rng.gauss(0, 1) * rough * 0.3
    lightning(c, x0, y0, mx, my, rough / 2, depth - 1, d, width, rng)
    lightning(c, mx, my, x1, y1, rough / 2, depth - 1, d, width, rng)
    if depth >= 4 and rng.random() < 0.45:
        ang = math.atan2(y1 - y0, x1 - x0) + rng.choice([-1, 1]) * rng.uniform(0.4, 0.9)
        L = math.hypot(x1 - x0, y1 - y0) * rng.uniform(0.3, 0.6)
        lightning(c, mx, my, mx + math.cos(ang) * L, my + math.sin(ang) * L, rough / 2, depth - 2, d, width * 0.55, rng)


@theme("storm", "night")
def storm(c):
    n = c.night
    hz = c.y(c.pick(0.66, 0.7))
    if n:
        c.fill(c.vcolor([(0, "#05060c"), (0.7, "#121a2c"), (1, "#22304a")], 0, hz))
    else:
        c.fill(c.vcolor([(0, "#4a5564"), (0.7, "#7d8996"), (1, "#a9b4bf")], 0, hz))
    bx = c.x(0.62)
    if n:
        c.glow(bx, c.y(0.25), c.u(0.45), "#7f7cff", 0.55)
    clouds = norm01(c.fbm2(2.5, 6, rng=c.ngeo))
    puff = norm01(c.fbm2(6, 4, rng=c.ngeo))
    cm = smoothstep(0.3, 0.75, clouds * 0.7 + puff * 0.3) * (1 - smoothstep(hz * 0.55, hz * 0.95, c.ys))
    lit = np.clip(1 - np.abs(c.xs - bx) / c.u(0.7), 0, 1) * (1 - c.ys / c.H)
    if n:
        ccol = mix("#0b0f1c", "#3b3f7a", (lit * puff)[..., None])
    else:
        ccol = mix("#3a4350", "#d5dbe2", (puff ** 1.5)[..., None])
    c.paint(cm, ccol, 0.95)
    # şimşek
    img, d = c.layer()
    rng = random.Random(seed_for("storm-bolt"))
    lightning(c, bx, c.y(0.18), bx - c.u(0.12), hz, c.u(0.16), 7, d, SS * 2.2, rng)
    bolt = c.arr(img)
    if n:
        c.screen(c.arr(img, SS * 18), "#8f8cff", 1.4)
        c.screen(c.arr(img, SS * 5), "#c9c7ff", 1.2)
        c.screen(bolt, "#ffffff", 1.0)
    else:
        c.screen(c.arr(img, SS * 8), "#ffffff", 0.6)
        c.screen(bolt, "#ffffff", 0.9)
    # deniz
    sea = c.vcolor([(0, "#1b2a3a" if not n else "#0b1220"), (1, "#0e1824" if not n else "#04070d")], hz, c.H)
    c.paint(under(c, hz), sea)
    img, d = c.layer()
    for k in range(int(140 * c.area)):
        y = hz + (c.H - hz) * c.geo.random() ** 1.6
        x = c.geo.uniform(0, c.W)
        depth = (y - hz) / (c.H - hz)
        L = c.u(0.03 + 0.14 * depth)
        pts = [(x + L * tt, y - c.u(0.001 + 0.003 * depth) * math.sin(tt * math.pi)) for tt in np.linspace(0, 1, 10)]
        d.line(pts, fill=int(120 + 135 * depth), width=max(1, int(SS * (0.6 + 1.6 * depth))))
    c.paint(c.arr(img, SS * 0.5), "#c9d6e2" if not n else "#6d78b5", 0.55)
    if n:
        refl = np.exp(-((c.xs - (bx - c.u(0.12))) / c.u(0.1)) ** 2) * under(c, hz) * np.exp(-(c.ys - hz) / c.u(0.3))
        c.screen(refl, "#8f8cff", 0.5)
    # yağmur
    img, d = c.layer()
    for _ in range(int(900 * c.area)):
        x, y = c.fx.uniform(-c.u(0.1), c.W), c.fx.uniform(0, c.H)
        L = c.u(c.fx.uniform(0.02, 0.05))
        d.line([(x, y), (x + L * 0.25, y + L)], fill=int(255 * c.fx.uniform(0.3, 0.8)), width=max(1, int(SS * 0.8)))
    c.screen(c.arr(img), "#cdd8ff" if n else "#e6edf4", 0.35)


# ---- Sade ve şık -------------------------------------------------------------

def paper_texture(c, strength):
    fine = norm01(c.fbm2(90, 2, rng=c.ngeo)) - 0.5
    coarse = norm01(c.fbm2(6, 4, rng=c.ngeo)) - 0.5
    c.px *= (1 + (fine * 0.05 + coarse * 0.04) * strength)[..., None]
    img, d = c.layer()
    for _ in range(int(500 * c.area)):
        x, y = c.geo.uniform(0, c.W), c.geo.uniform(0, c.H)
        a, L = c.geo.uniform(0, math.tau), c.u(c.geo.uniform(0.004, 0.02))
        d.line([(x, y), (x + math.cos(a) * L, y + math.sin(a) * L)], fill=int(c.geo.uniform(60, 160)), width=1)
    return c.arr(img, 0.6)


@theme("paper", "minimal")
def paper(c):
    n = c.night
    c.fill(c.vcolor([(0, "#f6f1e7" if not n else "#232326"), (1, "#efe8db" if not n else "#1b1b1e")]))
    fib = paper_texture(c, 1.0)
    c.paint(fib, "#d9cfbd" if not n else "#34343a", 0.35)
    # Üst üste iki kağıt yaprağı
    ang = math.radians(-8)
    ca, sa = math.cos(ang), math.sin(ang)
    ox, oy = c.x(0.58), c.y(c.pick(0.6, 0.64))
    u_ = (c.xs - ox) * ca + (c.ys - oy) * sa
    sheet = smoothstep(-SS, SS, u_) * np.ones((c.H, 1), np.float32)
    sh = c.arr(Image.fromarray((sheet * 255).astype(np.uint8)), c.u(0.02))
    shadow = np.roll(sh, -int(c.u(0.01)), axis=1) * (1 - sheet)
    c.paint(shadow, "#000000", 0.12 if not n else 0.35)
    c.paint(sheet, "#fbf8f1" if not n else "#2a2a2e")
    fib2 = paper_texture(c, 0.7)
    c.paint(fib2 * sheet, "#e3dac9" if not n else "#3a3a40", 0.3)
    vign = ((c.xs / c.W - 0.5) ** 2 + (c.ys / c.H - 0.5) ** 2) * 1.2
    c.paint(np.clip(vign, 0, 1), "#7a6a50" if not n else "#000000", 0.12 if not n else 0.3)


@theme("marble", "minimal")
def marble(c):
    n = c.night
    c.fill(c.vcolor([(0, "#f5f3f0" if not n else "#111114"), (1, "#ebe8e3" if not n else "#0a0a0c")]))
    cloud = norm01(c.fbm2(3, 5, rng=c.ngeo))
    c.px *= (1 + (cloud - 0.5)[..., None] * (0.06 if not n else 0.5))
    warp = norm01(c.fbm2(1.8, 6, rng=c.ngeo)) * 3.2
    warp2 = norm01(c.fbm2(4, 5, rng=c.ngeo)) * 2.2
    base = (c.xs * 0.8 + c.ys * 0.55) / c.u(0.3)
    v1 = np.abs(np.sin(base + warp))
    v2 = np.abs(np.sin(base * 2.3 + warp2 * 1.7 + 1.3))
    vein = np.exp(-v1 / 0.035) * (0.4 + 0.6 * norm01(c.fbm2(4, 3, rng=c.ngeo)))
    fine = np.exp(-v2 / 0.02) * 0.5 * smoothstep(0.4, 0.7, norm01(c.fbm2(3, 3, rng=c.ngeo)))
    soft = np.exp(-v1 / 0.2) * 0.25
    if n:
        c.paint(soft, "#2a2418", 0.6)
        c.screen(c.arr(Image.fromarray((np.clip(vein, 0, 1) * 255).astype(np.uint8)), SS * 3), "#d4a53a", 0.5)
        c.paint(vein, "#d9b04f", 0.95)
        c.paint(fine, "#a88536", 0.8)
    else:
        c.paint(soft, "#c9c4bd", 0.6)
        c.paint(vein, "#8f8a84", 0.85)
        c.paint(fine, "#b0aaa2", 0.7)
    sheen = np.exp(-(((c.xs / c.W) * 0.6 + (c.ys / c.H) * 0.4 - 0.35) / 0.25) ** 2)
    c.screen(sheen, "#ffffff", 0.18 if not n else 0.05)


@theme("mono", "minimal")
def mono(c):
    n = c.night
    bg, fg = ("#efeeea", "#141414") if not n else ("#0e0e10", "#f2f2ee")
    c.fill(c.vcolor([(0, bg), (1, "#e6e5e0" if not n else "#09090b")]))
    if c.tall:
        cx, cy, r = c.x(0.74), c.u(0.62), c.u(0.42)
    else:
        cx, cy, r = c.x(0.76), c.u(0.3), c.u(0.36)
    dist = np.sqrt((c.xs - cx) ** 2 + (c.ys - cy) ** 2)
    for rad, w, a in ((r, c.u(0.0045), 1.0), (r * 1.18, c.u(0.0018), 0.45), (r * 0.62, c.u(0.0018), 0.3)):
        m = 1 - smoothstep(w / 2 - SS * 0.7, w / 2 + SS * 0.7, np.abs(dist - rad))
        c.paint(m, fg, a)
    dot = 1 - smoothstep(c.u(0.022) - SS, c.u(0.022) + SS, np.sqrt((c.xs - (cx - r * 0.7071)) ** 2 + (c.ys - (cy + r * 0.7071)) ** 2))
    c.paint(dot, fg)
    c.paint(np.clip(((c.xs / c.W - 0.5) ** 2 + (c.ys / c.H - 0.5) ** 2) * 1.2, 0, 1), "#000000", 0.08 if not n else 0.25)


@theme("sand", "minimal")
def sand(c):
    n = c.night
    c.fill(c.vcolor([(0, "#ebe0cf" if not n else "#2b2622"), (1, "#e2d4bf" if not n else "#211d1a")]))
    h = c.fbm2(1.6, 5, rng=c.ngeo)
    h = norm01(h)
    K = 16
    f = h * K
    gy, gx = np.gradient(h)
    g = np.sqrt(gx * gx + gy * gy) * K + 1e-6
    dpx = np.abs(f - np.round(f)) / g
    lw = SS * 1.2
    lines = np.clip(1 - dpx / lw, 0, 1)
    major = (np.mod(np.round(f), 4) == 0).astype(np.float32)
    col = "#b8a587" if not n else "#6d6050"
    c.paint(lines * (0.55 + 0.45 * major), col, 0.9)
    grain = (c.nfx.random((c.H, c.W)) > 0.985).astype(np.float32)
    c.paint(grain, "#a8957a" if not n else "#3c342d", 0.25)


@theme("sage", "minimal")
def sage(c):
    n = c.night
    c.fill(c.vcolor([(0, "#d3dbc9" if not n else "#1b241f"), (1, "#c3cdb7" if not n else "#141b17")]))
    leaves = ["#93a68a", "#a9b99f", "#7f9478", "#b8c6ae"] if not n else ["#3a4b40", "#455748", "#33423a", "#506353"]
    stem_col = hexcol("#7a8a6e" if not n else "#2e3b33")
    img, d = c.rgba()

    def branch(p0, p1, p2, p3, count, size):
        pts = bezier(p0, p1, p2, p3, 60)
        d.line(pts, fill=stem_col, width=max(1, int(c.u(0.004))), joint="curve")
        for k in range(count):
            i = int((k + 0.5) / count * (len(pts) - 2))
            (x0, y0), (x1, y1) = pts[i], pts[i + 1]
            a = math.atan2(y1 - y0, x1 - x0)
            for side in (-1, 1):
                if (k + (side > 0)) % 2:
                    continue
                s = c.u(size) * (0.75 + 0.5 * (1 - k / count)) * c.geo.uniform(0.85, 1.1)
                la = a + side * math.radians(c.geo.uniform(55, 80))
                lx, ly = x0 + math.cos(la) * s * 0.9, y0 + math.sin(la) * s * 0.9
                col = hexcol(leaves[c.geo.randrange(len(leaves))])
                d.polygon(ellipse_pts(lx, ly, s * 0.95, s * 0.78, la, 24), fill=col)
                d.line([(x0, y0), (lx + math.cos(la) * s * 0.5, ly + math.sin(la) * s * 0.5)],
                       fill=blend(col, stem_col, 0.5), width=max(1, int(SS * 0.8)))

    W, H = c.W, c.H
    if c.tall:
        branch((W * 1.05, H * 0.08), (W * 0.75, H * 0.12), (W * 0.62, H * 0.3), (W * 0.48, H * 0.38), 9, 0.05)
        branch((W * 1.05, H * 0.95), (W * 0.8, H * 0.86), (W * 0.7, H * 0.78), (W * 0.55, H * 0.74), 8, 0.045)
    else:
        branch((W * 1.05, H * -0.02), (W * 0.82, H * 0.1), (W * 0.7, H * 0.32), (W * 0.52, H * 0.4), 9, 0.055)
        branch((W * 1.05, H * 1.02), (W * 0.85, H * 0.9), (W * 0.8, H * 0.78), (W * 0.66, H * 0.7), 7, 0.05)
    drop_shadow(c, img, c.u(0.004), c.u(0.008), c.u(0.01), "#000000", 0.12 if not n else 0.3)
    c.composite(img)
    fine = norm01(c.fbm2(80, 2, rng=c.ngeo)) - 0.5
    c.px *= (1 + fine * 0.03)[..., None]


# ---------------------------------------------------------------------------
# Çıktı
# ---------------------------------------------------------------------------

def seed_for(theme_id):
    return zlib.crc32(theme_id.encode()) & 0x7FFFFFFF


def render(theme_id, size, night):
    _, fn = THEMES[theme_id]
    c = Canvas(size[0], size[1], seed_for(theme_id), night)
    fn(c)
    return c.image(size)


def write_imageset(folder, name, day, night, quality):
    d = folder / f"{name}.imageset"
    d.mkdir(parents=True, exist_ok=True)
    day.save(d / f"{name}.jpg", quality=quality, optimize=True, subsampling=0 if quality >= 90 else 2)
    night.save(d / f"{name}-night.jpg", quality=quality, optimize=True, subsampling=0 if quality >= 90 else 2)
    contents = {
        "images": [
            {"filename": f"{name}.jpg", "idiom": "universal"},
            {"appearances": [{"appearance": "luminosity", "value": "dark"}],
             "filename": f"{name}-night.jpg", "idiom": "universal"},
        ],
        "info": {"author": "xcode", "version": 1},
    }
    (d / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


def ensure_catalog(folder):
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n")


def contact_sheet(items, path, cell=300):
    """items: [(etiket, gündüz, gece)] → yan yana önizleme sayfası."""
    cols = 2
    rows = len(items)
    sheet = Image.new("RGB", (cols * cell * 2 + 30, rows * (cell + 26) + 10), (30, 30, 34))
    d = ImageDraw.Draw(sheet)
    for i, (label, day, night) in enumerate(items):
        y = 10 + i * (cell + 26)
        for j, im in enumerate((day, night)):
            t = im.copy()
            t.thumbnail((cell * 2, cell))
            sheet.paste(t, (10 + j * (cell * 2 + 10), y + 20))
        d.text((10, y + 4), label, fill=(230, 230, 230))
    sheet.save(path)


# Fotoğraf temaları: görselleri kullanıcıdan gelir (tools/import_themes.py, art-src/temalar/themes.json).
# Bu betik onları çizmez ve silmez.
USER_THEMES = {t["id"] for t in json.loads((ROOT / "art-src/temalar/themes.json").read_text())}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("themes", nargs="*", help="sadece bu temalar (boşsa hepsi)")
    ap.add_argument("--preview", metavar="PNG",
                    help="assetlere yazmadan tek pafta PNG önizleme üret (her tema: gündüz/gece, kare + dikey)")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--fast", action="store_true", help="önizlemede küçük boy (hızlı)")
    args = ap.parse_args()

    if args.list:
        for tid, (fam, _) in THEMES.items():
            print(f"{tid:<12} {fam}")
        return
    ids = list(args.themes) or list(THEMES)
    # Fotoğraf temalarının görselleri kullanıcıdan gelir (tools/import_themes.py): atla, hata verme.
    skipped = [t for t in ids if t in USER_THEMES]
    if skipped:
        print("atlandı (görseli import_themes.py'den gelir):", ", ".join(skipped))
    ids = [t for t in ids if t not in USER_THEMES]
    unknown = [t for t in ids if t not in THEMES]
    if unknown:
        sys.exit(f"bilinmeyen tema: {', '.join(unknown)}")
    if not ids:
        return

    if args.preview:
        out = Path(args.preview)
        if out.suffix.lower() != ".png":
            out = out / "preview.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        sq = (512, 512) if args.fast else SQUARE
        tl = (540, 960) if args.fast else TALL
        items = []
        for tid in ids:
            day, night = render(tid, sq, False), render(tid, sq, True)
            tday, tnight = render(tid, tl, False), render(tid, tl, True)
            # kare ve dikeyi yan yana koy
            pair_d = Image.new("RGB", (sq[0] + tl[0] * sq[1] // tl[1] + 8, sq[1]), (30, 30, 34))
            pair_d.paste(day, (0, 0))
            pair_d.paste(tday.resize((tl[0] * sq[1] // tl[1], sq[1]), Image.LANCZOS), (sq[0] + 8, 0))
            pair_n = Image.new("RGB", pair_d.size, (30, 30, 34))
            pair_n.paste(night, (0, 0))
            pair_n.paste(tnight.resize((tl[0] * sq[1] // tl[1], sq[1]), Image.LANCZOS), (sq[0] + 8, 0))
            items.append((tid, pair_d, pair_n))
            print("çizildi:", tid, flush=True)
        contact_sheet(items, out, cell=260)
        print("önizleme:", out)
        return

    ensure_catalog(ART)
    ensure_catalog(SCENES)
    if not args.themes:
        # eski temaları temizle (kullanıcı temalarına dokunmadan)
        for folder in (ART, SCENES):
            for p in folder.glob("*.imageset"):
                base = p.stem.removesuffix("-thumb").removesuffix("-tall")
                if base not in USER_THEMES:
                    shutil.rmtree(p)
    for tid in ids:
        # eski düzende küçük resim Art'taydı; iki katalogda aynı ad kalmasın
        shutil.rmtree(ART / f"{tid}-thumb.imageset", ignore_errors=True)
        day, night = render(tid, SQUARE, False), render(tid, SQUARE, True)
        # Widget görseli Art'ta (uygulama + widget); küçük resim ve dikey görsel yalnızca uygulamada.
        write_imageset(ART, tid, day.resize(WIDGET, Image.LANCZOS), night.resize(WIDGET, Image.LANCZOS), 86)
        write_imageset(SCENES, f"{tid}-thumb", day.resize(THUMB, Image.LANCZOS), night.resize(THUMB, Image.LANCZOS), 82)
        tday, tnight = render(tid, TALL, False), render(tid, TALL, True)
        write_imageset(SCENES, f"{tid}-tall", tday, tnight, 82)
        print("yazıldı:", tid, flush=True)
    size = sum(p.stat().st_size for f in (ART, SCENES) for p in f.rglob("*.jpg"))
    print(f"toplam görsel boyutu: {size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
