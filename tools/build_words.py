#!/usr/bin/env python3
"""Kelime listelerini derler.

Kaynak:  words/<kategori>/*.txt
         Dosya adı rakamla başlıyorsa (1.txt, 2b.txt) seviye odur; dosya içinde
         "@1" / "@2" / "@3" satırı seviyeyi değiştirir (1 başlangıç, 2 orta, 3 ileri).
Satır:   kelime|tür|türkçe|örnek cümle      (# ile başlayan satırlar yorum)
         feel*.txt: duygusal, paylaşılası kelimeler ("f": 1; widget'ta kalp çıkartması). Kelime
         kategoride zaten varsa tekrar sayılmaz, yalnızca duygusal diye işaretlenir.

Çok dilli sözlük (EN–TR dışındaki tüm dil çiftleri):
  words/lang/concepts.txt   kimlik|konu|seviye|tür|en[|feel]   (d0001|daily|1|n|dog)
                            isteğe bağlı 6. alan "feel": duygusal kelime ("f": 1)
  words/lang/<dil>.txt      kimlik|kelime|anlam|okunuş|örnek
                            aynı kimlikler, concepts.txt ile aynı sırada; okunuş yalnızca
                            ja ("ねこ · neko") ve ko ("goyangi") için, diğerlerinde boş.

Sınav paketleri (YDS, YDT, IELTS):
  words/exam/<paket>/<sıra>-<ünite>.txt     (words/exam/yds/1-verbs.txt)
                            satır: kelime|tür|türkçe|örnek|eşanlamlılar (virgülle; boş olabilir)
                            ilk veri satırı @1/@2/@3; sıra 1'den ardışık, ünite EXAM_UNITS'ten.

Çıktılar:
  ios/Resources/words/<kategori>.json        iOS uygulaması + widget
  ios/Resources/words/exam-<paket>.json      [{"u","n","w","l","p","t","e","s"}, …] (Scriptable'a girmez)
  ios/Resources/words/lang-concepts.json     [{"i","c","l","p"}, …]
  ios/Resources/words/lang-<dil>.json        {"d0001": [kelime, anlam, okunuş, örnek], …}
  scriptable/eng.js                          Scriptable sürümü (varsayılan: daily)

Kullanım:
  python3 tools/build_words.py                     # hepsini üret
  python3 tools/build_words.py --scriptable daily travel
  python3 tools/build_words.py --check             # sadece doğrula
"""
import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORDS = ROOT / "words"
TOPICS = ["daily", "business", "engineering", "academic", "travel", "health", "love"]
POS = {"n", "v", "adj", "adv", "phr", "prep", "conj", "pron", "int", "abbr"}

LANG_DIR = WORDS / "lang"
LANGS = ["en", "tr", "es", "de", "fr", "it", "ja", "ko"]
LANG_TOPICS = {"d": "daily", "t": "travel", "l": "love", "b": "business", "h": "health"}
READING_LANGS = {"ja", "ko"}

# Sınav paketleri; adlar Swift'teki paket/ünite enum'larıyla birebir aynı olmalı.
EXAM_DIR = WORDS / "exam"
EXAM_PACKS = ["yds", "ydt", "ielts"]
EXAM_UNITS = ["essentials", "verbs", "nouns", "modifiers", "connectors", "phrasal",
              "collocations", "advanced", "science", "society"]
EXAM_POS = {"n", "v", "adj", "adv", "phr", "prep", "conj"}
EXAM_FILE_RE = re.compile(r"^(\d+)-([a-z]+)\.txt$")
assert not set(EXAM_PACKS) & (set(TOPICS) | set(LANGS)), "sınav paketi adı kategori/dil adıyla çakışıyor"
assert len(set(EXAM_PACKS)) == len(EXAM_PACKS) and len(set(EXAM_UNITS)) == len(EXAM_UNITS)
MAX_EXAMPLE_WORDS = 12          # boşlukla ayrılan dillerde örnek cümle sınırı (uyarı)
ID_RE = re.compile(r"^([a-z])\d{4}$")
KANA_RE = re.compile(r"^[ぁ-ゟ゠-ヿ ]+$")
LATIN_RE = re.compile(r"^[A-Za-zāīūēōĀĪŪĒŌ' -]+$")


def load_topic(topic):
    entries, seen, problems = [], {}, []
    files = sorted((WORDS / topic).glob("*.txt"), key=lambda p: (not p.name[0].isdigit(), p.name))
    if not files:
        problems.append(f"words/{topic}/ içinde .txt yok")
    for path in files:
        feel = path.name.startswith("feel")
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
                if feel:  # zaten var: tekrar ekleme, duygusal diye işaretle
                    seen[key][0]["f"] = 1
                else:
                    seen[key][1].append(where)
                continue
            entry = {"w": word, "l": level, "p": pos, "t": tr, "e": example}
            if feel:
                entry["f"] = 1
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


