#!/usr/bin/env python3
"""Kelime listelerini derler.

Kaynak:  words/<kategori>/*.txt
         Dosya adı rakamla başlıyorsa (1.txt, 2b.txt) seviye odur; dosya içinde
         "@1" / "@2" / "@3" satırı seviyeyi değiştirir (1 başlangıç, 2 orta, 3 ileri).
Satır:   kelime|tür|türkçe|örnek cümle      (# ile başlayan satırlar yorum)

Çıktılar:
  ios/Resources/words/<kategori>.json        iOS uygulaması + widget
  scriptable/eng.js                          Scriptable sürümü (varsayılan: daily)

Kullanım:
  python3 tools/build_words.py                     # hepsini üret
  python3 tools/build_words.py --scriptable daily travel
  python3 tools/build_words.py --check             # sadece doğrula
"""
import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORDS = ROOT / "words"
TOPICS = ["daily", "business", "engineering", "academic", "travel", "health", "love"]
POS = {"n", "v", "adj", "adv", "phr", "prep", "conj", "pron", "int", "abbr"}


def load_topic(topic):
    entries, seen, problems = [], {}, []
    files = sorted((WORDS / topic).glob("*.txt"), key=lambda p: (not p.name[0].isdigit(), p.name))
    if not files:
        problems.append(f"words/{topic}/ içinde .txt yok")
    for path in files:
        level = int(path.name[0]) if path.name[0] in "123" else None
        for no, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            line = raw.strip()
            if not line or line.startswith("#"):
                continue
            where = f"{path.relative_to(ROOT)}:{no}"
            if line in ("@1", "@2", "@3"):
                level = int(line[1])
                continue
            if level is None:
                problems.append(f"{where}: seviye belirtilmemiş (@1/@2/@3)")
                continue
            parts = [p.strip() for p in line.split("|")]
            if len(parts) != 4:
                problems.append(f"{where}: 4 alan bekleniyordu, {len(parts)} var")
                continue
            word, pos, tr, example = parts
            if not word or not tr:
                problems.append(f"{where}: kelime ya da anlam boş")
                continue
            if pos not in POS:
                problems.append(f"{where}: bilinmeyen tür '{pos}'")
            key = word.lower()
            if key in seen:
                seen[key][1].append(where)
                continue
            entry = {"w": word, "l": level, "p": pos, "t": tr, "e": example}
            seen[key] = (entry, [])
            entries.append(entry)
    dups = [(e["w"], w) for e, w in seen.values() if w]
    return entries, problems, dups


def build_scriptable(by_topic, topics):
    template = (ROOT / "scriptable/eng.template.js").read_text(encoding="utf-8")
    marker = "/*WORDS*/[]"
    assert template.count(marker) == 1, "şablonda kelime işareti yok"
    rows = []
    for t in topics:
        for e in by_topic[t]:
            rows.append("  " + json.dumps({**e, "c": t}, ensure_ascii=False))
    out = template.replace(marker, "[\n" + ",\n".join(rows) + "\n]")
    out = out.replace("// Bu dosya tools/build_words.py ile üretilir.",
                      "// OTOMATİK ÜRETİLDİ — elle düzenleme; eng.template.js'i düzenle.")
    (ROOT / "scriptable/eng.js").write_text(out, encoding="utf-8")
    return len(rows)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="sadece doğrula, dosya yazma")
    ap.add_argument("--scriptable", nargs="+", default=["daily"], choices=TOPICS,
                    help="Scriptable'a gömülecek kategoriler (varsayılan: daily)")
    args = ap.parse_args()

    by_topic, failed = {}, False
    print(f"{'kategori':<12} {'başl.':>6} {'orta':>6} {'ileri':>6} {'toplam':>7}  tekrar")
    for t in TOPICS:
        entries, problems, dups = load_topic(t)
        by_topic[t] = entries
        counts = [sum(1 for e in entries if e["l"] == l) for l in (1, 2, 3)]
        print(f"{t:<12} {counts[0]:>6} {counts[1]:>6} {counts[2]:>6} {len(entries):>7}  {len(dups)}")
        for p in problems:
            print("  HATA:", p)
            failed = True
    total = sum(len(v) for v in by_topic.values())
    print(f"{'TOPLAM':<12} {'':>6} {'':>6} {'':>6} {total:>7}")
    if failed:
        sys.exit(1)
    if args.check:
        return

    out_dir = ROOT / "ios/Resources/words"
    out_dir.mkdir(parents=True, exist_ok=True)
    for t, entries in by_topic.items():
        (out_dir / f"{t}.json").write_text(
            json.dumps(entries, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    n = build_scriptable(by_topic, args.scriptable)
    print(f"\nios/Resources/words/*.json yazıldı; scriptable/eng.js: {n} kelime ({', '.join(args.scriptable)})")


if __name__ == "__main__":
    main()
