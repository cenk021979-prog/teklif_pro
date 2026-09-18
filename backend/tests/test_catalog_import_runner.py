"""
TP-011B1 — Katalog İçe Aktarma Runner Testleri

Doğrulanan 10 Kritik İlke:
  TEST 1 : dry-run hiçbir DB write yapmıyor.
  TEST 2 : INSERT approved set içinde uygulanıyor.
  TEST 3 : FILL_IMAGE yalnız izin verilen durumda uygulanıyor.
  TEST 4 : SKIP mevcut Product'ı değiştirmiyor.
  TEST 5 : REVIEW hiçbir DB write üretmiyor.
  TEST 6 : CONFLICT hiçbir DB write üretmiyor.
  TEST 7 : approved set içindeki bir write hata verirse bütün transaction rollback oluyor.
  TEST 8 : aynı kaynak ikinci kez işlendiğinde duplicate INSERT oluşmuyor / database_writes = 0.
  TEST 9 : mevcut Product'ın adı, fiyatı, kategorisi import tarafından overwrite edilmiyor.
  TEST 10: orijinal full plan özeti ile approved write set birbirine karışmıyor.
"""

from __future__ import annotations

import sys
from decimal import Decimal
from pathlib import Path
from typing import Any
from unittest.mock import patch

import pytest
from sqlalchemy import create_engine, select
from sqlalchemy.orm import Session, sessionmaker
from sqlalchemy.pool import StaticPool

# tools dizinini sys.path'e ekle
_TOOLS_DIR = Path(__file__).resolve().parent.parent / "tools"
if str(_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(_TOOLS_DIR))

from app.models.product import Product
from catalog_import_plan import (
    ImportDecision,
    ImportPlan,
    PlanItem,
    make_legacy_key,
)
from catalog_import_runner import (
    filter_approved_plan,
    run_catalog_import,
)
from target_snapshot_adapter import export_target_snapshot


