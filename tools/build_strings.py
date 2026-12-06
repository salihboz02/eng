#!/usr/bin/env python3
"""Polyglow arayüz çevirileri (8 dil).

Kaynak dil Türkçe: Swift kodundaki Türkçe metinlerin kendisi anahtardır. Çeviriler
strings/*.json dosyalarında durur; her anahtar için yedi dil (en, es, de, fr, it, ja, ko):

    "Bugün": {"en": "Today", "es": "Hoy", ...},
    "%lld kelime": {"en": {"one": "%lld word", "other": "%lld words"}, ..., "ja": "%lld語"}

Çoğul biçimi ({"one": ..., "other": ...}) yalnızca tek sayı alan anahtarlarda kullanılır.
strings/InfoPlist.json izin metinleri içindir (anahtar Info.plist anahtarı, "tr" de yazılır).

Betik şunları yapar:
  1. ios/App, ios/Shared, ios/Widget altındaki Swift dosyalarından arayüz metinlerini toplar:
     SwiftUI'nin kendiliğinden çevirdiği yerler (Text("…"), Button("…"), .navigationTitle("…"),
     .accessibilityLabel("…"), widget/App Intent başlıkları…) ve String(localized: "…").
  2. String türünde kalmış Türkçe metinleri uyarır: bunlar ekranda Türkçe kalır, String(localized:)
     ile sarılmalı. Bilerek çevrilmeyen satırın sonuna `// l10n-ignore` yazılır; her dilde aynı
     kalacak metin için Text(verbatim:) kullanılır.
  3. Çevirileri denetler: eksik dil, biçim belirteçleri (%lld, %@, %1$@…) ve çoğul biçimleri.
  4. Üretir (commit edilmez; CI derlemeden önce üretir):
       ios/Shared/<dil>.lproj/Localizable.strings (+ .stringsdict)  → uygulama ve widget
       ios/App/<dil>.lproj/InfoPlist.strings                          → izin metinleri
     Telefonun dili bu sekizinden biri değilse iOS İngilizceye düşer (CFBundleDevelopmentRegion).

Kullanım:
  python3 tools/build_strings.py             # denetle ve üret
  python3 tools/build_strings.py --check     # yalnızca denetle
  python3 tools/build_strings.py --keys      # bulunan anahtarlar ve yerleri
  python3 tools/build_strings.py --missing   # çevirisi eksik anahtarlar (JSON iskeleti)
  python3 tools/build_strings.py --strict    # uyarı varsa hata koduyla çık
  python3 tools/build_strings.py --verify-build ios/build/dd --github   # CI, derlemeden sonra
"""
from __future__ import annotations

import argparse
import bisect
import json
import pathlib
import plistlib
import re
import sys
from dataclasses import dataclass, field

ROOT = pathlib.Path(__file__).resolve().parent.parent
IOS = ROOT / "ios"
SWIFT_DIRS = [IOS / "App", IOS / "Shared", IOS / "Widget"]
STRINGS_DIR = ROOT / "strings"
INFOPLIST_JSON = STRINGS_DIR / "InfoPlist.json"
LOCALIZABLE_OUT = IOS / "Shared"
INFOPLIST_OUT = IOS / "App"

SOURCE = "tr"
LANGS = ["tr", "en", "es", "de", "fr", "it", "ja", "ko"]
TARGETS = [lang for lang in LANGS if lang != SOURCE]
FALLBACK = "en"  # bir dilde çeviri eksikse üretilen dosyaya İngilizcesi yazılır

# "… (birim)" ile biten anahtar, sayının yanındaki ayrı bir etikettir ("5" + "gün"): sayıyı
# yalnızca çoğul biçimini seçmek için alır, göstermez. Türkçesi de "tr" ile yazılır.
UNIT_SUFFIX = " (birim)"

# CLDR tam sayı çoğul kategorileri ("zero" her dilde açıkça yazılabilir).
PLURAL_CATEGORIES = {
    "tr": {"one", "other"}, "en": {"one", "other"}, "de": {"one", "other"},
    "es": {"one", "many", "other"}, "fr": {"one", "many", "other"},
    "it": {"one", "many", "other"}, "ja": {"other"}, "ko": {"other"},
}

