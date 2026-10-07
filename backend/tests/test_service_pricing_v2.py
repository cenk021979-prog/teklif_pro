"""TP-021: sade mobil servis formu — fiyatlandırma v2, ayarlar, servis malzemesi."""
import sqlite3
from decimal import Decimal

import pytest
from alembic import command
from alembic.config import Config

from app.config import get_settings
from app.services.service_pricing import price_service_v2
from tests.test_operations_api import client, customer  # noqa: F401  (fixture)


# ----------------------------------------------------------------- saf hesap
def test_paid_labor_only_uses_standard_fee_vat_and_50_tl_rounding():
    p = price_service_v2(lines=[], labor_base_try=Decimal(2500), service_discount_rate=Decimal(0),
                         material_discount_rate=Decimal(0), vat_rate=Decimal(20))
    assert (p.labor_tl, p.vat_tl, p.subtotal_tl, p.grand_total_tl) == (2500, 500, 3000, 3000)


def test_discounts_are_applied_once_and_separately():
    p = price_service_v2(
        lines=[(Decimal(2), Decimal("349.60"))],  # birim 350, satır 700
        labor_base_try=Decimal(2500), service_discount_rate=Decimal(10),
        material_discount_rate=Decimal(10), vat_rate=Decimal(20),
    )
    assert p.line_units_tl == (350,) and p.line_totals_tl == (700,)
    assert (p.material_subtotal_tl, p.material_discount_tl, p.material_tl) == (700, 70, 630)
    assert (p.labor_base_tl, p.labor_discount_tl, p.labor_tl) == (2500, 250, 2250)
    assert p.vat_tl == 576 and p.subtotal_tl == 3456 and p.grand_total_tl == 3450


def test_full_discount_never_goes_negative_and_invalid_rate_rejected():
    p = price_service_v2(lines=[(Decimal(1), Decimal(100))], labor_base_try=Decimal(2500),
                         service_discount_rate=Decimal(100), material_discount_rate=Decimal(100),
                         vat_rate=Decimal(20))
    assert (p.material_tl, p.labor_tl, p.vat_tl, p.grand_total_tl) == (0, 0, 0, 0)
    with pytest.raises(ValueError):
        price_service_v2(lines=[], labor_base_try=Decimal(1), service_discount_rate=Decimal(101),
                         material_discount_rate=Decimal(0), vat_rate=Decimal(20))


# ----------------------------------------------------------------- API
def v2_payload(cid, **values):
    payload = {
        'customer_id': cid, 'pricing_version': 2, 'charge_type': 'paid',
        'labor_amount_try': 2500, 'service_discount_rate': 0, 'material_discount_rate': 0,
        'technician_notes': 'Switch değişti', 'notes': 'Müşteri memnun',
        'items': [], 'service_result': 'done', **values,
    }
    return payload


def test_v2_visit_is_completed_with_server_time_and_logged_in_technician(client):
    cid = customer(client)
    res = client.post('/api/v1/visits/', json=v2_payload(
        cid,
        # İstemci gönderse bile sunucu alanları yok sayılır.
        status='scheduled', technician_name='Sahte Kişi', scheduled_date='2020-01-01T00:00:00Z',
        items=[{'material_name': 'RJ45 konnektör', 'quantity': 10, 'price_currency': 'TRY',
                'unit_list_price': 5.4}],
    ))
    assert res.status_code == 201, res.text
    visit = res.json()
    assert visit['pricing_version'] == 2 and visit['status'] == 'completed'
    assert visit['technician_user_id'] == 1 and visit['technician_name'] == 'test'
    assert visit['actual_date'] and not visit['scheduled_date'].startswith('2020')
    assert visit['standard_fee_try'] == 2500
    item = visit['items'][0]
    # TL kaleme kur uygulanmaz.
    assert item['price_currency'] == 'TRY' and item['exchange_rate_used'] is None
    assert item['unit_price'] == 5 and item['total_price'] == 50
    # 50 + 2500 = 2550; KDV 510 → 3060 → 3050
    assert visit['material_total'] == 50 and visit['labor_amount'] == 2500
    assert visit['vat_total'] == 510 and visit['grand_total'] == 3050


