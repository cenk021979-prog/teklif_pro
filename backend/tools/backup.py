"""Teklif Pro yerel yedek aracı (TP-019K).

Kullanım (cwd fark etmez):
    python backend/tools/backup.py run                # günlük/haftalık/aylık yedek + budama
    python backend/tools/backup.py list               # mevcut yedekler
    python backend/tools/backup.py verify <yedek>     # geçici kopyaya aç, bütünlük + sayımlar
    python backend/tools/backup.py restore <yedek>    # backend kapalıyken geri yükle
    python backend/tools/backup.py code-bundle [--dest KLASÖR]   # git bundle (kod yedeği)

Politika (sade ve sabit):
    daily/   : her gün en çok bir kopya, son 7 gün
    weekly/  : ISO haftasının ilk kopyası, son 5 hafta
    monthly/ : ayın ilk kopyası, son 12 ay
    photos/  : servis fotoğraf arşivinin aynası (yalnız yeni/değişen dosya kopyalanır,
               hiçbir şey silinmez; --photos veya TEKLIFPRO_PHOTO_DIR verilirse)

Güvenlik:
    - SQLite online backup API kullanılır; backend çalışırken de tutarlı kopya alınır.
    - Budama yalnız işaret dosyası (.teklifpro-backup-root) bulunan kökte, yalnız bu aracın
      ad desenine uyan dosyalarda yapılır. Başka hiçbir dosyaya dokunulmaz.
    - Geri yüklemeden önce mevcut veritabanı pre_restore/ altına kopyalanır.
    - Her işlem backup_log.jsonl dosyasına eklenir (silinmez).
"""
from __future__ import annotations

import argparse
import contextlib
import datetime as dt
import gzip
import hashlib
import json
import os
import re
import shutil
import socket
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1]
REPO_DIR = BACKEND_DIR.parent
DEFAULT_ROOT = REPO_DIR / "backups" / "auto"
MARKER = ".teklifpro-backup-root"
LOG_NAME = "backup_log.jsonl"
RETENTION = {"daily": 7, "weekly": 5, "monthly": 12}
PRE_RESTORE_KEEP = 3
CODE_BUNDLE_KEEP = 4
NAME_RE = {
    "daily": re.compile(r"^teklif_pro_\d{4}-\d{2}-\d{2}\.db\.gz$"),
    "weekly": re.compile(r"^teklif_pro_\d{4}-W\d{2}\.db\.gz$"),
    "monthly": re.compile(r"^teklif_pro_\d{4}-\d{2}\.db\.gz$"),
    "pre_restore": re.compile(r"^pre_restore_\d{8}_\d{6}\.db\.gz$"),
    "code": re.compile(r"^teklif_pro_code_\d{8}_\d{6}\.bundle$"),
}
# Başlatıcı bu kodu görünce sunucuyu açmaz: veritabanı yok/yanlışsa SQLite
# boş bir dosya yaratır ve kullanıcı boş bir programla karşılaşırdı.
EXIT_CONFIG = 3
COUNT_TABLES = ("customers", "products", "quotes", "service_visits", "accounting_approvals")


# ----------------------------------------------------------------- yollar
def resolve_db_path() -> Path:
    """backend/.env içindeki DATABASE_URL'den SQLite dosyası (göreli yol backend/'e göredir)."""
    url = os.environ.get("DATABASE_URL")
    if not url:
        env = BACKEND_DIR / ".env"
        if env.exists():
            for line in env.read_text(encoding="utf-8").splitlines():
                if line.strip().startswith("DATABASE_URL="):
                    url = line.split("=", 1)[1].strip()
    if not url or not url.startswith("sqlite"):
        print("DATABASE_URL SQLite değil ya da bulunamadı.", file=sys.stderr)
        raise SystemExit(EXIT_CONFIG)
    raw = url.split(":///", 1)[1]
    path = Path(raw)
    return path if path.is_absolute() else (BACKEND_DIR / path)


def ensure_root(root: Path) -> Path:
    root.mkdir(parents=True, exist_ok=True)
    marker = root / MARKER
    if not marker.exists():
        marker.write_text(
            "Bu klasör Teklif Pro yedek aracı tarafından yönetilir.\n"
            "Araç yalnız kendi ad desenine uyan dosyaları budar.\n",
            encoding="utf-8",
        )
    for sub in ("daily", "weekly", "monthly", "pre_restore"):
        (root / sub).mkdir(exist_ok=True)
    return root


def _log(root: Path, **event) -> None:
    event = {"at": dt.datetime.now().isoformat(timespec="seconds"), **event}
    with open(root / LOG_NAME, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(event, ensure_ascii=False) + "\n")


