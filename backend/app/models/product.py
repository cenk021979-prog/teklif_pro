from datetime import datetime
from decimal import Decimal

from sqlalchemy import Boolean, DateTime, Integer, JSON, Numeric, String, Text, func
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base


class Product(Base):
    __tablename__ = "products"

    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str] = mapped_column(String(240), nullable=False, index=True)
    product_type: Mapped[str] = mapped_column(
        String(32), nullable=False, default="inventory", server_default="inventory"
    )
    sku: Mapped[str] = mapped_column(String(80), nullable=False, unique=True)
    barcode: Mapped[str | None] = mapped_column(String(120), unique=True)
    category: Mapped[str | None] = mapped_column(String(120), index=True)
    sub_category: Mapped[str | None] = mapped_column(String(120), index=True)
    device_type: Mapped[str | None] = mapped_column(String(120))
    technology: Mapped[str | None] = mapped_column(String(120))
    brand: Mapped[str | None] = mapped_column(String(120), index=True)
    display_name: Mapped[str | None] = mapped_column(String(300))
    offer_description: Mapped[str | None] = mapped_column(Text)
    supplier: Mapped[str | None] = mapped_column(String(160), index=True)
    tags: Mapped[list[str] | None] = mapped_column(JSON)
    match_codes: Mapped[list[str] | None] = mapped_column(JSON)
    unit: Mapped[str] = mapped_column(
        String(32), nullable=False, default="Adet", server_default="Adet"
    )
    list_price: Mapped[Decimal | None] = mapped_column(Numeric(14, 4))
    service_price_usd: Mapped[Decimal] = mapped_column(
        Numeric(14, 4), nullable=False, default=Decimal("0"), server_default="0"
    )
    site_price_usd: Mapped[Decimal] = mapped_column(
        Numeric(14, 4), nullable=False, default=Decimal("0"), server_default="0"
    )
    price_currency: Mapped[str] = mapped_column(
        String(3), nullable=False, default="USD", server_default="USD"
    )
    vat_rate: Mapped[Decimal] = mapped_column(
        Numeric(5, 2), nullable=False, default=Decimal("20"), server_default="20"
    )
    # TP-021: servis sırasında kullanılan malzeme (adaptör, RJ45, HDD…).
    # Ayrı katalog yerine sınıf: aynı ürün mükerrer oluşturulmaz.
    is_service_material: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=False, server_default="0", index=True
    )
    track_inventory: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=True, server_default="1"
    )
    stock_quantity: Mapped[Decimal] = mapped_column(
        Numeric(14, 3), nullable=False, default=Decimal("0"), server_default="0"
    )
    reorder_level: Mapped[Decimal] = mapped_column(
        Numeric(14, 3), nullable=False, default=Decimal("0"), server_default="0"
    )
    description: Mapped[str | None] = mapped_column(Text)
    image_url: Mapped[str | None] = mapped_column(String(500))
    source_image_path: Mapped[str | None] = mapped_column(String(500))
    source_pdf: Mapped[str | None] = mapped_column(String(500))
    source_page: Mapped[int | None] = mapped_column(Integer)
    import_source: Mapped[str | None] = mapped_column(String(80), index=True)
    legacy_key: Mapped[str | None] = mapped_column(String(64), unique=True)
    is_active: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=True, server_default="1"
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )
