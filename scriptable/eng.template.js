// Variables used by Scriptable.
// These must be at the very top of the file. Do not edit.
// icon-color: deep-purple; icon-glyph: book-open;

// eng — Günün İngilizce kelimesi (Scriptable widget)
// Bu dosya tools/build_words.py ile üretilir. Kelimeleri words/<kategori>/*.txt içinde düzenle.
//
// Kullanım:
//   • Kilit ekranı / ana ekran widget'ı: widget ekle → Scriptable → Script: eng
//   • Duvar kağıdı modu: Kestirmeler'de "Run Script (eng)" → "Set Wallpaper" (README'ye bak)
//   • Uygulamada çalıştırınca: kelimenin büyük önizlemesini gösterir

// ───────── Ayarlar ─────────
const LEVEL = 2; // 1 = Başlangıç (A1–A2), 2 = Orta (B1–B2), 3 = İleri (C1–C2)
const CHANGE_EVERY_MINUTES = 15; // widget'taki kelime kaç dakikada bir değişsin
const COLORS = {
  top: "#1E1B4B",
  bottom: "#4C1D95",
  word: "#FFFFFF",
  ipa: "#C7D2FE",
  tr: "#FDE68A",
  example: "#E0E7FF",
};

// ───────── Kelimeler (otomatik eklenir) ─────────
const ALL_WORDS = /*WORDS*/[];
const POS = { n: "isim", v: "fiil", adj: "sıfat", adv: "zarf", phr: "kalıp", prep: "edat", conj: "bağlaç", pron: "zamir", int: "ünlem", abbr: "kısaltma" };
const WORDS = (() => {
  const picked = ALL_WORDS.filter((x) => x.l === LEVEL);
  return (picked.length ? picked : ALL_WORDS).map((x) => ({ word: x.w, type: POS[x.p] || x.p, tr: x.t, example: x.e }));
})();

// ───────── Kelime seçimi ─────────

