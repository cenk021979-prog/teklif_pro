"""Servis sonucu, takip talebi zinciri, kilitli katalog fiyatı, kalem birimi ve
fotoğraf kaynağı (karar kaydı TP_ROL_VE_ACILIS_KARARLARI_2026-10-06).

Her servis kapanır ve bir sonuç taşır; parça/tekrar ziyaret gerekiyorsa eski
servise bağlı yeni talep açılabilir ve başka teknisyene atanabilir.
"""
import asyncio
import base64
import sqlite3

import pytest
from alembic import command
from alembic.config import Config
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.config import get_settings
from app.core.security import hash_password
from app.database import Base, get_session
from app.main import create_app
from app.models.user import User
from tests.test_operations_api import customer
from tests.test_service_photos import JPEG, archive  # noqa: F401  (fixture)


@pytest.fixture
def env():
    """(client, add_user): oturum conftest'teki Yönetici; atanacak kişiler DB'de gerçek."""
    engine = create_async_engine('sqlite+aiosqlite:///:memory:', poolclass=StaticPool)
    sessions = async_sessionmaker(engine, expire_on_commit=False)

    async def setup():
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
    asyncio.run(setup())

    def add_user(username, roles, active=True):
        async def create():
            async with sessions() as db:
                user = User(username=username, email=f'{username}@local.test', password_hash=hash_password('x' * 12),
                            full_name=username.title(), is_active=active, roles=roles)
                db.add(user)
                await db.commit()
                return user.id
        return asyncio.run(create())

    async def session():
        async with sessions() as db:
            yield db
    app = create_app()
    app.dependency_overrides[get_session] = session
    with TestClient(app) as client:
        yield client, add_user
    asyncio.run(engine.dispose())


def close_visit(client, cid, **values):
    payload = {'customer_id': cid, 'pricing_version': 2, 'charge_type': 'paid', 'labor_amount_try': 2500,
               'technician_notes': 'Kamera kontrol edildi', 'items': [], **values}
    return client.post('/api/v1/visits/', json=payload)


def test_parts_needed_closes_visit_and_opens_linked_follow_up_for_another_technician(env):
    client, add_user = env
    tech = add_user('mehmet', ['service'])
    cid = customer(client)
    res = close_visit(client, cid, service_result='parts_needed', follow_up={
        'reason': 'Adaptör yanmış, yenisi takılacak', 'needed_parts': '12V 2A adaptör',
        'assigned_user_id': tech, 'scheduled_date': '2026-10-08T09:00:00+03:00'})
    assert res.status_code == 201, res.text
    visit = res.json()
    # Eski servis kapanır; sonuç saklanır.
    assert visit['status'] == 'completed' and visit['service_result'] == 'parts_needed'

    linked = client.get(f"/api/v1/service-requests/?follow_up_of_visit_id={visit['id']}").json()
    assert len(linked) == 1
    request = linked[0]
    assert request['customer_id'] == cid and request['status'] == 'new'
    assert request['title'] == f"Takip: {visit['service_code']} · Parça gerekli"
    assert (request['description'], request['needed_parts']) == ('Adaptör yanmış, yenisi takılacak', '12V 2A adaptör')
    assert request['assigned_user_id'] == tech and request['scheduled_date'].startswith('2026-10-08')
    assert client.get(f'/api/v1/service-requests/?assigned_user_id={tech}').json()[0]['id'] == request['id']

    # Takip servisi talebe bağlanır: müşteri zinciri servis → talep → servis.
    second = close_visit(client, cid, service_request_id=request['id'], service_result='done')
    assert second.status_code == 201 and second.json()['service_request_id'] == request['id']