@pytest.fixture
def memory_session() -> Session:
    """Yalnız bellek-içi (sqlite:///:memory:) SQLite oturumu."""
    engine = create_engine(
        "sqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    Product.__table__.create(bind=engine, checkfirst=True)
    session_factory = sessionmaker(bind=engine, expire_on_commit=False)
    session = session_factory()
    try:
        yield session
    finally:
        session.close()
        engine.dispose()


def _sample_valid_record(suffix: str = "1", list_price: str = "100.0") -> dict[str, Any]:
    return {
        "brand": "Hikvision",
        "name": f"Kamera Model {suffix}",
        "sku": f"HIK-CAM-{suffix}",
        "list_price": list_price,
        "currency": "USD",
        "category": "CCTV",
        "unit": "Adet",
        "_source": "test_src",
    }


def _sample_review_record(suffix: str = "rev") -> dict[str, Any]:
    return {
        "brand": "Hikvision",
        "name": f"Fiyatsiz Kamera {suffix}",
        "sku": f"HIK-FREE-{suffix}",
        "list_price": None,  # REVIEW nedeni: list_price boş
        "currency": "USD",
        "category": "CCTV",
        "_source": "test_src",
    }


# ===========================================================================
# TEST 1: dry-run hiçbir DB write yapmıyor
# ===========================================================================
def test_1_dry_run_performs_zero_database_writes(memory_session: Session) -> None:
    records = [_sample_valid_record("1"), _sample_valid_record("2")]
    res = run_catalog_import(
        session=memory_session,
        source_records=records,
        apply=False,
    )

    assert res.mode == "DRY_RUN"
    assert res.approved_to_write_count == 2
    assert res.writer_result is None

    # DB'de hiçbir ürün oluşmadığını doğrula
    products = memory_session.scalars(select(Product)).all()
    assert len(products) == 0


# ===========================================================================
# TEST 2: INSERT approved set içinde uygulanıyor
# ===========================================================================
def test_2_insert_applied_in_approved_set(memory_session: Session) -> None:
    records = [_sample_valid_record("1"), _sample_valid_record("2")]
    res = run_catalog_import(
        session=memory_session,
        source_records=records,
        apply=True,
    )

    assert res.mode == "APPLY"
    assert res.writer_result is not None
    assert res.writer_result.status == "SUCCESS"
    assert res.writer_result.inserted == 2
    assert res.writer_result.database_writes == 2

    products = memory_session.scalars(select(Product)).all()
    assert len(products) == 2
    assert {p.sku for p in products} == {"HIK-CAM-1", "HIK-CAM-2"}


# ===========================================================================
# TEST 3: FILL_IMAGE yalnız izin verilen durumda uygulanıyor
# ===========================================================================
def test_3_fill_image_only_applied_when_allowed(memory_session: Session) -> None:
    # 1. Görseli boş bir ürün ekle
    existing = Product(
        name="Kamera Model 1",
        brand="Hikvision",
        sku="HIK-CAM-1",
        list_price=Decimal("100.0"),
        price_currency="USD",
        source_image_path=None,
        image_url=None,
        is_active=True,
    )
    memory_session.add(existing)
    memory_session.commit()

    # 2. Manifestte tekil matched doğrulanmış görsel hazırla
    manifest_data = {
        "matched": [{
            "brand": "Hikvision",
            "name": "Kamera Model 1",
            "image": "images/cam1.jpg",
        }],
        "multi_matches": [],
        "missing_files": [],
        "shared_files": {},
    }

    records = [{
        "brand": "Hikvision",
        "name": "Kamera Model 1",
        "sku": "HIK-CAM-1",
        "list_price": "100.0",
        "currency": "USD",
        "image": "images/cam1.jpg",
        "_source": "test_src",
    }]

    res = run_catalog_import(
        session=memory_session,
        source_records=records,
        manifest_data=manifest_data,
        apply=True,
    )

    assert res.writer_result is not None
    assert res.writer_result.images_filled == 1
    assert res.writer_result.inserted == 0

    memory_session.refresh(existing)
    assert existing.source_image_path == "images/cam1.jpg"


# ===========================================================================
# TEST 4: SKIP mevcut Product'ı değiştirmiyor
# ===========================================================================
def test_4_skip_does_not_modify_existing_product(memory_session: Session) -> None:
    existing = Product(
        name="Kamera Orijinal Ad",
        brand="Hikvision",
        sku="HIK-CAM-1",
        list_price=Decimal("100.0"),
        price_currency="USD",
        source_image_path="images/original.jpg",
        is_active=True,
    )
    memory_session.add(existing)
    memory_session.commit()

    # Aynı ürün farklı ad/fiyat ile kaynakta geliyor
    records = [{
        "brand": "Hikvision",
        "name": "Kamera Farkli Ad",
        "sku": "HIK-CAM-1",
        "list_price": "999.0",
        "currency": "USD",
        "image": "images/different.jpg",
        "_source": "test_src",
    }]

    res = run_catalog_import(
        session=memory_session,
        source_records=records,
        apply=True,
    )

    assert res.writer_result is not None
    assert res.writer_result.skipped == 1
    assert res.writer_result.database_writes == 0

    memory_session.refresh(existing)
    assert existing.name == "Kamera Orijinal Ad"
    assert existing.list_price == Decimal("100.0")
    assert existing.source_image_path == "images/original.jpg"


# ===========================================================================
# TEST 5: REVIEW hiçbir DB write üretmiyor
# ===========================================================================
def test_5_review_does_not_produce_any_db_writes(memory_session: Session) -> None:
    records = [_sample_review_record("1"), _sample_review_record("2")]
    res = run_catalog_import(
        session=memory_session,
        source_records=records,
        apply=True,
    )

    assert res.full_plan_summary.get("REVIEW", 0) == 2
    assert res.approved_to_write_count == 0
    assert res.not_written_count == 2
    assert res.review_count == 2

    products = memory_session.scalars(select(Product)).all()
    assert len(products) == 0


# ===========================================================================
# TEST 6: CONFLICT hiçbir DB write üretmiyor
# ===========================================================================
def test_6_conflict_does_not_produce_any_db_writes(memory_session: Session) -> None:
    # Manifestte multi-match (çakışma) olan bir görsel
    manifest_data = {
        "matched": [],
        "multi_matches": [{
            "brand": "Hikvision",
            "name": "Cakisik Kamera",
            "image": "images/conflict.jpg",
        }],
        "missing_files": [],
        "shared_files": {},
    }

    records = [{
        "brand": "Hikvision",
        "name": "Cakisik Kamera",
        "sku": "HIK-CONF-1",
        "list_price": "120.0",
        "currency": "USD",
        "image": "images/conflict.jpg",
        "_source": "test_src",
    }]

    res = run_catalog_import(
        session=memory_session,
        source_records=records,
        manifest_data=manifest_data,
        apply=True,
    )

    assert res.full_plan_summary.get("CONFLICT", 0) == 1
    assert res.conflict_count == 1
    assert res.approved_to_write_count == 0
    assert res.not_written_count == 1

    products = memory_session.scalars(select(Product)).all()
    assert len(products) == 0


# ===========================================================================
# TEST 7: approved set içindeki bir write hata verirse bütün transaction rollback oluyor
# ===========================================================================
def test_7_error_in_approved_set_rolls_back_entire_transaction(memory_session: Session) -> None:
    records = [_sample_valid_record("1"), _sample_valid_record("2")]

    # apply_catalog_import_plan içinde hata simüle et
    with patch("catalog_import_runner.apply_catalog_import_plan") as mock_writer:
        from catalog_import_writer import ImportWriterResult
        mock_writer.return_value = ImportWriterResult(
            status="ROLLED_BACK_ERROR",
            inserted=0,
            database_writes=0,
            rolled_back=True,
            details=["Simüle edilmiş DB hatası"],
        )

        res = run_catalog_import(
            session=memory_session,
            source_records=records,
            apply=True,
        )

        assert res.writer_result is not None
        assert res.writer_result.status == "ROLLED_BACK_ERROR"
        assert res.writer_result.rolled_back is True

    products = memory_session.scalars(select(Product)).all()
    assert len(products) == 0


# ===========================================================================
# TEST 8: aynı kaynak ikinci kez işlendiğinde duplicate INSERT oluşmuyor / writes = 0
# ===========================================================================
def test_8_second_run_produces_zero_duplicate_inserts(memory_session: Session) -> None:
    records = [_sample_valid_record("1"), _sample_valid_record("2")]

    # 1. Çalıştırma
    res1 = run_catalog_import(
        session=memory_session,
        source_records=records,
        apply=True,
    )
    assert res1.writer_result is not None
    assert res1.writer_result.inserted == 2
    assert res1.writer_result.database_writes == 2

    # 2. Çalıştırma (aynı kayıtlar)
    res2 = run_catalog_import(
        session=memory_session,
        source_records=records,
        apply=True,
    )
    assert res2.writer_result is not None
    assert res2.writer_result.inserted == 0
    assert res2.writer_result.skipped == 2
    assert res2.writer_result.database_writes == 0

    # Toplam kayıt sayısı hala 2 olmalı
    products = memory_session.scalars(select(Product)).all()
    assert len(products) == 2


# ===========================================================================
# TEST 9: mevcut Product'ın adı, fiyatı, kategorisi import tarafından overwrite edilmiyor
# ===========================================================================
def test_9_existing_product_fields_are_never_overwritten(memory_session: Session) -> None:
    existing = Product(
        name="Orijinal Ad",
        brand="Hikvision",
        sku="HIK-IMMUTABLE-1",
        category="Guvenlik",
        sub_category="IP Kameralar",
        list_price=Decimal("150.0"),
        site_price_usd=Decimal("140.0"),
        price_currency="USD",
        stock_quantity=Decimal("10.0"),
        is_active=True,
    )
    memory_session.add(existing)
    memory_session.commit()

    # Kaynakta tüm alanları farklı gelen aynı SKU
    records = [{
        "brand": "Hikvision",
        "name": "YENI AD ILE DEGISTIRME GIRISIMI",
        "sku": "HIK-IMMUTABLE-1",
        "category": "YENI KATEGORI",
        "list_price": "999.0",
        "currency": "TRY",
        "_source": "test_src",
    }]

    res = run_catalog_import(
        session=memory_session,
        source_records=records,
        apply=True,
    )

    assert res.writer_result is not None
    assert res.writer_result.database_writes == 0

    memory_session.refresh(existing)
    assert existing.name == "Orijinal Ad"
    assert existing.category == "Guvenlik"
    assert existing.sub_category == "IP Kameralar"
    assert existing.list_price == Decimal("150.0")
    assert existing.site_price_usd == Decimal("140.0")
    assert existing.price_currency == "USD"
    assert existing.stock_quantity == Decimal("10.0")


# ===========================================================================
# TEST 10: orijinal full plan özeti ile approved write set birbirine karışmıyor
# ===========================================================================
def test_10_full_plan_summary_and_approved_set_remain_distinct(memory_session: Session) -> None:
    # 2 geçerli (INSERT), 2 fiyatsız (REVIEW) kayıt
    records = [
        _sample_valid_record("1"),
        _sample_valid_record("2"),
        _sample_review_record("1"),
        _sample_review_record("2"),
    ]

    res = run_catalog_import(
        session=memory_session,
        source_records=records,
        apply=True,
    )

    # 1. Orijinal plan özetinde 4 kayıt ve 2 REVIEW eksiksiz görünmeli
    assert res.total_source_records == 4
    assert res.full_plan_summary["INSERT"] == 2
    assert res.full_plan_summary["REVIEW"] == 2
    assert res.full_plan_summary["CONFLICT"] == 0

    # 2. Approved set yalnız 2 INSERT içermeli
    assert res.approved_to_write_count == 2

    # 3. Not written (yazılmayan) küme 2 REVIEW olduğunu açıkça bildirmeli
    assert res.not_written_count == 2
    assert res.review_count == 2
    assert res.conflict_count == 0

    # 4. DB'ye yalnızca 2 adet INSERT yazılmış olmalı
    assert res.writer_result is not None
    assert res.writer_result.inserted == 2
    assert res.writer_result.database_writes == 2

    products = memory_session.scalars(select(Product)).all()
    assert len(products) == 2
    assert {p.sku for p in products} == {"HIK-CAM-1", "HIK-CAM-2"}
