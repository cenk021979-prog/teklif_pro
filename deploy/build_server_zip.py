"""Teklif Pro sunucu paketi (TEST / PILOT) üretir.

    python deploy/build_server_zip.py            # dist/TeklifPro_Server_<surum>.zip
    python deploy/build_server_zip.py --out DIR

Paket YALNIZ git HEAD'deki commit'lenmiş dosyalardan kurulur: working tree'deki
kirli/untracked dosyalar, .env, veritabanı, yedekler, .venv, build çıktıları
pakete giremez. Paket bitince içerik taranır; yasaklı bir şey varsa paket
silinir ve hata verilir.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import re
import subprocess
import sys
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
ROOT = "TeklifPro_Server"

# (git yolu önek/dosya, paketteki yer)
BACKEND_PREFIXES = ("backend/app/", "backend/alembic/")
BACKEND_FILES = (
    "backend/alembic.ini",
    "backend/tools/backup.py",
    "backend/tools/create_user.py",
    "backend/tools/quick_quote_calculator.py",  # app içinden import ediliyor
)
SERVER_DIR = "deploy/server/"
RENAMES = {
    "deploy/server/env.example": f"{ROOT}/.env.example",
    "deploy/server/requirements-server.txt": f"{ROOT}/backend/requirements-server.txt",
}
EXECUTABLE = re.compile(r"(\.sh|/teklifpro-admin)$")
FORBIDDEN = [
    re.compile(r"(^|/)\.env$"),
    re.compile(r"\.(db|sqlite3?|db-wal|db-shm)$"),
    re.compile(r"(^|/)(\.venv|venv|build|backups|logs|__pycache__|\.dart_tool)/"),
    re.compile(r"\.pyc$"),
    re.compile(r"last_exchange_rates\.json$"),
]


def git(*args: str, binary: bool = False):
    out = subprocess.run(["git", "-C", str(REPO), *args], check=True, capture_output=True)
    return out.stdout if binary else out.stdout.decode("utf-8").strip()


def head_files() -> list[str]:
    return git("ls-tree", "-r", "--name-only", "HEAD").splitlines()


def target_for(path: str) -> str | None:
    if path in RENAMES:
        return RENAMES[path]
    if path.startswith(BACKEND_PREFIXES) or path in BACKEND_FILES:
        return f"{ROOT}/{path}"
    if path.startswith(SERVER_DIR):
        return f"{ROOT}/{path[len(SERVER_DIR):]}"
    return None


def version_info() -> tuple[str, str, str]:
    pubspec = git("show", "HEAD:pubspec.yaml")
    match = re.search(r"^version:\s*(\S+)", pubspec, re.M)
    base = match.group(1) if match else "0.0.0"
    short = git("rev-parse", "--short", "HEAD")
    return f"{base}-{short}", git("rev-parse", "HEAD"), short


def build(out_dir: Path) -> Path:
    version, commit, short = version_info()
    built = dt.datetime.now().astimezone().isoformat(timespec="seconds")
    files = {p: target_for(p) for p in head_files()}
    files = {src: dst for src, dst in files.items() if dst}
    required = [f"{ROOT}/{name}" for name in (
        "install.sh", "update.sh", "backup.sh", "diagnose.sh", "healthcheck.sh", "uninstall.sh",
        "import_db.sh", "install_web.sh", "teklifpro-admin", "lib/common.sh", "README_SERVER.md", "SERVER_OWNER_FEEDBACK.md",
        "systemd/teklifpro.service", "backend/app/main.py", "backend/alembic.ini",
    )] + [f"{ROOT}/.env.example", f"{ROOT}/backend/requirements-server.txt"]
    missing = [r for r in required if r not in files.values()]
    if missing:
        raise SystemExit(f"HEAD'de eksik dosya (önce commit edin): {missing}")

    dirty = git("status", "--porcelain", "--", "backend/app", "backend/alembic", "deploy/server", *BACKEND_FILES)
    if dirty:
        print("UYARI: working tree'de bu yollarda commit edilmemiş değişiklik var; pakete GİRMEDİ:\n" + dirty)

    out_dir.mkdir(parents=True, exist_ok=True)
    safe = version.replace("+", "_")
    zip_path = out_dir / f"TeklifPro_Server_{safe}.zip"
    extra = {
        f"{ROOT}/VERSION": (
            f"{version}\n"
            "channel: server (ortam: .env ENVIRONMENT = test | production)\n"
            f"commit: {commit}\n"
            f"built: {built}\n"
            "source: git HEAD (commit edilmemiş değişiklikler dahil değil)\n"
        ),
        f"{ROOT}/VERSION.env": f"APP_VERSION={version}\n",
    }
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as zf:
        def add(name: str, data: bytes) -> None:
            info = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
            mode = 0o755 if EXECUTABLE.search(name) else 0o644
            info.external_attr = (0o100000 | mode) << 16
            # Unix olarak işaretlenmezse unzip izinleri yok sayar (MS-DOS varsayılanı).
            info.create_system = 3
            info.compress_type = zipfile.ZIP_DEFLATED
            if name.endswith((".sh", "teklifpro-admin", ".service", ".timer", ".example", ".txt", ".env")):
                data = data.replace(b"\r\n", b"\n")  # Linux satır sonu
            zf.writestr(info, data)

        for src, dst in sorted(files.items(), key=lambda kv: kv[1]):
            add(dst, git("show", f"HEAD:{src}", binary=True))
        for name, text in extra.items():
            add(name, text.encode("utf-8"))

    problems = scan(zip_path)
    if problems:
        zip_path.unlink()
        raise SystemExit("Paket güvenlik taramasından geçmedi, silindi:\n" + "\n".join(problems))
    digest = hashlib.sha256(zip_path.read_bytes()).hexdigest()
    (out_dir / (zip_path.name + ".sha256")).write_text(f"{digest}  {zip_path.name}\n", encoding="utf-8")
    print(f"{zip_path}\n{len(files) + len(extra)} dosya · {zip_path.stat().st_size / 1024:.0f} KB · sha256 {digest[:16]}…")
    return zip_path


def scan(zip_path: Path) -> list[str]:
    problems = []
    with zipfile.ZipFile(zip_path) as zf:
        for name in zf.namelist():
            if any(p.search(name) for p in FORBIDDEN):
                problems.append(f"yasaklı dosya: {name}")
            if name.endswith(".env.example"):
                text = zf.read(name).decode("utf-8")
                if re.search(r"^SECRET_KEY=\S", text, re.M):
                    problems.append(f"{name}: SECRET_KEY dolu olmamalı")
            if name.endswith((".sh", "teklifpro-admin")) and b"\r\n" in zf.read(name):
                problems.append(f"{name}: Windows satır sonu")
    return problems


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", type=Path, default=REPO / "dist")
    build(parser.parse_args(argv).out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
