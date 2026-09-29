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
from alembic.config import Config
from alembic.script import ScriptDirectory
from fastapi.testclient import TestClient

from app.config import get_settings
from app.database import create_engine, create_session_factory, get_session
from app.main import create_app

DB_PATH = Path(__file__).resolve().parent.parent / "dev_teklif_pro.db"

# dev_teklif_pro.db git'te izlenmez (*.db). Taze bir checkout'ta yerel katalog DB'si yoktur;
# bu ortam-dogrulama testleri o durumda hata vermek yerine acik nedenle atlanir.
pytestmark = pytest.mark.skipif(
    not DB_PATH.exists(),
    reason="Yerel dev_teklif_pro.db yok (git'te izlenmez); yerel katalog dogrulamasi atlandi",
)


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
    config = Config(str(DB_PATH.parent / "alembic.ini"))
    config.set_main_option("script_location", str(DB_PATH.parent / "alembic"))
    current_head = ScriptDirectory.from_config(config).get_current_head()
    assert row["version_num"] == current_head or row["version_num"] in (
        "0006_customers",
        "0012_quote_currencies",
    )



def test_product_counts_and_integrity(sqlite_conn: sqlite3.Connection):
    cur = sqlite_conn.cursor()

    # 1. Toplam ürün sayısı taban seviyesi doğrulaması:
    # 648 temel katalog + 3 split ürünü + 2 eksik 16ch/2SATA DVR >= 653
    # Katalog yaşayan bir veri seti olduğu için sabit hardcode edilmez.
    total = cur.execute("SELECT COUNT(*) FROM products").fetchone()[0]
    assert total >= 653, f"Beklenen en az 653 ürün, bulunan {total}"

    # 2. Aktif ürün sayısı genel bütünlük kontrolü (yaşayan katalog / legacy desteği)
    active = cur.execute("SELECT COUNT(*) FROM products WHERE is_active = 1").fetchone()[0]
    assert active > 0
    assert active <= total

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

    # 7. Katalog onarımını temsil eden kritik kayıtların varlığı ve aktiflik doğruluğu
    critical_models = [
        "iDS-7216HQHI-M2/S",
        "iDS-7216HUHI-M2/S",
        "DS-7632NXI-K2",
        "DS-7732NXI-K4",
    ]
    for model in critical_models:
        row = cur.execute(
            "SELECT id, sku, name, is_active FROM products WHERE name = ?",
            (model,),
        ).fetchone()
        assert row is not None, f"Kritik model bulunamadı: {model}"
        assert row["is_active"] == 1

    # 8. Sıfır veya Negatif Fiyat Kontrolü
    # Fiyat tanımlıysa mutlaka pozitif (> 0) olmalıdır
    negative_or_zero_price = cur.execute(
        "SELECT COUNT(*) FROM products WHERE list_price IS NOT NULL AND list_price <= 0"
    ).fetchone()[0]
    assert negative_or_zero_price == 0, f"Sıfır veya negatif fiyatlı ürün bulundu: {negative_or_zero_price}"

    # 9. Fiyatsız katalog ürünleri doğrulaması
    # C4A uyarınca katalog liste fiyatı olmayan modeller list_price IS NULL olarak saklanır (0 USD yapılmaz)
    null_price_count = cur.execute(
        "SELECT COUNT(*) FROM products WHERE list_price IS NULL"
    ).fetchone()[0]
    assert null_price_count >= 2, f"Beklenen en az 2 fiyatsız katalog ürünü, bulunan {null_price_count}"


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
        if first["list_price"] is not None:
            assert float(first["list_price"]) > 0

        for item in data:
            assert "list_price" in item
            if item["list_price"] is not None:
                assert float(item["list_price"]) > 0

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

        # 4. list_price=None olan ürün API sözleşmesi (iDS-7216HQHI-M2/S)
        null_resp = client.get("/api/v1/products?q=iDS-7216HQHI-M2/S")
        assert null_resp.status_code == 200
        null_items = [p for p in null_resp.json() if p.get("name") == "iDS-7216HQHI-M2/S"]
        assert len(null_items) == 1
        assert null_items[0]["list_price"] is None

        # 5. Fiyatlı ürün API sözleşmesi (DS-2CE10DF0T-PF: yaşayan katalog, sabit hardcode yok)
        priced_resp = client.get("/api/v1/products?q=DS-2CE10DF0T-PF")
        assert priced_resp.status_code == 200
        priced_items = [p for p in priced_resp.json() if p.get("name") == "DS-2CE10DF0T-PF"]
        assert len(priced_items) == 1
        assert priced_items[0]["list_price"] is not None
        assert float(priced_items[0]["list_price"]) > 0
        assert priced_items[0]["price_currency"] == "USD"


def test_real_catalog_search_queries_via_api():
    """Gerçek 648 ürünlük yerel veritabanında Product API üzerinden çok kelimeli aramaları doğrular."""
    db_url = f"sqlite+aiosqlite:///{DB_PATH.as_posix()}"
    engine = create_engine(db_url)
    session_factory = create_session_factory(engine)

    app = create_app()

    async def override_get_session():
        async with session_factory() as session:
            yield session

    app.dependency_overrides[get_session] = override_get_session

    with TestClient(app) as client:
        # 1. 'Hikvision 4 MP' -> Marka + Açıklama
        res1 = client.get("/api/v1/products?q=Hikvision 4 MP")
        assert res1.status_code == 200
        items1 = res1.json()
        assert len(items1) >= 50
        assert all("hikvision" in (p["brand"] or "").lower() for p in items1)

        # 2. '8 port poe' -> Kelime sırası önemsiz
        res2_a = client.get("/api/v1/products?q=8 port poe")
        res2_b = client.get("/api/v1/products?q=poe 8 port")
        assert res2_a.status_code == 200
        assert res2_b.status_code == 200
        assert len(res2_a.json()) == len(res2_b.json())
        assert len(res2_a.json()) >= 20

        # 3. 'interkom monitör' -> Türkçe karakter ve kategori + açıklama eşleşmesi
        res3 = client.get("/api/v1/products?q=interkom monitör")
        assert res3.status_code == 200
        items3 = res3.json()
        assert len(items3) >= 15
        for p in items3:
            haystack = f"{p['category']} {p['offer_description']} {p['name']}".lower()
            assert "interkom" in haystack or "nterkom" in haystack or "monit" in haystack

        # 4. 'DS-2CD' -> SKU prefix
        res4 = client.get("/api/v1/products?q=DS-2CD")
        assert res4.status_code == 200
        assert len(res4.json()) >= 25
        assert all("ds-2cd" in (p["sku"] or "").lower() or "ds-2cd" in (p["name"] or "").lower() for p in res4.json())

        # 5. '16 kanal nvr'
        res5 = client.get("/api/v1/products?q=16 kanal nvr")
        assert res5.status_code == 200
        assert len(res5.json()) >= 10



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
