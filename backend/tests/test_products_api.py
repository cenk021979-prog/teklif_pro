from __future__ import annotations

import asyncio
from decimal import Decimal
from unittest.mock import patch

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.database import Base, get_session
from app.main import create_app
from app.models.product import Product
from app.services.product_service import (
    classify_and_raise_integrity_error,
    is_column_unique_violation,
)


@pytest.fixture
def test_setup():
    """
    Yalnız bellek-içi (sqlite+aiosqlite:///:memory:) SQLite test ortamı.
    Diskte hiçbir kalıcı DB dosyası oluşturmaz.
    """
    engine = create_async_engine(
        "sqlite+aiosqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    session_factory = async_sessionmaker(engine, expire_on_commit=False)

    app = create_app()

    async def override_get_session():
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        async with session_factory() as session:
            yield session

    app.dependency_overrides[get_session] = override_get_session

    with TestClient(app) as client:
        # Tabloları ilk çağrıdan önce oluştur
        async def init_db():
            async with engine.begin() as conn:
                await conn.run_sync(Base.metadata.create_all)

        asyncio.run(init_db())
        yield client, session_factory

    async def cleanup():
        await engine.dispose()

    asyncio.run(cleanup())


# ---------------------------------------------------------------------------
# 1. Flutter JSON, Tip ve Sayfalama Uyumu
# ---------------------------------------------------------------------------


def test_list_products_empty(test_setup):
    client, _ = test_setup
    res = client.get("/api/v1/products/")
    assert res.status_code == 200
    assert res.json() == []


def test_create_product_full_flutter_contract(test_setup):
    client, _ = test_setup
    payload = {
        "name": "Hikvision 4 MP IP Dome Kamera",
        "product_type": "inventory",
        "sku": "DS-2CD2143G2-I",
        "barcode": "8680001112223",
        "category": "Kamera",
        "sub_category": "IP",
        "device_type": "Dome",
        "technology": "PoE",
        "brand": "Hikvision",
        "unit": "Adet",
        "service_price_usd": 125.50,
        "site_price_usd": 145.00,
        "price_currency": "USD",
        "vat_rate": 20.0,
        "track_inventory": True,
        "stock_quantity": 42.0,
        "reorder_level": 5.0,
        "description": "4 MP IR Dome IP Güvenlik Kamerası",
        "is_active": True,
    }
    res = client.post("/api/v1/products/", json=payload)
    assert res.status_code == 201
    data = res.json()

    assert data["id"] > 0
    assert data["name"] == payload["name"]
    assert data["sku"] == payload["sku"]
    assert data["barcode"] == payload["barcode"]
    assert data["category"] == payload["category"]
    assert data["sub_category"] == payload["sub_category"]
    assert data["device_type"] == payload["device_type"]
    assert data["technology"] == payload["technology"]
    assert data["brand"] == payload["brand"]
    assert data["unit"] == payload["unit"]
    assert isinstance(data["service_price_usd"], float)
    assert data["service_price_usd"] == 125.50
    assert isinstance(data["site_price_usd"], float)
    assert data["site_price_usd"] == 145.00
    assert isinstance(data["vat_rate"], float)
    assert data["vat_rate"] == 20.0
    assert isinstance(data["stock_quantity"], float)
    assert data["stock_quantity"] == 42.0
    assert isinstance(data["reorder_level"], float)
    assert data["reorder_level"] == 5.0
    assert data["is_active"] is True
    assert "created_at" in data
    assert "T" in data["created_at"]


def test_list_products_unbounded_default_returns_all_1001_items(test_setup):
    """
    Flutter istemcisi sayfalama yapmaz. Filtresiz çağrıda en az 1001 aktif ürünün
    tamamının sessizce kesilmeden döndüğü doğrulanır.
    """
    client, session_factory = test_setup

    async def bulk_insert():
        async with session_factory() as session:
            products = [
                Product(
                    name=f"Toplu Ürün {i}",
                    sku=f"PRD-BULK-{i:05d}",
                    product_type="inventory",
                    unit="Adet",
                    service_price_usd=Decimal("10.00"),
                    site_price_usd=Decimal("15.00"),
                    price_currency="USD",
                    vat_rate=Decimal("20.0"),
                    track_inventory=True,
                    stock_quantity=Decimal("10.0"),
                    reorder_level=Decimal("2.0"),
                    is_active=True,
                )
                for i in range(1001)
            ]
            session.add_all(products)
            await session.commit()

    asyncio.run(bulk_insert())

    res = client.get("/api/v1/products/")
    assert res.status_code == 200
    items = res.json()
    assert isinstance(items, list)
    assert len(items) == 1001


def test_list_products_with_explicit_pagination(test_setup):
    client, session_factory = test_setup

    async def create_items():
        async with session_factory() as session:
            products = [
                Product(
                    name=f"Sayfalı Ürün {i}",
                    sku=f"PRD-PAGE-{i:03d}",
                    service_price_usd=Decimal("10"),
                    site_price_usd=Decimal("15"),
                    is_active=True,
                )
                for i in range(25)
            ]
            session.add_all(products)
            await session.commit()

    asyncio.run(create_items())

    res = client.get("/api/v1/products/?skip=5&limit=10")
    assert res.status_code == 200
    items = res.json()
    assert len(items) == 10


# ---------------------------------------------------------------------------
# 2. SKU Sözleşmesi ve Otomatik Üretim / Transactional Retry
# ---------------------------------------------------------------------------


def test_create_product_without_sku_generates_auto_sku(test_setup):
    client, _ = test_setup
    payload = {"name": "Otomatik SKU Ürünü"}
    res = client.post("/api/v1/products/", json=payload)
    assert res.status_code == 201
    data = res.json()
    assert data["sku"].startswith("PRD-")
    assert len(data["sku"]) >= 8


def test_create_product_with_empty_sku_generates_auto_sku(test_setup):
    client, _ = test_setup
    payload = {"name": "Boşluklu SKU Ürünü", "sku": "   "}
    res = client.post("/api/v1/products/", json=payload)
    assert res.status_code == 201
    data = res.json()
    assert data["sku"].startswith("PRD-")


def test_auto_sku_retry_on_db_write_collision_succeeds(test_setup):
    """
    Ön kontrolü geçen ancak commit anında SKU çakışması yaşayan durumda
    rollback yapılarak yeni adayla tekrar denenmesi ve kaydın kalıcılığı.
    """
    client, session_factory = test_setup

    # Önceden çakışacak bir ürün ekle
    async def add_existing():
        async with session_factory() as session:
            p = Product(name="Mevcut Ürün", sku="PRD-COLLIDE1", is_active=True)
            session.add(p)
            await session.commit()

    asyncio.run(add_existing())

    # secrets.token_hex ilk çağrıda 'COLLIDE1', ikinci çağrıda 'SUCCESS2' üretsin
    token_returns = ["COLLIDE1", "SUCCESS2"]

    with patch("app.services.product_service.exists_by_sku", return_value=False):
        with patch("app.services.product_service.secrets.token_hex", side_effect=token_returns):
            res = client.post("/api/v1/products/", json={"name": "Retry Başarılı Ürün"})
            assert res.status_code == 201
            data = res.json()
            assert data["sku"] == "PRD-SUCCESS2"

    # Veritabanında kalıcı olduğunu doğrula
    async def verify():
        async with session_factory() as session:
            stmt = select(Product).where(Product.sku == "PRD-SUCCESS2")
            res_db = await session.execute(stmt)
            return res_db.scalar_one_or_none()

    saved = asyncio.run(verify())
    assert saved is not None
    assert saved.name == "Retry Başarılı Ürün"


def test_auto_sku_exhaustion_raises_409(test_setup):
    """5 aday SKU'nun tamamı çakıştığında 409 Conflict dönmesi."""
    client, _ = test_setup
    with patch("app.services.product_service.exists_by_sku", return_value=True):
        res = client.post("/api/v1/products/", json={"name": "Tükenme Testi"})
        assert res.status_code == 409
        assert "Otomatik benzersiz SKU üretilemedi" in res.json()["detail"]


def test_barcode_db_write_collision_does_not_retry_sku(test_setup):
    """
    Yazma (commit) anındaki barkod çakışmasında SKU retry işletilmemeli,
    doğrudan rollback + 409 üretilmelidir.
    """
    client, session_factory = test_setup

    async def add_existing():
        async with session_factory() as session:
            p = Product(name="Mevcut Barkod", sku="PRD-BAR-EXIST", barcode="BAR-WRITE-DUP", is_active=True)
            session.add(p)
            await session.commit()

    asyncio.run(add_existing())

    retry_count = 0

    def counting_token(*args, **kwargs):
        nonlocal retry_count
        retry_count += 1
        return f"BARTOK{retry_count}"

    # Ön kontrolü (exists_by_barcode) bypass ederek hatanın veritabanı yazma (commit) anında oluşmasını sağla
    with patch("app.services.product_service.exists_by_barcode", return_value=False):
        with patch("app.services.product_service.secrets.token_hex", side_effect=counting_token):
            res = client.post(
                "/api/v1/products/",
                json={"name": "Yeni Ürün", "barcode": "BAR-WRITE-DUP"},
            )
            assert res.status_code == 409
            assert "Barkod 'BAR-WRITE-DUP' zaten kullanımda" in res.json()["detail"]
            # Yazma anında barkod çakıştığında SKU retry yapılmamalı, token_hex yalnızca 1 kez çağrılmış olmalı
            assert retry_count == 1


def test_legacy_key_db_write_collision_does_not_retry_sku(test_setup):
    """
    Yazma (commit) anındaki legacy_key çakışmasında SKU retry işletilmemeli,
    doğrudan rollback + 409 üretilmelidir.
    """
    client, session_factory = test_setup

    async def add_existing():
        async with session_factory() as session:
            p = Product(name="Mevcut Legacy", sku="PRD-LEG-EXIST", legacy_key="LEG-WRITE-DUP", is_active=True)
            session.add(p)
            await session.commit()

    asyncio.run(add_existing())

    retry_count = 0

    def counting_token(*args, **kwargs):
        nonlocal retry_count
        retry_count += 1
        return f"LEGTOK{retry_count}"

    # Ön kontrolü (exists_by_legacy_key) bypass ederek hatanın veritabanı yazma (commit) anında oluşmasını sağla
    with patch("app.services.product_service.exists_by_legacy_key", return_value=False):
        with patch("app.services.product_service.secrets.token_hex", side_effect=counting_token):
            res = client.post(
                "/api/v1/products/",
                json={"name": "Yeni Ürün", "legacy_key": "LEG-WRITE-DUP"},
            )
            assert res.status_code == 409
            assert "Legacy key 'LEG-WRITE-DUP' zaten kullanımda" in res.json()["detail"]
            # Yazma anında legacy_key çakıştığında SKU retry yapılmamalı, token_hex yalnızca 1 kez çağrılmış olmalı
            assert retry_count == 1


def test_not_null_or_unrelated_db_error_does_not_retry_sku(test_setup):
    """NOT NULL veya SQL içinde 'sku' geçen başka bir hatada SKU retry işletilmemeli, 500 dönmelidir."""
    # is_column_unique_violation bir NOT NULL hatasını asla unique saymamalıdır
    dummy_orig = Exception("NOT NULL constraint failed: products.name")
    dummy_exc = IntegrityError("INSERT INTO products (name, sku) VALUES (?, ?)", params=[], orig=dummy_orig)

    assert not is_column_unique_violation(dummy_exc, "sku")
    assert not is_column_unique_violation(dummy_exc, "barcode")

    with pytest.raises(Exception) as exc_info:
        classify_and_raise_integrity_error(dummy_exc, None)
    assert exc_info.value.status_code == 500


def test_update_product_without_sku_preserves_existing_sku(test_setup):
    client, _ = test_setup
    created = client.post("/api/v1/products/", json={"name": "Orijinal", "sku": "SKU-FIXED"}).json()
    res = client.put(f"/api/v1/products/{created['id']}", json={"name": "Güncel İsim"})
    assert res.status_code == 200
    assert res.json()["sku"] == "SKU-FIXED"
    assert res.json()["name"] == "Güncel İsim"


def test_update_product_with_null_or_empty_sku_fails_422(test_setup):
    client, _ = test_setup
    created = client.post("/api/v1/products/", json={"name": "Orijinal", "sku": "SKU-TEST"}).json()
    res_null = client.put(f"/api/v1/products/{created['id']}", json={"sku": None})
    assert res_null.status_code == 422
    res_empty = client.put(f"/api/v1/products/{created['id']}", json={"sku": "   "})
    assert res_empty.status_code == 422


# ---------------------------------------------------------------------------
# 3. Üç Benzersiz Alan (sku, barcode, legacy_key) ve Çakışmalar
# ---------------------------------------------------------------------------


def test_create_duplicate_sku_conflict(test_setup):
    client, _ = test_setup
    client.post("/api/v1/products/", json={"name": "Ürün 1", "sku": "SKU-DUP"}).json()
    res = client.post("/api/v1/products/", json={"name": "Ürün 2", "sku": "SKU-DUP"})
    assert res.status_code == 409
    assert "SKU 'SKU-DUP' zaten kullanımda" in res.json()["detail"]


def test_create_duplicate_barcode_conflict(test_setup):
    client, _ = test_setup
    client.post("/api/v1/products/", json={"name": "Ürün 1", "barcode": "BAR-DUP"}).json()
    res = client.post("/api/v1/products/", json={"name": "Ürün 2", "barcode": "BAR-DUP"})
    assert res.status_code == 409
    assert "Barkod 'BAR-DUP' zaten kullanımda" in res.json()["detail"]


def test_create_duplicate_legacy_key_conflict(test_setup):
    client, _ = test_setup
    client.post("/api/v1/products/", json={"name": "Ürün 1", "legacy_key": "LEG-DUP"}).json()
    res = client.post("/api/v1/products/", json={"name": "Ürün 2", "legacy_key": "LEG-DUP"})
    assert res.status_code == 409
    assert "Legacy key 'LEG-DUP' zaten kullanımda" in res.json()["detail"]


def test_update_duplicate_sku_conflict(test_setup):
    client, _ = test_setup
    p1 = client.post("/api/v1/products/", json={"name": "Ürün 1", "sku": "SKU-1"}).json()
    p2 = client.post("/api/v1/products/", json={"name": "Ürün 2", "sku": "SKU-2"}).json()
    res = client.put(f"/api/v1/products/{p2['id']}", json={"sku": "SKU-1"})
    assert res.status_code == 409
    assert "SKU 'SKU-1' zaten kullanımda" in res.json()["detail"]


def test_update_duplicate_barcode_conflict(test_setup):
    client, _ = test_setup
    p1 = client.post("/api/v1/products/", json={"name": "Ürün 1", "barcode": "BAR-1"}).json()
    p2 = client.post("/api/v1/products/", json={"name": "Ürün 2", "barcode": "BAR-2"}).json()
    res = client.put(f"/api/v1/products/{p2['id']}", json={"barcode": "BAR-1"})
    assert res.status_code == 409
    assert "Barkod 'BAR-1' zaten kullanımda" in res.json()["detail"]


def test_update_duplicate_legacy_key_conflict(test_setup):
    client, _ = test_setup
    p1 = client.post("/api/v1/products/", json={"name": "Ürün 1", "legacy_key": "LEG-1"}).json()
    p2 = client.post("/api/v1/products/", json={"name": "Ürün 2", "legacy_key": "LEG-2"}).json()
    res = client.put(f"/api/v1/products/{p2['id']}", json={"legacy_key": "LEG-1"})
    assert res.status_code == 409
    assert "Legacy key 'LEG-1' zaten kullanımda" in res.json()["detail"]


def test_update_preserve_own_unique_fields(test_setup):
    client, _ = test_setup
    p = client.post(
        "/api/v1/products/",
        json={"name": "Kendini Koruyan", "sku": "SELF-SKU", "barcode": "SELF-BAR", "legacy_key": "SELF-LEG"},
    ).json()
    res = client.put(
        f"/api/v1/products/{p['id']}",
        json={"sku": "SELF-SKU", "barcode": "SELF-BAR", "legacy_key": "SELF-LEG", "name": "İsim Güncellendi"},
    )
    assert res.status_code == 200
    assert res.json()["name"] == "İsim Güncellendi"


def test_passive_product_unique_conflicts(test_setup):
    """Pasif durumdaki ürünlerin SKU, barkod ve legacy_key değerleri de çakışmalıdır."""
    client, _ = test_setup
    p = client.post(
        "/api/v1/products/",
        json={"name": "Pasif Olacak", "sku": "PASSIVE-SKU", "barcode": "PASSIVE-BAR", "legacy_key": "PASSIVE-LEG"},
    ).json()
    client.delete(f"/api/v1/products/{p['id']}")

    # 1. Pasif SKU çakışması
    res1 = client.post("/api/v1/products/", json={"name": "Yeni 1", "sku": "PASSIVE-SKU"})
    assert res1.status_code == 409

    # 2. Pasif Barkod çakışması
    res2 = client.post("/api/v1/products/", json={"name": "Yeni 2", "barcode": "PASSIVE-BAR"})
    assert res2.status_code == 409

    # 3. Pasif Legacy Key çakışması
    res3 = client.post("/api/v1/products/", json={"name": "Yeni 3", "legacy_key": "PASSIVE-LEG"})
    assert res3.status_code == 409


def test_multiple_null_barcodes_and_legacy_keys_allowed(test_setup):
    client, _ = test_setup
    p1 = client.post("/api/v1/products/", json={"name": "Barkodsuz 1", "barcode": None, "legacy_key": None})
    p2 = client.post("/api/v1/products/", json={"name": "Barkodsuz 2", "barcode": None, "legacy_key": None})
    assert p1.status_code == 201
    assert p2.status_code == 201


def test_db_integrity_error_rollback_and_409():
    """SQLite exc.orig analizi ile rollback ve 409 kontrolü."""
    dummy_orig = Exception("UNIQUE constraint failed: products.barcode")
    dummy_exc = IntegrityError("INSERT...", params=[], orig=dummy_orig)

    class Dummy:
        barcode = "12345"

    with pytest.raises(Exception) as exc_info:
        classify_and_raise_integrity_error(dummy_exc, Dummy())
    assert exc_info.value.status_code == 409
    assert "12345" in exc_info.value.detail


# ---------------------------------------------------------------------------
# 4. Güncelleme, Boş Değerler ve 404 Senaryoları
# ---------------------------------------------------------------------------


def test_update_unset_fields_preserved(test_setup):
    client, _ = test_setup
    p = client.post(
        "/api/v1/products/",
        json={"name": "Eski İsim", "brand": "Eski Marka", "service_price_usd": 50.0},
    ).json()
    res = client.put(f"/api/v1/products/{p['id']}", json={"name": "Yeni İsim"})
    assert res.status_code == 200
    data = res.json()
    assert data["name"] == "Yeni İsim"
    assert data["brand"] == "Eski Marka"
    assert data["service_price_usd"] == 50.0


def test_update_nullable_fields_to_null(test_setup):
    client, _ = test_setup
    p = client.post("/api/v1/products/", json={"name": "Ürün", "barcode": "BAR123", "category": "Kamera"}).json()
    res = client.put(f"/api/v1/products/{p['id']}", json={"barcode": None, "category": ""})
    assert res.status_code == 200
    data = res.json()
    assert data["barcode"] is None
    assert data["category"] is None


def test_update_non_nullable_fields_to_null_fails(test_setup):
    client, _ = test_setup
    p = client.post("/api/v1/products/", json={"name": "Ürün"}).json()
    for field in ["name", "product_type", "unit", "service_price_usd", "site_price_usd", "vat_rate", "is_active"]:
        res = client.put(f"/api/v1/products/{p['id']}", json={field: None})
        assert res.status_code == 422


def test_whitespace_stripping(test_setup):
    client, _ = test_setup
    p = client.post(
        "/api/v1/products/",
        json={"name": "  Boşluklu İsim  ", "brand": "  Marka  ", "sku": "  SKU-STRIP  "},
    ).json()
    assert p["name"] == "Boşluklu İsim"
    assert p["brand"] == "Marka"
    assert p["sku"] == "SKU-STRIP"


def test_get_nonexistent_product_returns_404(test_setup):
    client, _ = test_setup
    res = client.get("/api/v1/products/999999")
    assert res.status_code == 404


def test_update_nonexistent_product_returns_404(test_setup):
    client, _ = test_setup
    res = client.put("/api/v1/products/999999", json={"name": "Yok"})
    assert res.status_code == 404


def test_delete_nonexistent_product_returns_404(test_setup):
    client, _ = test_setup
    res = client.delete("/api/v1/products/999999")
    assert res.status_code == 404


# ---------------------------------------------------------------------------
# 5. Soft-Delete, Listeleme ve Filtre Önceliği
# ---------------------------------------------------------------------------


def test_delete_product_soft_delete(test_setup):
    client, _ = test_setup
    p = client.post("/api/v1/products/", json={"name": "Silinecek"}).json()
    res = client.delete(f"/api/v1/products/{p['id']}")
    assert res.status_code == 200
    assert res.json() == {"status": "deactivated", "id": p["id"], "is_active": False}

    get_res = client.get(f"/api/v1/products/{p['id']}")
    assert get_res.status_code == 200
    assert get_res.json()["is_active"] is False


def test_deleted_product_disappears_from_default_list(test_setup):
    client, _ = test_setup
    p1 = client.post("/api/v1/products/", json={"name": "Aktif Kalacak"}).json()
    p2 = client.post("/api/v1/products/", json={"name": "Silinecek Ürün"}).json()

    client.delete(f"/api/v1/products/{p2['id']}")

    list_res = client.get("/api/v1/products/")
    assert list_res.status_code == 200
    items = list_res.json()
    ids = [item["id"] for item in items]
    assert p1["id"] in ids
    assert p2["id"] not in ids


def test_filter_precedence_include_inactive_overrides_is_active(test_setup):
    """
    include_inactive=True parametresi is_active=False gelse dahi tüm ürünleri döndürmelidir.
    """
    client, _ = test_setup
    p1 = client.post("/api/v1/products/", json={"name": "Aktif"}).json()
    p2 = client.post("/api/v1/products/", json={"name": "Pasif Yapılacak"}).json()
    client.delete(f"/api/v1/products/{p2['id']}")

    # include_inactive=True ve is_active=False birlikte verildiğinde tümü döner
    res = client.get("/api/v1/products/?include_inactive=true&is_active=false")
    assert res.status_code == 200
    ids = [item["id"] for item in res.json()]
    assert p1["id"] in ids
    assert p2["id"] in ids


def test_filter_is_active_explicit(test_setup):
    client, _ = test_setup
    p1 = client.post("/api/v1/products/", json={"name": "Aktif"}).json()
    p2 = client.post("/api/v1/products/", json={"name": "Pasif"}).json()
    client.delete(f"/api/v1/products/{p2['id']}")

    res_passive = client.get("/api/v1/products/?is_active=false")
    assert res_passive.status_code == 200
    ids = [item["id"] for item in res_passive.json()]
    assert p1["id"] not in ids
    assert p2["id"] in ids


def test_search_by_query_string(test_setup):
    client, _ = test_setup
    client.post("/api/v1/products/", json={"name": "Dahua Kamera", "sku": "DH-IPC-1"}).json()
    client.post("/api/v1/products/", json={"name": "Hikvision NVR", "sku": "DS-7608"}).json()

    res1 = client.get("/api/v1/products/?q=Dahua")
    assert len(res1.json()) == 1
    assert res1.json()[0]["name"] == "Dahua Kamera"

    res2 = client.get("/api/v1/products/?search=7608")
    assert len(res2.json()) == 1
    assert res2.json()[0]["name"] == "Hikvision NVR"


def test_search_sku_code(test_setup):
    client, _ = test_setup
    client.post("/api/v1/products/", json={"name": "Dome Kamera", "sku": "DS-2CD1043G0-IUF"}).json()
    client.post("/api/v1/products/", json={"name": "Bullet Kamera", "sku": "IPC-HFW1230S"}).json()

    # Tam SKU araması
    res_full = client.get("/api/v1/products/?q=DS-2CD1043G0-IUF")
    assert len(res_full.json()) == 1
    assert res_full.json()[0]["sku"] == "DS-2CD1043G0-IUF"

    # Kısmi SKU araması
    res_part = client.get("/api/v1/products/?q=1043g0")
    assert len(res_part.json()) == 1
    assert res_part.json()[0]["sku"] == "DS-2CD1043G0-IUF"


def test_search_multi_token_across_different_fields(test_setup):
    """
    Farklı alanlarda bulunan terimlerin (marka, açıklama, kategori, cihaz tipi)
    AND mantığıyla birlikte aranabilmesini doğrular.
    """
    client, _ = test_setup
    client.post(
        "/api/v1/products/",
        json={
            "name": "Fixed Bullet Network Kamera",
            "sku": "DS-2CD1043",
            "brand": "Hikvision",
            "category": "Kamera",
            "device_type": "Bullet Kamera",
            "offer_description": "4 MP IP IR Bullet Kamera, H.265+",
        },
    ).json()
    client.post(
        "/api/v1/products/",
        json={
            "name": "NVR Kayıt Cihazı",
            "sku": "DS-7608NI",
            "brand": "Hikvision",
            "category": "Kayıt Cihazı",
            "device_type": "NVR",
            "offer_description": "8 Kanal 4K NVR",
        },
    ).json()

    # Marka (Hikvision) + Teklif açıklaması (4 MP)
    res = client.get("/api/v1/products/?q=Hikvision 4 MP")
    assert len(res.json()) == 1
    assert res.json()[0]["sku"] == "DS-2CD1043"

    # Cihaz tipi (Bullet) + Çözünürlük (4 MP) + Marka (Hikvision)
    res2 = client.get("/api/v1/products/?q=Bullet 4 MP Hikvision")
    assert len(res2.json()) == 1
    assert res2.json()[0]["sku"] == "DS-2CD1043"


def test_search_token_order_independence(test_setup):
    """
    Arama terimlerinin sırasının sonucu değiştirmediğini kanıtlar.
    """
    client, _ = test_setup
    client.post(
        "/api/v1/products/",
        json={
            "name": "Gigabit Desktop Switch",
            "sku": "MS108GP",
            "brand": "Mercusys",
            "device_type": "Switch",
            "offer_description": "8 Port Gigabit Desktop Switch with 7-Port PoE+",
        },
    ).json()

    # '8 port poe' vs 'poe 8 port' vs 'port poe 8'
    res1 = client.get("/api/v1/products/?q=8 port poe")
    res2 = client.get("/api/v1/products/?q=poe 8 port")
    res3 = client.get("/api/v1/products/?q=port poe 8")

    assert len(res1.json()) == 1
    assert len(res2.json()) == 1
    assert len(res3.json()) == 1
    assert res1.json()[0]["sku"] == res2.json()[0]["sku"] == res3.json()[0]["sku"] == "MS108GP"


def test_search_unmatched_token_returns_empty(test_setup):
    """
    Tüm kelimeler eşleşmeli; bir kelime dahi eşleşmezse yanlış eşleşme dönmemelidir (AND mantığı).
    """
    client, _ = test_setup
    client.post(
        "/api/v1/products/",
        json={
            "name": "Kamera",
            "sku": "CAM-01",
            "brand": "Hikvision",
            "offer_description": "4 MP IP Kamera",
        },
    ).json()

    # Hikvision ve 4 MP var, ancak Panasonic yok
    res = client.get("/api/v1/products/?q=Hikvision 4 MP Panasonic")
    assert len(res.json()) == 0


def test_search_turkish_character_case_insensitivity(test_setup):
    """
    Türkçe büyük/küçük harf duyarsızlığı: 'İnterkom' vs 'interkom', 'monitör' vs 'MONİTÖR'.
    """
    client, _ = test_setup
    client.post(
        "/api/v1/products/",
        json={
            "name": "Daire Monitörü",
            "sku": "TGD-7IP24",
            "brand": "TEKNOLINE",
            "category": "İnterkom - IP",
            "offer_description": "7 inç IP daire monitörü, 24 V PoE",
        },
    ).json()

    # Küçük harfle 'interkom monitör'
    res1 = client.get("/api/v1/products/?q=interkom monitör")
    assert len(res1.json()) == 1
    assert res1.json()[0]["sku"] == "TGD-7IP24"

    # Büyük harfle 'İNTERKOM MONİTÖR'
    res2 = client.get("/api/v1/products/?q=İNTERKOM MONİTÖR")
    assert len(res2.json()) == 1
    assert res2.json()[0]["sku"] == "TGD-7IP24"

    # Baş harfleri büyük 'İnterkom Monitör'
    res3 = client.get("/api/v1/products/?q=İnterkom Monitör")
    assert len(res3.json()) == 1
    assert res3.json()[0]["sku"] == "TGD-7IP24"


def test_search_empty_and_whitespace_query(test_setup):
    """
    Boş arama veya salt boşluk girildiğinde tüm ürünler listelenmeli, hata veya boş dönmemelidir.
    """
    client, _ = test_setup
    client.post("/api/v1/products/", json={"name": "Ürün 1", "sku": "P-1"}).json()
    client.post("/api/v1/products/", json={"name": "Ürün 2", "sku": "P-2"}).json()

    # Boş string
    res_empty = client.get("/api/v1/products/?q=")
    assert len(res_empty.json()) == 2

    # Salt boşluk
    res_spaces = client.get("/api/v1/products/?q=    ")
    assert len(res_spaces.json()) == 2


def test_search_pagination_and_limit(test_setup):
    """
    Arama sonuçlarında skip ve limit sayfalama mekanizmasının çalıştığını doğrular.
    """
    client, _ = test_setup
    for i in range(5):
        client.post(
            "/api/v1/products/",
            json={"name": f"Kamera {i}", "sku": f"DH-CAM-{i}", "brand": "Dahua"},
        ).json()

    res_all = client.get("/api/v1/products/?q=Dahua")
    assert len(res_all.json()) == 5

    res_page1 = client.get("/api/v1/products/?q=Dahua&skip=0&limit=2")
    assert len(res_page1.json()) == 2

    res_page2 = client.get("/api/v1/products/?q=Dahua&skip=2&limit=2")
    assert len(res_page2.json()) == 2

    res_page3 = client.get("/api/v1/products/?q=Dahua&skip=4&limit=2")
    assert len(res_page3.json()) == 1

    # Sayfalar arası çakışma olmamalı
    ids_p1 = {p["id"] for p in res_page1.json()}
    ids_p2 = {p["id"] for p in res_page2.json()}
    assert ids_p1.isdisjoint(ids_p2)


def test_search_inactive_products_behavior(test_setup):
    """
    Arama yapılırken pasif ürünlerin varsayılan olarak elendiğini,
    ancak include_inactive=True olduğunda listelendiğini kanıtlar.
    """
    client, _ = test_setup
    p_active = client.post("/api/v1/products/", json={"name": "Aktif Switch", "sku": "SW-ACT"}).json()
    p_passive = client.post("/api/v1/products/", json={"name": "Eski Switch", "sku": "SW-PAS"}).json()
    client.delete(f"/api/v1/products/{p_passive['id']}")

    # Varsayılan arama: Yalnız aktif switch gelmeli
    res_default = client.get("/api/v1/products/?q=Switch")
    assert len(res_default.json()) == 1
    assert res_default.json()[0]["id"] == p_active["id"]

    # include_inactive=True ile arama: Her ikisi de gelmeli
    res_inactive = client.get("/api/v1/products/?q=Switch&include_inactive=true")
    assert len(res_inactive.json()) == 2


def test_filter_by_category_and_type(test_setup):
    client, _ = test_setup
    client.post("/api/v1/products/", json={"name": "Kamera 1", "category": "Kamera", "product_type": "inventory"}).json()
    client.post("/api/v1/products/", json={"name": "Hizmet 1", "category": "Montaj", "product_type": "service"}).json()

    res_cat = client.get("/api/v1/products/?category=Kamera")
    assert len(res_cat.json()) == 1

    res_type = client.get("/api/v1/products/?product_type=service")
    assert len(res_type.json()) == 1


# ---------------------------------------------------------------------------
# 6. Gerçek Veritabanı ve Ağ İzolasyonu
# ---------------------------------------------------------------------------


def test_no_real_database_or_network_connection(test_setup):
    """Testlerin yalnızca izole bellek-içi SQLite kullandığını doğrular."""
    _, session_factory = test_setup

    async def check_engine():
        async with session_factory() as session:
            url = str(session.bind.url)
            assert "sqlite" in url
            assert ":memory:" in url
            assert "postgresql" not in url

    asyncio.run(check_engine())
