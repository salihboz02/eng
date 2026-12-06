#!/usr/bin/env python3
"""site/ klasörünü salihboz02/polyglow deposuna gönderir; GitHub Pages oradan yayınlar.

Adres: https://salihboz02.github.io/polyglow/ (QR kod, paylaşım kartları ve uygulamadaki gizlilik
bağlantısı buraya gider).

Her çalıştırmada:
  1. depo geçici bir klasöre klonlanır;
  2. içeriği site/ ile değiştirilir (.nojekyll eklenir);
  3. değişiklik varsa tek bir commit olarak gönderilir (force push yok).

Commit kimliği bu deponun yerel git ayarından (user.name / user.email) alınır. E-posta GitHub'ın
noreply adresi değilse betik durur, böylece kişisel e-posta herkese açık depoya sızmaz.

Kullanım: python3 tools/publish_site.py
"""
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
REMOTE = "https://github.com/salihboz02/polyglow.git"
URL = "https://salihboz02.github.io/polyglow/"
ENV = {**os.environ, "GIT_TERMINAL_PROMPT": "0"}


def git(*args, cwd, check=True):
    return subprocess.run(["git", *args], cwd=cwd, env=ENV, text=True, capture_output=True, check=check)


def main():
    name = git("config", "--local", "user.name", cwd=ROOT, check=False).stdout.strip()
    email = git("config", "--local", "user.email", cwd=ROOT, check=False).stdout.strip()
    if not name or not email.endswith("@users.noreply.github.com"):
        sys.exit("Durdum: bu deponun yerel git e-postası GitHub'ın noreply adresi değil "
                 "(kişisel e-posta herkese açık depoya gitmesin).")
    source = git("rev-parse", "--short", "HEAD", cwd=ROOT).stdout.strip()

    with tempfile.TemporaryDirectory() as tmp:
        work = pathlib.Path(tmp) / "polyglow"
        clone = git("clone", "--quiet", REMOTE, str(work), cwd=tmp, check=False)
        if clone.returncode != 0:
            sys.exit(f"Depo klonlanamadı ({REMOTE}):\n{clone.stderr.strip()}")
        if git("rev-parse", "--verify", "--quiet", "HEAD", cwd=work, check=False).returncode != 0:
            git("symbolic-ref", "HEAD", "refs/heads/main", cwd=work)  # boş depo: ilk dal main

        for item in work.iterdir():
            if item.name != ".git":
                shutil.rmtree(item) if item.is_dir() else item.unlink()
        for item in SITE.iterdir():
            target = work / item.name
            shutil.copytree(item, target) if item.is_dir() else shutil.copy2(item, target)
        (work / ".nojekyll").touch()

        git("add", "-A", cwd=work)
        if not git("status", "--porcelain", cwd=work).stdout.strip():
            print(f"Site zaten güncel: {URL}")
            return
        git("-c", f"user.name={name}", "-c", f"user.email={email}",
            "commit", "--quiet", "-m", f"Siteyi güncelle (eng {source})", cwd=work)
        branch = git("symbolic-ref", "--short", "HEAD", cwd=work).stdout.strip()
        push = git("push", "--quiet", "origin", f"{branch}:main", cwd=work, check=False)
        if push.returncode != 0:
            sys.exit(f"Gönderilemedi:\n{push.stderr.strip()}")
    print(f"Gönderildi. GitHub Pages 1-2 dakikada yeniler: {URL}")


if __name__ == "__main__":
    main()
