#!/usr/bin/env python3
"""Gizli bilgi ve kişisel veri taraması.

Neye bakar:
  * GitHub / AWS / Google / Slack / Stripe / npm anahtarları, özel anahtar blokları
    (-----BEGIN ... PRIVATE KEY-----), koda yazılmış parolalar ("password=" vb.)
  * Apple: Team ID, App Store Connect anahtar dosyası (AuthKey_*.p8), issuer ID
  * Kişisel veri: e-posta adresleri, telefon numaraları
  * Hassas dosya adları (.p8, .p12, .mobileprovision, .env, GoogleService-Info.plist ...)

Nerede:
  varsayılan   git'in izlediği dosyalar + henüz eklenmemiş (yoksayılmamış) yeni dosyalar
  --history    ayrıca TÜM git geçmişi: geçmişteki her dosya sürümü (ikili dosyalar dahil),
               commit mesajları ve commit yazar/committer e-postaları

Bulunan değerler ASLA yazdırılmaz: yalnızca kural, konum, uzunluk ve parmak izi
(sha256'nın ilk 8 hanesi) görünür. Aynı değer her yerde aynı parmak iziyle çıkar;
elinizdeki bir değerle karşılaştırmak için:  printf '%s' 'DEĞER' | sha256sum

Bir satırı bilerek dışarıda bırakmak için satıra "security-scan: ignore" yazın.

Çıkış kodu: YÜKSEK bulgu varsa 1 (--strict ile ORTA bulgular da 1), yoksa 0.

Kullanım:
  python3 tools/security_scan.py               # yayımlamadan / push'tan önce
  python3 tools/security_scan.py --history     # geçmişle birlikte tam tarama
  python3 tools/security_scan.py --github      # CI: GitHub uyarısı olarak yaz
"""
import argparse
import hashlib
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HIGH, MEDIUM = "YÜKSEK", "ORTA"
IGNORE_MARK = "security-scan: ignore"

# (kural, önem, regex, değer grubu). Desenler kendi kaynak kodlarıyla eşleşmeyecek
# biçimde yazıldı; bu dosya da taranır.
_BEGIN = "-----" + "BEGIN"
RULES = [
    ("github-token", HIGH, r"\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{36,}\b", 0),
    ("github-pat", HIGH, r"\bgithub_pat_[A-Za-z0-9_]{22,}", 0),
    ("ozel-anahtar", HIGH, _BEGIN + r"(?: [A-Z0-9]+)* PRIVATE KEY(?: BLOCK)?-----", 0),
    ("pem-blogu", MEDIUM, _BEGIN + r" (?!(?:[A-Z0-9]+ )*PRIVATE KEY)[A-Z0-9 ]{3,40}-----", 0),
    ("aws-erisim-anahtari", HIGH, r"\b(?:AKIA|ASIA|ABIA|ACCA|AGPA|AIDA|AIPA|ANPA|ANVA|AROA|APKA)[A-Z0-9]{16}\b", 0),
    ("aws-gizli-anahtar", HIGH, r"(?i)aws.{0,20}?(?:secret|private).{0,20}?[\s'\"=:]([A-Za-z0-9/+=]{40})(?![A-Za-z0-9/+=])", 1),
    ("google-api-anahtari", HIGH, r"\bAIza[0-9A-Za-z_\-]{35}(?![0-9A-Za-z_\-])", 0),
    ("google-oauth", HIGH, r"\b(?:ya29\.[0-9A-Za-z_\-]{20,}|GOCSPX-[0-9A-Za-z_\-]{20,})", 0),
    ("google-servis-hesabi", HIGH, r"\"type\"\s*:\s*\"service_account\"", 0),
    ("slack-token", HIGH, r"\bxox[abposr]-[0-9A-Za-z-]{10,}", 0),
    ("stripe-anahtari", HIGH, r"\b[sr]k_live_[0-9A-Za-z]{16,}", 0),
    ("npm-token", HIGH, r"\bnpm_[A-Za-z0-9]{36}\b", 0),
    ("ai-api-anahtari", HIGH, r"\bsk-(?:ant-|proj-)[A-Za-z0-9_\-]{20,}", 0),
    # Koda yazılmış parola/anahtar: yalnızca tırnak içindeki düz değerler (değişkenler değil)
    ("parola-atamasi", HIGH,
     r"(?i)\b(?:password|passwd|pwd|passphrase|secret|api[_-]?key|access[_-]?token|auth[_-]?token|"
     r"client[_-]?secret|private[_-]?key)\b[\"']?\s*[:=]\s*[\"']([^\"'\s$]{6,})[\"']", 1),
    # .env / kabuk stili: PASSWORD=değer (değişken referansı değil)
    ("parola-atamasi", HIGH,
     r"(?m)^\s*(?:export\s+)?[A-Z0-9_]*(?:PASSWORD|PASSWD|SECRET|TOKEN|API_KEY)[A-Z0-9_]*=(?![\"']?\$)[\"']?([^\s\"'#]{6,})", 1),
    ("apple-team-id", MEDIUM,
     r"(?i:development_team|team[_ -]?id|teamid)[\"'\s]*(?:=|:|</key>\s*<string>)\s*[\"']?"
     r"((?=[A-Z0-9]*\d)(?=[A-Z0-9]*[A-Z])[A-Z0-9]{10})\b", 1),
    ("asc-anahtar-dosyasi", MEDIUM, r"\bAuthKey_([A-Z0-9]{10})\.p8\b", 1),
    ("asc-issuer-id", MEDIUM,
     r"(?i)issuer[_ -]?id\b[^\n]{0,30}?\b([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\b", 1),
]
RULES = [(n, s, re.compile(p), g) for n, s, p, g in RULES]