def read_rows(path):
    """(konum, alanlar) çiftleri; boş satırları ve # yorumlarını atlar."""
    for no, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = raw.strip()
        if line and not line.startswith("#"):
            yield f"{path.relative_to(ROOT)}:{no}", [p.strip() for p in line.split("|")]


def load_concepts():
    path = LANG_DIR / "concepts.txt"
    concepts, problems, warnings, seen, ids = [], [], [], {}, set()
    if not path.exists():
        return concepts, [f"{path.relative_to(ROOT)} yok"], warnings
    for where, parts in read_rows(path):
        if len(parts) not in (5, 6):
            problems.append(f"{where}: 5 alan bekleniyordu, {len(parts)} var")
            continue
        cid, topic, level, pos, en = parts[:5]
        feel = len(parts) == 6 and parts[5] == "feel"
        if len(parts) == 6 and not feel:
            problems.append(f"{where}: 6. alan yalnızca 'feel' olabilir ('{parts[5]}')")
        m = ID_RE.match(cid)
        if topic not in LANG_TOPICS.values():
            problems.append(f"{where}: bilinmeyen konu '{topic}'")
        elif not m or LANG_TOPICS.get(m.group(1)) != topic:
            problems.append(f"{where}: kimlik '{cid}' '{topic}' konusuna uymuyor")
        if level not in ("1", "2", "3"):
            problems.append(f"{where}: seviye 1, 2 ya da 3 olmalı ('{level}')")
        if pos not in POS:
            problems.append(f"{where}: bilinmeyen tür '{pos}'")
        if not en:
            problems.append(f"{where}: en kelimesi boş")
        if cid in ids:
            problems.append(f"{where}: '{cid}' tekrar ediyor")
            continue
        ids.add(cid)
        key = (topic, pos, en.lower())
        if key in seen:
            warnings.append(f"{where}: '{en}' ({pos}) {topic} içinde zaten var ({seen[key]})")
        seen.setdefault(key, cid)
        concept = {"i": cid, "c": topic, "l": int(level) if level in ("1", "2", "3") else 0,
                   "p": pos, "en": en}
        if feel:
            concept["f"] = 1
        concepts.append(concept)
    return concepts, problems, warnings


def load_lang(code, concepts):
    path = LANG_DIR / f"{code}.txt"
    rows, order, problems, warnings = {}, [], [], []
    if not path.exists():
        return rows, [f"{path.relative_to(ROOT)} yok"], warnings
    known = {c["i"]: c for c in concepts}
    for where, parts in read_rows(path):
        if len(parts) != 5:
            problems.append(f"{where}: 5 alan bekleniyordu, {len(parts)} var")
            continue
        cid, word, gloss, reading, example = parts
        if cid not in known:
            problems.append(f"{where}: concepts.txt'de olmayan kimlik '{cid}'")
            continue
        if cid in rows:
            problems.append(f"{where}: '{cid}' tekrar ediyor")
            continue
        order.append(cid)
        if not word or not example:
            problems.append(f"{where}: kelime ya da örnek boş")
        if code in READING_LANGS:
            if not reading:
                problems.append(f"{where}: okunuş boş")
            elif code == "ja":
                kana, sep, romaji = reading.partition(" · ")
                if not (sep and KANA_RE.match(kana) and LATIN_RE.match(romaji)):
                    problems.append(f"{where}: okunuş 'かな · romaji' biçiminde değil: {reading}")
            elif not LATIN_RE.match(reading):
                problems.append(f"{where}: okunuş Latin harfli olmalı: {reading}")
        elif reading:
            problems.append(f"{where}: okunuş yalnızca ja/ko'da dolu olur")
        if code == "en" and word != known[cid]["en"]:
            problems.append(f"{where}: '{word}' concepts.txt'deki '{known[cid]['en']}' ile aynı değil")
        if code != "ja" and len(example.split()) > MAX_EXAMPLE_WORDS:
            warnings.append(f"{where}: örnek {len(example.split())} kelime (en çok {MAX_EXAMPLE_WORDS})")
        rows[cid] = [word, gloss, reading, example]
    missing = [c["i"] for c in concepts if c["i"] not in rows]
    if missing:
        more = " …" if len(missing) > 5 else ""
        problems.append(f"{path.relative_to(ROOT)}: {len(missing)} kavram eksik "
                        f"({', '.join(missing[:5])}{more})")
    expected = [c["i"] for c in concepts if c["i"] in rows]
    if order != expected:
        first = next(a for a, b in zip(order, expected) if a != b)
        problems.append(f"{path.relative_to(ROOT)}: sıra concepts.txt ile aynı değil (ilk fark: {first})")
    return rows, problems, warnings


