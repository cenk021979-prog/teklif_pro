"""
TP-005C-2 -- Idempotent Transaction Writer Unit Testleri

Bellek-ici SQLite (sqlite:///:memory:) uzerinde zorunlu 15 kabul senaryosu (A-O):
A) Tek guvenli INSERT plani
B) Ayni INSERT plani ikinci kez calistirilir (Idempotency)
C) FILL_IMAGE yalnizca bos gorsel alanini doldurur
D) Hedef gorsel zaten doluysa ezilmez
E) SKIP karari veritabanina yazmaz
F) CONFLICT plani strict modda rollback yapar (DATABASE_WRITES = 0)
G) REVIEW plani strict modda rollback yapar (DATABASE_WRITES = 0)
H) INSERT + CONFLICT karisik planda hicbir sey commit edilmez
I) FILL_IMAGE + REVIEW karisik planda gorsel bile degistirilmez
J) Transaction exception aninda tam rollback
K) FILL_IMAGE izin verilmeyen diger alanlari degistirmez
L) Iki ardisik calisma sonrasi ayni final DB snapshot'i
M) Kalici SQLite dosyasi olusmaz (memory-only)
N) Gercek PostgreSQL/API kullanilmaz
O) Gercek target katalog olmadiginda ana dry-run STATUS = BLOCKED_NO_TARGET_CATALOG korunur
"""

from __future__ import annotations

import copy
import sys
from decimal import Decimal
from pathlib import Path
from unittest.mock import patch

import pytest
from sqlalchemy import select

# tools/ dizinine erisim icin path ayarla
_TOOLS_DIR = Path(__file__).resolve().parents[1] / "tools"
if str(_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(_TOOLS_DIR))

from app.models.product import Product
from catalog_dry_run import run_catalog_dry_run
from catalog_import_plan import (
    ImportDecision,
    ImportPlan,
    PlanItem,
)
from catalog_import_writer import (
    ALLOWED_INSERT_FIELDS,
    ImportWriterResult,
    apply_catalog_import_plan,
    create_memory_test_session,
)
from target_snapshot_adapter import export_target_snapshot


@pytest.fixture
def memory_session():
    """Her test icin izole bellek-ici SQLite oturumu saglar."""
    engine, session = create_memory_test_session()
    yield session
    session.close()
    engine.dispose()


# ---------------------------------------------------------------------------
# Test A: Tek Güvenli INSERT Planı
# ---------------------------------------------------------------------------


def test_a_single_safe_insert_plan(memory_session):
    """A) Tek guvenli INSERT plani: 1 Product eklenir, whitelist alanlari aktarilir, commit olur."""
    source_rec = {
        "_source": "seed",
        "brand": "Hikvision",
        "name": "DS-2CD2043G2-I",
        "list_price": 65.50,
        "currency": "USD",
        "category": "IP Kamera",
        "sku": "HIK-2043-4MP",
        "barcode": "8680001001",
        "description": "4 MP AcuSense Bullet Kamera",
        "image": "assets/product_images/cam2043.png",
    }
    plan = ImportPlan(
        status="READY",
        total_source_records=1,
        decisions_summary={"INSERT": 1, "FILL_IMAGE": 0, "SKIP": 0, "CONFLICT": 0, "REVIEW": 0},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.INSERT,
                source_record=source_rec,
                reason="Hedefte bulunmayan yeni urun",
            )
        ],
    )

    result = apply_catalog_import_plan(memory_session, plan, strict=True)

    assert result.status == "SUCCESS"
    assert result.inserted == 1
    assert result.database_writes == 1
    assert result.rolled_back is False

    # Veritabanindaki kaydi dogrula
    products = memory_session.execute(select(Product)).scalars().all()
    assert len(products) == 1
    prod = products[0]
    assert prod.name == "DS-2CD2043G2-I"
    assert prod.brand == "Hikvision"
    assert prod.sku == "HIK-2043-4MP"
    assert prod.barcode == "8680001001"
    assert prod.list_price == Decimal("65.50")
    assert prod.price_currency == "USD"
    assert prod.category == "IP Kamera"
    assert prod.source_image_path == "assets/product_images/cam2043.png"
    assert prod.import_source == "seed"


# ---------------------------------------------------------------------------
# Test B: Idempotency (Aynı INSERT Planı İkinci Kez Çalıştırılır)
# ---------------------------------------------------------------------------