# SwiftUI / WidgetKit / App Intents: düz metin verildiğinde LocalizedStringKey ya da
# LocalizedStringResource olarak alıp kendisi çeviren yerler. (çağrı adı → argüman etiketleri;
# None: ilk etiketsiz argüman)
AUTO = {
    "Text": {None}, "Button": {None}, "Label": {None}, "Toggle": {None}, "Picker": {None},
    "Section": {None}, "TextField": {None}, "SecureField": {None}, "Stepper": {None},
    "DatePicker": {None}, "Link": {None}, "ShareLink": {None}, "NavigationLink": {None},
    "Menu": {None}, "ContentUnavailableView": {None}, "LabeledContent": {None},
    "ProgressView": {None}, "GroupBox": {None}, "DisclosureGroup": {None},
    ".navigationTitle": {None}, ".alert": {None}, ".confirmationDialog": {None},
    ".accessibilityLabel": {None}, ".accessibilityHint": {None}, ".accessibilityValue": {None},
    ".accessibilityAction": {"named"}, ".help": {None}, ".badge": {None},
    ".configurationDisplayName": {None}, ".description": {None},
    "IntentDescription": {None}, "Parameter": {"title", "description"},
    "DisplayRepresentation": {"title", "subtitle"},
    # Projenin LocalizedStringKey alan kendi bileşenleri ("#n": n'inci etiketsiz argüman, 0'dan)
    "HelpRow": {"text"}, "Step": {"text"},
    "stepRow": {"#1", "#2"},  # LessonsView.stepRow(_ symbol:, _ title:, _ detail:)
    "stat": {"#1"},           # LessonsView.stat(_ value:, _ label:, _ symbol:)
}
WRAPPED = {"String": {"localized"}, "LocalizedStringResource": {None}, "LocalizedStringKey": {None}}
DECL_AUTO = re.compile(
    r":\s*(?:LocalizedStringResource|LocalizedStringKey|TypeDisplayRepresentation)\??\s*=\s*$")

# Arayüz metni olmayan yerler: simge, anahtar, dosya, adres…
IGNORE_LABELS = {"systemImage", "systemName", "symbol", "forKey", "forResource", "withExtension",
                 "identifier", "named", "separator", "verbatim", "subsystem", "category",
                 "suiteName", "kind", "attestation", "of", "with"}
IGNORE_CALLS = {"Image", "Color", "UIImage", "URL", "Data", "print", "fatalError", "assert",
                "assertionFailure", "precondition", "preconditionFailure", "NSPredicate",
                "Logger", ".hasPrefix", ".hasSuffix", ".contains", ".replacingOccurrences",
                ".components", ".split", ".firstRange", ".range", ".trimmingPrefix",
                "CIFilter", "DispatchQueue", "Notification.Name", "UTType", "SFSymbol"}

# İçine değişken gömülen metinlerde değişkenin biçim belirteci. Sık görülen biçimler
# otomatik tanınır (sayı, .count, aritmetik, .title/.text…); tanınmayanlar buraya yazılır.
TYPE_HINTS: dict[str, str] = {
    # Int → %lld
    **{name: "%lld" for name in (
        "xp", "words", "poolCount", "streak", "done", "journey.xp", "journey.xpToNextLevel",
        "journey.bestStreak", "QuestKind.bonus", "QuestKind.reward", "Self.weeks", "activeDays",
        "weekXP", "count", "due", "PlacementTest.length", "score.correct", "score.total", "total",
        "correct", "remaining", "left", "SkyLayout.groupSize", "entry.streak", "entry.doneCount",
        "entry.level", "level", "minutes", "DailyUsage.freeLimit", "earned", "size", "n", "value",
        "model.store.count(in: topic, level: model.settings.level, pair: pair)", "80",
        "min(index + 1, total)", "constellations")},
    # String → %@
    **{name: "%@" for name in (
        "summary", "cloud.summary", "model.backupSnapshot.summary", "detail", "when", "list", "language", "title", "cefr", "heard",
        "Brand.feedbackEmail", 'boxes.map(String.init).joined(separator: ", ")', "base", "trial",
        "perMonth", "Journey.rankName(level)", "Journey.rankName(journey.level + 1)", "trial.uppercased(with: .ui)")},
}


# ---------------------------------------------------------------- Swift taraması

@dataclass
class Literal:
    file: pathlib.Path
    start: int
    end: int
    parts: list  # [("t", ham metin) | ("i", ifade)]
    multiline: bool
    line: int = 0

    @property
    def text_parts(self) -> str:
        return "".join(t for k, t in self.parts if k == "t")

    @property
    def interpolations(self) -> list[str]:
        return [t for k, t in self.parts if k == "i"]

    def display(self) -> str:
        return "".join(t if k == "t" else "\\(" + t + ")" for k, t in self.parts)


