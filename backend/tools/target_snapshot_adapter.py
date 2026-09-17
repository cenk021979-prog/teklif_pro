"""
TP-005B-2 — Bellek-İçi SQLite Hedef Snapshot Test Adaptörü

Gerçek Product ORM modelini (app.models.product.Product) kullanarak
bir SQLAlchemy Session üzerinden deterministik target_snapshot (list[dict]) üretir.

Kurallar:
- Salt-okunurdur: SELECT/projeksiyon yapar, veritabanındaki kayıtları asla değiştirmez.
- Deterministiktir: Sabit ORDER BY (id ASC, sku ASC) uygular.
- Testlerde sqlite:///:memory: kullanılır; diskte kalıcı .db dosyası oluşturmaz.
- Canlı veritabanı veya dış API bağlantısı yapmaz.
"""

from __future__ import annotations

from decimal import Decimal
from typing import Any

from sqlalchemy import Engine, create_engine, select
from sqlalchemy.orm import Session
from sqlalchemy.pool import StaticPool

from app.models.product import Product


def export_target_snapshot(session: Session) -> list[dict[str, Any]]:
    """
    Session üzerinden Product kayıtlarını okuyup catalog_import_plan.py
    sözleşmesine uygun deterministik list[dict] döndürür.
    Kayıtlar üzerinde hiçbir değişiklik yapmaz (salt-okunur projeksiyon).
    """
    stmt = select(Product).order_by(Product.id.asc(), Product.sku.asc())
    products = session.scalars(stmt).all()

    snapshot: list[dict[str, Any]] = []
    for p in products:
        item: dict[str, Any] = {
            "id": p.id,
            "sku": p.sku,
            "barcode": p.barcode,
            "legacy_key": p.legacy_key,
            "brand": p.brand,
            "name": p.name,
            "image_url": p.image_url,
            "source_image_path": p.source_image_path,
            # Karar motorunun immutability ve uyumluluk denetimleri için ek alanlar
            "category": p.category,
            "list_price": float(p.list_price) if p.list_price is not None else None,
            "price_currency": p.price_currency,
            "site_price_usd": float(p.site_price_usd) if p.site_price_usd is not None else 0.0,
            "vat_rate": float(p.vat_rate) if p.vat_rate is not None else 20.0,
            "stock_quantity": float(p.stock_quantity) if p.stock_quantity is not None else 0.0,
            "is_active": p.is_active,
        }
        snapshot.append(item)
    return snapshot


def create_in_memory_engine() -> Engine:
    """Yalnızca test amaçlı bellek-içi (in-memory) SQLite engine oluşturur."""
    return create_engine(
        "sqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )


def init_product_table(engine: Engine) -> None:
    """Product tablosunu ORM metadata üzerinden SQLite üzerinde oluşturur."""
    Product.__table__.create(bind=engine, checkfirst=True)
