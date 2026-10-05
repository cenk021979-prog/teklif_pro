"""TP-025: düzeltme kitaplığı.

Onaylı örnekler kaydedilir; tedarikçiye özel kurallar yalnız ÖNERİ olarak
uygulanır (onayı atlamaz), başka tedarikçiye sızmaz, kapatılabilir.
"""
import base64
import sqlite3

from alembic import command
from alembic.config import Config

from app.config import get_settings
from tests.test_document_drafts import UBL, archive  # noqa: F401  (fixture)
from tests.test_operations_api import client  # noqa: F401  (fixture)

_seq = iter(range(1, 10_000))
CORRECT_NAME = "Kablo Dünyası Elektrik Ltd. Şti."


def xml(number="GIB2026000000042", vkn="1112223334"):
    ettn = f"{next(_seq):08d}-2222-3333-4444-555555555555".encode()
    return (UBL.replace(b"GIB2026000000042", number.encode()).replace(b"1112223334", vkn.encode())
            .replace(b"11111111-2222-3333-4444-555555555555", ettn))


def upload(client, raw):
    res = client.post("/api/v1/documents/drafts", json={
        "client_uid": f"lib-{next(_seq):08d}", "file_name": "efatura.xml",
        "data_base64": base64.b64encode(raw).decode()})
    assert res.status_code == 201, res.text
    return res.json()


def product(client, name="RJ45 Konnektör"):
    res = client.post("/api/v1/products/", json={"name": name, "list_price": 2, "price_currency": "TRY",
                                                 "stock_quantity": 0, "unit": "Adet"})
    assert res.status_code == 201, res.text
    return res.json()["id"]


def confirm_with(client, draft, *, name=None, product_id=None, factor=None, key=None):
    fields = dict(draft["fields"])
    if name:
        fields["supplier_name"] = name
    line = dict(fields["lines"][0], product_id=product_id, stock_factor=factor)
    fields["lines"] = [line]
    assert client.patch(f"/api/v1/documents/drafts/{draft['id']}", json={"fields": fields}).status_code == 200
    res = client.post(f"/api/v1/documents/drafts/{draft['id']}/confirm",
                      json={"idempotency_key": key or f"lib-key-{next(_seq):06d}"})
    assert res.status_code == 200, res.text
    return res.json()


def test_confirmation_teaches_rules_that_only_suggest_on_next_document(client, archive):
    pid = product(client)
    first = confirm_with(client, upload(client, xml()), name=CORRECT_NAME, product_id=pid, factor="100")
    # Birim kuralı: 3 paket × 100 = 300 adet; maliyet stok birimine bölünür.
    [move] = first["movements"]
    assert (move["quantity"], move["unit_cost"]) == (300.0, 0.6)

    rules = client.get("/api/v1/documents/rules").json()
    kinds = {(r["kind"], r["supplier_key"]) for r in rules}
    assert kinds == {("supplier_name", "vkn:1112223334"), ("product_match", "vkn:1112223334")}
    match = next(r for r in rules if r["kind"] == "product_match")
    assert match["source_text"] == "rj45 konnektor 100 lu" and match["target_product_id"] == pid
    assert match["stock_factor"] == 100.0 and match["is_enabled"] is True
    corrections = client.get("/api/v1/documents/corrections").json()
    assert {c["field"] for c in corrections} == {"supplier_name", "lines"}
    name_fix = next(c for c in corrections if c["field"] == "supplier_name")
    assert (name_fix["extracted_value"], name_fix["confirmed_value"]) == ("Kablo Dünyası A.Ş.", CORRECT_NAME)

    second = upload(client, xml(number="GIB2026000000043"))
    assert second["status"] == "draft"  # öneri onayı atlamaz
    assert second["fields"]["supplier_name"] == CORRECT_NAME
    assert second["flags"]["supplier_name"]["level"] == "suggested"
    line = second["fields"]["lines"][0]
    assert (line["product_id"], line["stock_factor"]) == (pid, "100")
    assert second["flags"]["lines"]["level"] == "suggested"
    # İlk makine okuması değişmeden saklanır (örnek karşılaştırması için).
    assert second["extracted_fields"]["supplier_name"] == "Kablo Dünyası A.Ş."
    assert second["extracted_fields"]["lines"][0]["product_id"] is None
    assert len(client.get("/api/v1/accounting/incoming-invoices").json()) == 1
    used = next(r for r in client.get("/api/v1/documents/rules").json() if r["kind"] == "product_match")
    assert used["uses_count"] == 1


def test_rules_do_not_leak_to_another_supplier(client, archive):
    pid = product(client)
    confirm_with(client, upload(client, xml()), name=CORRECT_NAME, product_id=pid)
    other = upload(client, xml(number="ZZZ2026000000001", vkn="9998887776"))
    assert other["fields"]["supplier_name"] == "Kablo Dünyası A.Ş."
    assert other["fields"]["lines"][0]["product_id"] is None
    assert "supplier_name" not in other["flags"]


def test_suggestions_can_be_switched_off_globally_or_per_rule(client, archive):
    pid = product(client)
    confirm_with(client, upload(client, xml()), name=CORRECT_NAME, product_id=pid)

    assert client.put("/api/v1/documents/settings", json={"suggestions_enabled": False}).json() == {
        "suggestions_enabled": False}
    off = upload(client, xml(number="GIB2026000000050"))
    assert off["fields"]["lines"][0]["product_id"] is None
    assert off["fields"]["supplier_name"] == "Kablo Dünyası A.Ş."
    # Kapalıyken yeni kural da çıkarılmaz.
    other_pid = product(client, name="Cat6 Kablo")
    confirm_with(client, upload(client, xml(number="AAA2026000000001", vkn="5554443332")), product_id=other_pid)
    assert all(r["supplier_key"] != "vkn:5554443332" for r in client.get("/api/v1/documents/rules").json())

    client.put("/api/v1/documents/settings", json={"suggestions_enabled": True})
    rule = next(r for r in client.get("/api/v1/documents/rules").json() if r["kind"] == "product_match")
    toggled = client.patch(f"/api/v1/documents/rules/{rule['id']}", json={"is_enabled": False}).json()
    assert toggled["is_enabled"] is False
    without = upload(client, xml(number="GIB2026000000051"))
    assert without["fields"]["lines"][0]["product_id"] is None
    assert without["fields"]["supplier_name"] == CORRECT_NAME  # ad kuralı hâlâ açık
    assert client.delete(f"/api/v1/documents/rules/{rule['id']}").json() == {"id": rule["id"], "deleted": True}
    assert client.patch(f"/api/v1/documents/rules/{rule['id']}", json={"is_enabled": True}).status_code == 404


def test_migration_0019_round_trip(tmp_path, monkeypatch):
    database = tmp_path / "lib.sqlite3"
    monkeypatch.setenv("DATABASE_URL", f"sqlite+aiosqlite:///{database.as_posix()}")
    get_settings.cache_clear()
    try:
        config = Config("alembic.ini")
        command.upgrade(config, "0019_correction_library")
        with sqlite3.connect(database) as db:
            tables = {row[0] for row in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            assert {"document_corrections", "supplier_rules"} <= tables
        command.downgrade(config, "0018_document_confirmation")
        with sqlite3.connect(database) as db:
            tables = {row[0] for row in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            assert "supplier_rules" not in tables and "stock_movements" in tables
    finally:
        get_settings.cache_clear()
