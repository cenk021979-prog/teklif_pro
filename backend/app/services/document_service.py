"""TP-023: belge yükleme → düzenlenebilir fatura taslağı.

Belge arşivde saklanır; taslak önce kullanıcıya gösterilir, düzenlenir.
Muhasebe/stok kaydı yalnız kullanıcı onayıyla yapılır (TP-024).
"""
from __future__ import annotations

from datetime import datetime, timezone

from fastapi import HTTPException
from pydantic import ValidationError
from sqlalchemy import select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.documents import DocumentDraft
from app.schemas.documents import DocumentUpload, DraftFields, DraftUpdate
from app.services import correction_service, document_extract, file_archive

DOCUMENT_DIR_ENV = "TEKLIFPRO_DOCUMENT_DIR"
MAX_DOCUMENT_BYTES = 15 * 1024 * 1024
DOCUMENT_TYPES = {
    "application/pdf", "application/xml",
    "image/jpeg", "image/png", "image/webp", "image/heic",
}


def document_root():
    return file_archive.archive_root(DOCUMENT_DIR_ENV, "documents")


def _content_type(raw: bytes) -> str | None:
    sniffed = file_archive.sniff_type(raw)
    if sniffed is None and document_extract.looks_like_xml(raw):
        return "application/xml"
    return sniffed


def sanitize(fields: dict, flags: dict) -> dict:
    """Okunan alanları düzenleme şemasından geçirir.

    Geçersiz değer (ör. 12 haneli VKN, desteklenmeyen para birimi) tahminle
    düzeltilmez; boş bırakılır ve işaretlenir. Saklanan biçim PATCH ile
    aynıdır; böylece değişmeyen alanın işareti yanlışlıkla kalkmaz.
    """
    fields = dict(fields)
    fields["lines"] = [dict(line) for line in fields.get("lines") or []]
    for _ in range(10):
        try:
            return DraftFields.model_validate(fields).model_dump(mode="json")
        except ValidationError as exc:
            for error in exc.errors():
                loc = error["loc"]
                if loc[0] == "lines" and len(loc) >= 3:
                    fields["lines"][loc[1]][loc[2]] = "" if loc[2] == "description" else None
                    flags["lines"] = {"level": "uncertain", "reason": "Bazı kalem değerleri geçersizdi; boş bırakıldı"}
                elif loc[0] == "lines":
                    fields["lines"] = []
                    flags["lines"] = {"level": "missing", "reason": "Kalemler okunamadı; elle ekleyin"}
                else:
                    fields[loc[0]] = None
                    flags[loc[0]] = {"level": "missing", "reason": "Okunan değer geçersizdi; elle girin"}
    return DraftFields().model_dump(mode="json")


async def list_drafts(session: AsyncSession, status: str | None = None) -> list[dict]:
    query = select(DocumentDraft)
    if status:
        query = query.where(DocumentDraft.status == status)
    else:
        query = query.where(DocumentDraft.status != "discarded")
    rows = (await session.scalars(query.order_by(DocumentDraft.id.desc()))).all()
    return [
        {
            "id": row.id, "original_name": row.original_name, "content_type": row.content_type,
            "source_kind": row.source_kind, "status": row.status,
            "supplier_name": (row.fields or {}).get("supplier_name"),
            "invoice_number": (row.fields or {}).get("invoice_number"),
            "grand_total": (row.fields or {}).get("grand_total"),
            "currency": (row.fields or {}).get("currency"),
            "flag_count": len(row.flags or {}), "created_at": row.created_at,
        }
        for row in rows
    ]