def scan_swift(src: str):
    """Swift kaynağındaki string literalleri ve yorumların yerlerini bulur."""
    literals: list[tuple[int, int, list, bool]] = []
    skips: list[tuple[int, int]] = []  # yorumlar ve literaller
    n = len(src)

    def read_string(i: int):
        raw = 0
        while src[i] == "#":
            raw += 1
            i += 1
        multi = src.startswith('"""', i)
        quote = '"""' if multi else '"'
        i += len(quote)
        close = quote + "#" * raw
        esc = "\\" + "#" * raw
        parts, buf = [], []
        while i < n:
            if src.startswith(close, i):
                if buf:
                    parts.append(("t", "".join(buf)))
                return i + len(close), parts, multi
            if src.startswith(esc, i):
                j = i + len(esc)
                c = src[j] if j < n else ""
                if c == "(":
                    if buf:
                        parts.append(("t", "".join(buf)))
                        buf = []
                    k, depth = j + 1, 1
                    start = k
                    while k < n and depth:
                        ch = src[k]
                        if ch == '"' or (ch == "#" and src.startswith('#"', k)):
                            k, _, _ = read_string(k)
                            continue
                        if ch == "(":
                            depth += 1
                        elif ch == ")":
                            depth -= 1
                        k += 1
                    parts.append(("i", src[start:k - 1]))
                    i = k
                    continue
                if c == "u" and src.startswith("{", j + 1):
                    k = src.index("}", j)
                    buf.append(src[i:k + 1])
                    i = k + 1
                    continue
                buf.append(src[i:j + 1])
                i = j + 1
                continue
            if not multi and src[i] == "\n":
                raise ValueError("kapanmayan string")
            buf.append(src[i])
            i += 1
        raise ValueError("kapanmayan string")

    i = 0
    while i < n:
        c = src[i]
        if src.startswith("//", i):
            j = src.find("\n", i)
            j = n if j < 0 else j
            skips.append((i, j))
            i = j
            continue
        if src.startswith("/*", i):
            start, depth, i = i, 1, i + 2
            while i < n and depth:
                if src.startswith("/*", i):
                    depth += 1
                    i += 2
                elif src.startswith("*/", i):
                    depth -= 1
                    i += 2
                else:
                    i += 1
            skips.append((start, i))
            continue
        if c == '"' or (c == "#" and re.match(r'#+"', src[i:i + 6])):
            start = i
            end, parts, multi = read_string(i)
            literals.append((start, end, parts, multi))
            skips.append((start, end))
            i = end
            continue
        i += 1
    skips.sort()
    return literals, skips


SWIFT_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "0": "\0", '"': '"', "'": "'", "\\": "\\"}


def decode_text(raw: str) -> str:
    out, i = [], 0
    while i < len(raw):
        c = raw[i]
        if c == "\\" and i + 1 < len(raw):
            j = i + 1
            while j < len(raw) and raw[j] == "#":
                j += 1
            d = raw[j] if j < len(raw) else ""
            if d == "u" and raw.startswith("{", j + 1):
                k = raw.index("}", j)
                out.append(chr(int(raw[j + 2:k], 16)))
                i = k + 1
                continue
            if d in SWIFT_ESCAPES:
                out.append(SWIFT_ESCAPES[d])
                i = j + 1
                continue
        out.append(c)
        i += 1
    return "".join(out)