def test_b_idempotent_insert_second_run(memory_session):
    """B) Ayni INSERT plani ikinci kez calistirildiginda duplicate olusmaz, kayit sayisi degismez."""
    source_rec = {
        "_source": "seed",
        "brand": "Dahua",
        "name": "IPC-HFW2431S",
        "list_price": 55.0,
        "sku": "DAH-2431",
    }
    plan = ImportPlan(
        status="READY",
        total_source_records=1,
        decisions_summary={"INSERT": 1, "FILL_IMAGE": 0, "SKIP": 0, "CONFLICT": 0, "REVIEW": 0},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.INSERT,
                source_record=source_rec,
                reason="Yeni urun",
            )
        ],
    )

    # Ilk calistirma
    res1 = apply_catalog_import_plan(memory_session, plan)
    assert res1.inserted == 1
    assert res1.database_writes == 1

    # Ikinci calistirma (ayni plan)
    res2 = apply_catalog_import_plan(memory_session, plan)
    assert res2.inserted == 0
    assert res2.database_writes == 0
    assert res2.skipped == 1

    # Toplam kayit sayisi degismemeli
    count = len(memory_session.execute(select(Product)).scalars().all())
    assert count == 1


# ---------------------------------------------------------------------------
# Test C: FILL_IMAGE Yalnızca Boş Görsel Alanını Doldurur
# ---------------------------------------------------------------------------


def test_c_fill_image_success(memory_session):
    """C) FILL_IMAGE: Yalnizca bos gorsel alani doldurulur; fiyat/ad/kategori/stok degismez."""
    # Onceden veritabanina gorselsiz urun ekle
    existing = Product(
        name="DS-2CD1023G0-IUF",
        brand="Hikvision",
        sku="HIK-1023",
        list_price=Decimal("45.0"),
        stock_quantity=Decimal("15"),
        category="IP Kamera",
        source_image_path=None,
        image_url=None,
    )
    memory_session.add(existing)
    memory_session.commit()
    prod_id = existing.id

    plan = ImportPlan(
        status="READY",
        total_source_records=1,
        decisions_summary={"INSERT": 0, "FILL_IMAGE": 1, "SKIP": 0, "CONFLICT": 0, "REVIEW": 0},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.FILL_IMAGE,
                source_record={"brand": "Hikvision", "name": "DS-2CD1023G0-IUF"},
                reason="Hedef gorsel bos, TP-004 tekil MATCHED",
                target_match_id=prod_id,
                target_match_sku="HIK-1023",
                image_to_fill="assets/product_images/cam1023.png",
            )
        ],
    )

    res = apply_catalog_import_plan(memory_session, plan)
    assert res.status == "SUCCESS"
    assert res.images_filled == 1
    assert res.database_writes == 1

    # DB kontrolu
    memory_session.expire_all()
    updated = memory_session.get(Product, prod_id)
    assert updated.source_image_path == "assets/product_images/cam1023.png"
    assert updated.name == "DS-2CD1023G0-IUF"
    assert updated.list_price == Decimal("45.0")
    assert updated.stock_quantity == Decimal("15")
    assert updated.category == "IP Kamera"


# ---------------------------------------------------------------------------
# Test D: Hedef Görsel Zaten Doluysa Ezilmez
# ---------------------------------------------------------------------------


def test_d_fill_image_already_filled_no_overwrite(memory_session):
    """D) Hedef gorsel zaten doluysa uzerine yazilmaz; guvenli sekilde engellenir."""
    existing = Product(
        name="DS-2CD1023G0-IUF",
        brand="Hikvision",
        sku="HIK-1023",
        list_price=Decimal("45.0"),
        source_image_path="assets/original_image.png",
    )
    memory_session.add(existing)
    memory_session.commit()
    prod_id = existing.id

    plan = ImportPlan(
        status="READY",
        total_source_records=1,
        decisions_summary={"INSERT": 0, "FILL_IMAGE": 1, "SKIP": 0, "CONFLICT": 0, "REVIEW": 0},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.FILL_IMAGE,
                source_record={"brand": "Hikvision", "name": "DS-2CD1023G0-IUF"},
                reason="Gorsel doldurma istegi",
                target_match_id=prod_id,
                target_match_sku="HIK-1023",
                image_to_fill="assets/different_new_image.png",
            )
        ],
    )

    res = apply_catalog_import_plan(memory_session, plan)
    assert res.images_filled == 0
    assert res.database_writes == 0
    assert res.blocked == 1

    memory_session.expire_all()
    prod = memory_session.get(Product, prod_id)
    assert prod.source_image_path == "assets/original_image.png"  # Degismedi!