def check_lang():
    """Çok dilli sözlüğü doğrular, tabloyu basar; (geçti mi, kavramlar, dil→satırlar) döner."""
    concepts, problems, warnings = load_concepts()
    topics = list(LANG_TOPICS.values())
    print(f"\nÇok dilli sözlük (words/lang)\n{'konu':<12} {'başl.':>6} {'orta':>6} {'ileri':>6} {'toplam':>7}")
    for t in topics:
        levels = [sum(1 for c in concepts if c["c"] == t and c["l"] == l) for l in (1, 2, 3)]
        print(f"{t:<12} {levels[0]:>6} {levels[1]:>6} {levels[2]:>6} {sum(levels):>7}")
    feel = sum(1 for c in concepts if c.get("f"))
    print(f"{'TOPLAM':<12} {'':>6} {'':>6} {'':>6} {len(concepts):>7}  (duygusal: {feel})\n")
    print(f"{'dil':<5}" + "".join(f"{t:>10}" for t in topics) + f"{'toplam':>9}")
    data, missing = {}, []
    for code in LANGS:
        # Sözlük yazılırken dil dosyaları tek tek gelir. Dosyası hiç olmayan dil derlemeyi
        # durdurmaz (uygulama lang-*.json'u henüz okumuyor); olan dosya ise tam denetlenir.
        if not (LANG_DIR / f"{code}.txt").exists():
            missing.append(code)
            print(f"{code:<5}" + "".join(f"{'-':>10}" for _ in topics) + f"{'yok':>9}")
            continue
        rows, p, w = load_lang(code, concepts)
        data[code] = rows
        problems += p
        warnings += w
        counts = [sum(1 for c in concepts if c["c"] == t and c["i"] in rows) for t in topics]
        print(f"{code:<5}" + "".join(f"{n:>10}" for n in counts) + f"{len(rows):>9}")
    if missing:
        warnings.append(f"henüz dosyası olmayan diller: {', '.join(missing)} "
                        "(sözlük tamamlanınca lang-*.json yazılır)")
    for w in warnings:
        print("  UYARI:", w)
    for p in problems:
        print("  HATA:", p)
    ready = not problems and not missing
    return not problems, ready, concepts, data


def write_lang(out_dir, concepts, data):
    def dump(obj):
        return json.dumps(obj, ensure_ascii=False, separators=(",", ":"))
    plain = [{k: c[k] for k in ("i", "c", "l", "p", "f") if k in c} for c in concepts]
    (out_dir / "lang-concepts.json").write_text(dump(plain), encoding="utf-8")
    for code, rows in data.items():
        ordered = {c["i"]: rows[c["i"]] for c in concepts}
        (out_dir / f"lang-{code}.json").write_text(dump(ordered), encoding="utf-8")


def load_exam(pack):
    """words/exam/<paket>/<sıra>-<ünite>.txt dosyalarını okur; (kelimeler, sorunlar) döner."""
    entries, problems, seen = [], [], {}
    folder = EXAM_DIR / pack
    if not folder.is_dir():
        return entries, [f"words/exam/{pack}/ yok"]
    files, units = [], set()
    for path in sorted(folder.iterdir()):
        if path.name.startswith("."):  # .DS_Store gibi gizli dosyalar
            continue
        name = f"{path.relative_to(ROOT)}"
        m = EXAM_FILE_RE.match(path.name)
        if not m:
            problems.append(f"{name}: dosya adı '<sıra>-<ünite>.txt' biçiminde değil")
            continue
        unit = m.group(2)
        if unit not in EXAM_UNITS:
            problems.append(f"{name}: bilinmeyen ünite '{unit}' (EXAM_UNITS)")
            continue
        if unit in units:
            problems.append(f"{name}: '{unit}' ünitesi pakette iki kez var")
            continue
        units.add(unit)
        files.append((int(m.group(1)), unit, path))
    files.sort()
    order = [n for n, _, _ in files]
    if order != list(range(1, len(files) + 1)):
        problems.append(f"words/exam/{pack}/: sıra numaraları 1'den ardışık değil ({order})")
    if not files:
        problems.append(f"words/exam/{pack}/ içinde ünite dosyası yok")
    for n, unit, path in files:
        level = None
        for where, parts in read_rows(path):
            if len(parts) == 1 and parts[0] in ("@1", "@2", "@3"):
                level = int(parts[0][1])
                continue
            if level is None:
                problems.append(f"{where}: ilk veri satırı @1/@2/@3 olmalı")
                level = 0
                continue
            if len(parts) != 5:
                problems.append(f"{where}: 5 alan bekleniyordu, {len(parts)} var")
                continue
            word, pos, tr, example, syn = parts
            if not word or word != word.lower():
                problems.append(f"{where}: kelime boş ya da küçük harf değil ('{word}')")
            if pos not in EXAM_POS:
                problems.append(f"{where}: bilinmeyen tür '{pos}' ({', '.join(sorted(EXAM_POS))})")
            if not tr or not example:
                problems.append(f"{where}: türkçe ya da örnek boş")
            if word in seen:
                problems.append(f"{where}: '{word}' pakette tekrar ediyor (ilki {seen[word]})")
                continue
            seen[word] = where
            entries.append({"u": unit, "n": n, "w": word, "l": level, "p": pos, "t": tr,
                            "e": example, "s": [x.strip() for x in syn.split(",") if x.strip()]})
    return entries, problems


