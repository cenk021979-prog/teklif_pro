"""
TP-011B1 — Local DB Katalog Doğrulama ve API Testleri

dev_teklif_pro.db üzerindeki 648 ürünün:
  - Sayısı (648)
  - Tekillikleri (SKU, barcode)
  - Alan bütünlüğü (ad, fiyat, para birimi)
  - Alembic HEAD sürümü
  - Product API üzerinden okunabilirliği
doğrulanır.
"""

from __future__ import annotations

import sqlite3
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.config import get_settings
from app.database import create_engine, create_session_factory, get_session
from app.main import create_app

DB_PATH = Path(__file__).resolve().parent.parent / "dev_teklif_pro.db"


@pytest.fixture(scope="module")
def sqlite_conn():
    assert DB_PATH.exists(), f"Local DB mevcut değil: {DB_PATH}"
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    yield conn
    conn.close()


def test_alembic_head_version(sqlite_conn: sqlite3.Connection):
    cur = sqlite_conn.cursor()
    row = cur.execute("SELECT version_num FROM alembic_version").fetchone()
    assert row is not None
    assert row["version_num"] == "0004_quotes"


def test_product_counts_and_integrity(sqlite_conn: sqlite3.Connection):
    cur = sqlite_conn.cursor()

    # 1. Toplam ürün sayısı
    total = cur.execute("SELECT COUNT(*) FROM products").fetchone()[0]
    assert total == 648, f"Beklenen 648, bulunan {total}"

    # 2. Aktif / Pasif sayıları
    active = cur.execute("SELECT COUNT(*) FROM products WHERE is_active = 1").fetchone()[0]
    inactive = cur.execute("SELECT COUNT(*) FROM products WHERE is_active = 0").fetchone()[0]
    assert active == 648
    assert inactive == 0

    # 3. Mükerrer SKU
    dup_sku = cur.execute(
        "SELECT sku, COUNT(*) FROM products GROUP BY sku HAVING COUNT(*) > 1"
    ).fetchall()
    assert len(dup_sku) == 0, f"Mükerrer SKU bulundu: {dup_sku}"

    # 4. Mükerrer Barkod (NULL hariç)
    dup_barcode = cur.execute(
        "SELECT barcode, COUNT(*) FROM products WHERE barcode IS NOT NULL AND barcode != '' GROUP BY barcode HAVING COUNT(*) > 1"
    ).fetchall()
    assert len(dup_barcode) == 0, f"Mükerrer barkod bulundu: {dup_barcode}"

    # 5. Boş SKU
    empty_sku = cur.execute(
        "SELECT COUNT(*) FROM products WHERE sku IS NULL OR trim(sku) = ''"
    ).fetchone()[0]
    assert empty_sku == 0

    # 6. Boş Ürün Adı
    empty_name = cur.execute(
        "SELECT COUNT(*) FROM products WHERE name IS NULL OR trim(name) = ''"
    ).fetchone()[0]
    assert empty_name == 0

    # 7. Geçersiz / Sıfır / NULL Fiyat
    invalid_price = cur.execute(
        "SELECT COUNT(*) FROM products WHERE list_price IS NULL OR list_price <= 0"
    ).fetchone()[0]
    assert invalid_price == 0, f"Geçersiz fiyatlı ürün bulundu: {invalid_price}"


def test_sample_products_inspection(sqlite_conn: sqlite3.Connection):
    cur = sqlite_conn.cursor()
    samples = cur.execute(
        "SELECT id, sku, name, brand, list_price, price_currency, category FROM products ORDER BY id ASC LIMIT 5"
    ).fetchall()
    assert len(samples) == 5
    for p in samples:
        assert p["sku"]
        assert p["name"]
        assert p["list_price"] > 0
        assert p["price_currency"] in ("USD", "TRY", "EUR")