# ---------------------------------------------------------------------------
# Test E: SKIP Kararı Veritabanına Yazmaz
# ---------------------------------------------------------------------------


def test_e_skip_decision_no_writes(memory_session):
    """E) SKIP: DATABASE_WRITES = 0."""
    plan = ImportPlan(
        status="READY",
        total_source_records=1,
        decisions_summary={"INSERT": 0, "FILL_IMAGE": 0, "SKIP": 1, "CONFLICT": 0, "REVIEW": 0},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.SKIP,
                source_record={"brand": "Brand", "name": "Name"},
                reason="Hedefte mevcut veya mukerrer",
            )
        ],
    )

    res = apply_catalog_import_plan(memory_session, plan)
    assert res.database_writes == 0
    assert res.skipped == 1


# ---------------------------------------------------------------------------
# Test F: CONFLICT Bulunan Plan Strict Modda Rollback Yapar
# ---------------------------------------------------------------------------


def test_f_conflict_plan_strict_rollback(memory_session):
    """F) CONFLICT bulunan plan: STATUS = BLOCKED_REVIEW_REQUIRED, rollback, DATABASE_WRITES = 0."""
    plan = ImportPlan(
        status="READY",
        total_source_records=1,
        decisions_summary={"INSERT": 0, "FILL_IMAGE": 0, "SKIP": 0, "CONFLICT": 1, "REVIEW": 0},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.CONFLICT,
                source_record={"brand": "Brand", "name": "Name"},
                reason="Coklu hedef eslesmesi",
            )
        ],
    )

    res = apply_catalog_import_plan(memory_session, plan, strict=True)
    assert res.status == "BLOCKED_REVIEW_REQUIRED"
    assert res.database_writes == 0
    assert res.rolled_back is True
    assert res.blocked == 1


# ---------------------------------------------------------------------------
# Test G: REVIEW Bulunan Plan Strict Modda Rollback Yapar
# ---------------------------------------------------------------------------


def test_g_review_plan_strict_rollback(memory_session):
    """G) REVIEW bulunan plan: STATUS = BLOCKED_REVIEW_REQUIRED, rollback, DATABASE_WRITES = 0."""
    plan = ImportPlan(
        status="READY",
        total_source_records=1,
        decisions_summary={"INSERT": 0, "FILL_IMAGE": 0, "SKIP": 0, "CONFLICT": 0, "REVIEW": 1},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.REVIEW,
                source_record={"brand": "Brand", "name": "Name", "list_price": None},
                reason="Fiyat yok",
            )
        ],
    )

    res = apply_catalog_import_plan(memory_session, plan, strict=True)
    assert res.status == "BLOCKED_REVIEW_REQUIRED"
    assert res.database_writes == 0
    assert res.rolled_back is True
    assert res.blocked == 1


# ---------------------------------------------------------------------------
# Test H: Aynı Plan İçinde INSERT + CONFLICT (Kısmi Yazma Engeli)
# ---------------------------------------------------------------------------


def test_h_insert_plus_conflict_all_rolled_back(memory_session):
    """H) Ayni plan icinde INSERT + CONFLICT: INSERT bile yapilmamali, tum transaction rollback."""
    plan = ImportPlan(
        status="READY",
        total_source_records=2,
        decisions_summary={"INSERT": 1, "FILL_IMAGE": 0, "SKIP": 0, "CONFLICT": 1, "REVIEW": 0},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.INSERT,
                source_record={"brand": "BrandA", "name": "ProdA", "list_price": 10.0},
                reason="Yeni urun",
            ),
            PlanItem(
                decision=ImportDecision.CONFLICT,
                source_record={"brand": "BrandB", "name": "ProdB"},
                reason="Cakisma",
            ),
        ],
    )

    res = apply_catalog_import_plan(memory_session, plan, strict=True)
    assert res.status == "BLOCKED_REVIEW_REQUIRED"
    assert res.database_writes == 0
    assert res.rolled_back is True

    # Veritabaninda hicbir sey olmamali
    prods = memory_session.execute(select(Product)).scalars().all()
    assert len(prods) == 0


