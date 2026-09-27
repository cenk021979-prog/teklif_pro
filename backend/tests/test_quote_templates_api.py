import asyncio
from decimal import Decimal

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.database import Base, get_session
from app.models.quote_template import QuoteTemplate
from app.routers.products import router as products_router
from app.routers.quotes import router as quotes_router
from app.routers.quote_templates import router as templates_router


@pytest.fixture
def setup():
    engine = create_async_engine("sqlite+aiosqlite:///:memory:", poolclass=StaticPool)
    factory = async_sessionmaker(engine, expire_on_commit=False)

    async def initialize():
        async with engine.begin() as connection:
            await connection.run_sync(Base.metadata.create_all)
    asyncio.run(initialize())

    async def session_override():
        async with factory() as session:
            yield session

    app = FastAPI()
    for router in (templates_router, products_router, quotes_router):
        app.include_router(router, prefix="/api/v1")
    app.dependency_overrides[get_session] = session_override
    with TestClient(app) as client:
        yield client, factory
    asyncio.run(engine.dispose())


def row(**updates):
    return {
        "product_code": "CAM-001", "description": "Kamera", "quantity": 2,
        "unit": "Adet", "list_price_usd": 100, "discount_rate": 10, "vat_rate": 20,
        **updates,
    }


def create(client, rows=None):
    response = client.post("/api/v1/quote-templates", json={"title": "Kamera Şablonu", "rows": rows or [row()]})
    assert response.status_code == 201, response.text
    return response.json()


def test_template_roundtrip_update_and_soft_delete(setup):
    client, factory = setup
    saved = create(client)
    template_id = saved["id"]
    assert saved["title"] == "Kamera Şablonu"
    assert Decimal(saved["rows"][0]["discount_rate"]) == 10
    assert client.get(f"/api/v1/quote-templates/{template_id}").json() == saved
    assert client.get("/api/v1/quote-templates").json() == [saved]
    updated = client.put(f"/api/v1/quote-templates/{template_id}", json={"title": "Yeni Başlık", "rows": [row(quantity=3)]})
    assert updated.status_code == 200
    assert updated.json()["title"] == "Yeni Başlık"
    assert Decimal(updated.json()["rows"][0]["quantity"]) == 3
    assert client.delete(f"/api/v1/quote-templates/{template_id}").status_code == 200
    assert client.get("/api/v1/quote-templates").json() == []
    assert client.get(f"/api/v1/quote-templates/{template_id}").status_code == 404
    assert client.get(f"/api/v1/quote-templates/{template_id}/preview").status_code == 404

    async def check_record():
        async with factory() as session:
            record = await session.get(QuoteTemplate, template_id)
            assert record is not None and record.is_active is False
    asyncio.run(check_record())


def test_preview_uses_current_prices_without_changing_saved_quote_or_template(setup):
    client, _ = setup
    product = client.post("/api/v1/products/", json={"name": "Kamera", "sku": "CAM-001", "list_price": 150, "service_price_usd": 120}).json()
    quote_response = client.post("/api/v1/quotes/", json={
        "customer_id": 1, "title": "Eski Teklif", "exchange_rate": 40,
        "items": [{"product_code": "CAM-001", "description": "Kamera", "quantity": 2, "unit_price_usd": 90, "list_price_usd": 100, "discount_rate": 10, "vat_rate": 20}],
    })
    assert quote_response.status_code == 201, quote_response.text
    old_quote = quote_response.json()
    saved = create(client)
    preview = client.get(f'/api/v1/quote-templates/{saved["id"]}/preview').json()
    assert float(preview["rows"][0]["list_price_usd"]) == 150
    assert preview["rows"][0]["unit_price_usd"] == 135
    assert preview["rows"][0]["product"]["id"] == product["id"]
    assert preview["warnings"] == []
    client.put(f'/api/v1/products/{product["id"]}', json={"list_price": None, "service_price_usd": 200})
    preview = client.get(f'/api/v1/quote-templates/{saved["id"]}/preview').json()
    assert preview["rows"][0]["unit_price_usd"] == 180
    assert client.get(f'/api/v1/quotes/{old_quote["id"]}').json() == old_quote
    assert client.get(f'/api/v1/quote-templates/{saved["id"]}').json() == saved


def test_missing_inactive_and_foreign_currency_prices_are_explicit(setup):
    client, _ = setup
    client.post("/api/v1/products/", json={"name": "Pasif", "sku": "OLD", "service_price_usd": 999, "is_active": False})
    client.post("/api/v1/products/", json={"name": "TL Kamera", "sku": "TRY", "service_price_usd": 9000, "price_currency": "TRY"})
    saved = create(client, [row(product_code="MISSING"), row(product_code="OLD"), row(product_code="TRY"), row(product_code=None)])
    preview = client.get(f'/api/v1/quote-templates/{saved["id"]}/preview').json()
    assert [item["price_source"] for item in preview["rows"]] == ["snapshot", "snapshot", "catalog", "snapshot"]
    assert [item["unit_price_usd"] for item in preview["rows"]] == [90, 90, 0, 90]
    assert len(preview["warnings"]) == 3
    assert preview["rows"][2]["price_currency"] == "TRY"
    assert preview["rows"][2]["source_unit_price"] == 8100


def test_eur_template_preserves_native_price_without_a_catalog_match(setup):
    client, _ = setup
    saved = create(client, [row(product_code=None, price_currency="EUR", source_list_price=200, list_price_usd=0, discount_rate=25)])
    preview = client.get(f'/api/v1/quote-templates/{saved["id"]}/preview').json()
    item = preview['rows'][0]
    assert item['price_currency'] == 'EUR'
    assert float(item['source_list_price']) == 200
    assert item['source_unit_price'] == 150
    assert item['unit_price_usd'] == 0
    assert 'EUR' in preview['warnings'][0]
    invalid = client.post('/api/v1/quote-templates', json={
        'title': 'Hatalı döviz', 'rows': [row(price_currency='EUR')]})
    assert invalid.status_code == 422


@pytest.mark.parametrize("field,value", [
    ("quantity", 0), ("quantity", -1), ("list_price_usd", -1),
    ("discount_rate", 101), ("discount_rate", -1), ("vat_rate", 101),
    ("description", "   "), ("unit", ""), ("list_price_usd", "NaN"),
    ("quantity", "Infinity"), ("price_currency", "TRY"),
])
def test_invalid_template_row_rejected(setup, field, value):
    client, _ = setup
    response = client.post("/api/v1/quote-templates", json={"title": "Test", "rows": [row(**{field: value})]})
    assert response.status_code == 422, response.text


@pytest.mark.parametrize("payload", [{"title": "  ", "rows": [row()]}, {"title": "Test", "rows": []}])
def test_empty_template_rejected(setup, payload):
    client, _ = setup
    assert client.post("/api/v1/quote-templates", json=payload).status_code == 422
