#!/usr/bin/env python3
"""Uygulama ikonunu üretir: ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
S = 1024
top, bottom = (51, 46, 133), (92, 69, 199)   # widget gradyanıyla aynı

img = Image.new("RGB", (S, S))
px = img.load()
for y in range(S):
    for x in range(S):
        t = (x + y) / (2 * (S - 1))
        px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(top, bottom))

draw = ImageDraw.Draw(img)
font = None
for path in ["/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"]:
    try:
        font = ImageFont.truetype(path, 500)
    except OSError:
        pass
text = "Aa"
box = draw.textbbox((0, 0), text, font=font)
w, h = box[2] - box[0], box[3] - box[1]
draw.text(((S - w) / 2 - box[0], (S - h) / 2 - box[1] - 30), text, font=font, fill=(255, 255, 255))
# Altında ince vurgu çizgisi
draw.rounded_rectangle((S * 0.36, S * 0.74, S * 0.64, S * 0.765), radius=12, fill=(253, 230, 138))
img.save(OUT, optimize=True)
print("yazıldı:", OUT.relative_to(ROOT))