// Sabit tohumlu karıştırma: tüm widget'lar aynı anda aynı kelimeyi gösterir.
function mulberry32(seed) {
  return function () {
    seed |= 0;
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function shuffledOrder(round) {
  const rand = mulberry32(20261205 + round * 7919);
  const order = WORDS.map((_, i) => i);
  for (let i = order.length - 1; i > 0; i--) {
    const j = Math.floor(rand() * (i + 1));
    [order[i], order[j]] = [order[j], order[i]];
  }
  return order;
}

// n. kelime: her tur listeyi farklı karıştırır, hepsi bitmeden tekrar yok.
function wordAt(n) {
  const round = Math.floor(n / WORDS.length);
  return WORDS[shuffledOrder(round)[n % WORDS.length]];
}

function currentSlot() {
  return Math.floor(Date.now() / (CHANGE_EVERY_MINUTES * 60 * 1000));
}

// Duvar kağıdı modu: her çalıştırmada bir sonraki kelime.
function nextWallpaperWord() {
  const key = "eng_wallpaper_index";
  const n = Keychain.contains(key) ? parseInt(Keychain.get(key), 10) + 1 : 0;
  Keychain.set(key, String(n));
  return wordAt(n);
}

function subtitle(w) {
  return w.type || "";
}

// ───────── Widget ─────────

function addText(stack, text, font, color, opts = {}) {
  const t = stack.addText(text);
  t.font = font;
  t.textColor = new Color(color);
  t.minimumScaleFactor = opts.minScale ?? 0.6;
  if (opts.lines) t.lineLimit = opts.lines;
  if (opts.center) t.centerAlignText();
  return t;
}

function buildWidget(w, family) {
  const widget = new ListWidget();
  const next = new Date((currentSlot() + 1) * CHANGE_EVERY_MINUTES * 60 * 1000);
  widget.refreshAfterDate = next;

  // Kilit ekranı widget'ları (sistem renklendirir)
  if (family === "accessoryInline") {
    widget.addText(`${w.word} — ${w.tr}`);
    return widget;
  }
  if (family === "accessoryCircular") {
    widget.addAccessoryWidgetBackground = true;
    const t = widget.addText(w.word);
    t.font = Font.boldSystemFont(12);
    t.minimumScaleFactor = 0.4;
    t.centerAlignText();
    return widget;
  }
  if (family === "accessoryRectangular") {
    const a = widget.addText(w.word);
    a.font = Font.boldSystemFont(16);
    a.minimumScaleFactor = 0.6;
    a.lineLimit = 1;
    const b = widget.addText(w.tr);
    b.font = Font.systemFont(13);
    b.minimumScaleFactor = 0.6;
    b.lineLimit = 2;
    return widget;
  }

  // Ana ekran widget'ları
  const g = new LinearGradient();
  g.colors = [new Color(COLORS.top), new Color(COLORS.bottom)];
  g.locations = [0, 1];
  widget.backgroundGradient = g;
  widget.setPadding(14, 16, 14, 16);

  const big = family === "large" || family === "extraLarge";
  const small = family === "small";

  widget.addSpacer();
  addText(widget, w.word, Font.boldSystemFont(big ? 40 : small ? 24 : 30), COLORS.word, { lines: 1 });
  widget.addSpacer(2);
  addText(widget, subtitle(w), Font.systemFont(small ? 11 : 13), COLORS.ipa, { lines: 1 });
  widget.addSpacer(small ? 6 : 8);
  addText(widget, w.tr, Font.semiboldSystemFont(small ? 15 : big ? 22 : 18), COLORS.tr, { lines: 2 });
  if (!small && w.example) {
    widget.addSpacer(big ? 14 : 6);
    addText(widget, `“${w.example}”`, Font.italicSystemFont(big ? 17 : 13), COLORS.example, { lines: big ? 4 : 2 });
  }
  widget.addSpacer();
  return widget;
}

// ───────── Duvar kağıdı resmi ─────────

function mix(a, b, t) {
  const ca = new Color(a), cb = new Color(b);
  const ch = (x, y) => Math.round((x + (y - x) * t) * 255).toString(16).padStart(2, "0");
  return new Color("#" + ch(ca.red, cb.red) + ch(ca.green, cb.green) + ch(ca.blue, cb.blue));
}

function buildWallpaper(w) {
  const size = Device.screenResolution();
  const W = size.width, H = size.height;
  const ctx = new DrawContext();
  ctx.size = new Size(W, H);
  ctx.respectScreenScale = false;
  ctx.opaque = true;

  // Dikey gradyan
  const steps = 80;
  for (let i = 0; i < steps; i++) {
    ctx.setFillColor(mix(COLORS.top, COLORS.bottom, i / (steps - 1)));
    ctx.fillRect(new Rect(0, Math.floor((H * i) / steps), W, Math.ceil(H / steps) + 1));
  }

  const u = W / 100;
  const x = W * 0.08, tw = W * 0.84;
  // Saatin altında kalsın diye ekranın ortasından biraz aşağıya yerleştir.
  let y = H * 0.42;
  ctx.setTextAlignedCenter();

  const line = (text, font, color, h) => {
    ctx.setFont(font);
    ctx.setTextColor(new Color(color));
    ctx.drawTextInRect(text, new Rect(x, y, tw, h));
    y += h;
  };
  line(w.word, Font.boldSystemFont(u * 13), COLORS.word, u * 17);
  line(subtitle(w), Font.systemFont(u * 4.5), COLORS.ipa, u * 10);
  line(w.tr, Font.semiboldSystemFont(u * 6.5), COLORS.tr, u * 18);
  if (w.example) line(`“${w.example}”`, Font.italicSystemFont(u * 4.8), COLORS.example, u * 22);

  return ctx.getImage();
}

// ───────── Çalıştır ─────────

if (config.runsInWidget) {
  Script.setWidget(buildWidget(wordAt(currentSlot()), config.widgetFamily));
} else if (config.runsWithSiri || config.runsInActionExtension) {
  // Kestirmeler'den çağrıldı: duvar kağıdı resmini döndür.
  const img = buildWallpaper(nextWallpaperWord());
  Script.setShortcutOutput(img);
} else {
  // Uygulama içinde: önizleme
  const w = wordAt(currentSlot());
  await buildWidget(w, "large").presentLarge();
}
Script.complete();
