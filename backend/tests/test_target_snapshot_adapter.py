"""
TP-005B-2 — Bellek-İçi SQLite Hedef Snapshot Test Adaptörü Test Paketi

Zorunlu Testler:
A) ORM Product kaydı -> target_snapshot alanları doğru aktarılıyor.
B) image_url dolu ürün doğru aktarılıyor.
C) image_url boş + source_image_path boş ürün doğru aktarılıyor.
D) sku / legacy_key / barcode nullable durumları güvenli işleniyor.
E) Numeric / list_price veya modeldeki diğer alanlar snapshot üretimini bozmuyor.
F) Aynı SQLite fixture iki kez okunduğunda çıktı birebir aynı ve aynı sırada.
G) Snapshot üretimi sonrasında veritabanındaki Product kayıtları değişmemiş.
H) Üretilen snapshot catalog_import_plan.py içine verildiğinde hedefteki ürün farazi INSERT üretmiyor.
I) Gerçek target snapshot kullanılmadığında STATUS = BLOCKED_NO_TARGET_CATALOG korunuyor.
"""

from __future__ import annotations

import sys
from decimal import Decimal
from pathlib import Path

import pytest
from sqlalchemy.orm import Session

# backend/tools ve backend/app erişimi için sys.path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))

from app.models.product import Product
from catalog_import_plan import ImportDecision, evaluate_catalog_import_plan
from target_snapshot_adapter import (
    create_in_memory_engine,
    export_target_snapshot,
    init_product_table,
)


@pytest.fixture
def in_memory_session():
    """Bellek-içi SQLite engine ve session fikstürü."""
    engine = create_in_memory_engine()
    init_product_table(engine)
    with Session(engine) as session:
        yield session
    engine.dispose()


# ---------------------------------------------------------------------------
# A) ORM Product kaydı -> target_snapshot alanları doğru aktarılıyor
# ---------------------------------------------------------------------------


def test_orm_to_snapshot_field_mapping(in_memory_session: Session):
    p = Product(
        name="DS-2CD1023G0-IUF",
        product_type="inventory",
        sku="HIK-DS-2CD1023",
        barcode="868000000001",
        legacy_key="seed|hikvision|ds-2cd1023g0-iuf|abcdef123456",
        brand="Hikvision",
        category="IP Kamera",
        list_price=Decimal("45.5000"),
        site_price_usd=Decimal("50.0000"),
        price_currency="USD",
        vat_rate=Decimal("20.00"),
        stock_quantity=Decimal("12.000"),
        image_url="https://storage.example.com/cam.png",
        source_image_path="assets/product_images/cam.png",
        is_active=True,
    )
    in_memory_session.add(p)
    in_memory_session.commit()

    snapshot = export_target_snapshot(in_memory_session)

    assert len(snapshot) == 1
    row = snapshot[0]
    assert row["id"] == p.id
    assert row["sku"] == "HIK-DS-2CD1023"
    assert row["barcode"] == "868000000001"
    assert row["legacy_key"] == "seed|hikvision|ds-2cd1023g0-iuf|abcdef123456"
    assert row["brand"] == "Hikvision"
    assert row["name"] == "DS-2CD1023G0-IUF"
    assert row["category"] == "IP Kamera"
    assert row["list_price"] == 45.5
    assert row["image_url"] == "https://storage.example.com/cam.png"
    assert row["source_image_path"] == "assets/product_images/cam.png"
    assert row["is_active"] is True


# ---------------------------------------------------------------------------
# B) image_url dolu ürün doğru aktarılıyor
# ---------------------------------------------------------------------------


def test_product_with_image_url(in_memory_session: Session):
    p = Product(
        name="Cam-With-URL",
        sku="CAM-URL-01",
        brand="Hikvision",
        image_url="https://images.example.com/cam.png",
        source_image_path=None,
    )
    in_memory_session.add(p)
    in_memory_session.commit()

    snapshot = export_target_snapshot(in_memory_session)
    assert len(snapshot) == 1
    assert snapshot[0]["image_url"] == "https://images.example.com/cam.png"
    assert snapshot[0]["source_image_path"] is None


# ---------------------------------------------------------------------------
# C) image_url boş + source_image_path boş ürün doğru aktarılıyor
# ---------------------------------------------------------------------------


def test_product_with_empty_images(in_memory_session: Session):
    p = Product(
        name="No-Image-Product",
        sku="NO-IMG-01",
        brand="BrandX",
        image_url=None,
        source_image_path=None,
    )
    in_memory_session.add(p)
    in_memory_session.commit()

    snapshot = export_target_snapshot(in_memory_session)
    assert len(snapshot) == 1
    assert snapshot[0]["image_url"] is None
    assert snapshot[0]["source_image_path"] is None


# ---------------------------------------------------------------------------
# D) sku / legacy_key / barcode nullable durumları güvenli işleniyor
# ---------------------------------------------------------------------------


def test_nullable_fields_handling(in_memory_session: Session):
    p = Product(
        name="Minimal-Product",
        sku="MIN-01",  # sku not null
        barcode=None,  # barcode null
        legacy_key=None,  # legacy_key null
        brand=None,  # brand null
        list_price=None,  # list_price null
    )
    in_memory_session.add(p)
    in_memory_session.commit()

    snapshot = export_target_snapshot(in_memory_session)
    assert len(snapshot) == 1
    row = snapshot[0]
    assert row["sku"] == "MIN-01"
    assert row["barcode"] is None
    assert row["legacy_key"] is None
    assert row["brand"] is None
    assert row["list_price"] is None


