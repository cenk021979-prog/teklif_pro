import pytest

from tests.test_quotes_api import test_setup


def create(client, **item):
    return client.post('/api/v1/quotes/', json={'customer_id': 1, 'title': 'İskontolu teklif',
        'exchange_rate': 40, 'items': [{'description': 'Kamera', 'quantity': 2,
            'unit_price_usd': 999, 'list_price_usd': 100, 'discount_rate': 10, **item}]})


def test_discount_uses_list_price_and_ignores_client_net_price(test_setup):
    client, _ = test_setup
    res = create(client)
    assert res.status_code == 201, res.text
    quote = res.json()
    assert quote['subtotal_usd'] == 180
    assert quote['total_amount_usd'] == 216
    assert quote['total_amount'] == 8640
    row = quote['items'][0]
    assert row['unit_price_usd'] == 90
    assert row['list_price_usd'] == 100
    assert row['discount_rate'] == 10


def test_discount_snapshot_survives_revision_and_does_not_change_source(test_setup):
    client, _ = test_setup
    original = create(client).json()
    oid = original['id']
    assert client.patch(f'/api/v1/quotes/{oid}/status', json={'status': 'sent'}).status_code == 200
    revised = client.post(f'/api/v1/quotes/{oid}/revisions')
    assert revised.status_code in (200, 201), revised.text
    revision = revised.json()
    assert revision['items'][0]['discount_rate'] == 10
    assert revision['items'][0]['list_price_usd'] == 100
    changed = client.put(f"/api/v1/quotes/{revision['id']}", json={'items': [{
        'description': 'Kamera', 'quantity': 2, 'list_price_usd': 100, 'discount_rate': 25}]})
    assert changed.status_code == 200, changed.text
    assert changed.json()['subtotal_usd'] == 150
    assert client.get(f'/api/v1/quotes/{oid}').json()['subtotal_usd'] == 180


@pytest.mark.parametrize('discount', [-1, 101, 1.234])
def test_invalid_discount_is_rejected(test_setup, discount):
    client, _ = test_setup
    assert create(client, discount_rate=discount).status_code == 422


def test_full_discount_and_legacy_payload(test_setup):
    client, _ = test_setup
    assert create(client, discount_rate=100).json()['total_amount_usd'] == 0
    legacy = create(client, list_price_usd=None, discount_rate=0, unit_price_usd=75)
    assert legacy.status_code == 201
    assert legacy.json()['subtotal_usd'] == 150
    assert legacy.json()['items'][0]['list_price_usd'] is None
    assert create(client, list_price_usd=None, discount_rate=5).status_code == 422
