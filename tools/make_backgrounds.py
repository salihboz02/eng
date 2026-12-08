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
  python3 tools/make_backgrounds.py lake sakura        # sadece bu temalar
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


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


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
