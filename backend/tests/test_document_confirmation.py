"""TP-024: onaydan sonra gelen fatura + kalemler + stok girişi tek işlemde.

Mükerrer/yeniden gönderim koruması, kısmi başarı yok, alış maliyeti satış
fiyatını değiştirmez, düzeltme ters kayıtla ve izlenebilir.
"""
import base64
import sqlite3

import pytest
from alembic import command
from alembic.config import Config

from app.config import get_settings
from app.services import purchase_service
from tests.test_document_drafts import UBL, archive, make_pdf  # noqa: F401  (fixture)
from tests.test_operations_api import client  # noqa: F401  (fixture)

_seq = iter(range(1, 10_000))


def upload(client, raw, name="efatura.xml"):
    res = client.post("/api/v1/documents/drafts", json={
        "client_uid": f"conf-{next(_seq):08d}", "file_name": name,
        "data_base64": base64.b64encode(raw).decode()})
    assert res.status_code == 201, res.text
    return res.json()


def product(client, name="RJ45 Konnektör", **values):
    body = {"name": name, "list_price": 100, "price_currency": "TRY", "stock_quantity": 5, **values}
    res = client.post("/api/v1/products/", json=body)
    assert res.status_code == 201, res.text
    return res.json()


def stock(client, product_id):
    data = client.get(f"/api/v1/products/{product_id}").json()
    return float(data["stock_quantity"]), float(data["list_price"])


def match(client, draft, product_id):
    fields = dict(draft["fields"])
    fields["lines"] = [dict(fields["lines"][0], product_id=product_id), *fields["lines"][1:]]
    res = client.patch(f"/api/v1/documents/drafts/{draft['id']}", json={"fields": fields})
    assert res.status_code == 200, res.text
    return res.json()


def confirm(client, draft_id, key="confirm-key-0001", **extra):
    return client.post(f"/api/v1/documents/drafts/{draft_id}/confirm",
                       json={"idempotency_key": key, **extra})


def invoices(client, inactive=False):
    return client.get("/api/v1/accounting/incoming-invoices",
                      params={"include_inactive": inactive}).json()


def test_confirm_writes_invoice_lines_and_stock_without_touching_sale_price(client, archive):
    item = product(client)
    draft = match(client, upload(client, UBL), item["id"])
    res = confirm(client, draft["id"], due_date="2026-10-28")
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["draft"]["status"] == "confirmed" and body["draft"]["incoming_invoice_id"]
    assert [(m["kind"], m["quantity"], m["unit_cost"]) for m in body["movements"]] == [("purchase", 3.0, 60.0)]
    assert stock(client, item["id"]) == (8.0, 100.0)  # alış 60 TL satış fiyatını değiştirmez
    [invoice] = invoices(client)
    assert (invoice["supplier"], invoice["invoice_number"], invoice["amount"]) == (
        "Kablo Dünyası A.Ş.", "GIB2026000000042", 216.0)
    assert invoice["supplier_tax_id"] == "1112223334" and invoice["source_draft_id"] == draft["id"]
    assert invoice["due_date"] == "2026-10-28"
    # Onaylı taslak artık düzenlenemez.
    assert client.patch(f"/api/v1/documents/drafts/{draft['id']}",
                        json={"fields": draft["fields"]}).status_code == 409


def test_replay_returns_same_result_and_other_key_is_refused(client, archive):
    item = product(client)
    draft = match(client, upload(client, UBL), item["id"])
    first = confirm(client, draft["id"]).json()
    again = confirm(client, draft["id"])
    assert again.status_code == 200 and again.json()["invoices"] == first["invoices"]
    assert confirm(client, draft["id"], key="another-key-0002").status_code == 409
    assert len(invoices(client)) == 1 and stock(client, item["id"])[0] == 8.0