EMAIL = re.compile(r"(?<![\w.+-])[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.([A-Za-z]{2,})\b")
NOT_TLD = {"png", "jpg", "jpeg", "gif", "svg", "pdf", "webp", "heic", "swift", "json", "txt", "js"}
SAFE_EMAIL = re.compile(r"(?i)(?:@users\.noreply\.github\.com|^noreply@github\.com|^noreply@anthropic\.com|"
                        r"@example\.(?:com|org|net)|^git@github\.com|"
                        # Uygulamanın herkese açık geri bildirim adresi (Brand.feedbackEmail): bilerek yayında.
                        r"^eng\.feedback@gmail\.com)$")
PUBLIC_MAIL = {"gmail.com", "googlemail.com", "outlook.com", "hotmail.com", "live.com", "icloud.com",
               "me.com", "yahoo.com", "yandex.com", "yandex.com.tr", "proton.me", "protonmail.com"}
PHONE = re.compile(r"(?<![\w+.])(?:(?:\+|00)\d{1,3}[\s.-]?)?\(?0?5\d{2}\)?[\s.-]?\d{3}[\s.-]?\d{2}[\s.-]?\d{2}(?![\w.])"
                   r"|(?<![\w+.])(?:\+|00)[1-9]\d{0,2}(?:[\s.-]?\(?\d{2,4}\)?){3,5}(?![\w.])")

SENSITIVE_FILE = re.compile(
    r"(?i)(?:\.(?:p8|p12|pfx|mobileprovision|provisionprofile|cer|der|pem|key|keystore|jks|"
    r"xcprivacy-secret)$|(?:^|/)\.env(?:\.[\w-]+)?$|(?:^|/)(?:credentials|service[-_]?account[\w-]*)\.json$|"
    r"(?:^|/)GoogleService-Info\.plist$|(?:^|/)id_(?:rsa|dsa|ecdsa|ed25519)$|(?:^|/)\.(?:netrc|npmrc|pypirc)$)")


# Sıkıştırılmış görsel/ses/yazı tipi dosyaları: içerikleri rastgele bayt, gizli bilgi taşımaz;
# taramak yalnızca yanlış alarm üretir (ör. JPEG baytlarında "e-posta"). Adları yine denetlenir.
MEDIA_FILE = re.compile(r"(?i)\.(?:jpe?g|png|gif|webp|heic|ico|icns|car|ttf|otf|woff2?|mp3|m4a|wav|caf|aac|mov|mp4)$")


def fingerprint(value):
    return hashlib.sha256(value.encode("utf-8", "surrogateescape")).hexdigest()[:8]


