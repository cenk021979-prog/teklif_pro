"""Servis fotoğrafı ilişkisi ve metadata (TP-022).

Dosya veritabanında tutulmaz (BLOB yok); servis numarasıyla adlandırılmış
arşiv klasöründe durur (docs/decisions/service_photos_2026-09-30.md).
"""
from datetime import datetime, timezone

from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base


class ServiceVisitPhoto(Base):
    __tablename__ = "service_visit_photos"
    id: Mapped[int] = mapped_column(primary_key=True)
    visit_id: Mapped[int] = mapped_column(ForeignKey("service_visits.id", ondelete="RESTRICT"), index=True)
    # Yeniden gönderimde aynı fotoğraf ikinci kez kaydedilmez.
    client_uid: Mapped[str] = mapped_column(String(64), unique=True)
    stored_path: Mapped[str] = mapped_column(String(500))
    original_name: Mapped[str | None] = mapped_column(String(255))
    content_type: Mapped[str] = mapped_column(String(64))
    size_bytes: Mapped[int] = mapped_column(Integer)
    sha256: Mapped[str] = mapped_column(String(64), index=True)
    caption: Mapped[str | None] = mapped_column(Text)
    uploaded_by_user_id: Mapped[int | None] = mapped_column(Integer)
    # "camera" = uygulamada çekildi, "gallery" = galeriden eklendi.
    source: Mapped[str | None] = mapped_column(String(16))
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=lambda: datetime.now(timezone.utc)
    )
