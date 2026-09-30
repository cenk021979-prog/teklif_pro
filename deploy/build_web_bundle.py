"""Teklif Pro web istemcisini derler ve sunucu kurulum paketini üretir.

    backend\\.venv\\Scripts\\python.exe deploy\\build_web_bundle.py
    ... --skip-build     # build/web hazırsa yalnız paketle

Çıktı: dist/TeklifPro_Web_<sürüm>-<commit>[_dirty].zip (+ .sha256)
Kurulum (sunucuda): sudo /opt/teklifpro/current/install_web.sh <zip>

- Web sürümü API'yi kendi kökeninden çağırır (/api/v1, bkz.
  lib/core/constants.dart); pakete sunucu adresi gömülmez.
- CanvasKit ve fontlar CDN'den değil sunucudan yüklenir (--no-web-resources-cdn).
- Flutter derlemesi working tree'den yapılır (Windows sürümüyle aynı); kirli
  working tree'de paket adı ve WEB_VERSION "dirty" işareti taşır.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
ROOT = "TeklifPro_Web"
BUILD = REPO / "build" / "web"
REQUIRED = ("index.html", "flutter_bootstrap.js", "main.dart.js", "manifest.json")
FORBIDDEN = [
    re.compile(r"\.(db|sqlite3?|env|map|pyc)$"),
    re.compile(r"(^|/)(\.dart_tool|backups|logs)/"),
]


def git(*args: str) -> str:
    out = subprocess.run(["git", "-C", str(REPO), *args], check=True, capture_output=True)
    return out.stdout.decode("utf-8").strip()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--skip-build", action="store_true")
    parser.add_argument("--out", type=Path, default=REPO / "dist")
    args = parser.parse_args()

    pubspec = (REPO / "pubspec.yaml").read_text(encoding="utf-8")
    match = re.search(r"^version:\s*(\S+)", pubspec, re.M)
    base = match.group(1) if match else "0.0.0"
    commit = git("rev-parse", "--short", "HEAD")
    dirty = bool(git("status", "--porcelain", "--untracked-files=no"))
    version = f"{base}-{commit}" + ("-dirty" if dirty else "")
    built = dt.datetime.now().astimezone().isoformat(timespec="seconds")

    if not args.skip_build:
        flutter = shutil.which("flutter") or shutil.which("flutter.bat")
        if not flutter:
            sys.exit("flutter bulunamadı (PATH).")
        cmd = [
            flutter, "build", "web", "--release", "--no-web-resources-cdn", "--no-wasm-dry-run",
            f"--dart-define=APP_VERSION={base}",
            f"--dart-define=BUILD_COMMIT={commit}",
            f"--dart-define=BUILD_DATE={built[:16].replace('T', ' ')}",
            f"--dart-define=BUILD_DIRTY={'true' if dirty else 'false'}",
        ]
        print("$ " + " ".join(Path(cmd[0]).name if i == 0 else c for i, c in enumerate(cmd)))
        subprocess.run(cmd, cwd=REPO, check=True)

    missing = [f for f in REQUIRED if not (BUILD / f).is_file()]
    if missing:
        sys.exit(f"build/web eksik: {missing} (önce derleyin)")

    args.out.mkdir(parents=True, exist_ok=True)
    zip_path = args.out / f"TeklifPro_Web_{version.replace('+', '_')}.zip"
    files = sorted(p for p in BUILD.rglob("*") if p.is_file())
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for path in files:
            rel = path.relative_to(BUILD).as_posix()
            info = zipfile.ZipInfo(f"{ROOT}/{rel}", date_time=(2026, 1, 1, 0, 0, 0))
            info.create_system = 3  # Unix: izinler Linux'ta korunur
            info.external_attr = (0o100644 << 16)
            info.compress_type = zipfile.ZIP_DEFLATED
            zf.writestr(info, path.read_bytes())
        meta = zipfile.ZipInfo(f"{ROOT}/WEB_VERSION", date_time=(2026, 1, 1, 0, 0, 0))
        meta.create_system = 3
        meta.external_attr = (0o100644 << 16)
        zf.writestr(meta, f"{version}\ncommit: {commit}\nbuilt: {built}\napi: same-origin /api/v1\n")

    with zipfile.ZipFile(zip_path) as zf:
        bad = [n for n in zf.namelist() if any(p.search(n) for p in FORBIDDEN) or not n.startswith(ROOT + "/")]
    if bad:
        zip_path.unlink()
        sys.exit(f"Pakette olmaması gereken dosyalar: {bad[:10]}")

    digest = hashlib.sha256(zip_path.read_bytes()).hexdigest()
    zip_path.with_suffix(".zip.sha256").write_text(f"{digest}  {zip_path.name}\n", encoding="utf-8")
    size = zip_path.stat().st_size / 1024 / 1024
    print(f"{zip_path}\n{len(files) + 1} dosya · {size:.1f} MB · sha256 {digest[:16]}…")
    if dirty:
        print("UYARI: working tree kirli; paket 'dirty' işaretli.")


if __name__ == "__main__":
    main()
