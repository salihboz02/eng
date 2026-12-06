#!/usr/bin/env python3
"""CI: FIREBASE_PLIST_B64 secret'ından GoogleService-Info.plist yazar (docs/GIRIS.md).

Değer base64 de olabilir, dosyanın kendisi (XML) de; kopyalarken araya giren boşluk, satır sonu
ya da zsh'in satır sonu işareti (%) atılır. Secret'ın değeri hiçbir zaman yazdırılmaz; yanlışsa
yalnızca neye benzediği söylenir (JSON, web ayarı, tek anahtar...).

Secret yoksa ya da bozuksa uygulama girişsiz derlenir (uyarı). FIREBASE_STRICT=1 ise (TestFlight)
bozuk secret derlemeyi durdurur.

Kullanım: FIREBASE_PLIST_B64=... python3 tools/firebase_plist.py App/GoogleService-Info.plist
"""
import base64
import binascii
import os
import plistlib
import re
import sys

REQUIRED = ("API_KEY", "PROJECT_ID")


def decode(value):
    """Secret'ın baytları; çözülemezse None."""
    if "<plist" in value:
        return value.encode("utf-8")
    cleaned = re.sub(r"[^A-Za-z0-9+/=]", "", value).rstrip("=")
    if not cleaned:
        return None
    try:
        return base64.b64decode(cleaned + "=" * (-len(cleaned) % 4))
    except (binascii.Error, ValueError):
        return None


def describe(value, data):
    """Yanlış secret neye benziyor? (Değer yazdırılmaz.)"""
    text = value.lstrip()
    decoded = (data or b"").lstrip()
    if text.startswith("{") or decoded.startswith(b"{"):
        if '"project_info"' in text or b'"project_info"' in decoded:
            return "Android'in google-services.json dosyası gibi görünüyor; iOS uygulamasının plist dosyası gerekiyor"
        return "JSON gibi görünüyor; iOS uygulamasının GoogleService-Info.plist dosyası gerekiyor"
    if "apiKey" in text or "firebaseConfig" in text or b"apiKey" in decoded:
        return "web uygulamasının ayarı (firebaseConfig) gibi görünüyor; iOS uygulamasının plist dosyası gerekiyor"
    if re.fullmatch(r"AIza[0-9A-Za-z_\-]{20,}", text.strip()):
        return "yalnızca API anahtarı gibi görünüyor; dosyanın tamamı gerekiyor"
    return "metin eksik ya da bozuk kopyalanmış olabilir"


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "App/GoogleService-Info.plist"
    strict = os.environ.get("FIREBASE_STRICT") == "1"
    value = os.environ.get("FIREBASE_PLIST_B64", "").strip()
    if not value:
        print("FIREBASE_PLIST_B64 yok: giriş kapalı derleniyor.")
        return 0

    def fail(reason):
        if os.path.exists(path):
            os.remove(path)
        level = "error" if strict else "warning"
        tail = "" if strict else " Uygulama girişsiz derleniyor."
        print(f"::{level}::FIREBASE_PLIST_B64 kullanılamadı: {reason}. Secret'ı docs/GIRIS.md 5. adımdaki "
              f"gibi yeniden ekle (değer yazdırılmadı).{tail}")
        return 1 if strict else 0

    data = decode(value)
    try:
        plist = plistlib.loads(data) if data else None
    except Exception:  # plistlib bozuk girdide çeşitli hatalar fırlatır
        plist = None
    if not isinstance(plist, dict):
        return fail(describe(value, data))
    missing = [key for key in REQUIRED if not str(plist.get(key) or "").strip()]
    if missing:
        return fail(f"plist'te {', '.join(missing)} yok; Firebase'den indirilen GoogleService-Info.plist olmalı")
    with open(path, "wb") as handle:
        plistlib.dump(plist, handle)
    google = "açık" if plist.get("CLIENT_ID") and plist.get("REVERSED_CLIENT_ID") else \
        "kapalı (plist'te CLIENT_ID yok: Google girişini açtıktan sonra plist'i yeniden indir)"
    print(f"Firebase ayarı yazıldı (giriş açık; Google ile giriş {google}).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