def test_v2_foreign_items_store_rate_and_tl_and_reject_missing_rate(client):
    cid = customer(client)
    pid = client.post('/api/v1/products/', json={
        'name': 'PoE switch', 'list_price': 50, 'price_currency': 'USD'}).json()['id']
    items = [
        {'product_id': pid, 'product_code': 'SW-POE-8', 'material_name': 'PoE switch', 'quantity': 1,
         'price_currency': 'USD', 'unit_list_price': 50, 'discount_rate': 10},
        {'material_name': 'HDD 2 TB', 'quantity': 1, 'price_currency': 'EUR', 'unit_list_price': 60},
    ]
    missing = client.post('/api/v1/visits/', json=v2_payload(cid, items=items, exchange_rate=40))
    assert missing.status_code == 422 and 'EUR' in missing.text
    res = client.post('/api/v1/visits/', json=v2_payload(
        cid, items=items, exchange_rate=40, exchange_rate_date='2026-10-05T00:00:00Z',
        eur_exchange_rate=45, eur_exchange_rate_date='2026-10-05T00:00:00Z'))
    assert res.status_code == 201, res.text
    usd, eur = res.json()['items']
    assert (usd['unit_list_price'], usd['discount_rate'], usd['unit_net_price']) == (50, 10, 45)
    assert usd['exchange_rate_used'] == 40 and usd['unit_price'] == 1800 and usd['product_id'] == pid
    assert eur['exchange_rate_used'] == 45 and eur['unit_price'] == 2700


def test_free_service_zeroes_labor_but_still_charges_materials(client):
    cid = customer(client)
    res = client.post('/api/v1/visits/', json=v2_payload(
        cid, charge_type='free', labor_amount_try=2500, service_discount_rate=20,
        items=[{'material_name': '12V adaptör', 'quantity': 2, 'price_currency': 'TRY', 'unit_list_price': 250}]))
    visit = res.json()
    assert visit['labor_amount'] == 0 and visit['labor_amount_try'] == 0
    assert visit['material_total'] == 500 and visit['grand_total'] == 600  # 500 + 100 KDV


def test_v2_update_keeps_first_record_time_technician_and_fee_snapshot(client):
    cid = customer(client)
    created = client.post('/api/v1/visits/', json=v2_payload(cid)).json()
    assert client.put('/api/v1/settings/service', json={'standard_fee_try': 2750}).json() == {'standard_fee_try': 2750}
    path = f"/api/v1/visits/{created['id']}"
    updated = client.put(path, json={
        'technician_name': 'Başkası', 'status': 'scheduled', 'actual_date': '2020-01-01T00:00:00Z',
        'material_discount_rate': 5, 'labor_amount_try': 3000,
    })
    assert updated.status_code == 200, updated.text
    body = updated.json()
    assert body['technician_name'] == created['technician_name'] == 'test'
    assert body['status'] == 'completed' and body['actual_date'] == created['actual_date']
    assert body['standard_fee_try'] == 2500  # sonradan değişen ayar eski servisi değiştirmez
    assert body['labor_amount'] == 3000 and body['grand_total'] == 3600
    newer = client.post('/api/v1/visits/', json=v2_payload(cid)).json()
    assert newer['standard_fee_try'] == 2750


def test_settings_default_and_validation(client):
    assert client.get('/api/v1/settings/service').json() == {'standard_fee_try': 2500}
    assert client.put('/api/v1/settings/service', json={'standard_fee_try': -1}).status_code == 422
    assert client.put('/api/v1/settings/service', json={'standard_fee_try': 2600}).json() == {'standard_fee_try': 2600}
    assert client.get('/api/v1/settings/service').json() == {'standard_fee_try': 2600}


def test_free_service_with_materials_is_debited_on_approval(client):
    cid = customer(client)
    visit = client.post('/api/v1/visits/', json=v2_payload(
        cid, charge_type='free',
        items=[{'material_name': 'Patch cord', 'quantity': 4, 'price_currency': 'TRY', 'unit_list_price': 100}])).json()
    approval = client.post(f"/api/v1/accounting/services/{visit['id']}/approve", json={'currency': 'TRY'})
    assert approval.status_code == 200, approval.text
    assert approval.json()['amount'] == visit['grand_total'] == 500  # 400 + 80 KDV = 480 → 500
    balances = client.get('/api/v1/accounting/balances').json()
    assert any(b['customer_id'] == cid and b['balance'] == 500 for b in balances)


