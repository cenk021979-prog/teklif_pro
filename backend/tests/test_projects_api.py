import asyncio

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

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


def quote(client, customer_id, title='Kamera'):
    result = client.post('/api/v1/quotes/', json={'customer_id': customer_id, 'title': title,
        'exchange_rate': 40, 'items': [{'description': title, 'quantity': 2, 'unit_price_usd': 100}]})
    assert result.status_code == 201, result.text
    return result.json()


def test_project_links_reorders_and_totals_saved_quotes(client):
    cid = customer(client)
    project = client.post('/api/v1/projects/', json={'customer_id': cid, 'title': 'Villa'}).json()
    path = f"/api/v1/projects/{project['id']}"
    first, second = quote(client, cid), quote(client, cid, 'İnterkom')
    for q in (first, second):
        res = client.post(path + '/quotes', json={'quote_id': q['id'], 'section_title': q['title']})
        assert res.status_code == 201, res.text
    data = res.json()
    assert data['total_amount_usd'] == 480
    assert data['total_amount'] == 19200
    renamed = client.put(path + f"/quotes/{second['id']}", json={'section_title': 'Yeni İnterkom'})
    assert renamed.status_code == 200, renamed.text
    assert [s['section_title'] for s in renamed.json()['sections'] if s['quote_id'] == second['id']] == ['Yeni İnterkom']
    ordered = client.put(path + '/quotes/order', json={'quote_ids': [second['id'], first['id']]})
    assert [s['quote_id'] for s in ordered.json()['sections']] == [second['id'], first['id']]
    assert client.put(path + '/quotes/order', json={'quote_ids': [first['id'], first['id']]}).status_code == 422
    assert client.delete(path + f"/quotes/{first['id']}").json()['total_amount_usd'] == 240
    assert client.get(f"/api/v1/quotes/{first['id']}").json()['total_amount_usd'] == 240


def test_project_rejects_cross_customer_and_duplicate_quote(client):
    cid = customer(client)
    other = customer(client, 'Diğer')
    project = client.post('/api/v1/projects/', json={'customer_id': cid, 'title': 'Proje'}).json()
    path = f"/api/v1/projects/{project['id']}"
    wrong = quote(client, other)
    assert client.post(path + '/quotes', json={'quote_id': wrong['id'], 'section_title': 'X'}).status_code == 409
    correct = quote(client, cid)
    payload = {'quote_id': correct['id'], 'section_title': 'Doğru'}
    assert client.post(path + '/quotes', json=payload).status_code == 201
    assert client.post(path + '/quotes', json=payload).status_code == 409
    assert client.put(path, json={'customer_id': other}).status_code == 409
    assert client.put(path, json={'title': None}).status_code == 422


def test_project_archival_restore_and_inactive_quote_exclusion(client):
    cid = customer(client)
    project = client.post('/api/v1/projects/', json={'customer_id': cid, 'title': 'Proje'}).json()
    path = f"/api/v1/projects/{project['id']}"
    q = quote(client, cid)
    client.post(path + '/quotes', json={'quote_id': q['id'], 'section_title': 'Kamera'})
    # Quote delete is a soft archive in the current API.
    res = client.delete(f"/api/v1/quotes/{q['id']}")
    assert res.status_code == 200, res.text
    data = client.get(path).json()
    assert data['excluded_quote_count'] == 1
    assert data['total_amount_usd'] == 0
    assert client.delete(path).status_code == 200
    assert client.get('/api/v1/projects/').json() == []
    assert client.put(path, json={'is_active': True}).status_code == 200


def test_document_uses_saved_quotes_in_section_order_and_excludes_archived(client):
    cid = customer(client, 'Güncel müşteri')
    project = client.post('/api/v1/projects/', json={'customer_id': cid, 'title': 'Belge projesi'}).json()
    path = f"/api/v1/projects/{project['id']}"
    assert client.get(path + '/document').status_code == 409
    first = quote(client, cid)
    second = client.post('/api/v1/quotes/', json={
        'customer_id': cid, 'customer_company_name': 'Kayıtlı eski müşteri', 'title': 'EUR bölüm',
        'exchange_rate': 40, 'eur_exchange_rate': 50,
        'eur_exchange_rate_date': '2026-09-18T00:00:00Z', 'eur_exchange_rate_source': 'Kayıtlı kaynak',
        'items': [{'description': 'EUR cihaz', 'price_currency': 'EUR', 'source_list_price': 200, 'discount_rate': 10}],
    }).json()
    archived = quote(client, cid, 'Arşiv')
    for q in [first, second, archived]:
        client.post(path + '/quotes', json={'quote_id': q['id'], 'section_title': q['title']})
    client.put(path + '/quotes/order', json={'quote_ids': [second['id'], first['id'], archived['id']]})
    client.delete(f"/api/v1/quotes/{archived['id']}")
    client.put(f'/api/v1/customers/{cid}', json={'company_name': 'Sonraki müşteri adı'})
    result = client.get(path + '/document')
    assert result.status_code == 200, result.text
    data = result.json()
    assert [s['quote']['id'] for s in data['sections']] == [second['id'], first['id']]
    assert data['sections'][0]['quote'] == second
    assert data['sections'][0]['quote']['items'][0]['source_unit_price'] == 180
    assert data['project']['total_amount'] == first['total_amount'] + second['total_amount']
    assert data['project']['excluded_quote_count'] == 1
    client.delete(path)
    assert client.get(path + '/document').status_code == 200
    assert client.get('/api/v1/projects/999999/document').status_code == 404
