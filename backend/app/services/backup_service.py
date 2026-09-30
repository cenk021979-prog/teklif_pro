"""Teklif Pro yedek servisi (TP-019K, TP-020).

CLI: ``python backend/tools/backup.py <komut>`` (bkz. tools/backup.py).
API: ``/api/v1/system/*`` (bkz. app/routers/system.py).

YEREL politika (her zaman açık):
    daily/   : her gün en çok bir kopya, son 7 gün
    weekly/  : ISO haftasının ilk kopyası, son 5 hafta
    monthly/ : ayın ilk kopyası, son 12 ay
    manual/  : "Şimdi Yedekle" kopyaları, son 5
    photos/  : servis fotoğraf arşivinin aynası (yalnız yeni/değişen, silme yok)

HARİCİ politika (TP-020, varsayılan KAPALI):
    Kullanıcının seçtiği normal bir klasör (OneDrive/Google Drive Desktop
    senkron klasörü, USB, NAS...). Teklif Pro yalnız dosya yolu görür; bulut
    API'si, OAuth veya kimlik bilgisi yoktur.
    <hedef>\\TeklifPro_Backup\\weekly_YYYY-Www\\   son 5
    <hedef>\\TeklifPro_Backup\\monthly_YYYY-MM\\   son 12
    Her klasörde: teklif_pro.db.gz, backup_manifest.json, source\\ (git bundle,
    HEAD, git status, working_tree.patch, untracked_manifest.txt).

Güvenlik:
    - SQLite online backup API; backend çalışırken de tutarlı kopya.
    - Yerel budama yalnız işaret dosyalı kökte, yalnız aracın ad desenlerinde.
    - Harici budama yalnız <hedef>\\TeklifPro_Backup altında, ad desenine UYAN
      ve içinde bu uygulamanın manifest'i BULUNAN klasörlerde. Hedef kökündeki
      başka dosya/klasöre dokunulmaz.
    - Harici yedek hata verirse yerel yedek etkilenmez; hata durum dosyasına ve
      kayda yazılır, "başarılı" denmez.
"""
from __future__ import annotations

import contextlib
import datetime as dt
import gzip
import hashlib
import json
import os
import platform
import re
import shutil
import socket
import sqlite3
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[2]
REPO_DIR = BACKEND_DIR.parent
DEFAULT_ROOT = REPO_DIR / "backups" / "auto"
LOG_DIR = Path(os.environ.get("TEKLIFPRO_LOG_DIR") or REPO_DIR / "logs")
RELEASE_DIR = REPO_DIR / "build" / "windows" / "x64" / "runner" / "Release"
MARKER = ".teklifpro-backup-root"
LOG_NAME = "backup_log.jsonl"
RETENTION = {"daily": 7, "weekly": 5, "monthly": 12, "manual": 5}
PRE_RESTORE_KEEP = 3
CODE_BUNDLE_KEEP = 4
NAME_RE = {
    "daily": re.compile(r"^teklif_pro_\d{4}-\d{2}-\d{2}\.db\.gz$"),
    "weekly": re.compile(r"^teklif_pro_\d{4}-W\d{2}\.db\.gz$"),
    "monthly": re.compile(r"^teklif_pro_\d{4}-\d{2}\.db\.gz$"),
    "manual": re.compile(r"^teklif_pro_manual_\d{8}_\d{6}\.db\.gz$"),
    "pre_restore": re.compile(r"^pre_restore_\d{8}_\d{6}\.db\.gz$"),
    "code": re.compile(r"^teklif_pro_code_\d{8}_\d{6}\.bundle$"),
}
# Başlatıcı bu kodu görünce sunucuyu açmaz: veritabanı yok/yanlışsa SQLite
# boş bir dosya yaratır ve kullanıcı boş bir programla karşılaşırdı.
EXIT_CONFIG = 3
COUNT_TABLES = ("customers", "products", "quotes", "service_visits", "accounting_approvals")

APP_ID = "TeklifPro"
EXTERNAL_DIR_NAME = "TeklifPro_Backup"
EXTERNAL_RETENTION = {"weekly": 5, "monthly": 12}
EXTERNAL_RE = {
    "weekly": re.compile(r"^weekly_\d{4}-W\d{2}$"),
    "monthly": re.compile(r"^monthly_\d{4}-\d{2}$"),
}
MANIFEST_NAME = "backup_manifest.json"
TMP_MARK = ".teklifpro-tmp"
EXTERNAL_FAILED_MESSAGE = "Harici yedek alınamadı. Yerel yedek başarıyla oluşturuldu."