def test_v1_payload_still_uses_legacy_pricing(client):
    cid = customer(client)
    res = client.post('/api/v1/visits/', json={
        'customer_id': cid, 'scheduled_date': '2026-09-20T09:00:00Z', 'labor_amount_usd': 50,
        'vat_rate': 20, 'exchange_rate': 40,
        'items': [{'material_name': 'Kamera', 'quantity': 2, 'unit_price_usd': 100}]})
    assert res.status_code == 201, res.text
    visit = res.json()
    assert visit['pricing_version'] == 1 and visit['status'] == 'scheduled'
    assert visit['material_total_usd'] == 200 and visit['items'][0]['price_currency'] == 'USD'
    assert client.post('/api/v1/visits/', json={'customer_id': cid}).status_code == 422


def test_service_material_catalog_filter(client):
    created = client.post('/api/v1/products/', json={
        'name': '24V adaptör', 'list_price': 300, 'price_currency': 'TRY', 'is_service_material': True})
    assert created.status_code == 201, created.text
    other = client.post('/api/v1/products/', json={'name': 'NVR 16 kanal', 'list_price': 200}).json()
    names = [p['name'] for p in client.get('/api/v1/products/?service_material=true').json()]
    assert names == ['24V adaptör']
    flagged = client.put(f"/api/v1/products/{other['id']}", json={'is_service_material': True}).json()
    assert flagged['is_service_material'] is True
    assert len(client.get('/api/v1/products/?service_material=true').json()) == 2


def test_migration_0015_keeps_existing_visits_as_v1_and_seeds_fee(tmp_path, monkeypatch):
    database = tmp_path / 'v2.sqlite3'
    monkeypatch.setenv('DATABASE_URL', f'sqlite+aiosqlite:///{database.as_posix()}')
    get_settings.cache_clear()
    try:
        config = Config('alembic.ini')
        command.upgrade(config, '0014_service_final_total')
        with sqlite3.connect(database) as db:
            db.execute("INSERT INTO customers(id, company_name) VALUES (1, 'Firma')")
            db.execute(
                "INSERT INTO service_visits(id, customer_id, service_code, scheduled_date, status, "
                "labor_amount_usd, labor_amount, vat_rate, material_total_usd, material_total, "
                "vat_total_usd, vat_total, grand_total_usd, grand_total, exchange_rate, base_currency, "
                "display_currency, is_active, created_at, updated_at) VALUES (1, 1, 'SRV-1', '2026-09-30', "
                "'completed', 0, 0, 20, 10, 400, 2, 80, 12, 500, 40, 'USD', 'TRY', 1, '2026-09-30', '2026-09-30')")
            db.execute("INSERT INTO service_visit_items(visit_id, material_name, quantity, unit_price_usd, "
                       "unit_price, total_price_usd, total_price) VALUES (1, 'Adaptör', 1, 10, 400, 10, 400)")
            db.commit()
        command.upgrade(config, 'head')
        with sqlite3.connect(database) as db:
            assert db.execute('SELECT pricing_version, grand_total FROM service_visits').fetchone() == (1, 500)
            assert db.execute('SELECT price_currency FROM service_visit_items').fetchone() == ('USD',)
            fee = db.execute("SELECT value FROM app_settings WHERE key='service.standard_fee_try'").fetchone()[0]
            assert float(fee) == 2500
            assert db.execute('SELECT COUNT(*) FROM products WHERE is_service_material = 1').fetchone() == (0,)
        command.downgrade(config, '0014_service_final_total')
        with sqlite3.connect(database) as db:
            columns = [row[1] for row in db.execute('PRAGMA table_info(service_visits)')]
            assert 'pricing_version' not in columns
            assert db.execute('SELECT grand_total FROM service_visits').fetchone() == (500,)
    finally:
        get_settings.cache_clear()