# ---------------------------------------------------------------------------
# E) Numeric / list_price veya modeldeki diğer alanlar snapshot üretimini bozmuyor
# ---------------------------------------------------------------------------


def test_numeric_and_extra_fields_compatibility(in_memory_session: Session):
    p = Product(
        name="Numeric-Test",
        sku="NUM-01",
        list_price=Decimal("9999.9900"),
        site_price_usd=Decimal("8500.5000"),
        service_price_usd=Decimal("1200.0000"),
        stock_quantity=Decimal("150.750"),
        reorder_level=Decimal("25.000"),
    )
    in_memory_session.add(p)
    in_memory_session.commit()

    snapshot = export_target_snapshot(in_memory_session)
    row = snapshot[0]
    assert row["list_price"] == 9999.99
    assert row["site_price_usd"] == 8500.5
    assert row["stock_quantity"] == 150.75


# ---------------------------------------------------------------------------
# F) Aynı SQLite fixture iki kez okunduğunda çıktı birebir aynı ve aynı sırada
# ---------------------------------------------------------------------------


def test_deterministic_ordering_and_reproducibility(in_memory_session: Session):
    products = [
        Product(id=3, name="Product-3", sku="SKU-C"),
        Product(id=1, name="Product-1", sku="SKU-A"),
        Product(id=2, name="Product-2", sku="SKU-B"),
    ]
    in_memory_session.add_all(products)
    in_memory_session.commit()

    snap1 = export_target_snapshot(in_memory_session)
    snap2 = export_target_snapshot(in_memory_session)

    assert snap1 == snap2
    # Sabit ORDER BY: id ASC (1, 2, 3)
    assert [p["id"] for p in snap1] == [1, 2, 3]
    assert [p["sku"] for p in snap1] == ["SKU-A", "SKU-B", "SKU-C"]


# ---------------------------------------------------------------------------
# G) Snapshot üretimi sonrasında veritabanındaki Product kayıtları değişmemiş (immutability)
# ---------------------------------------------------------------------------


def test_database_records_immutability(in_memory_session: Session):
    p = Product(
        name="Immutable-Product",
        sku="IMM-01",
        brand="Hikvision",
        list_price=Decimal("100.0000"),
        site_price_usd=Decimal("120.0000"),
        stock_quantity=Decimal("50.000"),
    )
    in_memory_session.add(p)
    in_memory_session.commit()

    # Snapshot al
    export_target_snapshot(in_memory_session)

    # Veritabanındaki kaydı tekrar sorgula
    refreshed = in_memory_session.get(Product, p.id)
    assert refreshed is not None
    assert refreshed.name == "Immutable-Product"
    assert refreshed.sku == "IMM-01"
    assert refreshed.brand == "Hikvision"
    assert refreshed.list_price == Decimal("100.0000")
    assert refreshed.site_price_usd == Decimal("120.0000")
    assert refreshed.stock_quantity == Decimal("50.000")
    # Session dirty olmamalı
    assert not in_memory_session.dirty


# ---------------------------------------------------------------------------
# H) Üretilen snapshot catalog_import_plan.py içine verildiğinde farazi INSERT üretmiyor
# ---------------------------------------------------------------------------


def test_integration_with_catalog_import_plan_no_phantom_insert(in_memory_session: Session):
    p1 = Product(
        name="AE-DC2018-D1",
        sku="HIK-AE-DC2018-D1",
        brand="Hikvision",
        image_url="https://storage.example.com/cam.png",
        list_price=Decimal("32.4500"),
    )
    in_memory_session.add(p1)
    in_memory_session.commit()

    # Bellek-içi SQLite'tan snapshot üret
    target_snapshot = export_target_snapshot(in_memory_session)
    assert len(target_snapshot) == 1

    source_records = [
        {
            "brand": "Hikvision",
            "name": "AE-DC2018-D1",
            "list_price": 32.45,
            "currency": "USD",
            "_source": "seed",
        }
    ]

    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
    )

    # Hedefte ürün bulunduğu için INSERT değil, SKIP (görseli dolu) üretmeli
    assert plan.status == "READY"
    assert plan.decisions_summary["INSERT"] == 0
    assert plan.decisions_summary["SKIP"] == 1
    assert plan.plan_items[0].decision == ImportDecision.SKIP
    assert plan.plan_items[0].target_match_id == p1.id


# ---------------------------------------------------------------------------
# I) Gerçek target snapshot kullanılmadığında STATUS = BLOCKED_NO_TARGET_CATALOG korunuyor
# ---------------------------------------------------------------------------


def test_real_target_status_remains_blocked_when_no_snapshot_provided():
    source_records = [
        {"brand": "Hikvision", "name": "Prod-1", "list_price": 10.0, "currency": "USD", "_source": "seed"}
    ]
    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=None,  # Gerçek snapshot yok
    )

    assert plan.status == "BLOCKED_NO_TARGET_CATALOG"
    assert plan.target_status == "BLOCKED_NO_TARGET_CATALOG"
    assert plan.decisions_summary["INSERT"] == 0
    assert "HEDEF KATALOG BULUNAMADI" in (plan.blocker_reason or "")