class Source:
    def __init__(self, path: pathlib.Path):
        self.path = path
        self.src = path.read_text(encoding="utf-8")
        raw, self.skips = scan_swift(self.src)
        self.skip_starts = [s for s, _ in self.skips]
        self.literals = []
        for start, end, parts, multi in raw:
            lit = Literal(path, start, end, parts, multi)
            lit.line = self.src.count("\n", 0, start) + 1
            self.literals.append(lit)

    def line_text(self, line: int) -> str:
        return self.src.split("\n")[line - 1]

    def _skip_back(self, i: int) -> int:
        """i bir literal/yorumun içindeyse onun başından bir önceki konum."""
        k = bisect.bisect_right(self.skip_starts, i) - 1
        if k >= 0:
            s, e = self.skips[k]
            if s <= i < e:
                return s - 1
        return i

    def _skip_fwd(self, i: int) -> int:
        k = bisect.bisect_right(self.skip_starts, i) - 1
        if k >= 0:
            s, e = self.skips[k]
            if s <= i < e:
                return e
        return i

    def enclosing(self, lit: Literal):
        """(çağrı adı, açılış karakteri, argüman etiketi, argüman metni, argüman sırası) ya da None."""
        src = self.src
        depth = 0
        i = lit.start - 1
        arg_start = None
        while i >= 0:
            j = self._skip_back(i)
            if j != i:
                i = j
                continue
            c = src[i]
            if c in ")]}":
                depth += 1
            elif c in "([{":
                if depth == 0:
                    break
                depth -= 1
            elif c == "," and depth == 0 and arg_start is None:
                arg_start = i + 1
            i -= 1
        if i < 0:
            return None
        opener = src[i]
        if opener == "{":
            return None
        if arg_start is None:
            arg_start = i + 1
        # argümanın sırası: açılıştan argümana kadar en üst düzeydeki virgüller
        position, depth2, t = 0, 0, i + 1
        while t < arg_start:
            j = self._skip_fwd(t)
            if j != t:
                t = j
                continue
            ch = src[t]
            if ch in "([{":
                depth2 += 1
            elif ch in ")]}":
                depth2 -= 1
            elif ch == "," and depth2 == 0:
                position += 1
            t += 1
        # argümanın sonu
        depth, k = 0, lit.end
        while k < len(src):
            j = self._skip_fwd(k)
            if j != k:
                k = j
                continue
            c = src[k]
            if c in "([{":
                depth += 1
            elif c in ")]}":
                if depth == 0:
                    break
                depth -= 1
            elif c == "," and depth == 0:
                break
            k += 1
        arg = src[arg_start:k]
        label = None
        m = re.match(r"\s*([A-Za-z_][A-Za-z0-9_]*)\s*:(?!:)", arg)
        if m:
            label = m.group(1)
            arg_expr_start = arg_start + m.end()
        else:
            arg_expr_start = arg_start
        # çağrı adı
        p = i - 1
        while p >= 0 and src[p] in " \t":
            p -= 1
        q = p
        while q >= 0 and (src[q].isalnum() or src[q] == "_"):
            q -= 1
        name = src[q + 1:p + 1]
        if name and q >= 0 and src[q] == ".":
            name = "." + name
        prev = src[q] if q >= 0 else ""
        if opener == "[":
            subscript = bool(name) or prev in ")]?!"
            return ("[]" if subscript else "[", opener, label, (arg_expr_start, k), position)
        return (name, opener, label, (arg_expr_start, k), position)

    def expr_with_placeholders(self, start: int, end: int) -> str:
        out, i = [], start
        for s, e in self.skips:
            if e <= start or s >= end:
                continue
            out.append(self.src[i:max(i, s)])
            out.append("§" if self.src[s] in '"#' else " ")
            i = e
        out.append(self.src[i:end])
        return re.sub(r"\s+", " ", "".join(out)).strip()


def find_top(expr: str, token: str) -> int:
    depth = 0
    for i, c in enumerate(expr):
        if c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        elif depth == 0 and expr.startswith(token, i):
            return i
    return -1


def pure_literal(expr: str) -> bool:
    """Argüman yalnızca literal mi (ya da dalları literal olan ?: ifadesi)?"""
    expr = expr.strip()
    while expr.startswith("(") and expr.endswith(")") and find_top(expr[1:-1], ")") < 0:
        expr = expr[1:-1].strip()
    if expr == "§":
        return True
    q = find_top(expr, " ? ")
    if q < 0:
        return False
    rest = expr[q + 3:]
    c = find_top(rest, " : ")
    if c < 0:
        return False
    return pure_literal(rest[:c]) and pure_literal(rest[c + 3:])


def has_letter(text: str) -> bool:
    return any(ch.isalpha() for ch in text)


def looks_like_ui(text: str) -> bool:
    """Kodda bırakılmış bir arayüz metnine benziyor mu? (simge/anahtar adlarını eler)"""
    if any(ch.isalpha() and ord(ch) > 127 for ch in text):
        return True
    if len(re.findall(r"[A-Za-z]{2,}", text)) >= 2 and re.search(r"[A-Za-z]\s+[A-Za-z]", text):
        return True
    for word in re.findall(r"[A-Za-z]+", text):
        if len(word) >= 3 and any(ch.islower() for ch in word):
            if " " in text.strip() or re.fullmatch(r"[A-Z][a-z]+", word):
                return True
    return False