async def upload(session: AsyncSession, payload: DocumentUpload, user=None) -> DocumentDraft:
    existing = await session.scalar(select(DocumentDraft).where(DocumentDraft.client_uid == payload.client_uid))
    if existing is not None:
        return existing  # bağlantı kopup yeniden gönderilen aynı yükleme
    raw = file_archive.decode_base64(payload.data_base64, max_bytes=MAX_DOCUMENT_BYTES)
    content_type = _content_type(raw)
    if content_type not in DOCUMENT_TYPES:
        raise HTTPException(415, "Yalnız PDF, e-Fatura XML veya fotoğraf (JPEG/PNG/WebP/HEIC) yüklenebilir.")
    digest = file_archive.sha256(raw)
    same = await session.scalar(
        select(DocumentDraft).where(DocumentDraft.sha256 == digest, DocumentDraft.status != "discarded")
    )
    if same is not None:
        raise HTTPException(409, f"Bu belge daha önce yüklendi (taslak #{same.id}).")

    extraction = document_extract.extract(raw, content_type)
    flags = dict(extraction.flags)
    machine = sanitize(extraction.fields, flags)
    # TP-025: önceki onaylardan öneri (yalnız ön doldurma, işaretli).
    fields, flags = await correction_service.apply_suggestions(session, machine, flags)
    now = datetime.now(timezone.utc)
    stem = f"{now:%Y%m%d}_{digest[:12]}"
    label = file_archive.slug(payload.file_name.rsplit(".", 1)[0] if payload.file_name else None)
    if label:
        stem = f"{stem}_{label}"
    ext = "xml" if content_type == "application/xml" else file_archive.EXTENSIONS[content_type]
    root = document_root()
    relative = file_archive.write_unique(root, f"{now:%Y-%m}", stem, ext, raw)
    record = DocumentDraft(
        client_uid=payload.client_uid, stored_path=relative, original_name=payload.file_name,
        content_type=content_type, size_bytes=len(raw), sha256=digest,
        source_kind=extraction.source_kind, page_count=extraction.page_count,
        extracted_text=extraction.text, extracted_fields=machine,
        fields=fields, flags=flags,
        uploaded_by_user_id=getattr(user, "id", None),
    )
    session.add(record)
    try:
        await session.commit()
    except IntegrityError:
        await session.rollback()
        (root / relative).unlink(missing_ok=True)
        existing = await session.scalar(select(DocumentDraft).where(DocumentDraft.client_uid == payload.client_uid))
        if existing is not None:
            return existing
        raise HTTPException(409, "Belge kaydedilemedi; tekrar deneyin.")
    await session.refresh(record)
    return record


async def get_draft(session: AsyncSession, draft_id: int) -> DocumentDraft:
    draft = await session.get(DocumentDraft, draft_id)
    if draft is None:
        raise HTTPException(404, "Belge taslağı bulunamadı.")
    return draft


def _editable(draft: DocumentDraft) -> None:
    if draft.status != "draft":
        labels = {"confirmed": "onaylanmış", "discarded": "vazgeçilmiş"}
        raise HTTPException(409, f"Taslak {labels.get(draft.status, draft.status)}; düzenlenemez.")


async def update_draft(session: AsyncSession, draft_id: int, payload: DraftUpdate) -> DocumentDraft:
    draft = await get_draft(session, draft_id)
    _editable(draft)
    new_fields = payload.fields.model_dump(mode="json")
    old_fields = draft.fields or {}
    flags = dict(draft.flags or {})
    for name in list(flags):
        # Kullanıcı değeri değiştirdiyse ya da "kontrol ettim" dediyse işaret kalkar.
        if name in payload.reviewed or new_fields.get(name) != old_fields.get(name):
            flags.pop(name)
    # Okuma ile yazma arasında başka oturum onaylamış/vazgeçmiş olabilir: durum
    # yazma anında koşulla denetlenir (onaylı kayıt asla ezilmez).
    moved = await session.execute(
        update(DocumentDraft)
        .where(DocumentDraft.id == draft_id, DocumentDraft.status == "draft")
        .values(fields=new_fields, flags=flags)
        .execution_options(synchronize_session=False)
    )
    await _require_moved(session, moved.rowcount, "düzenlenemez")
    await session.commit()
    await session.refresh(draft)
    return draft


async def _require_moved(session: AsyncSession, rowcount: int, action: str) -> None:
    if rowcount != 1:
        await session.rollback()
        raise HTTPException(409, f"Taslak başka bir işlemle değişti; {action}. Sayfayı yenileyin.")


async def discard_draft(session: AsyncSession, draft_id: int) -> DocumentDraft:
    draft = await get_draft(session, draft_id)
    _editable(draft)
    # Arşiv dosyası silinmez; taslak pasifleşir (izlenebilir). Yalnız hâlâ
    # 'draft' ise: onaylanmış taslak bu yoldan discarded yapılamaz, ters kayıt
    # (reverse) yolu korunur.
    moved = await session.execute(
        update(DocumentDraft)
        .where(DocumentDraft.id == draft_id, DocumentDraft.status == "draft")
        .values(status="discarded")
        .execution_options(synchronize_session=False)
    )
    await _require_moved(session, moved.rowcount, "vazgeçilemedi")
    await session.commit()
    await session.refresh(draft)
    return draft


async def draft_file(session: AsyncSession, draft_id: int):
    draft = await get_draft(session, draft_id)
    return file_archive.resolve_inside(document_root(), draft.stored_path), draft.content_type