def _sha256(path: Path) -> str:
    with open(path, "rb") as fh:
        return hashlib.file_digest(fh, "sha256").hexdigest()


# ----------------------------------------------------------------- doğrulama
def inspect_db(path: Path) -> dict:
    # Windows: bağlantı açıkça kapatılmazsa dosya kilitli kalır.
    with contextlib.closing(
        sqlite3.connect(f"file:{path.as_posix()}?mode=ro", uri=True)
    ) as db:
        integrity = db.execute("PRAGMA integrity_check").fetchone()[0]
        tables = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        counts = {t: db.execute(f"SELECT COUNT(*) FROM {t}").fetchone()[0]
                  for t in COUNT_TABLES if t in tables}
        version = None
        if "alembic_version" in tables:
            row = db.execute("SELECT version_num FROM alembic_version").fetchone()
            version = row[0] if row else None
    return {"integrity": integrity, "counts": counts, "alembic": version}


def _snapshot(db_path: Path, dest_gz: Path) -> dict:
    """Online backup → geçici .db → doğrula → gzip. Başarısızsa hedef oluşmaz."""
    with tempfile.TemporaryDirectory() as tmp:
        raw = Path(tmp) / "snapshot.db"
        with contextlib.closing(
            sqlite3.connect(f"file:{db_path.as_posix()}?mode=ro", uri=True)
        ) as src, contextlib.closing(sqlite3.connect(raw)) as dst:
            src.backup(dst)
        info = inspect_db(raw)
        if info["integrity"] != "ok":
            raise RuntimeError(f"Yedek bütünlük kontrolünden geçmedi: {info['integrity']}")
        partial = dest_gz.with_suffix(dest_gz.suffix + ".part")
        with open(raw, "rb") as fin, gzip.open(partial, "wb", compresslevel=6) as fout:
            shutil.copyfileobj(fin, fout)
        os.replace(partial, dest_gz)
    return info


def open_backup(backup: Path, into: Path) -> Path:
    """.db.gz veya .db yedeğini düz .db olarak açar."""
    if backup.suffix == ".gz":
        with gzip.open(backup, "rb") as fin, open(into, "wb") as fout:
            shutil.copyfileobj(fin, fout)
    else:
        shutil.copyfile(backup, into)
    return into


def verify_backup(backup: Path) -> dict:
    with tempfile.TemporaryDirectory() as tmp:
        return inspect_db(open_backup(backup, Path(tmp) / "verify.db"))


# ----------------------------------------------------------------- budama
def prune(root: Path, kind: str, keep: int) -> list[str]:
    if not (root / MARKER).exists():
        raise RuntimeError(f"{root} yedek kökü değil ({MARKER} yok); budama yapılmadı.")
    folder = root / kind
    if not folder.is_dir():
        return []
    pattern = NAME_RE[kind]
    ours = sorted(p for p in folder.iterdir() if p.is_file() and pattern.match(p.name))
    removed = []
    for old in ours[:-keep] if keep > 0 else ours:
        old.unlink()
        removed.append(old.name)
    return removed


# ----------------------------------------------------------------- run
def run(root: Path, db_path: Path, today: dt.date | None = None,
        photos: Path | None = None) -> dict:
    today = today or dt.date.today()
    ensure_root(root)
    if not db_path.exists():
        print(f"Veritabanı bulunamadı: {db_path}", file=sys.stderr)
        raise SystemExit(EXIT_CONFIG)
    iso = today.isocalendar()
    names = {
        "daily": f"teklif_pro_{today:%Y-%m-%d}.db.gz",
        "weekly": f"teklif_pro_{iso.year}-W{iso.week:02d}.db.gz",
        "monthly": f"teklif_pro_{today:%Y-%m}.db.gz",
    }
    result = {"created": [], "pruned": [], "db": str(db_path)}
    daily = root / "daily" / names["daily"]
    if not daily.exists():
        info = _snapshot(db_path, daily)
        result["created"].append(f"daily/{daily.name}")
        _log(root, action="snapshot", file=f"daily/{daily.name}", sha256=_sha256(daily),
             size=daily.stat().st_size, **info)
    for kind in ("weekly", "monthly"):
        target = root / kind / names[kind]
        if not target.exists():
            shutil.copyfile(daily, target)
            result["created"].append(f"{kind}/{target.name}")
            _log(root, action="promote", file=f"{kind}/{target.name}", source=f"daily/{daily.name}")
    for kind, keep in RETENTION.items():
        removed = prune(root, kind, keep)
        result["pruned"].extend(f"{kind}/{n}" for n in removed)
    if result["pruned"]:
        _log(root, action="prune", files=result["pruned"])
    if photos is not None:
        result["photos"] = mirror_photos(root, photos)
    return result