def test_product_api_reads_local_catalog():
    """FastAPI Product API endpoint'inin local DB'deki ürünleri okuduğunu doğrular."""
    db_url = f"sqlite+aiosqlite:///{DB_PATH.as_posix()}"
    engine = create_engine(db_url)
    session_factory = create_session_factory(engine)

    app = create_app()

    async def override_get_session():
        async with session_factory() as session:
            yield session

    app.dependency_overrides[get_session] = override_get_session

    with TestClient(app) as client:
        # 1. Ürün listeleme
        resp = client.get("/api/v1/products?limit=10")
        assert resp.status_code == 200
        data = resp.json()
        assert len(data) == 10

        first = data[0]
        assert "id" in first
        assert "sku" in first
        assert "name" in first
        assert "list_price" in first
        assert float(first["list_price"]) > 0

        # 2. Tekil ürün sorgulama
        prod_id = first["id"]
        detail_resp = client.get(f"/api/v1/products/{prod_id}")
        assert detail_resp.status_code == 200
        detail = detail_resp.json()
        assert detail["id"] == prod_id
        assert detail["sku"] == first["sku"]

        # 3. İsimle arama filtresi
        search_resp = client.get(f"/api/v1/products?q={first['sku']}")
        assert search_resp.status_code == 200
        search_data = search_resp.json()
        assert any(p["id"] == prod_id for p in search_data)


def test_normalize_string_list_edge_cases():
    """_normalize_string_list fonksiyonunun edge-case girdilerini doğru işlediğini kanıtlar."""
    from app.schemas.product import _normalize_string_list

    # None ve boş değerler
    assert _normalize_string_list(None) is None
    assert _normalize_string_list("") is None
    assert _normalize_string_list("   ") is None
    assert _normalize_string_list("[]") is None
    assert _normalize_string_list("[   ]") is None

    # Basit tekil ve CSV stringler
    assert _normalize_string_list("switch") == ["switch"]
    assert _normalize_string_list(" switch ") == ["switch"]
    assert _normalize_string_list("switch, poe, 16+2") == ["switch", "poe", "16+2"]
    assert _normalize_string_list("  switch ,  poe ,  ") == ["switch", "poe"]

    # JSON ve Python list string temsilleri
    assert _normalize_string_list('["switch", "poe"]') == ["switch", "poe"]
    assert _normalize_string_list("['switch', 'poe']") == ["switch", "poe"]
    assert _normalize_string_list("[switch, poe]") == ["switch", "poe"]

    # Liste, tuple, set koleksiyonları
    assert _normalize_string_list(["switch", " poe ", ""]) == ["switch", "poe"]
    assert _normalize_string_list(("switch", "poe")) == ["switch", "poe"]


def test_product_schemas_tags_and_match_codes_normalization():
    """ProductCreate, ProductUpdate ve ProductResponse modellerinde tags ve match_codes alanlarının
    string, csv, json ve liste biçimlerinde hatasız normalize edildiğini doğrular."""
    from datetime import datetime, timezone
    from app.schemas.product import ProductCreate, ProductUpdate, ProductResponse

    # 1. ProductCreate
    created = ProductCreate(
        name="Test Ürün",
        tags="cctv, ip camera, 4k",
        match_codes='["CAM-01", "CAM-02"]',
    )
    assert created.tags == ["cctv", "ip camera", "4k"]
    assert created.match_codes == ["CAM-01", "CAM-02"]

    # 2. ProductUpdate
    updated = ProductUpdate(
        tags="['network', 'switch']",
        match_codes="MC-1, MC-2",
    )
    assert updated.tags == ["network", "switch"]
    assert updated.match_codes == ["MC-1", "MC-2"]

    # 3. ProductResponse
    now = datetime.now(timezone.utc)
    resp = ProductResponse(
        id=101,
        name="Test Ürün",
        product_type="inventory",
        sku="TEST-SKU-101",
        tags="wifi, ap, poe",
        match_codes=None,
        created_at=now,
        updated_at=now,
    )
    assert resp.tags == ["wifi", "ap", "poe"]
    assert resp.match_codes is None

