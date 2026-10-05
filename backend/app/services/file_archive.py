"""Uygulama dışı dosya arşivi (servis fotoğrafları, belgeler).

Kök: ortam değişkeni (ör. TEKLIFPRO_PHOTO_DIR) → yoksa SQLite dosyasının
yanındaki klasör (sunucuda /var/lib/teklifpro/<klasör>; servis yalnız oraya
yazabilir) → yoksa backend/data/<klasör>. DB'de yalnız köke göreli yol tutulur.
"""
from __future__ import annotations

import base64
import binascii
import hashlib
import os
import re
import unicodedata
from pathlib import Path

from fastapi import HTTPException

from app.config import get_settings

BACKEND_DIR = Path(__file__).resolve().parents[2]

_TR = str.maketrans("çğıöşüÇĞİÖŞÜ", "cgiosuCGIOSU")


def archive_root(env_name: str, folder: str) -> Path:
    configured = os.environ.get(env_name)
    if configured:
        return Path(configured)
    url = get_settings().database_url or ""
    if url.startswith("sqlite") and ":///" in url:
        raw = url.split(":///", 1)[1]
        if raw and ":memory:" not in raw:
            db = Path(raw)
            db = db if db.is_absolute() else BACKEND_DIR / db
            return db.parent / folder
    return BACKEND_DIR / "data" / folder


def slug(text: str | None, limit: int = 40) -> str:
    value = (text or "").translate(_TR)
    value = unicodedata.normalize("NFKD", value).encode("ascii", "ignore").decode()
    value = re.sub(r"[^a-zA-Z0-9]+", "-", value).strip("-").lower()
    return value[:limit].strip("-")


def decode_base64(data: str, *, max_bytes: int) -> bytes:
    try:
        raw = base64.b64decode(data, validate=True)
    except (binascii.Error, ValueError) as exc:
        raise HTTPException(422, "Dosya içeriği okunamadı (base64).") from exc
    if not raw:
        raise HTTPException(422, "Dosya boş.")
    if len(raw) > max_bytes:
        raise HTTPException(413, f"Dosya en fazla {max_bytes // (1024 * 1024)} MB olabilir.")
    return raw


def sniff_type(raw: bytes) -> str | None:
    """İçeriğin gerçek türü (uzantıya/istemciye güvenilmez)."""
    if raw[:3] == b"\xff\xd8\xff":
        return "image/jpeg"
    if raw[:8] == b"\x89PNG\r\n\x1a\n":
        return "image/png"
    if raw[:4] == b"RIFF" and raw[8:12] == b"WEBP":
        return "image/webp"
    if raw[4:8] == b"ftyp" and raw[8:12] in (b"heic", b"heix", b"mif1", b"msf1", b"heim", b"heis"):
        return "image/heic"
    if raw[:5] == b"%PDF-":
        return "application/pdf"
    return None


EXTENSIONS = {
    "image/jpeg": "jpg", "image/png": "png", "image/webp": "webp",
    "image/heic": "heic", "application/pdf": "pdf",
}


def sha256(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def write_unique(root: Path, relative_dir: str, stem: str, ext: str, raw: bytes) -> str:
    """Dosyayı geçici adla yazıp yerine taşır; çakışmada sonuna sayı ekler."""
    target_dir = (root / relative_dir).resolve()
    target_dir.mkdir(parents=True, exist_ok=True)
    candidate = target_dir / f"{stem}.{ext}"
    counter = 2
    while candidate.exists():
        candidate = target_dir / f"{stem}-{counter}.{ext}"
        counter += 1
    temp = candidate.with_suffix(candidate.suffix + ".part")
    temp.write_bytes(raw)
    os.replace(temp, candidate)
    return candidate.relative_to(root.resolve()).as_posix()


def resolve_inside(root: Path, relative: str) -> Path:
    """DB'deki göreli yolu köke çözer; kök dışına çıkışı reddeder."""
    base = root.resolve()
    path = (base / relative).resolve()
    if base != path and base not in path.parents:
        raise HTTPException(404, "Dosya bulunamadı.")
    if not path.is_file():
        raise HTTPException(404, "Dosya arşivde bulunamadı.")
    return path