def test_same_invoice_from_another_file_is_not_processed_twice(client, archive):
    item = product(client)
    confirm(client, match(client, upload(client, UBL), item["id"])["id"])
    copy = match(client, upload(client, UBL + b"\n<!-- kopya -->"), item["id"])
    res = confirm(client, copy["id"], key="copy-key-0001")
    assert res.status_code == 409 and "zaten kayıtlı" in res.json()["detail"]
    assert client.get(f"/api/v1/documents/drafts/{copy['id']}").json()["status"] == "draft"
    assert len(invoices(client)) == 1 and stock(client, item["id"])[0] == 8.0


def test_missing_required_fields_are_listed_and_nothing_is_written(client, archive):
    scanned = upload(client, make_pdf([]), name="tarama.pdf")
    res = confirm(client, scanned["id"])
    assert res.status_code == 422
    for label in ("Satıcı", "Fatura no", "Fatura tarihi", "Genel toplam"):
        assert label in res.json()["detail"]
    assert invoices(client) == []


def test_failure_mid_transaction_rolls_everything_back(client, archive, monkeypatch):
    item = product(client)
    draft = match(client, upload(client, UBL), item["id"])

    def broken(**_):
        raise RuntimeError("disk dolu")
    monkeypatch.setattr(purchase_service, "StockMovement", broken)
    with pytest.raises(RuntimeError):
        confirm(client, draft["id"])
    monkeypatch.undo()
    assert client.get(f"/api/v1/documents/drafts/{draft['id']}").json()["status"] == "draft"
    assert invoices(client, inactive=True) == []
    assert stock(client, item["id"])[0] == 5.0
    # Sorun giderilince aynı anahtarla tekrar onay normal çalışır.
    assert confirm(client, draft["id"]).status_code == 200
    assert stock(client, item["id"])[0] == 8.0


def test_reverse_is_traceable_and_allows_corrected_reconfirm(client, archive):
    item = product(client)
    draft = match(client, upload(client, UBL), item["id"])
    confirm(client, draft["id"])
    res = client.post(f"/api/v1/documents/drafts/{draft['id']}/reverse",
                      json={"reason": "Miktar 3 değil 2 olmalı"})
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["draft"]["status"] == "draft" and body["draft"]["incoming_invoice_id"] is None
    kinds = [(m["kind"], m["quantity"]) for m in body["movements"]]
    assert kinds == [("purchase", 3.0), ("purchase_reversal", -3.0)]
    assert body["movements"][1]["reversal_of_id"] == body["movements"][0]["id"]
    assert stock(client, item["id"])[0] == 5.0
    [old] = body["invoices"]
    assert old["is_active"] is False and old["reversal_note"] == "Miktar 3 değil 2 olmalı"
    assert old["invoice_number"] == f"GIB2026000000042 (ters #{old['id']})"
    assert client.post(f"/api/v1/documents/drafts/{draft['id']}/reverse",
                       json={"reason": "ikinci kez"}).status_code == 409

    fields = dict(body["draft"]["fields"])
    fields["lines"] = [dict(fields["lines"][0], quantity="2", line_total="120.00")]
    fields.update(subtotal="120.00", vat_total="24.00", grand_total="144.00")
    assert client.patch(f"/api/v1/documents/drafts/{draft['id']}", json={"fields": fields}).status_code == 200
    again = confirm(client, draft["id"], key="confirm-key-0002")
    assert again.status_code == 200, again.text
    again = again.json()
    assert stock(client, item["id"])[0] == 7.0
    assert [i["is_active"] for i in again["invoices"]] == [False, True]
    assert len(invoices(client)) == 1 and len(invoices(client, inactive=True)) == 2