# Kaynak yedeğinde listelenen ama kopyalanmayan ağır/üretilmiş alanlar.
HEAVY_PREFIXES = ("build/", ".dart_tool/", ".venv/", "backups/", "logs/", "node_modules/")
SMALL_TEXT_SUFFIXES = {".py", ".dart", ".md", ".txt", ".ps1", ".bat", ".json", ".yaml", ".yml", ".csv"}


class ExternalBackupError(RuntimeError):
    """Harici hedefe ulaşılamadı / yazılamadı / doğrulanamadı."""


# ----------------------------------------------------------------- yollar ve ayar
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


def local_root() -> Path:
    return Path(os.environ.get("TEKLIFPRO_BACKUP_DIR", DEFAULT_ROOT))


def config_dir() -> Path:
    """Kullanıcıya özel ayar klasörü: %LOCALAPPDATA%\\TeklifPro (sır içermez)."""
    override = os.environ.get("TEKLIFPRO_CONFIG_DIR")
    if override:
        return Path(override)
    base = os.environ.get("LOCALAPPDATA") or str(Path.home() / "AppData" / "Local")
    return Path(base) / "TeklifPro"


def _read_json(path: Path, default: dict) -> dict:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return dict(default)


def _write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".part")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    os.replace(tmp, path)


def load_config() -> dict:
    data = _read_json(config_dir() / "config.json", {})
    ext = data.get("external_backup") or {}
    return {"external_backup": {"enabled": bool(ext.get("enabled", False)), "path": ext.get("path") or None}}


def save_external_config(enabled: bool, path: str | None) -> dict:
    data = _read_json(config_dir() / "config.json", {})
    data["external_backup"] = {"enabled": bool(enabled), "path": (path or "").strip() or None}
    _write_json(config_dir() / "config.json", data)
    return load_config()


def load_status() -> dict:
    return _read_json(config_dir() / "backup_status.json", {})


def update_status(**changes) -> dict:
    status = load_status()
    status.update(changes)
    _write_json(config_dir() / "backup_status.json", status)
    return status


def _now_iso() -> str:
    return dt.datetime.now().isoformat(timespec="seconds")


def ensure_root(root: Path) -> Path:
    root.mkdir(parents=True, exist_ok=True)
    marker = root / MARKER
    if not marker.exists():
        marker.write_text(
            "Bu klasör Teklif Pro yedek aracı tarafından yönetilir.\n"
            "Araç yalnız kendi ad desenine uyan dosyaları budar.\n",
            encoding="utf-8",
        )
    for sub in ("daily", "weekly", "monthly", "manual", "pre_restore"):
        (root / sub).mkdir(exist_ok=True)
    return root


def _log(root: Path, **event) -> None:
    event = {"at": _now_iso(), **event}
    with open(root / LOG_NAME, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(event, ensure_ascii=False) + "\n")


def _sha256(path: Path) -> str:
    # hashlib.file_digest 3.11+; sunucu (Ubuntu 22.04) Python 3.10 çalıştırır.
    digest = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


# ----------------------------------------------------------------- doğrulama
def inspect_db(path: Path, *, quick: bool = False) -> dict:
    # Windows: bağlantı açıkça kapatılmazsa dosya kilitli kalır.
    with contextlib.closing(
        sqlite3.connect(f"file:{path.as_posix()}?mode=ro", uri=True)
    ) as db:
        pragma = "PRAGMA quick_check" if quick else "PRAGMA integrity_check"
        integrity = db.execute(pragma).fetchone()[0]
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
        info["db_sha256"] = _sha256(raw)
        info["db_size"] = raw.stat().st_size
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
        raw = open_backup(backup, Path(tmp) / "verify.db")
        info = inspect_db(raw)
        info["db_sha256"] = _sha256(raw)
        return info


# ----------------------------------------------------------------- yerel budama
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


# ----------------------------------------------------------------- yerel run
def run(root: Path, db_path: Path, today: dt.date | None = None,
        photos: Path | None = None, *, external: bool = True) -> dict:
    """Yerel yedek (günlük/haftalık/aylık); açıksa ardından harici yedek.

    Harici yedek hatası yerel sonucu bozmaz: result["external"]["state"] == "failed".
    """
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
    for kind in ("daily", "weekly", "monthly"):
        removed = prune(root, kind, RETENTION[kind])
        result["pruned"].extend(f"{kind}/{n}" for n in removed)
    if result["pruned"]:
        _log(root, action="prune", files=result["pruned"])
    if photos is not None:
        result["photos"] = mirror_photos(root, photos)
    update_status(local_last_success=_now_iso(), local_last_file=str(daily))
    if external:
        result["external"] = run_external(db_path, today=today)
    return result


