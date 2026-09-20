from __future__ import annotations

import asyncio
import pytest
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.database import Base, get_session
from app.main import create_app


@pytest.fixture
def test_setup():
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
        async def init_db():
            async with engine.begin() as conn:
                await conn.run_sync(Base.metadata.create_all)

        asyncio.run(init_db())
        yield client, session_factory

    async def cleanup():
        await engine.dispose()

    asyncio.run(cleanup())


def test_customer_crud_flow(test_setup):
    client, _ = test_setup

    # 1. Create Customer
    payload = {
        "company_name": "Güde Güvenlik Sistemleri Ltd. Şti.",
        "contact_name": "Ahmet Yılmaz",
        "phone": "0532 111 22 33",
        "email": "ahmet@gudeguvenlik.com",
        "address": "Atatürk Mah. No:10",
        "city": "İzmir",
        "tax_number": "1234567890",
        "tax_office": "Konak",
        "notes": "Öncelikli B2B müşteri",
    }
    res = client.post("/api/v1/customers", json=payload)
    assert res.status_code == 201, res.text
    data = res.json()
    cust_id = data["id"]
    assert data["company_name"] == "Güde Güvenlik Sistemleri Ltd. Şti."
    assert data["full_name"] == "Güde Güvenlik Sistemleri Ltd. Şti."
    assert data["city"] == "İzmir"
    assert data["is_active"] is True

    # 1.1 Test creating with full_name alias
    res_alias = client.post("/api/v1/customers", json={
        "full_name": "Test Güvenlik A.Ş.",
        "phone": "0555 444 33 22",
    })
    assert res_alias.status_code == 201, res_alias.text
    assert res_alias.json()["company_name"] == "Test Güvenlik A.Ş."
    assert res_alias.json()["full_name"] == "Test Güvenlik A.Ş."

    # 2. Get Single Customer
    get_res = client.get(f"/api/v1/customers/{cust_id}")
    assert get_res.status_code == 200
    assert get_res.json()["contact_name"] == "Ahmet Yılmaz"

    # 3. Duplicate tax number protection
    dup_res = client.post("/api/v1/customers", json={
        "company_name": "Farklı İsim A.Ş.",
        "tax_number": "1234567890",
    })
    assert dup_res.status_code == 409
    assert "vergi numarasına" in dup_res.json()["detail"]

    # 4. Duplicate company name protection
    dup_name = client.post("/api/v1/customers", json={
        "company_name": "güde güvenlik sistemleri ltd. şti.",
    })
    assert dup_name.status_code == 409
    assert "unvanına sahip müşteri zaten kayıtlı" in dup_name.json()["detail"]

    # 5. Search customers
    client.post("/api/v1/customers", json={
        "company_name": "Akdeniz Bilişim Teknolojileri",
        "city": "Antalya",
        "phone": "0242 999 88 77",
    })

    search_res = client.get("/api/v1/customers?search=Akdeniz Antalya")
    assert search_res.status_code == 200
    results = search_res.json()
    assert len(results) == 1
    assert results[0]["company_name"] == "Akdeniz Bilişim Teknolojileri"

    # 6. Update Customer
    up_res = client.put(f"/api/v1/customers/{cust_id}", json={
        "contact_name": "Ahmet Yılmaz (Genel Müdür)",
        "city": "İzmir / Bornova",
    })
    assert up_res.status_code == 200
    assert up_res.json()["contact_name"] == "Ahmet Yılmaz (Genel Müdür)"

    # 7. Delete Customer (soft delete)
    del_res = client.delete(f"/api/v1/customers/{cust_id}")
    assert del_res.status_code == 204

    # Now listing active customers should exclude cust_id
    list_res = client.get("/api/v1/customers")
    assert list_res.status_code == 200
    active_ids = [c["id"] for c in list_res.json()]
    assert cust_id not in active_ids
