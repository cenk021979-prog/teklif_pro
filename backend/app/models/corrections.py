"""TP-025: düzeltme kitaplığı.

Onaylı örnekler (ilk makine okuması ↔ kullanıcının onayladığı değer) ve
bunlardan çıkarılan tedarikçiye özel kurallar. Bu bir model eğitimi değildir:
kural yalnız aynı tedarikçiden gelen aynı metin için önceki onayı ÖNERİ olarak
getirir; öneri onayı atlamaz. Veriler bu veritabanında kalır.
"""
from datetime import datetime, timezone
from decimal import Decimal

from sqlalchemy import JSON, Boolean, DateTime, Integer, Numeric, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base


class DocumentCorrection(Base):
    __tablename__ = "document_corrections"
    id: Mapped[int] = mapped_column(primary_key=True)
    draft_id: Mapped[int] = mapped_column(Integer, index=True)
    supplier_key: Mapped[str] = mapped_column(String(160), index=True)
    field: Mapped[str] = mapped_column(String(40))
    extracted_value: Mapped[object] = mapped_column(JSON, nullable=True)
    confirmed_value: Mapped[object] = mapped_column(JSON, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=lambda: datetime.now(timezone.utc)
    )


class SupplierRule(Base):
    __tablename__ = "supplier_rules"
    __table_args__ = (UniqueConstraint("supplier_key", "kind", "source_text", name="uq_supplier_rule"),)
    id: Mapped[int] = mapped_column(primary_key=True)
    # vkn:<no> ya da ad:<normalize ad>; kurallar tedarikçiler arasında paylaşılmaz.
    supplier_key: Mapped[str] = mapped_column(String(160), index=True)
    # product_match | supplier_name
    kind: Mapped[str] = mapped_column(String(24))
    source_text: Mapped[str] = mapped_column(String(300))
    target_product_id: Mapped[int | None] = mapped_column(Integer)
    target_value: Mapped[str | None] = mapped_column(String(255))
    # Birim kuralı: 1 belge birimi = stock_factor stok birimi (ör. 1 Kutu = 305 m).
    stock_factor: Mapped[Decimal | None] = mapped_column(Numeric(14, 4))
    is_enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    uses_count: Mapped[int] = mapped_column(Integer, default=0)
    created_from_draft_id: Mapped[int | None] = mapped_column(Integer)
    last_used_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=lambda: datetime.now(timezone.utc)
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        onupdate=lambda: datetime.now(timezone.utc),
    )