def classify(source: Source, lit: Literal) -> str:
    """auto | wrapped | ignored | bare | none"""
    line = source.line_text(lit.line)
    if "l10n-ignore" in line:
        return "ignored"
    if not has_letter(lit.text_parts):
        return "none"
    before = source.src[max(0, lit.start - 160):lit.start]
    stripped = before.rstrip()
    if re.search(r"(?:==|!=|~=)$", stripped) or re.search(r"\bcase$", stripped):
        return "ignored"
    if re.search(r"\bcase\b[^\n:]*,$", stripped):  # case "a", "b":
        return "ignored"
    if DECL_AUTO.search(before):
        return "auto"
    enc = source.enclosing(lit)
    if enc:
        name, opener, label, (a, b), position = enc
        bare_name = name.lstrip(".")
        if opener == "[" and name == "[]":
            return "ignored"
        if label in IGNORE_LABELS or name in IGNORE_CALLS or bare_name in IGNORE_CALLS:
            return "ignored"
        if name in WRAPPED and label in WRAPPED[name]:
            return "wrapped"
        allowed = AUTO.get(name) or AUTO.get(bare_name if not name.startswith(".") else name)
        if allowed is not None and (label in allowed or (label is None and f"#{position}" in allowed)):
            expr = source.expr_with_placeholders(a, b)
            if pure_literal(expr):
                return "auto"
            return "bare"
    return "bare" if looks_like_ui(lit.text_parts) else "none"


# ---------------------------------------------------------------- anahtarlar

FORMAT_RE = re.compile(r"%(?:(\d+)\$)?([-+ #0']*)(\d+|\*)?(?:\.(\d+|\*))?(hh|h|ll|l|q|L|z|t|j)?([@dDiuUxXoOfFeEgGcCsSpaA%])")


def infer_specifier(expr: str) -> str | None:
    e = re.sub(r"\s+", " ", expr.strip())
    if e in TYPE_HINTS:
        return TYPE_HINTS[e]
    m = re.search(r',\s*specifier:\s*"([^"]+)"', e)
    if m:
        return m.group(1)
    if re.search(r",\s*(format|style):", e):
        return "%@"
    if re.match(r"(Image|Text)\(", e):
        return "%@"
    if re.fullmatch(r"\d+", e):
        return "%lld"
    if re.search(r"\.count$", e):
        return "%lld"
    if re.search(r"\.(title|shortTitle|text|meaning|shortMeaning|flag|localizedDescription|"
                 r"displayPrice|version|name|nativeName|nameInSentence|exampleMeaning)$", e):
        return "%@"
    top = e
    while True:  # parantez içlerini at: rankName(level + 1) bir sayı değil
        stripped = re.sub(r"\([^()]*\)", "()", top)
        if stripped == top:
            break
        top = stripped
    if '"' not in e and re.search(r"[A-Za-z_\]]\s*[-+*/%]\s*[A-Za-z0-9_(]", top):
        return "%lld"
    return None


@dataclass
class Key:
    key: str
    places: list = field(default_factory=list)  # (dosya, satır, sınıf)


def literal_key(lit: Literal, problems: list) -> str | None:
    if lit.multiline:
        problems.append((lit, "çok satırlı metin çevrilemez; tek satıra al"))
        return None
    interp = bool(lit.interpolations)
    out = []
    for kind, value in lit.parts:
        if kind == "t":
            text = decode_text(value)
            out.append(text.replace("%", "%%") if interp else text)
        else:
            spec = infer_specifier(value)
            if spec is None:
                problems.append((lit, f"\\({value}) için biçim bilinmiyor; TYPE_HINTS'e ekle"))
                return None
            out.append(spec)
    return "".join(out)


def collect():
    sources = []
    for d in SWIFT_DIRS:
        for path in sorted(d.rglob("*.swift")):
            sources.append(Source(path))
    keys: dict[str, Key] = {}
    bare, problems = [], []
    counts = {"auto": 0, "wrapped": 0, "ignored": 0, "bare": 0, "none": 0}
    for source in sources:
        for lit in source.literals:
            kind = classify(source, lit)
            counts[kind] += 1
            if kind in ("auto", "wrapped"):
                if not has_letter(lit.text_parts):
                    continue
                key = literal_key(lit, problems)
                if key is None:
                    continue
                keys.setdefault(key, Key(key)).places.append((lit.file, lit.line, kind))
            elif kind == "bare":
                bare.append(lit)
    return sources, keys, bare, problems, counts


# ---------------------------------------------------------------- çeviriler

