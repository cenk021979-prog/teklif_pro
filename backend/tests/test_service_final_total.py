"""TP-019D: servisin tek gerçek bedeli 50 TL'ye yuvarlanmış final TL'dir.

Müşteri PDF'i, servis kaydı (grand_total) ve cari aynı sayıyı kullanır.
"""
import sqlite3
from decimal import Decimal
from types import SimpleNamespace

import pytest
from alembic import command
from alembic.config import Config

from app.config import get_settings
from app.services.service_pricing import final_service_total_tl, round_to_nearest_50_tl
from tests.test_operations_api import client, customer  # noqa: F401  (fixture)


@pytest.mark.parametrize('raw,final', [
    (873, 850), (463, 450), (857, 850), (875, 900), (874, 850),
    (300, 300), (24, 0), (25, 50), (0, 0), (1225, 1250),
])
def test_round_to_nearest_50_matches_flutter_rule(raw, final):
    # lib/models/visit.dart roundToNearest50TL ile aynı: 25 TL'de yukarı.
    assert round_to_nearest_50_tl(raw) == final


def item(qty, usd, unit_tl=0):
    return SimpleNamespace(quantity=Decimal(str(qty)), unit_price_usd=Decimal(str(usd)),
                           unit_price=Decimal(str(unit_tl)))


def test_item_rounding_path_matches_flutter_fixture():
    # test/visit_document_service_test.dart: 3 × 291 TL = 873 → 850 TL.
    total = final_service_total_tl(
        items=[item(3, '7.66', '291.08')], exchange_rate=Decimal(38), vat_rate=Decimal(0),
        raw_material_try=Decimal('873'), raw_labor_try=Decimal(0),
        raw_vat_try=Decimal(0), raw_grand_try=Decimal('872.86'),
    )
    assert total == 850


def test_fractional_quantity_and_vat_are_rounded_per_rule():
    # 1,5 × 389 TL = 583,5 → 584; KDV %20 = 116,8 → 117; 701 → 700.
    total = final_service_total_tl(
        items=[item('1.5', 10)], exchange_rate=Decimal('38.9'), vat_rate=Decimal(20),
        raw_material_try=Decimal(0), raw_labor_try=Decimal(0),
        raw_vat_try=Decimal(0), raw_grand_try=Decimal(0),
    )
    assert total == 700


def make_visit(client, cid, **values):
    payload = {'customer_id': cid, 'scheduled_date': '2026-09-30T09:00:00Z',
               'status': 'completed', 'vat_rate': 0, 'exchange_rate': 38,
               'items': [{'material_name': 'Kamera adaptörü', 'quantity': 3, 'unit_price_usd': 7.66}]}
    payload.update(values)
    res = client.post('/api/v1/visits/', json=payload)
    assert res.status_code == 201, res.text
    return res.json()


def test_visit_stores_final_rounded_tl_not_raw_amount(client):
    v = make_visit(client, customer(client))
    # Ham karşılık 22,98 USD × 38 = 873,24 TL; saklanan tek bedel 850 TL.
    assert v['grand_total_usd'] == pytest.approx(22.98)
    assert v['grand_total'] == 850
    updated = client.put(f"/api/v1/visits/{v['id']}", json={'labor_amount_usd': 0, 'vat_rate': 0,
        'items': [{'material_name': 'İşçilik', 'quantity': 1, 'unit_price_usd': 463}],
        'exchange_rate': 1}).json()
    assert updated['grand_total'] == 450


def test_accounting_uses_same_final_tl_as_document(client):
    v = make_visit(client, customer(client))
    path = f"/api/v1/accounting/services/{v['id']}/approve"
    assert client.post(path, json={'currency': 'USD'}).status_code == 422
    res = client.post(path, json={})
    assert res.status_code == 200, res.text
    assert res.json()['currency'] == 'TRY'
    assert res.json()['amount'] == 850 == v['grand_total']
    balance = client.get('/api/v1/accounting/balances').json()[0]
    assert (balance['currency'], balance['balance']) == ('TRY', 850)
    listed = client.get('/api/v1/accounting/services').json()[0]
    assert listed['grand_total'] == 850


def test_migration_rewrites_raw_totals_but_keeps_approved_services(tmp_path, monkeypatch):
    database = tmp_path / 'final_total.sqlite3'
    monkeypatch.setenv('DATABASE_URL', f'sqlite+aiosqlite:///{database.as_posix()}')
    get_settings.cache_clear()
    try:
        config = Config('alembic.ini')
        command.upgrade(config, '0013_quote_show_vat')
        with sqlite3.connect(database) as db:
            db.execute("INSERT INTO customers(id, company_name) VALUES (1, 'Firma')")
            for vid in (1, 2):
                db.execute(
                    "INSERT INTO service_visits(id, customer_id, service_code, scheduled_date, status, "
                    "labor_amount_usd, labor_amount, vat_rate, material_total_usd, material_total, "
                    "vat_total_usd, vat_total, grand_total_usd, grand_total, exchange_rate, "
                    "base_currency, display_currency, is_active, created_at, updated_at) VALUES "
                    "(?, 1, ?, '2026-09-30', 'completed', 0, 0, 0, 22.98, 873.24, 0, 0, 22.98, 873.24, 38, "
                    "'USD', 'TRY', 1, '2026-09-30', '2026-09-30')", (vid, f'SRV-{vid}'))
                db.execute(
                    "INSERT INTO service_visit_items(visit_id, material_name, quantity, unit_price_usd, "
                    "unit_price, total_price_usd, total_price) VALUES (?, 'Adaptör', 3, 7.66, 291.08, 22.98, 873.24)",
                    (vid,))
            db.execute(
                "INSERT INTO accounting_approvals(visit_id, customer_id, customer_name, service_code, "
                "charge_type, currency, amount, visit_snapshot, created_at) VALUES "
                "(2, 1, 'Firma', 'SRV-2', 'paid', 'TRY', 873.24, '{}', '2026-09-30')")
            db.commit()
        command.upgrade(config, 'head')
        with sqlite3.connect(database) as db:
            totals = dict(db.execute('SELECT id, grand_total FROM service_visits'))
        assert totals == {1: 850, 2: 873.24}
        command.downgrade(config, '0013_quote_show_vat')
        with sqlite3.connect(database) as db:
            totals = dict(db.execute('SELECT id, grand_total FROM service_visits'))
        assert totals[1] == pytest.approx(873.24)
    finally:
        get_settings.cache_clear()
