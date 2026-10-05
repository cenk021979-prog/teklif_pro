"""Fiş/fatura belge taslağı (TP-023).

Dosya veritabanında tutulmaz (BLOB yok); belge arşivinde durur. DB'de ilk
makine okuması (``extracted_fields``, değişmez), kullanıcının düzenlediği
taslak (``fields``) ve belirsiz/eksik alan işaretleri (``flags``) tutulur.
"""
from datetime import datetime, timezone

from sqlalchemy import JSON, DateTime, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base


class DocumentDraft(Base):
    __tablename__ = "document_drafts"
    id: Mapped[int] = mapped_column(primary_key=True)
    # Yeniden gönderimde aynı belge ikinci kez kaydedilmez.
    client_uid: Mapped[str] = mapped_column(String(64), unique=True)
    stored_path: Mapped[str] = mapped_column(String(500))
    original_name: Mapped[str | None] = mapped_column(String(255))
    content_type: Mapped[str] = mapped_column(String(64))
    size_bytes: Mapped[int] = mapped_column(Integer)
    sha256: Mapped[str] = mapped_column(String(64), index=True)
    # pdf_text | pdf_scanned | image | ubl_xml
    source_kind: Mapped[str] = mapped_column(String(24))
    page_count: Mapped[int | None] = mapped_column(Integer)
    # Belgeden okunan metin yalnız veridir; komut olarak yorumlanmaz.
    extracted_text: Mapped[str | None] = mapped_column(Text)
    extracted_fields: Mapped[dict] = mapped_column(JSON)
    fields: Mapped[dict] = mapped_column(JSON)
    flags: Mapped[dict] = mapped_column(JSON)
    # draft | confirmed | discarded
    status: Mapped[str] = mapped_column(String(16), default="draft", index=True)
    uploaded_by_user_id: Mapped[int | None] = mapped_column(Integer)
    # TP-024 onayı: oluşan gelen fatura ve tekrar gönderim anahtarı.
    incoming_invoice_id: Mapped[int | None] = mapped_column(Integer)
    confirm_key: Mapped[str | None] = mapped_column(String(64), unique=True)
    confirmed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    confirmed_by_user_id: Mapped[int | None] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=lambda: datetime.now(timezone.utc)
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        onupdate=lambda: datetime.now(timezone.utc),
    )