def load_translations(problems: list):
    table: dict[str, dict] = {}
    origin: dict[str, str] = {}
    for path in sorted(STRINGS_DIR.glob("*.json")):
        if path == INFOPLIST_JSON:
            continue
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as exc:
            problems.append((None, f"{path.name}: JSON hatası: {exc}"))
            continue
        for key, value in data.items():
            if key.startswith("//"):
                continue
            if key in table:
                problems.append((None, f"{path.name}: '{key}' {origin[key]} dosyasında da var"))
                continue
            if not isinstance(value, dict):
                problems.append((None, f"{path.name}: '{key}' değeri dil sözlüğü olmalı"))
                continue
            table[key] = value
            origin[key] = path.name
    return table, origin


def specifiers(text: str):
    """[(konum veya None, tür)] — %% hariç."""
    out = []
    for m in FORMAT_RE.finditer(text):
        if m.group(6) == "%":
            continue
        conv = m.group(6)
        length = m.group(5) or ""
        kind = "@" if conv == "@" else ("int" if conv in "dDiuUxXoOc" else
                                        "float" if conv in "fFeEgGaA" else conv + length)
        out.append((int(m.group(1)) if m.group(1) else None, kind))
    return out


def check_format(key: str, value: str) -> str | None:
    want = [k for _, k in specifiers(key)]
    got = specifiers(value)
    if any(pos is not None for pos, _ in got):
        types = {}
        seq = 0
        for pos, kind in got:
            if pos is None:
                seq += 1
                pos = seq
            if pos in types and types[pos] != kind:
                return "aynı konum iki farklı türde"
            types[pos] = kind
        have = [types.get(i + 1) for i in range(len(want))]
        if have != want or len(types) != len(want):
            return f"belirteçler uyuşmuyor (anahtar {want}, çeviri {[types.get(i + 1) for i in range(max(types) if types else 0)]})"
    else:
        if [k for _, k in got] != want:
            return f"belirteçler uyuşmuyor (anahtar {want}, çeviri {[k for _, k in got]})"
    stray = re.sub(FORMAT_RE, "", value)
    if want and "%" in stray:
        return "tek başına % var; yüzde işareti için %% yaz"
    return None


def validate(keys: dict, table: dict, problems: list, warnings: list):
    for key, entry in table.items():
        for lang, value in entry.items():
            if lang.startswith("_"):
                continue
            if lang not in LANGS:
                problems.append((None, f"'{key}': bilinmeyen dil '{lang}'"))
                continue
            variants = value if isinstance(value, dict) else {"": value}
            if isinstance(value, dict):
                nums = [k for k in (k for _, k in specifiers(key)) if k == "int"]
                if len(specifiers(key)) != 1 or len(nums) != 1:
                    problems.append((None, f"'{key}' [{lang}]: çoğul biçimi yalnızca tek sayı alan anahtarda olur"))
                    continue
                allowed = PLURAL_CATEGORIES[lang] | {"zero"}
                if "other" not in value or set(value) - allowed:
                    problems.append((None, f"'{key}' [{lang}]: çoğul kategorileri {sorted(value)} (izinli: {sorted(allowed)}, 'other' şart)"))
                    continue
            for cat, text in variants.items():
                if not isinstance(text, str) or not text.strip():
                    problems.append((None, f"'{key}' [{lang}{'/' + cat if cat else ''}]: boş çeviri"))
                    continue
                if cat and key.endswith(UNIT_SUFFIX) and not specifiers(text):
                    continue  # birim etiketi: sayı yanında ayrıca yazılıyor
                err = check_format(key, text)
                if err:
                    problems.append((None, f"'{key}' [{lang}{'/' + cat if cat else ''}]: {err}"))
    for key, entry in table.items():
        if key.endswith(UNIT_SUFFIX) and not isinstance(entry.get(SOURCE), dict):
            problems.append((None, f"'{key}': birim etiketinin Türkçesi de çoğul sözlüğü olarak yazılmalı (\"tr\": {{\"other\": …}})"))
    for key, info in keys.items():
        entry = table.get(key)
        if entry is None:
            f, line, _ = info.places[0]
            warnings.append((f, line, f"çevirisi yok: {key!r}"))
            continue
        missing = [lang for lang in TARGETS if lang not in entry]
        if missing:
            f, line, _ = info.places[0]
            warnings.append((f, line, f"{', '.join(missing)} çevirisi eksik: {key!r}"))
    for key in table:
        if key not in keys:
            warnings.append((None, 0, f"kodda kullanılmayan çeviri: {key!r}"))


