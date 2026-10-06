"""Servis fotoğrafları (TP-022): arşivde dosya, DB'de ilişki + metadata."""
from __future__ import annotations

from datetime import datetime, timezone

from fastapi import HTTPException
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.operations import ServiceVisit
from app.models.photos import ServiceVisitPhoto
from app.schemas.photos import PhotoCreate, PhotoUpdate
from app.services import file_archive

PHOTO_DIR_ENV = "TEKLIFPRO_PHOTO_DIR"
MAX_PHOTO_BYTES = 10 * 1024 * 1024
IMAGE_TYPES = {"image/jpeg", "image/png", "image/webp", "image/heic"}


def photo_root():
    return file_archive.archive_root(PHOTO_DIR_ENV, "service_photos")


async def _visit(session: AsyncSession, visit_id: int) -> ServiceVisit:
    visit = await session.get(ServiceVisit, visit_id)
    if visit is None or not visit.is_active:
        raise HTTPException(404, "Servis bulunamadı.")
    return visit


async def list_photos(session: AsyncSession, visit_id: int) -> list[ServiceVisitPhoto]:
    await _visit(session, visit_id)
    rows = await session.scalars(
        select(ServiceVisitPhoto)
        .where(ServiceVisitPhoto.visit_id == visit_id, ServiceVisitPhoto.is_active.is_(True))
        .order_by(ServiceVisitPhoto.id)
    )
    return list(rows.all())


async def add_photo(session: AsyncSession, visit_id: int, payload: PhotoCreate, user=None) -> ServiceVisitPhoto:
    existing = await session.scalar(select(ServiceVisitPhoto).where(ServiceVisitPhoto.client_uid == payload.client_uid))
    if existing is not None:
        # Bağlantı kopup yeniden gönderilen aynı fotoğraf: ilk kayıt döner.
        if existing.visit_id != visit_id:
            raise HTTPException(409, "Bu yükleme kimliği başka bir servise ait.")
        return existing
    visit = await _visit(session, visit_id)
    raw = file_archive.decode_base64(payload.data_base64, max_bytes=MAX_PHOTO_BYTES)
    content_type = file_archive.sniff_type(raw)
    if content_type not in IMAGE_TYPES:
        raise HTTPException(415, "Yalnız JPEG, PNG, WebP veya HEIC fotoğraf yüklenebilir.")
    count = await session.scalar(
        select(func.count()).select_from(ServiceVisitPhoto).where(ServiceVisitPhoto.visit_id == visit_id)
    ) or 0
    when = visit.actual_date or visit.created_at or datetime.now(timezone.utc)
    # Ad kuralı: <Servis No>_<sıra>_<kısa-açıklama> (TP-019J kararı).
    stem = f"{visit.service_code}_{count + 1:02d}"
    label = file_archive.slug(payload.caption)
    if label:
        stem = f"{stem}_{label}"
    root = photo_root()
    relative = file_archive.write_unique(
        root, f"{when:%Y-%m}", stem, file_archive.EXTENSIONS[content_type], raw
    )
    record = ServiceVisitPhoto(
        visit_id=visit_id, client_uid=payload.client_uid, stored_path=relative,
        original_name=payload.file_name, content_type=content_type, size_bytes=len(raw),
        sha256=file_archive.sha256(raw), caption=payload.caption,
        uploaded_by_user_id=getattr(user, "id", None), source=payload.source,
    )
    session.add(record)
    try:
        await session.commit()
    except IntegrityError:
        await session.rollback()
        (root / relative).unlink(missing_ok=True)
        existing = await session.scalar(select(ServiceVisitPhoto).where(ServiceVisitPhoto.client_uid == payload.client_uid))
        if existing is not None and existing.visit_id == visit_id:
            return existing
        raise HTTPException(409, "Fotoğraf kaydedilemedi; tekrar deneyin.")
    await session.refresh(record)
    return record


async def _photo(session: AsyncSession, visit_id: int, photo_id: int) -> ServiceVisitPhoto:
    photo = await session.get(ServiceVisitPhoto, photo_id)
    if photo is None or photo.visit_id != visit_id or not photo.is_active:
        raise HTTPException(404, "Fotoğraf bulunamadı.")
    return photo


async def update_photo(session: AsyncSession, visit_id: int, photo_id: int, payload: PhotoUpdate):
    photo = await _photo(session, visit_id, photo_id)
    photo.caption = payload.caption
    await session.commit()
    await session.refresh(photo)
    return photo


async def remove_photo(session: AsyncSession, visit_id: int, photo_id: int):
    photo = await _photo(session, visit_id, photo_id)
    # Arşiv dosyası silinmez; ilişki pasifleşir (geri alınabilir, izlenebilir).
    photo.is_active = False
    await session.commit()
    return {"id": photo_id, "is_active": False}


async def photo_file(session: AsyncSession, visit_id: int, photo_id: int):
    photo = await _photo(session, visit_id, photo_id)
    return file_archive.resolve_inside(photo_root(), photo.stored_path), photo.content_type