# ---------------------------------------------------------------------------
# Test I: Aynı Plan İçinde FILL_IMAGE + REVIEW (Kısmi Yazma Engeli)
# ---------------------------------------------------------------------------


def test_i_fill_image_plus_review_all_rolled_back(memory_session):
    """I) Ayni plan icinde FILL_IMAGE + REVIEW: gorsel bile degistirilmemeli, tum transaction rollback."""
    existing = Product(
        name="ProdA",
        brand="BrandA",
        sku="SKU-A",
        list_price=Decimal("10.0"),
        source_image_path=None,
    )
    memory_session.add(existing)
    memory_session.commit()
    prod_id = existing.id

    plan = ImportPlan(
        status="READY",
        total_source_records=2,
        decisions_summary={"INSERT": 0, "FILL_IMAGE": 1, "SKIP": 0, "CONFLICT": 0, "REVIEW": 1},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.FILL_IMAGE,
                source_record={"brand": "BrandA", "name": "ProdA"},
                reason="Gorsel doldur",
                target_match_id=prod_id,
                image_to_fill="assets/new_cam.png",
            ),
            PlanItem(
                decision=ImportDecision.REVIEW,
                source_record={"brand": "BrandB", "name": "ProdB", "list_price": 0.0},
                reason="Fiyat sifir",
            ),
        ],
    )

    res = apply_catalog_import_plan(memory_session, plan, strict=True)
    assert res.status == "BLOCKED_REVIEW_REQUIRED"
    assert res.database_writes == 0
    assert res.rolled_back is True

    memory_session.expire_all()
    prod = memory_session.get(Product, prod_id)
    assert prod.source_image_path is None  # Degismedi!


# ---------------------------------------------------------------------------
# Test J: Transaction Ortasında Yapay Exception
# ---------------------------------------------------------------------------


def test_j_transaction_exception_full_rollback(memory_session):
    """J) Transaction ortasinda yapay exception: tam rollback, oncesi/sonrasi DB birebir ayni."""
    source_rec = {"brand": "Brand", "name": "Prod", "list_price": 20.0}
    plan = ImportPlan(
        status="READY",
        total_source_records=1,
        decisions_summary={"INSERT": 1, "FILL_IMAGE": 0, "SKIP": 0, "CONFLICT": 0, "REVIEW": 0},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.INSERT,
                source_record=source_rec,
                reason="Yeni urun",
            )
        ],
    )

    with patch.object(memory_session, "commit", side_effect=RuntimeError("Yapay DB hatasi")):
        res = apply_catalog_import_plan(memory_session, plan, strict=False)

    assert res.status == "ROLLED_BACK_ERROR"
    assert res.database_writes == 0
    assert res.rolled_back is True

    prods = memory_session.execute(select(Product)).scalars().all()
    assert len(prods) == 0


# ---------------------------------------------------------------------------
# Test K: FILL_IMAGE İzin Verilmeyen Alanları Değiştirmez
# ---------------------------------------------------------------------------


def test_k_disallowed_fields_not_modified_on_fill_image(memory_session):
    """K) Writer mevcut hedef Product alanlarindan izin verilmeyen hicbirini degistirmez."""
    existing = Product(
        name="Kamera 100",
        brand="Hikvision",
        sku="SKU-100",
        barcode="BAR-100",
        category="IP Kamera",
        sub_category="Bullet",
        supplier="Tedarikci A",
        list_price=Decimal("123.4500"),
        price_currency="USD",
        stock_quantity=Decimal("42.000"),
        is_active=True,
        source_image_path=None,
    )
    memory_session.add(existing)
    memory_session.commit()
    prod_id = existing.id

    plan = ImportPlan(
        status="READY",
        total_source_records=1,
        decisions_summary={"INSERT": 0, "FILL_IMAGE": 1, "SKIP": 0, "CONFLICT": 0, "REVIEW": 0},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.FILL_IMAGE,
                source_record={"brand": "Hikvision", "name": "Kamera 100"},
                reason="Gorsel doldur",
                target_match_id=prod_id,
                target_match_sku="SKU-100",
                image_to_fill="assets/cam100.png",
            )
        ],
    )

    apply_catalog_import_plan(memory_session, plan)

    memory_session.expire_all()
    p = memory_session.get(Product, prod_id)
    assert p.source_image_path == "assets/cam100.png"
    assert p.name == "Kamera 100"
    assert p.brand == "Hikvision"
    assert p.sku == "SKU-100"
    assert p.barcode == "BAR-100"
    assert p.category == "IP Kamera"
    assert p.sub_category == "Bullet"
    assert p.supplier == "Tedarikci A"
    assert p.list_price == Decimal("123.4500")
    assert p.price_currency == "USD"
    assert p.stock_quantity == Decimal("42.000")
    assert p.is_active is True