def backup_now(root: Path, db_path: Path, now: dt.datetime | None = None) -> dict:
    """"Şimdi Yedekle": yeni bir manuel yerel kopya + (açıksa) bu haftanın harici
    snapshot'ını tazeler."""
    now = now or dt.datetime.now()
    ensure_root(root)
    if not db_path.exists():
        raise FileNotFoundError(f"Veritabanı bulunamadı: {db_path}")
    target = root / "manual" / f"teklif_pro_manual_{now:%Y%m%d_%H%M%S}.db.gz"
    info = _snapshot(db_path, target)
    _log(root, action="manual", file=f"manual/{target.name}", sha256=_sha256(target),
         size=target.stat().st_size, **info)
    prune(root, "manual", RETENTION["manual"])
    update_status(local_last_success=_now_iso(), local_last_file=str(target))
    return {
        "local": {"file": str(target), "integrity": info["integrity"], "counts": info["counts"]},
        "external": run_external(db_path, today=now.date(), refresh=True),
    }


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


# ----------------------------------------------------------------- build / git bilgisi
def build_info() -> dict | None:
    """launcher\\prepare_release.ps1'in exe yanına yazdığı build_info.json."""
    path = RELEASE_DIR / "build_info.json"
    if not path.exists():
        return None
    return _read_json(path, {}) or None


def _git(*args: str, repo: Path | None = None, text: bool = True, check: bool = True):
    return subprocess.run(["git", "-C", str(repo or REPO_DIR), *args], capture_output=True,
                          text=text, encoding="utf-8" if text else None, check=check)


def git_state(repo: Path | None = None) -> dict | None:
    try:
        head = _git("rev-parse", "HEAD", repo=repo).stdout.strip()
        dirty = bool(_git("status", "--porcelain", "--untracked-files=no", repo=repo).stdout.strip())
    except (OSError, subprocess.CalledProcessError):
        return None
    return {"head": head, "dirty": dirty}


def classify_untracked(rel: str, size: int) -> str:
    low = rel.lower()
    if low.startswith(HEAVY_PREFIXES):
        return "heavy-generated (kopyalanmadı)"
    if Path(low).suffix in SMALL_TEXT_SUFFIXES and size <= 256 * 1024:
        return "small-text (kopyalanmadı; önemliyse commit edin)"
    return "binary/large (kopyalanmadı)"