def test_result_rules_reject_follow_up_without_need_and_other_without_note(env):
    client, add_user = env
    cid = customer(client)
    done = close_visit(client, cid, service_result='done', follow_up={'reason': 'x'})
    assert done.status_code == 422 and 'Parça gerekli' in done.text
    assert close_visit(client, cid, service_result='other').status_code == 422
    assert close_visit(client, cid, service_result='yanlis').status_code == 422
    ok = close_visit(client, cid, service_result='other', result_note='Kapı kilitliydi, komşuya bilgi verildi')
    assert ok.status_code == 201 and ok.json()['result_note'].startswith('Kapı')
    # Sonuç sonradan düzeltilebilir; 'Diğer' yine açıklama ister.
    path = f"/api/v1/visits/{ok.json()['id']}"
    assert client.put(path, json={'service_result': 'customer_absent'}).json()['service_result'] == 'customer_absent'
    assert client.put(path, json={'service_result': 'other', 'result_note': None}).status_code == 422
    assert close_visit(client, cid, service_result='other', result_note='   ').status_code == 422
    # v2 servis sonuçsuz veya null sonuçla kaydedilmez.
    assert close_visit(client, cid).status_code == 422
    assert close_visit(client, cid, service_result=None).status_code == 422
    # Tamamlanmış servisin sonucu açıkça null yapılamaz; ilgisiz alan düzenlenebilir.
    assert client.put(path, json={'service_result': None}).status_code == 422
    assert client.put(path, json={'notes': 'not'}).json()['service_result'] == 'customer_absent'
    # Eski (v1, planlı) form null sonuçla kaydedilir: sonuç uydurulmaz.
    legacy = client.post('/api/v1/visits/', json={'customer_id': cid, 'scheduled_date': '2026-10-09T10:00:00Z'})
    assert legacy.status_code == 201 and legacy.json()['service_result'] is None


def test_follow_up_assignee_must_be_active_service_user_and_nothing_is_saved_otherwise(env):
    client, add_user = env
    seller = add_user('satis', ['sales'])
    passive = add_user('eski', ['service'], active=False)
    cid = customer(client)
    for assignee in (seller, passive, 999):
        res = close_visit(client, cid, service_result='revisit_needed',
                          follow_up={'reason': 'Tekrar gidilecek', 'assigned_user_id': assignee})
        assert res.status_code == 422, (assignee, res.text)
    assert client.get('/api/v1/visits/').json() == []
    assert client.get('/api/v1/service-requests/').json() == []
    assert client.post('/api/v1/service-requests/', json={
        'customer_id': cid, 'title': 'Arıza', 'assigned_user_id': seller}).status_code == 422


def test_follow_up_later_from_a_closed_service_only(env):
    client, add_user = env
    cid = customer(client)
    closed = close_visit(client, cid, service_result='no_action').json()
    res = client.post(f"/api/v1/visits/{closed['id']}/follow-up", json={'reason': 'Müşteri yeniden aradı'})
    assert res.status_code == 201, res.text
    assert res.json()['follow_up_of_visit_id'] == closed['id']
    assert res.json()['title'].endswith('Sorun tespit edildi / işlem yapılmadı')
    # Aynı servisten ikinci açık takip açılmaz; ilki kapanınca açılabilir.
    again = client.post(f"/api/v1/visits/{closed['id']}/follow-up", json={'reason': 'çift tık'})
    assert again.status_code == 409
    client.put(f"/api/v1/service-requests/{res.json()['id']}", json={'status': 'completed'})
    assert client.post(f"/api/v1/visits/{closed['id']}/follow-up", json={}).status_code == 201
    planned = client.post('/api/v1/visits/', json={
        'customer_id': cid, 'scheduled_date': '2026-10-09T10:00:00Z', 'status': 'scheduled'}).json()
    assert client.post(f"/api/v1/visits/{planned['id']}/follow-up", json={}).status_code == 409
    # Takip talebinin müşterisi değiştirilemez (zincir bozulmaz).
    other = customer(client, name='Başka Firma')
    assert client.put(f"/api/v1/service-requests/{res.json()['id']}", json={'customer_id': other}).status_code == 409