# ---------------------------------------------------------------------------
# Test L: İki Ardışık Başarılı Çalışma Sonrası Aynı Final DB Snapshot'ı
# ---------------------------------------------------------------------------


def test_l_consecutive_runs_produce_same_final_snapshot(memory_session):
    """L) Iki ardisik basarili calisma sonrasi ayni final DB snapshot'i."""
    plan = ImportPlan(
        status="READY",
        total_source_records=1,
        decisions_summary={"INSERT": 1, "FILL_IMAGE": 0, "SKIP": 0, "CONFLICT": 0, "REVIEW": 0},
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=[
            PlanItem(
                decision=ImportDecision.INSERT,
                source_record={"brand": "Brand", "name": "UniqueProd", "list_price": 50.0, "sku": "UNIQ-1"},
                reason="Yeni urun",
            )
        ],
    )

    # 1. Calisma
    apply_catalog_import_plan(memory_session, plan)
    snap1 = export_target_snapshot(memory_session)

    # 2. Calisma
    apply_catalog_import_plan(memory_session, plan)
    snap2 = export_target_snapshot(memory_session)

    assert snap1 == snap2


# ---------------------------------------------------------------------------
# Test M: Bellek-İçi SQLite, Kalıcı Disk Dosyası Yok
# ---------------------------------------------------------------------------


def test_m_sqlite_memory_only_no_disk_files():
    """M) Yalnizca sqlite:///:memory: kullanilir; diskte kalici dosya olusmaz."""
    backend_dir = Path(__file__).resolve().parents[1]

    # Test oncesi disk snapshot'i
    before_files = set()
    for ext in ("*.db", "*.sqlite", "*.sqlite3"):
        before_files.update(backend_dir.glob(ext))

    engine, session = create_memory_test_session()
    assert str(engine.url) == "sqlite:///:memory:"
    session.close()
    engine.dispose()

    # Test sonrasi disk durumu: Testin kendisi hicbir yeni disk dosyasi uretmemelidir
    after_files = set()
    for ext in ("*.db", "*.sqlite", "*.sqlite3"):
        after_files.update(backend_dir.glob(ext))

    new_files = after_files - before_files
    assert len(new_files) == 0, f"Bellek testi diske dosya sizdirdi: {new_files}"

    # Diskteki mevcut dosyalar arasinda yalnizca mesru yerel DB (dev_teklif_pro.db) bulunabilir,
    # testi kirleten istenmeyen/gecici SQLite dosyalari bulunmamalidir.
    legitimate_local_dbs = {"dev_teklif_pro.db"}
    unexpected_files = [p for p in after_files if p.name not in legitimate_local_dbs]
    assert len(unexpected_files) == 0, f"Beklenmeyen gecici SQLite dosyalari bulundu: {unexpected_files}"


# ---------------------------------------------------------------------------
# Test N: Gerçek PostgreSQL / API Kullanılmıyor
# ---------------------------------------------------------------------------


def test_n_no_postgres_or_network_used(memory_session):
    """N) Test oturumu SQLite bellek motorudur, harici ag ve postgres kullanilmaz."""
    bind = memory_session.get_bind()
    assert bind.dialect.name == "sqlite"


# ---------------------------------------------------------------------------
# Test O: Gerçek Hedef Katalog Olmadığında Ana Dry-Run Korunuyor
# ---------------------------------------------------------------------------


def test_o_real_target_status_remains_blocked():
    """O) Gercek hedef katalog olmadiginda STATUS = BLOCKED_NO_TARGET_CATALOG korunur."""
    res = run_catalog_dry_run(
        source_records=[{"brand": "Test", "name": "Test", "list_price": 10.0}],
        target_snapshot=None,
    )
    assert res.status == "BLOCKED_NO_TARGET_CATALOG"
    assert res.insert_count == 0
    assert res.database_writes == 0