def test_document_invoice_is_locked_against_manual_delete_or_amount_edit(client, archive):
    item = product(client)
    confirm(client, match(client, upload(client, UBL), item["id"])["id"])
    [invoice] = invoices(client)
    path = f"/api/v1/accounting/incoming-invoices/{invoice['id']}"
    assert client.delete(path).status_code == 409
    body = {k: invoice[k] for k in ("supplier", "invoice_number", "invoice_date", "due_date",
                                    "amount", "currency", "paid", "notes")}
    assert client.put(path, json=dict(body, amount=1)).status_code == 409
    paid = client.put(path, json=dict(body, paid=True))
    assert paid.status_code == 200 and paid.json()["paid"] is True
    # Elle girilen fatura eskisi gibi düzenlenir/silinir.
    manual = client.post("/api/v1/accounting/incoming-invoices", json=dict(
        body, invoice_number="EL-1", supplier="Elle Tedarikçi")).json()
    assert client.delete(f"/api/v1/accounting/incoming-invoices/{manual['id']}").status_code == 200


def test_untracked_product_and_expense_lines_create_no_stock_movement(client, archive):
    untracked = product(client, name="Montaj hizmeti", track_inventory=False)
    raw = UBL.replace(b"</cac:InvoiceLine>\n</Invoice>", b"""</cac:InvoiceLine>
 <cac:InvoiceLine><cbc:ID>2</cbc:ID><cbc:InvoicedQuantity unitCode="C62">1</cbc:InvoicedQuantity>
  <cbc:LineExtensionAmount currencyID="TRY">0.00</cbc:LineExtensionAmount>
  <cac:Item><cbc:Name>Nakliye</cbc:Name></cac:Item>
  <cac:Price><cbc:PriceAmount currencyID="TRY">0.00</cbc:PriceAmount></cac:Price>
 </cac:InvoiceLine>
</Invoice>""")
    draft = match(client, upload(client, raw), untracked["id"])
    body = confirm(client, draft["id"]).json()
    assert body["movements"] == [] and body["expense_lines"] == 1
    assert stock(client, untracked["id"])[0] == 5.0


def test_migration_0018_keeps_existing_invoices_and_stock(tmp_path, monkeypatch):
    database = tmp_path / "conf.sqlite3"
    monkeypatch.setenv("DATABASE_URL", f"sqlite+aiosqlite:///{database.as_posix()}")
    get_settings.cache_clear()
    try:
        config = Config("alembic.ini")
        command.upgrade(config, "0017_document_drafts")
        with sqlite3.connect(database) as db:
            db.execute("INSERT INTO incoming_invoices(id, supplier, invoice_number, invoice_date, amount, currency, "
                       "paid, is_active, created_at, updated_at) VALUES (1, 'Eski', 'E-1', '2026-09-01', 500, 'TRY', "
                       "0, 1, '2026-09-01', '2026-09-01')")
            db.execute("INSERT INTO products(id, sku, name, product_type, unit, list_price, service_price_usd, "
                       "site_price_usd, price_currency, vat_rate, track_inventory, stock_quantity, reorder_level, "
                       "is_service_material, is_active, created_at, updated_at) VALUES (1, 'K-1', 'Kamera', 'inventory', "
                       "'Adet', 100, 0, 0, 'TRY', 20, 1, 4, 0, 0, 1, '2026-09-01', '2026-09-01')")
            db.commit()
        command.upgrade(config, "0018_document_confirmation")
        with sqlite3.connect(database) as db:
            assert db.execute("SELECT supplier, amount, source_draft_id FROM incoming_invoices").fetchone() == (
                "Eski", 500, None)
            assert db.execute("SELECT stock_quantity FROM products").fetchone() == (4,)
            assert db.execute("SELECT COUNT(*) FROM stock_movements").fetchone() == (0,)
        command.downgrade(config, "0017_document_drafts")
        with sqlite3.connect(database) as db:
            columns = [row[1] for row in db.execute("PRAGMA table_info(incoming_invoices)")]
            assert "source_draft_id" not in columns
            assert db.execute("SELECT supplier, amount FROM incoming_invoices").fetchone() == ("Eski", 500)
    finally:
        get_settings.cache_clear()