class Report:
    def __init__(self):
        self.items, self.seen = [], set()

    def add(self, severity, rule, where, value, note="", file=None, line=None):
        key = (rule, where, fingerprint(value) if value else "")
        if key in self.seen:
            return
        self.seen.add(key)
        self.items.append(dict(severity=severity, rule=rule, where=where, note=note, file=file, line=line,
                               fp=fingerprint(value) if value else "", length=len(value) if value else 0))


def email_kind(addr):
    domain = addr.rsplit("@", 1)[1].lower()
    return f"kişisel ({domain})" if domain in PUBLIC_MAIL else "özel alan adı"


KEY_BODY = re.compile(r"[A-Za-z0-9+/=]{40,}")


def has_key_body(rest_of_line, next_lines):
    """Özel anahtar başlığının ardından base64 gövde geliyor mu (aynı satırda ya da sonraki satırlarda)?"""
    rest = rest_of_line.replace("\\n", "\n")
    return bool(KEY_BODY.search(rest)) or any(KEY_BODY.search(l) for l in next_lines)


def scan_text(text, where, report, file=None):
    """Metni satır satır tarar; where='yol' ise satır numarası eklenir."""
    lines = text.splitlines()
    # Çok satırlı plist durumları (<key>teamID</key>\n<string>…) için satırları birleştirerek de bak
    for idx, line in enumerate(lines, 1):
        if IGNORE_MARK in line:
            continue
        window = line if idx == len(lines) else line + "\n" + lines[idx]
        loc = f"{where}:{idx}"
        for name, sev, rx, grp in RULES:
            target = window if name == "apple-team-id" else line
            for m in rx.finditer(target):
                if name == "apple-team-id" and m.start() >= len(line):
                    continue
                if name == "ozel-anahtar" and not has_key_body(line[m.end():], lines[idx:idx + 3]):
                    continue  # yalnızca başlıktan söz ediliyor (ör. belgede), anahtarın kendisi yok
                report.add(sev, name, loc, m.group(grp), file=file, line=idx)
        for m in EMAIL.finditer(line):
            addr = m.group(0)
            if m.group(1).lower() in NOT_TLD or SAFE_EMAIL.search(addr):
                continue
            report.add(MEDIUM, "e-posta", loc, addr, note=email_kind(addr), file=file, line=idx)
        for m in PHONE.finditer(line):
            digits = re.sub(r"\D", "", m.group(0))
            if 10 <= len(digits) <= 15:
                report.add(MEDIUM, "telefon", loc, m.group(0), file=file, line=idx)


def git(*args, binary=False):
    out = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, check=True)
    return out.stdout if binary else out.stdout.decode("utf-8", "surrogateescape")


def scan_worktree(report, explicit=None):
    if explicit:  # elle verilen dosya/klasörler (git dışı da olabilir)
        files, base = [], Path.cwd()
        for p in map(Path, explicit):
            files += [str(f) for f in sorted(p.rglob("*")) if f.is_file()] if p.is_dir() else [str(p)]
        tracked = set(files)
    else:
        base = ROOT
        files = git("ls-files", "-z", "--cached", "--others", "--exclude-standard").split("\0")
        tracked = set(git("ls-files", "-z").split("\0"))
    count = 0
    for rel in sorted(f for f in files if f):
        path = base / rel
        label = rel if rel in tracked else f"{rel} (henüz eklenmemiş)"
        if SENSITIVE_FILE.search(rel):
            report.add(HIGH, "hassas-dosya", label, None, note="bu dosya repoda olmamalı")
        if not path.is_file() or MEDIA_FILE.search(rel):
            continue
        data = path.read_bytes()
        count += 1
        scan_text(data.decode("utf-8", "surrogateescape") if b"\0" not in data[:8000] else data.decode("latin-1"),
                  label, report, file=rel)
    return count