# ---------------------------------------------------------------- üretim

def strings_escape(text: str) -> str:
    return (text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
            .replace("\t", "\\t").replace("\r", "\\r"))


HEADER = "/* Üretilmiş dosya: python3 tools/build_strings.py — elle düzenleme; kaynak strings/*.json */\n"


def value_for(entry: dict | None, key: str, lang: str):
    if lang == SOURCE:
        return entry.get(SOURCE, key) if entry else key
    if entry and lang in entry:
        return entry[lang]
    if entry and FALLBACK in entry:
        return entry[FALLBACK]
    return key


def plural_dict(key: str, forms: dict) -> dict:
    spec = next(m for m in FORMAT_RE.finditer(key) if m.group(6) != "%")
    value_type = (spec.group(5) or "") + spec.group(6)
    rule = {"NSStringFormatSpecTypeKey": "NSStringPluralRuleType",
            "NSStringFormatValueTypeKey": value_type}
    rule.update({cat: text for cat, text in forms.items()})
    return {"NSStringLocalizedFormatKey": "%#@count@", "count": rule}


def generate(keys: dict, table: dict, info_table: dict) -> list[pathlib.Path]:
    written = []
    for lang in LANGS:
        folder = LOCALIZABLE_OUT / f"{lang}.lproj"
        folder.mkdir(parents=True, exist_ok=True)
        lines, plurals = [HEADER], {}
        for key in sorted(keys):
            value = value_for(table.get(key), key, lang)
            if isinstance(value, dict):
                plurals[key] = plural_dict(key, value)
                value = value["other"]
            lines.append(f'"{strings_escape(key)}" = "{strings_escape(value)}";\n')
        path = folder / "Localizable.strings"
        path.write_text("".join(lines), encoding="utf-8")
        written.append(path)
        dict_path = folder / "Localizable.stringsdict"
        if plurals:
            dict_path.write_bytes(plistlib.dumps(plurals, sort_keys=True))
            written.append(dict_path)
        elif dict_path.exists():
            dict_path.unlink()
    for lang in LANGS:
        folder = INFOPLIST_OUT / f"{lang}.lproj"
        folder.mkdir(parents=True, exist_ok=True)
        lines = [HEADER]
        for key in sorted(info_table):
            entry = info_table[key]
            value = entry.get(lang) or entry.get(FALLBACK)
            if value:
                lines.append(f'"{key}" = "{strings_escape(value)}";\n')
        path = folder / "InfoPlist.strings"
        path.write_text("".join(lines), encoding="utf-8")
        written.append(path)
    return written


def load_infoplist(problems: list) -> dict:
    if not INFOPLIST_JSON.exists():
        return {}
    data = json.loads(INFOPLIST_JSON.read_text(encoding="utf-8"))
    table = {k: v for k, v in data.items() if not k.startswith("//")}
    for key, entry in table.items():
        missing = [lang for lang in LANGS if lang not in entry]
        if missing:
            problems.append((None, f"InfoPlist.json '{key}': {', '.join(missing)} eksik"))
    return table


# ---------------------------------------------------------------- CI doğrulaması

def collect_stringsdata(root: pathlib.Path) -> dict[str, list[str]]:
    found: dict[str, list[str]] = {}

    def walk(node, source):
        if isinstance(node, dict):
            if isinstance(node.get("key"), str) and ("location" in node or "comment" in node):
                found.setdefault(node["key"], []).append(source)
            for value in node.values():
                walk(value, source)
        elif isinstance(node, list):
            for value in node:
                walk(value, source)

    for path in root.rglob("*.stringsdata"):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            continue
        walk(data.get("tables", data), pathlib.Path(str(data.get("source", path.name))).name)
    return found


