import asyncio
import sqlite3

import pytest
from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.config import get_settings
from app.database import Base, get_session
from app.main import create_app


@pytest.fixture
def client():
    engine = create_async_engine('sqlite+aiosqlite:///:memory:', poolclass=StaticPool)
    sessions = async_sessionmaker(engine, expire_on_commit=False)
    async def setup():
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
    asyncio.run(setup())
    async def session():
        async with sessions() as db:
            yield db
    app = create_app()
    app.dependency_overrides[get_session] = session
    with TestClient(app) as test_client:
        yield test_client
    asyncio.run(engine.dispose())


def customer(client, name='Test Firma'):
    result = client.post('/api/v1/customers/', json={'company_name': name, 'contact_name': 'Yetkili'})
    assert result.status_code == 201, result.text
    return result.json()['id']


def test_service_request_crud_validation_and_soft_delete(client):
    cid = customer(client)
    created = client.post('/api/v1/service-requests/', json={
        'customer_id': cid, 'title': 'Kamera arızası', 'priority': 'high',
        'scheduled_date': '2026-09-20T12:00:00+03:00',
    })
    assert created.status_code == 201, created.text
    record = created.json()
    path = f"/api/v1/service-requests/{record['id']}"
    assert record['status'] == 'new'
    assert client.put(path, json={'status': 'completed'}).json()['status'] == 'completed'
    assert client.put(path, json={'status': 'invalid'}).status_code == 422
    assert client.put(path, json={'title': None}).status_code == 422
    assert len(client.get('/api/v1/service-requests/?status=completed').json()) == 1
    assert client.delete(path).status_code == 200
    assert client.get(path).status_code == 404
    assert client.get('/api/v1/service-requests/').json() == []
    assert client.get(path + '?include_inactive=true').json()['is_active'] is False


def test_visit_calculates_totals_and_preserves_snapshot(client):
    cid = customer(client)
    payload = {'customer_id': cid, 'scheduled_date': '2026-09-20T09:00:00Z',
        'labor_amount_usd': 50, 'vat_rate': 20, 'exchange_rate': 40,
        'exchange_rate_date': '2026-09-18T00:00:00Z',
        'items': [{'material_name': 'Kamera', 'quantity': 2, 'unit_price_usd': 100}],
        'grand_total_usd': 1}
    res = client.post('/api/v1/visits/', json=payload)
    assert res.status_code == 201, res.text
    visit = res.json()
    assert visit['material_total_usd'] == 200
    assert visit['grand_total_usd'] == 300
    assert visit['grand_total'] == 12000
    assert visit['service_code'].startswith('SRV')
    client.put(f'/api/v1/customers/{cid}', json={'company_name': 'Yeni Firma'})
    path = f"/api/v1/visits/{visit['id']}"
    updated = client.put(path, json={'status': 'completed', 'notes': 'Tamamlandı'}).json()
    assert updated['customer_company_name'] == 'Test Firma'
    assert updated['grand_total'] == 12000
    changed = client.put(path, json={'labor_amount_usd': 0, 'items': []}).json()
    assert changed['grand_total'] == 0
    assert changed['items'] == []
    assert client.delete(path).status_code == 200
    assert client.get('/api/v1/visits/').json() == []


def test_visit_request_must_belong_to_customer(client):
    cid = customer(client)
    other = customer(client, 'Başka Firma')
    request = client.post('/api/v1/service-requests/', json={'customer_id': cid, 'title': 'Arıza'}).json()
    data = {'customer_id': other, 'service_request_id': request['id'], 'scheduled_date': '2026-09-20T09:00:00Z'}
    assert client.post('/api/v1/visits/', json=data).status_code == 409
    data['customer_id'] = cid
    visit = client.post('/api/v1/visits/', json=data)
    assert visit.status_code == 201, visit.text
    assert client.put(f"/api/v1/visits/{visit.json()['id']}", json={'customer_id': other}).status_code == 409
    assert client.put(f"/api/v1/service-requests/{request['id']}", json={'customer_id': other}).status_code == 409