def scan_history(report):
    # Geçmişteki her nesne (dosya sürümü, ağaç, etiket) ve ilk görüldüğü yol
    paths = {}
    for line in git("rev-list", "--objects", "--all").splitlines():
        sha, _, path = line.partition(" ")
        paths.setdefault(sha, path)
    for path in set(paths.values()):
        if path and SENSITIVE_FILE.search(path):
            report.add(HIGH, "hassas-dosya", f"geçmiş: {path}", None, note="geçmişte bu dosya var")
    batch = subprocess.run(["git", "-C", str(ROOT), "cat-file", "--batch"],
                           input="".join(f"{sha}\n" for sha in paths).encode(),
                           capture_output=True, check=True).stdout
    pos, blobs = 0, 0
    while pos < len(batch):
        header_end = batch.index(b"\n", pos)
        header = batch[pos:header_end].decode().split()
        if len(header) != 3:  # "<sha> missing"
            pos = header_end + 1
            continue
        sha, kind, size = header
        body = batch[header_end + 1:header_end + 1 + int(size)]
        pos = header_end + 1 + int(size) + 1
        if kind not in ("blob", "tag") or MEDIA_FILE.search(paths.get(sha) or ""):
            continue
        blobs += 1
        text = body.decode("latin-1") if b"\0" in body[:8000] else body.decode("utf-8", "surrogateescape")
        scan_text(text, f"geçmiş {sha[:7]} {paths.get(sha) or kind}", report)
    # Commit mesajları
    commits = 0
    for chunk in git("log", "--all", "--format=%H%x1f%B%x1e").split("\x1e"):
        if "\x1f" not in chunk:
            continue
        sha, msg = chunk.strip("\n").split("\x1f", 1)
        commits += 1
        scan_text(msg, f"commit mesajı {sha[:7]}", report)
    # Yazar / committer kimlikleri
    who = {}
    for line in git("log", "--all", "--format=%H%x1f%ae%x1f%ce").splitlines():
        sha, *emails = line.split("\x1f")
        for addr in emails:
            who.setdefault(addr, []).append(sha[:7])
    for addr, shas in who.items():
        if addr and not SAFE_EMAIL.search(addr):
            report.add(MEDIUM, "commit-e-postasi", f"{len(set(shas))} commit (ör. {shas[-1]})", addr,
                       note=email_kind(addr) if "@" in addr else "geçersiz adres")
    return blobs, commits


def main():
    ap = argparse.ArgumentParser(description="Gizli bilgi ve kişisel veri taraması (değerleri yazdırmaz).")
    ap.add_argument("--history", action="store_true", help="tüm git geçmişini de tara")
    ap.add_argument("--strict", action="store_true", help="ORTA bulgularda da hata kodu döndür")
    ap.add_argument("--github", action="store_true", help="GitHub Actions uyarısı olarak yaz")
    ap.add_argument("paths", nargs="*", help="git yerine yalnızca bu dosya/klasörleri tara")
    args = ap.parse_args()

    report = Report()
    try:
        files = scan_worktree(report, args.paths)
        summary = f"{files} dosya"
        if args.history:
            blobs, commits = scan_history(report)
            summary += f", geçmişte {blobs} dosya sürümü ve {commits} commit"
    except (subprocess.CalledProcessError, FileNotFoundError) as exc:
        print(f"git çalıştırılamadı: {exc}", file=sys.stderr)
        return 2

    order = {HIGH: 0, MEDIUM: 1}
    for it in sorted(report.items, key=lambda i: (order[i["severity"]], i["rule"], i["where"])):
        detail = f"değer gizlendi, {it['length']} karakter, parmak izi {it['fp']}" if it["fp"] else ""
        detail = "; ".join(x for x in (detail, it["note"]) if x)
        if args.github:
            level = "error" if it["severity"] == HIGH else "warning"
            loc = f" file={it['file']},line={it['line']}" if it["file"] else ""
            print(f"::{level}{loc}::{it['rule']} — {it['where']} ({detail})")
        else:
            print(f"[{it['severity']}] {it['rule']:<20} {it['where']}  ({detail})")
    high = sum(i["severity"] == HIGH for i in report.items)
    medium = len(report.items) - high
    print(f"\nTarandı: {summary}. Bulgu: {high} YÜKSEK, {medium} ORTA.")
    return 1 if high or (args.strict and medium) else 0


if __name__ == "__main__":
    sys.exit(main())
