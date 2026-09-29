from uuid import uuid4

import pytest

from tests.test_operations_api import client, customer


def visit(client, cid, **values):
    res = client.post('/api/v1/visits/', json={'customer_id': cid,
        'scheduled_date': '2026-09-20T09:00:00Z', 'status': 'completed',
        'labor_amount_usd': 100, 'vat_rate': 20, 'exchange_rate': 40, **values})
    assert res.status_code == 201, res.text
    return res.json()


def test_paid_approval_is_idempotent_and_locks_service(client):
    v = visit(client, customer(client))
    path = f"/api/v1/accounting/services/{v['id']}/approve"
    res = client.post(path, json={'currency': 'TRY'})
    assert res.status_code == 200, res.text
    # TP-019D: 120 USD × 40 = 4.800 TL final servis bedeli; cari aynı tutar.
    assert res.json()['amount'] == 4800 == v['grand_total']
    assert res.json()['visit_snapshot']['labor_amount_usd'] == 100
    assert client.post(path, json={'currency': 'TRY'}).json()['id'] == res.json()['id']
    assert client.post(path, json={'currency': 'USD'}).status_code == 409
    balance = client.get('/api/v1/accounting/balances').json()[0]
    assert balance['balance'] == 4800
    assert len(client.get('/api/v1/accounting/movements').json()) == 1
    assert client.put(f"/api/v1/visits/{v['id']}", json={'labor_amount_usd': 1}).status_code == 409
    assert client.delete(f"/api/v1/visits/{v['id']}").status_code == 409
    assert client.get('/api/v1/accounting/services').json()[0]['approval']['id'] == res.json()['id']


@pytest.mark.parametrize('charge_type', ['free', 'warranty', 'maintenance', 'contract'])
def test_free_service_approval_does_not_create_debt(client, charge_type):
    v = visit(client, customer(client), charge_type=charge_type)
    res = client.post(f"/api/v1/accounting/services/{v['id']}/approve", json={})
    assert res.status_code == 200, res.text
    assert res.json()['amount'] == 0
    assert client.get('/api/v1/accounting/balances').json() == []


def test_pending_service_and_unverified_conversion_are_rejected(client):
    cid = customer(client)
    v = visit(client, cid, status='scheduled')
    assert client.post(f"/api/v1/accounting/services/{v['id']}/approve", json={}).status_code == 409
    v = visit(client, cid, exchange_rate=None)
    path = f"/api/v1/accounting/services/{v['id']}/approve"
    assert client.post(path, json={'currency': 'TRY'}).status_code == 409
    # TP-019D: servis cari kaydı yalnız TL final bedelle; USD/EUR reddedilir.
    assert client.post(path, json={'currency': 'EUR'}).status_code == 422
    res = client.post(path, json={'currency': 'EUR', 'eur_per_usd': 0.8, 'conversion_note': 'Test kuru 20.09.2026'})
    assert res.status_code == 422
    assert client.post(path, json={'currency': 'USD'}).status_code == 422


def test_payment_retries_and_currency_balances(client):
    cid = customer(client)
    v = visit(client, cid)
    client.post(f"/api/v1/accounting/services/{v['id']}/approve", json={'currency': 'TRY'})
    payload = {'customer_id': cid, 'amount': 20, 'currency': 'TRY', 'idempotency_key': str(uuid4())}
    first = client.post('/api/v1/accounting/payments', json=payload)
    assert first.status_code == 201
    assert client.post('/api/v1/accounting/payments', json=payload).json()['id'] == first.json()['id']
    assert client.post('/api/v1/accounting/payments', json={**payload, 'amount': 30}).status_code == 409
    assert client.post('/api/v1/accounting/payments', json={**payload, 'amount': -1}).status_code == 422
    client.post('/api/v1/accounting/payments', json={**payload, 'idempotency_key': str(uuid4()), 'currency': 'EUR', 'amount': 10})
    balances = {b['currency']: b['balance'] for b in client.get('/api/v1/accounting/balances').json()}
    assert balances == {'TRY': 4780, 'EUR': -10}


def test_incoming_invoice_crud_duplicate_and_dates(client):
    data = {'supplier': 'Tedarikçi', 'invoice_number': 'A-1', 'invoice_date': '2026-09-20',
        'due_date': '2026-10-20', 'amount': 150, 'currency': 'TRY'}
    res = client.post('/api/v1/accounting/incoming-invoices', json=data)
    assert res.status_code == 201, res.text
    assert client.post('/api/v1/accounting/incoming-invoices', json=data).status_code == 409
    assert client.post('/api/v1/accounting/incoming-invoices', json={**data, 'due_date': '2026-08-20'}).status_code == 422
    path = f"/api/v1/accounting/incoming-invoices/{res.json()['id']}"
    assert client.put(path, json={**data, 'paid': True}).json()['paid'] is True
    assert client.delete(path).status_code == 200
    assert client.get('/api/v1/accounting/incoming-invoices').json() == []