def test_invoice_crud_ignores_client_total_and_validates_money(client):
    cid = customer(client)
    res = client.post('/api/v1/invoices/', json={'customer_id': cid, 'title': 'Hizmet',
        'total_amount': 1, 'items': [{'description': 'Montaj', 'quantity': 2, 'unit_price': 123.45}]})
    assert res.status_code == 201, res.text
    inv = res.json()
    assert inv['total_amount'] == 246.9
    assert inv['currency'] == 'TRY'
    path = f"/api/v1/invoices/{inv['id']}"
    assert client.put(path, json={'status': 'paid'}).json()['status'] == 'paid'
    assert client.put(path, json={'items': [{'description': 'X', 'quantity': -1}]}).status_code == 422
    assert client.put(path, json={'items': None}).status_code == 422
    assert client.put(path, json={'items': []}).json()['total_amount'] == 0
    assert client.delete(path).status_code == 200
    assert client.get('/api/v1/invoices/').json() == []


def test_quote_invoice_is_idempotent_and_uses_saved_totals(client):
    cid = customer(client)
    res = client.post('/api/v1/quotes/', json={'customer_id': cid, 'title': 'Teklif',
        'customer_company_name': 'Sabit Firma', 'exchange_rate': 40,
        'items': [{'product_code': 'CAM', 'description': 'Kamera', 'quantity': 2,
                   'unit_price_usd': 100, 'vat_rate': 20}]})
    assert res.status_code == 201, res.text
    quote = res.json()
    path = f"/api/v1/invoices/from-quote/{quote['id']}"
    first = client.post(path)
    assert first.status_code == 201, first.text
    invoice = first.json()
    assert invoice['total_amount'] == quote['total_amount'] == 9600
    assert invoice['customer_company_name'] == 'Sabit Firma'
    assert invoice['items'][0]['total_price'] == 9600
    assert client.post(path).json()['id'] == invoice['id']
    assert len(client.get('/api/v1/invoices/').json()) == 1
    client.delete(f"/api/v1/invoices/{invoice['id']}")
    assert client.post(path).status_code == 409


@pytest.mark.parametrize('path,payload', [
    ('service-requests', {'title': 'Test'}),
    ('visits', {'scheduled_date': '2026-09-20T09:00:00Z'}),
    ('invoices', {'title': 'Test'}),
])
def test_operations_reject_missing_customer(client, path, payload):
    assert client.post(f'/api/v1/{path}/', json={'customer_id': 999, **payload}).status_code == 404


def test_operations_migration_roundtrip_preserves_existing_data(tmp_path, monkeypatch):
    path = tmp_path / 'migration.sqlite3'
    monkeypatch.setenv('DATABASE_URL', f'sqlite+aiosqlite:///{path.as_posix()}')
    get_settings.cache_clear()
    try:
        cfg = Config('alembic.ini')
        command.upgrade(cfg, '0006_customers')
        with sqlite3.connect(path) as db:
            db.execute("INSERT INTO customers(company_name) VALUES ('Korunacak Firma')")
            db.commit()
        command.upgrade(cfg, '0007_operations')
        with sqlite3.connect(path) as db:
            tables = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            assert {'service_requests', 'service_visits', 'service_visit_items', 'invoices', 'invoice_items'} <= tables
            assert db.execute('SELECT company_name FROM customers').fetchone()[0] == 'Korunacak Firma'
        command.downgrade(cfg, '0006_customers')
        with sqlite3.connect(path) as db:
            assert db.execute('SELECT company_name FROM customers').fetchone()[0] == 'Korunacak Firma'
            assert db.execute("SELECT name FROM sqlite_master WHERE name='invoices'").fetchone() is None
    finally:
        get_settings.cache_clear()
