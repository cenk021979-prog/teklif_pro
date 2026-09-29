import pytest

from tests.test_operations_api import client, customer


def create(client, **override):
    payload = {
        'customer_id': customer(client), 'title': 'Karışık döviz',
        'exchange_rate': 40, 'exchange_rate_date': '2026-09-18T00:00:00Z',
        'eur_exchange_rate': 50, 'eur_exchange_rate_date': '2026-09-18T00:00:00Z',
        'eur_exchange_rate_source': 'Test sabit kur',
        'items': [
            {'description': 'USD kamera', 'quantity': 2, 'list_price_usd': 100, 'discount_rate': 10},
            {'description': 'EUR cihaz', 'price_currency': 'EUR', 'quantity': 3,
             'source_list_price': 200, 'discount_rate': 25, 'unit_price_usd': 999},
            {'description': 'TL hizmet', 'price_currency': 'TRY', 'source_unit_price': 1000},
        ],
    }
    return client.post('/api/v1/quotes/', json=payload | override)


def test_mixed_currency_totals_native_snapshots_revision_invoice_and_rate_update(client):
    response = create(client)
    assert response.status_code == 201, response.text
    quote = response.json()
    assert quote['subtotal_usd'] == 767.5  # 180 USD + 450 EUR * 50 / 40 + 1000 TRY / 40
    assert quote['total_amount_usd'] == 921
    assert quote['total_amount'] == 36840
    euro = quote['items'][1]
    assert euro['source_unit_price'] == 150
    assert euro['source_total_price'] == 540
    assert euro['unit_price_usd'] == 187.5
    path = f"/api/v1/quotes/{quote['id']}"
    changed = client.put(path, json={'eur_exchange_rate': 60})
    assert changed.status_code == 200, changed.text
    r1 = changed.json()
    assert r1['revision_number'] == 1
    assert r1['total_amount'] == 42240
    assert r1['items'][1]['source_unit_price'] == 150
    assert client.get(path).json()['eur_exchange_rate'] == 50
    assert client.get(path).json()['total_amount'] == 36840
    r1_path = f"/api/v1/quotes/{r1['id']}"
    client.patch(r1_path + '/status', json={'status': 'sent'})
    revision = client.post(r1_path + '/revisions').json()
    assert revision['eur_exchange_rate'] == 60
    assert revision['eur_exchange_rate_source'] == 'Test sabit kur'
    assert revision['items'][1]['source_list_price'] == 200
    assert revision['items'][1]['price_currency'] == 'EUR'
    invoice = client.post(f"/api/v1/invoices/from-quote/{r1['id']}")
    assert invoice.status_code in (200, 201), invoice.text
    assert invoice.json()['total_amount'] == 42240
    assert invoice.json()['items'][1]['total_price'] == 32400
    # A subsequent revision edit must leave the original snapshot untouched.
    client.put(f"/api/v1/quotes/{revision['id']}", json={'eur_exchange_rate': 70})
    assert client.get(r1_path).json()['eur_exchange_rate'] == 60


@pytest.mark.parametrize('override', [
    {'eur_exchange_rate': None}, {'eur_exchange_rate': 0}, {'eur_exchange_rate': -1},
    {'eur_exchange_rate': 'NaN'}, {'exchange_rate': None},
    {'eur_exchange_rate_date': None}, {'eur_exchange_rate_source': None},
    {'items': [{'description': 'Eksik fiyat', 'price_currency': 'EUR'}]},
    {'items': [{'description': 'Geçersiz', 'price_currency': 'GBP', 'source_unit_price': 10}]},
    {'items': [{'description': 'Geçersiz', 'price_currency': 'EUR', 'source_unit_price': 10, 'discount_rate': 5}]},
])
def test_invalid_or_missing_currency_data_is_rejected(client, override):
    assert create(client, **override).status_code == 422


def test_native_rounding_and_legacy_usd_rate_only_update(client):
    quote = create(client, items=[{'description': 'Eski USD', 'quantity': 3, 'unit_price_usd': 12.1234}]).json()
    assert quote['items'][0]['source_unit_price'] == 12.1234
    updated = client.put(f"/api/v1/quotes/{quote['id']}", json={'exchange_rate': 45})
    assert updated.status_code == 200
    assert updated.json()['total_amount_usd'] == quote['total_amount_usd']
    assert updated.json()['total_amount'] != quote['total_amount']