def verify_build(derived: pathlib.Path, keys: dict, table: dict, gh: bool) -> int:
    notes = []
    products = derived / "Build" / "Products"
    apps = list(products.glob("*-iphoneos/Eng.app")) or list(products.glob("*/Eng.app"))
    if not apps:
        notes.append("Eng.app bulunamadı; dil klasörleri denetlenemedi")
    for app in apps:
        bundles = [app] + list(app.glob("PlugIns/*.appex"))
        for bundle in bundles:
            for lang in LANGS:
                if not (bundle / f"{lang}.lproj" / "Localizable.strings").exists():
                    notes.append(f"{bundle.name}: {lang}.lproj/Localizable.strings yok")
        for lang in LANGS:
            if not (app / f"{lang}.lproj" / "InfoPlist.strings").exists():
                notes.append(f"{app.name}: {lang}.lproj/InfoPlist.strings yok")
    extracted = collect_stringsdata(derived)
    if not extracted:
        notes.append("Derleyicinin çıkardığı metin bulunamadı (*.stringsdata yok; SWIFT_EMIT_LOC_STRINGS?)")
    # Harfsiz anahtarlar ("%lld/%lld", "“%@”", "") çevrilmez: tabloda yoksa iOS anahtarın kendisini gösterir.
    missing = sorted(k for k in extracted if k not in table and has_letter(FORMAT_RE.sub("", k)))
    for key in missing:
        notes.append(f"derleyici bu metni buldu ama çevirisi yok: {key!r} ({', '.join(sorted(set(extracted[key])))})")
    print(f"Derleyicinin bulduğu metin: {len(extracted)}, çevirisi olmayan: {len(missing)}, "
          f"bu betiğin bulduğu anahtar: {len(keys)}")
    for note in notes:
        print(("::warning::" if gh else "UYARI: ") + note)
    return 0


# ---------------------------------------------------------------- ana akış

def rel(path) -> str:
    try:
        return str(pathlib.Path(path).relative_to(ROOT))
    except ValueError:
        return str(path)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--check", action="store_true", help="yalnızca denetle, dosya yazma")
    ap.add_argument("--keys", action="store_true", help="anahtarları yerleriyle listele")
    ap.add_argument("--missing", action="store_true", help="eksik çevirileri JSON iskeleti olarak yaz")
    ap.add_argument("--strict", action="store_true", help="uyarı varsa hata koduyla çık")
    ap.add_argument("--github", action="store_true", help="uyarıları GitHub annotation olarak yaz")
    ap.add_argument("--verify-build", metavar="DERIVED_DATA", help="CI: derleme çıktısını denetle")
    args = ap.parse_args()

    problems: list = []
    warnings: list = []
    sources, keys, bare, scan_problems, counts = collect()
    problems += scan_problems
    table, _ = load_translations(problems)
    info_table = load_infoplist(problems)

    if args.verify_build:
        return verify_build(pathlib.Path(args.verify_build), keys, table, args.github)

    if args.keys:
        for key, info in keys.items():
            places = ", ".join(f"{p.name}:{line}" for p, line, _ in info.places)
            print(f"{key!r}\t{places}")
        return 0

    for lit in bare:
        warnings.append((lit.file, lit.line,
                         f"String olarak kalmış metin (ekranda Türkçe kalır): \"{lit.display()}\" "
                         f"→ String(localized:) ile sar ya da satıra // l10n-ignore yaz"))
    validate(keys, table, problems, warnings)

    if args.missing:
        skeleton = {}
        for key in keys:
            entry = table.get(key, {})
            todo = [lang for lang in TARGETS if lang not in entry]
            if todo:
                skeleton[key] = {lang: entry.get(lang, "") for lang in TARGETS}
        print(json.dumps(skeleton, ensure_ascii=False, indent=1))
        return 0

    for lit, message in problems:
        if lit is not None:
            loc = f"{rel(lit.file)}:{lit.line}"
            print(f"::error file={loc.split(':')[0]},line={lit.line}::{message}" if args.github
                  else f"HATA {loc}: {message}")
        else:
            print(f"::error::{message}" if args.github else f"HATA: {message}")
    for path, line, message in warnings:
        if args.github:
            where = f" file={rel(path)},line={line}" if path else ""
            print(f"::warning{where}::{message}")
        else:
            loc = f"{rel(path)}:{line}: " if path else ""
            print(f"UYARI {loc}{message}")

    translated = sum(1 for k in keys if k in table and all(l in table[k] for l in TARGETS))
    print(f"Metinler: {counts['auto']} kendiliğinden çevrilen yer, {counts['wrapped']} String(localized:), "
          f"{counts['bare']} sarılmamış; {len(keys)} anahtar, {translated} tanesi 8 dilde tam. "
          f"{len(problems)} hata, {len(warnings)} uyarı.")
    if problems:
        return 1
    if not args.check:
        written = generate(keys, table, info_table)
        print(f"Yazıldı: {len(written)} dosya ({rel(LOCALIZABLE_OUT)}/*.lproj, {rel(INFOPLIST_OUT)}/*.lproj)")
    if args.strict and warnings:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