def mirror_photos(root: Path, photos: Path) -> dict:
    """Fotoğraf arşivinin aynası: yalnız yeni/değişen dosya kopyalanır, silme yok."""
    if not photos.is_dir():
        return {"skipped": f"{photos} yok"}
    target = root / "photos"
    copied = 0
    for src in photos.rglob("*"):
        if not src.is_file():
            continue
        dst = target / src.relative_to(photos)
        if dst.exists() and dst.stat().st_size == src.stat().st_size \
                and dst.stat().st_mtime >= src.stat().st_mtime:
            continue
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        copied += 1
    if copied:
        _log(root, action="photos", source=str(photos), copied=copied)
    return {"copied": copied}


# ----------------------------------------------------------------- restore
def backend_running(port: int = 8055) -> bool:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.settimeout(0.3)
        return sock.connect_ex(("127.0.0.1", port)) == 0


def restore(root: Path, backup: Path, db_path: Path, *, check_running: bool = True) -> dict:
    ensure_root(root)
    if check_running and backend_running():
        raise SystemExit("Backend çalışıyor (127.0.0.1:8055). Önce uygulamayı ve sunucuyu kapatın.")
    info = verify_backup(backup)
    if info["integrity"] != "ok":
        raise SystemExit(f"Yedek bozuk, geri yüklenmedi: {info['integrity']}")
    safety = None
    if db_path.exists():
        safety = root / "pre_restore" / f"pre_restore_{dt.datetime.now():%Y%m%d_%H%M%S}.db.gz"
        _snapshot(db_path, safety)
        prune(root, "pre_restore", PRE_RESTORE_KEEP)
    with tempfile.TemporaryDirectory(dir=db_path.parent) as tmp:
        staged = open_backup(backup, Path(tmp) / "restore.db")
        for suffix in ("-wal", "-shm"):
            side = db_path.with_name(db_path.name + suffix)
            if side.exists():
                side.unlink()
        os.replace(staged, db_path)
    _log(root, action="restore", source=str(backup), safety_copy=str(safety) if safety else None, **info)
    return {"restored_from": str(backup), "safety_copy": str(safety) if safety else None, **info}


# ----------------------------------------------------------------- kod yedeği
def code_bundle(dest: Path) -> Path:
    dest.mkdir(parents=True, exist_ok=True)
    out = dest / f"teklif_pro_code_{dt.datetime.now():%Y%m%d_%H%M%S}.bundle"
    subprocess.run(["git", "-C", str(REPO_DIR), "bundle", "create", str(out), "--branches", "--tags"],
                   check=True, capture_output=True)
    subprocess.run(["git", "-C", str(REPO_DIR), "bundle", "verify", str(out)],
                   check=True, capture_output=True)
    pattern = NAME_RE["code"]
    ours = sorted(p for p in dest.iterdir() if p.is_file() and pattern.match(p.name))
    for old in ours[:-CODE_BUNDLE_KEEP]:
        old.unlink()
    return out


# ----------------------------------------------------------------- CLI
def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description="Teklif Pro yedek aracı")
    parser.add_argument("--root", type=Path, default=Path(os.environ.get("TEKLIFPRO_BACKUP_DIR", DEFAULT_ROOT)))
    sub = parser.add_subparsers(dest="cmd", required=True)
    p_run = sub.add_parser("run")
    p_run.add_argument("--photos", type=Path, default=os.environ.get("TEKLIFPRO_PHOTO_DIR"))
    sub.add_parser("list")
    p_verify = sub.add_parser("verify")
    p_verify.add_argument("backup", type=Path)
    p_restore = sub.add_parser("restore")
    p_restore.add_argument("backup", type=Path)
    p_code = sub.add_parser("code-bundle")
    p_code.add_argument("--dest", type=Path, default=None)
    args = parser.parse_args(argv)

    root = args.root
    if args.cmd == "run":
        photos = Path(args.photos) if args.photos else None
        print(json.dumps(run(root, resolve_db_path(), photos=photos), ensure_ascii=False, indent=2))
    elif args.cmd == "list":
        ensure_root(root)
        for kind in ("daily", "weekly", "monthly", "pre_restore"):
            for p in sorted((root / kind).glob("*.db.gz")):
                print(f"{kind:12} {p.name:36} {p.stat().st_size:>10,} B")
    elif args.cmd == "verify":
        print(json.dumps(verify_backup(args.backup), ensure_ascii=False, indent=2))
    elif args.cmd == "restore":
        print(json.dumps(restore(root, args.backup, resolve_db_path()), ensure_ascii=False, indent=2))
    elif args.cmd == "code-bundle":
        print(code_bundle(args.dest or (root / "code")))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