def write_source_backup(dest: Path, repo: Path | None = None) -> dict:
    """Kod yedeği: commit'li kod (bundle) + kirli tracked değişiklik (patch) +
    durum ve untracked listesi. Untracked içerik KOPYALANMAZ."""
    repo = repo or REPO_DIR
    dest.mkdir(parents=True, exist_ok=True)
    try:
        head = _git("rev-parse", "HEAD", repo=repo).stdout.strip()
    except (OSError, subprocess.CalledProcessError) as exc:
        return {"skipped": f"git deposu okunamadı: {exc}"}
    bundle = dest / "TeklifPro_source.bundle"
    _git("bundle", "create", str(bundle), "HEAD", "--branches", "--tags", repo=repo)
    _git("bundle", "verify", str(bundle), repo=repo)
    last = _git("log", "-1", "--format=%H%n%an <%ae>%n%ad%n%s", repo=repo).stdout
    (dest / "HEAD.txt").write_text(last, encoding="utf-8")
    status = _git("status", "--short", "--branch", repo=repo).stdout
    (dest / "git_status.txt").write_text(status, encoding="utf-8")
    patch = _git("diff", "HEAD", "--binary", repo=repo, text=False).stdout
    has_patch = bool(patch.strip())
    if has_patch:
        (dest / "working_tree.patch").write_bytes(patch)
    raw = _git("ls-files", "--others", "--exclude-standard", "-z", repo=repo, text=False).stdout
    lines = ["# Untracked dosyalar: LİSTELENDİ, KOPYALANMADI.", "# boyut_bayt\tsınıf\tyol"]
    untracked = [p for p in raw.decode("utf-8", "replace").split("\0") if p]
    for rel in sorted(untracked):
        try:
            size = (repo / rel).stat().st_size
        except OSError:
            size = -1
        lines.append(f"{size}\t{classify_untracked(rel, size)}\t{rel}")
    (dest / "untracked_manifest.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
    return {
        "head": head,
        "bundle": bundle.name,
        "bundle_sha256": _sha256(bundle),
        "bundle_size": bundle.stat().st_size,
        "working_tree_patch": "working_tree.patch" if has_patch else None,
        "untracked_listed": len(untracked),
        "untracked_copied": 0,
    }


# ----------------------------------------------------------------- harici yedek
def external_root(base: str | Path) -> Path:
    return Path(base) / EXTERNAL_DIR_NAME


def _ensure_external_root(base: str | Path) -> Path:
    base = Path(base)
    if not base.is_dir():
        raise ExternalBackupError(f"Harici yedek klasörüne ulaşılamıyor: {base}")
    root = external_root(base)
    try:
        root.mkdir(exist_ok=True)
        marker = root / MARKER
        if not marker.exists():
            marker.write_text(
                "Bu klasörü Teklif Pro yönetir. Yalnız weekly_*/monthly_* adlı ve içinde\n"
                "Teklif Pro backup_manifest.json bulunan klasörler budanır.\n",
                encoding="utf-8",
            )
    except OSError as exc:
        raise ExternalBackupError(f"Harici yedek klasörüne yazılamıyor: {root} ({exc})") from exc
    return root


def check_external_target(base: str | Path) -> dict:
    """Klasör var mı, TeklifPro_Backup oluşturulabilir mi, yazılıp okunabiliyor mu?"""
    try:
        root = _ensure_external_root(base)
        probe = root / f".write_test_{uuid.uuid4().hex}.tmp"
        payload = f"teklif-pro {_now_iso()}"
        probe.write_text(payload, encoding="utf-8")
        ok = probe.read_text(encoding="utf-8") == payload
        probe.unlink()
        free = shutil.disk_usage(root).free
    except (ExternalBackupError, OSError) as exc:
        return {"ok": False, "error": str(exc)}
    if not ok:
        return {"ok": False, "error": "Yazılan test dosyası geri okunamadı."}
    return {"ok": True, "root": str(root), "free_bytes": free}


def _manifest(folder: Path) -> dict | None:
    data = _read_json(folder / MANIFEST_NAME, {})
    return data if data.get("app") == APP_ID else None


def _is_ours(folder: Path, kind: str) -> bool:
    return (folder.is_dir() and EXTERNAL_RE[kind].match(folder.name) is not None
            and (_manifest(folder) or {}).get("kind") == kind)


def _external_label(kind: str, day: dt.date) -> str:
    if kind == "weekly":
        iso = day.isocalendar()
        return f"{iso.year}-W{iso.week:02d}"
    return f"{day:%Y-%m}"


def create_external_snapshot(base: str | Path, db_path: Path, kind: str, label: str, *,
                             include_source: bool = True, repo: Path | None = None) -> dict:
    root = _ensure_external_root(base)
    final = root / f"{kind}_{label}"
    tmp = root / f".tmp_{kind}_{label}_{uuid.uuid4().hex[:8]}"
    try:
        tmp.mkdir()
        (tmp / TMP_MARK).write_text("Teklif Pro yarım kalmış yedek", encoding="utf-8")
        db_gz = tmp / "teklif_pro.db.gz"
        info = _snapshot(db_path, db_gz)
        # Hedefe yazılan kopya geri okunur: bozuk kopya "başarılı" sayılmaz.
        check = verify_backup(db_gz)
        if check["integrity"] != "ok" or check["db_sha256"] != info["db_sha256"]:
            raise ExternalBackupError("Harici hedefe yazılan veritabanı kopyası doğrulanamadı.")
        source = write_source_backup(tmp / "source", repo=repo) if include_source else {"skipped": "istenmedi"}
        manifest = {
            "app": APP_ID,
            "format": 1,
            "kind": kind,
            "label": label,
            "created_at": _now_iso(),
            "machine": platform.node(),
            "build": build_info(),
            "git": git_state(repo),
            "db": {
                "source_path": str(db_path),
                "file": db_gz.name,
                "size": info["db_size"],
                "sha256": info["db_sha256"],
                "gz_size": db_gz.stat().st_size,
                "gz_sha256": _sha256(db_gz),
                "integrity": check["integrity"],
                "alembic": info["alembic"],
                "counts": info["counts"],
            },
            "extra_dirs": [],
            "source": source,
            "verified": True,
        }
        (tmp / MANIFEST_NAME).write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
        (tmp / TMP_MARK).unlink()
        if final.exists():
            if not _is_ours(final, kind):
                raise ExternalBackupError(f"{final} Teklif Pro'ya ait görünmüyor; üzerine yazılmadı.")
            shutil.rmtree(final)
        os.replace(tmp, final)
    except BaseException:
        shutil.rmtree(tmp, ignore_errors=True)
        raise
    return {"folder": str(final), "kind": kind, "label": label, "db_sha256": info["db_sha256"],
            "source": source}


def verify_external_snapshot(folder: Path, *, repo: Path | None = None) -> dict:
    """Manifest + gz özeti + SQLite bütünlüğü (+ bundle) kontrolü."""
    problems = []
    manifest = _manifest(folder)
    if manifest is None:
        return {"ok": False, "problems": ["Teklif Pro manifest'i yok veya okunamıyor."]}
    db_gz = folder / manifest["db"]["file"]
    if not db_gz.exists():
        problems.append("Veritabanı kopyası yok.")
    else:
        if _sha256(db_gz) != manifest["db"]["gz_sha256"]:
            problems.append("Veritabanı kopyasının özeti manifest ile uyuşmuyor.")
        try:
            info = verify_backup(db_gz)
            if info["integrity"] != "ok":
                problems.append(f"SQLite bütünlüğü: {info['integrity']}")
            if info["db_sha256"] != manifest["db"]["sha256"]:
                problems.append("Açılan veritabanının özeti manifest ile uyuşmuyor.")
        except (OSError, sqlite3.DatabaseError, EOFError) as exc:
            problems.append(f"Veritabanı kopyası açılamadı: {exc}")
    bundle_name = (manifest.get("source") or {}).get("bundle")
    if bundle_name:
        bundle = folder / "source" / bundle_name
        if not bundle.exists() or _sha256(bundle) != manifest["source"]["bundle_sha256"]:
            problems.append("Kod paketi eksik veya özeti uyuşmuyor.")
    return {"ok": not problems, "problems": problems, "manifest": manifest}


def prune_external(base: str | Path, kind: str, keep: int) -> list[str]:
    root = external_root(base)
    if not (root / MARKER).exists():
        raise RuntimeError(f"{root} Teklif Pro yedek kökü değil; budama yapılmadı.")
    ours = sorted(p for p in root.iterdir() if _is_ours(p, kind))
    removed = []
    for old in ours[:-keep] if keep > 0 else ours:
        shutil.rmtree(old)
        removed.append(old.name)
    # Çökmüş çalıştırmadan kalan, bu uygulamanın işaretlediği geçici klasörler.
    for stale in root.glob(".tmp_*"):
        if stale.is_dir() and (stale / TMP_MARK).exists():
            shutil.rmtree(stale, ignore_errors=True)
    return removed


def run_external(db_path: Path, today: dt.date | None = None, *, refresh: bool = False,
                 repo: Path | None = None) -> dict:
    """Açıksa bu haftanın ve ayın harici snapshot'ını (yoksa) oluşturur.

    refresh=True: bu haftanın snapshot'ı yeniden alınır ("Şimdi Yedekle").
    Asla istisna fırlatmaz: sonuç ve hata durum dosyasına yazılır.
    """
    cfg = load_config()["external_backup"]
    if not cfg["enabled"]:
        return {"state": "disabled"}
    today = today or dt.date.today()
    created, pruned = [], []
    try:
        if not cfg["path"]:
            raise ExternalBackupError("Harici yedek açık ama klasör seçilmemiş.")
        root = _ensure_external_root(cfg["path"])
        for kind in ("weekly", "monthly"):
            label = _external_label(kind, today)
            exists = _is_ours(root / f"{kind}_{label}", kind)
            if not exists or (refresh and kind == "weekly"):
                snap = create_external_snapshot(cfg["path"], db_path, kind, label, repo=repo)
                created.append(Path(snap["folder"]).name)
            pruned += prune_external(cfg["path"], kind, EXTERNAL_RETENTION[kind])
        latest = sorted((p for p in root.iterdir() if _is_ours(p, "weekly")), key=lambda p: p.name)
        update_status(external_last_success=_now_iso(),
                      external_last_snapshot=str(latest[-1]) if latest else None,
                      external_last_error=None)
        return {"state": "ok", "created": created, "pruned": pruned, "root": str(root)}
    except Exception as exc:  # noqa: BLE001 — harici hata yerel akışı asla durdurmaz
        message = f"{EXTERNAL_FAILED_MESSAGE} Neden: {exc}"
        update_status(external_last_error={"at": _now_iso(), "message": message})
        with contextlib.suppress(OSError):
            LOG_DIR.mkdir(parents=True, exist_ok=True)
            with open(LOG_DIR / "backup_external.log", "a", encoding="utf-8") as fh:
                fh.write(f"{_now_iso()}  {message}\n")
        return {"state": "failed", "error": message, "created": created}


# ----------------------------------------------------------------- durum
def _latest(folder: Path, pattern: re.Pattern) -> Path | None:
    if not folder.is_dir():
        return None
    files = sorted(p for p in folder.iterdir() if p.is_file() and pattern.match(p.name))
    return files[-1] if files else None


def system_status() -> dict:
    status = load_status()
    cfg = load_config()["external_backup"]
    try:
        db_path = resolve_db_path()
        db = {"path": str(db_path), "exists": db_path.exists()}
        if db_path.exists():
            db["size"] = db_path.stat().st_size
            info = inspect_db(db_path, quick=True)
            db.update(integrity=info["integrity"], alembic=info["alembic"], counts=info["counts"])
    except SystemExit:
        db = {"path": None, "exists": False, "error": "DATABASE_URL SQLite değil ya da bulunamadı."}
    root = local_root()
    last_local = status.get("local_last_file")
    if not last_local:
        found = _latest(root / "daily", NAME_RE["daily"])
        last_local = str(found) if found else None
    return {
        "backend": {"running": True},
        "build": build_info(),
        "git": git_state(),
        "database": db,
        "local_backup": {
            "root": str(root),
            "last_success_at": status.get("local_last_success"),
            "last_file": last_local,
            "policy": "7 günlük · 5 haftalık · 12 aylık · 5 manuel",
        },
        "external_backup": {
            "enabled": cfg["enabled"],
            "path": cfg["path"],
            "root": str(external_root(cfg["path"])) if cfg["path"] else None,
            "last_success_at": status.get("external_last_success"),
            "last_snapshot": status.get("external_last_snapshot"),
            "last_error": status.get("external_last_error"),
            "policy": "5 haftalık · 12 aylık",
        },
        "logs_dir": str(LOG_DIR),
        "config_dir": str(config_dir()),
        "restore_doc": str(REPO_DIR / "docs" / "operations" / "backup_and_restore.md"),
    }


def append_feedback(screen: str, text: str, app_version: str | None) -> Path:
    """Pilot geri bildirim notu: yalnız yerel JSONL dosyasına eklenir, gönderilmez."""
    path = config_dir() / "pilot_feedback.jsonl"
    path.parent.mkdir(parents=True, exist_ok=True)
    entry = {"at": _now_iso(), "app_version": app_version, "screen": screen, "text": text}
    with open(path, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(entry, ensure_ascii=False) + "\n")
    return path


# ----------------------------------------------------------------- restore
def backend_running(port: int | None = None) -> bool:
    # Sunucuda port TEKLIFPRO_PORT ile değişebilir; 8055'i başka bir uygulama
    # kullanıyorsa geri yükleme yanlışlıkla reddedilmesin.
    port = port or int(os.environ.get("TEKLIFPRO_PORT") or 8055)
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.settimeout(0.3)
        return sock.connect_ex(("127.0.0.1", port)) == 0


def restore(root: Path, backup: Path, db_path: Path, *, check_running: bool = True) -> dict:
    """Yerel .db.gz ya da harici snapshot klasörü (manifest doğrulanarak) geri yüklenir."""
    ensure_root(root)
    if check_running and backend_running():
        raise SystemExit("Backend çalışıyor. Önce uygulamayı ve sunucuyu kapatın.")
    if backup.is_dir():
        check = verify_external_snapshot(backup)
        if not check["ok"]:
            raise SystemExit("Harici yedek doğrulanamadı, geri yüklenmedi: " + "; ".join(check["problems"]))
        backup = backup / check["manifest"]["db"]["file"]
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


# ----------------------------------------------------------------- kod yedeği (yerel)
def code_bundle(dest: Path) -> Path:
    dest.mkdir(parents=True, exist_ok=True)
    out = dest / f"teklif_pro_code_{dt.datetime.now():%Y%m%d_%H%M%S}.bundle"
    _git("bundle", "create", str(out), "HEAD", "--branches", "--tags")
    _git("bundle", "verify", str(out))
    pattern = NAME_RE["code"]
    ours = sorted(p for p in dest.iterdir() if p.is_file() and pattern.match(p.name))
    for old in ours[:-CODE_BUNDLE_KEEP]:
        old.unlink()
    return out