def check_exams():
    """Sınav paketlerini doğrular, tabloyu basar; (geçti mi, paket→kelimeler) döner."""
    packs, ok = {}, True
    print("\nSınav paketleri (words/exam)")
    for pack in EXAM_PACKS:
        entries, problems = load_exam(pack)
        packs[pack] = entries
        print(f"\n{pack}\n{'sıra':>4} {'ünite':<14} {'seviye':>6} {'kelime':>7}")
        units = []
        for e in entries:
            if not units or units[-1][0] != (e["n"], e["u"]):
                units.append([(e["n"], e["u"]), set(), 0])
            units[-1][1].add(e["l"])
            units[-1][2] += 1
        for (n, u), levels, count in units:
            lv = "/".join(str(l) for l in sorted(levels))
            print(f"{n:>4} {u:<14} {lv:>6} {count:>7}")
        print(f"{'':>4} {'TOPLAM':<14} {'':>6} {len(entries):>7}")
        for p in problems:
            print("  HATA:", p)
            ok = False
    total = sum(len(v) for v in packs.values())
    print(f"\nSınav kelimeleri toplam: {total} ("
          + ", ".join(f"{p} {len(packs[p])}" for p in EXAM_PACKS) + ")")
    return ok, packs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="sadece doğrula, dosya yazma")
    ap.add_argument("--scriptable", nargs="+", default=["daily"], choices=TOPICS,
                    help="Scriptable'a gömülecek kategoriler (varsayılan: daily)")
    args = ap.parse_args()

    by_topic, failed = {}, False
    print(f"{'kategori':<12} {'başl.':>6} {'orta':>6} {'ileri':>6} {'toplam':>7}  tekrar  duygusal")
    for t in TOPICS:
        entries, problems, dups = load_topic(t)
        by_topic[t] = entries
        counts = [sum(1 for e in entries if e["l"] == l) for l in (1, 2, 3)]
        feel = sum(1 for e in entries if e.get("f"))
        print(f"{t:<12} {counts[0]:>6} {counts[1]:>6} {counts[2]:>6} {len(entries):>7}  {len(dups):>6}  {feel:>8}")
        for p in problems:
            print("  HATA:", p)
            failed = True
    total = sum(len(v) for v in by_topic.values())
    print(f"{'TOPLAM':<12} {'':>6} {'':>6} {'':>6} {total:>7}")
    lang_ok, lang_ready, concepts, lang_data = check_lang()
    exam_ok, exams = check_exams()
    if failed or not lang_ok or not exam_ok:
        sys.exit(1)
    if args.check:
        return

    out_dir = ROOT / "ios/Resources/words"
    out_dir.mkdir(parents=True, exist_ok=True)
    for t, entries in by_topic.items():
        (out_dir / f"{t}.json").write_text(
            json.dumps(entries, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    for pack, entries in exams.items():
        (out_dir / f"exam-{pack}.json").write_text(
            json.dumps(entries, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"ios/Resources/words/exam-*.json yazıldı: "
          f"{sum(len(v) for v in exams.values())} sınav kelimesi ({', '.join(EXAM_PACKS)})")
    n = build_scriptable(by_topic, args.scriptable)
    print(f"\nios/Resources/words/*.json yazıldı; scriptable/eng.js: {n} kelime ({', '.join(args.scriptable)})")
    if lang_ready:
        write_lang(out_dir, concepts, lang_data)
        print(f"ios/Resources/words/lang-*.json yazıldı: {len(concepts)} kavram × {len(LANGS)} dil")
    else:
        print("Çok dilli sözlük henüz tamamlanmadı; lang-*.json yazılmadı.")


if __name__ == "__main__":
    main()