def test_catalog_price_is_locked_snapshot_kept_on_edit_open_items_free(env):
    client, _ = env
    cid = customer(client)
    camera = client.post('/api/v1/products/', json={'name': 'IP kamera', 'list_price': 100, 'price_currency': 'USD'}).json()
    no_price = client.post('/api/v1/products/', json={'name': 'Özel kablo', 'price_currency': 'TRY'}).json()
    rates = {'exchange_rate': 40, 'exchange_rate_date': '2026-10-06T00:00:00Z'}
    items = [
        # İstemci katalog fiyatını 1 USD'ye indirmeye çalışır: sunucu katalog fiyatını yazar.
        {'product_id': camera['id'], 'material_name': 'IP kamera', 'quantity': 1, 'price_currency': 'TRY',
         'unit_list_price': 1, 'discount_rate': 10},
        # Katalogda fiyatı olmayan ürün: girilen fiyat geçerli.
        {'product_id': no_price['id'], 'material_name': 'Özel kablo', 'quantity': 3, 'price_currency': 'TRY',
         'unit_list_price': 120, 'unit': 'metre'},
        # Katalog dışı kalem: ad, miktar, birim, fiyat, para birimi, iskonto serbest.
        {'material_name': 'Montaj aparatı', 'quantity': 2, 'unit': 'takım', 'price_currency': 'TRY',
         'unit_list_price': 250, 'discount_rate': 20},
    ]
    res = close_visit(client, cid, items=items, service_result='done', **rates)
    assert res.status_code == 201, res.text
    cam, cable, mount = res.json()['items']
    assert (cam['price_currency'], cam['unit_list_price'], cam['unit_net_price']) == ('USD', 100, 90)
    assert cam['unit_price'] == 3600  # 90 USD × 40 → TL
    assert (cable['unit_list_price'], cable['unit']) == (120, 'metre')
    assert (mount['product_id'], mount['unit'], mount['unit_net_price']) == (None, 'takım', 200)

    # Katalog fiyatı sonradan değişir: düzenlenen formdaki ürün kayıt anının fiyatını korur.
    client.put(f"/api/v1/products/{camera['id']}", json={'list_price': 150})
    edited = client.put(f"/api/v1/visits/{res.json()['id']}", json={'items': items, **rates})
    assert edited.status_code == 200, edited.text
    assert edited.json()['items'][0]['unit_list_price'] == 100
    # Yeni eklenen katalog ürünü güncel katalog fiyatıyla gelir.
    fresh = close_visit(client, cid, items=items[:1], service_result='done', **rates).json()
    assert fresh['items'][0]['unit_list_price'] == 150
    # Uydurma ürün kimliği katalog dışı kalem sayılır.
    bogus = close_visit(client, cid, items=[{**items[2], 'product_id': 99999}], service_result='done').json()
    assert bogus['items'][0]['product_id'] is None


def test_photo_source_is_recorded(env, archive):
    client, _ = env
    visit = close_visit(client, customer(client), service_result='done').json()

    def upload(uid, source):
        body = {'client_uid': uid, 'data_base64': base64.b64encode(JPEG).decode()}
        if source is not None:
            body['source'] = source
        return client.post(f"/api/v1/visits/{visit['id']}/photos", json=body)
    assert upload('uid-camera01', 'camera').json()['source'] == 'camera'
    assert upload('uid-galler01', 'gallery').json()['source'] == 'gallery'
    assert upload('uid-oldcli01', None).json()['source'] is None
    assert upload('uid-wrongs01', 'internet').status_code == 422


def test_migration_0023_adds_and_removes_columns(tmp_path, monkeypatch):
    database = tmp_path / 'chain.sqlite3'
    monkeypatch.setenv('DATABASE_URL', f'sqlite+aiosqlite:///{database.as_posix()}')
    get_settings.cache_clear()

    def columns(table):
        with sqlite3.connect(database) as db:
            return {row[1] for row in db.execute(f'PRAGMA table_info({table})')}
    try:
        config = Config('alembic.ini')
        command.upgrade(config, '0023_service_result_follow_up')
        assert {'service_result', 'result_note'} <= columns('service_visits')
        assert {'follow_up_of_visit_id', 'needed_parts', 'assigned_user_id'} <= columns('service_requests')
        assert 'unit' in columns('service_visit_items') and 'source' in columns('service_visit_photos')
        command.downgrade(config, '0022_user_roles')
        assert 'service_result' not in columns('service_visits')
        assert 'follow_up_of_visit_id' not in columns('service_requests')
        assert 'unit' not in columns('service_visit_items') and 'source' not in columns('service_visit_photos')
    finally:
        get_settings.cache_clear()
