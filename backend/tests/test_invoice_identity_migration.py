"""0020: gelen fatura kimliği tekilliği — geçici SQLite dosyalarında göç ve gerçek yarış.

Gerçek yerel/production veritabanına dokunulmaz; her test kendi tmp_path DB'sini kurar.
"""
import asyncio
import sqlite3

import pytest
from alembic import command
from alembic.config import Config
from fastapi import HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.config import get_settings
from app.models.accounting import IncomingInvoice
from app.models.documents import DocumentDraft
from app.models.product import Product
from app.models.stock import IncomingInvoiceLine, StockMovement
from app.schemas.documents import DraftConfirm, DraftFields, DraftLine, DraftReverse
from app.services import purchase_service

REVISION = "0020_invoice_identity_unique"
PREVIOUS = "0019_correction_library"
INDEXES = {"uq_incoming_invoice_ettn_open", "uq_incoming_invoice_taxid_number_open"}


@pytest.fixture
def database(tmp_path, monkeypatch):
    path = tmp_path / "identity.sqlite3"
    monkeypatch.setenv("DATABASE_URL", f"sqlite+aiosqlite:///{path.as_posix()}")
    get_settings.cache_clear()
    yield path
    get_settings.cache_clear()


def insert_invoice(db, supplier, number, ettn=None, tax_id=None, reversed_at=None):
    db.execute(
        "INSERT INTO incoming_invoices(supplier, invoice_number, invoice_date, amount, currency, paid, is_active, "
        "ettn, supplier_tax_id, reversed_at, created_at, updated_at) "
        "VALUES (?, ?, '2026-09-01', 100, 'TRY', 0, 1, ?, ?, ?, '2026-09-01', '2026-09-01')",
        (supplier, number, ettn, tax_id, reversed_at))


def index_names(path):
    with sqlite3.connect(path) as db:
        return {r[0] for r in db.execute(
            "SELECT name FROM sqlite_master WHERE type='index' AND name LIKE 'uq_incoming_invoice_%'")}


def test_upgrade_downgrade_and_partial_index_conditions(database):
    config = Config("alembic.ini")
    command.upgrade(config, PREVIOUS)
    with sqlite3.connect(database) as db:
        insert_invoice(db, "Eski A", "A-1", ettn="E-1", tax_id="1112223334")
        db.commit()
    command.upgrade(config, REVISION)
    assert index_names(database) == INDEXES

    with sqlite3.connect(database) as db:
        # Aynı ETTN ve aynı VKN+numara açık kayıtta reddedilir.
        with pytest.raises(sqlite3.IntegrityError):
            insert_invoice(db, "Başka", "B-1", ettn="E-1")
        with pytest.raises(sqlite3.IntegrityError):
            insert_invoice(db, "Başka", "A-1", tax_id="1112223334")
        # ETTN/VKN boş olan elle kayıtlar birbirini engellemez.
        insert_invoice(db, "Elle 1", "M-1")
        insert_invoice(db, "Elle 2", "M-2")
        # Ters kayıtla kapanmış kayıt kapsam dışıdır.
        insert_invoice(db, "Kapalı", "A-1", ettn="E-1", tax_id="1112223334", reversed_at="2026-09-02")
        db.commit()
        assert db.execute("SELECT COUNT(*) FROM incoming_invoices").fetchone() == (4,)

    command.downgrade(config, PREVIOUS)
    assert index_names(database) == set()
    with sqlite3.connect(database) as db:
        assert db.execute("SELECT COUNT(*) FROM incoming_invoices").fetchone() == (4,)
    # Geri alındıktan sonra yeniden yükseltilebilir (kapalı kayıt çakışma sayılmaz).
    command.upgrade(config, REVISION)
    assert index_names(database) == INDEXES


@pytest.mark.parametrize("label, first, second", [
    ("ETTN", dict(supplier="A", number="1", ettn="E-9"), dict(supplier="B", number="2", ettn="E-9")),
    ("VKN+fatura no", dict(supplier="A", number="9", tax_id="1112223334"),
     dict(supplier="B", number="9", tax_id="1112223334")),
])
def test_existing_duplicates_stop_migration_without_touching_data(database, label, first, second):
    config = Config("alembic.ini")
    command.upgrade(config, PREVIOUS)
    with sqlite3.connect(database) as db:
        for row in (first, second):
            insert_invoice(db, row["supplier"], row["number"], row.get("ettn"), row.get("tax_id"))
        db.commit()
    with pytest.raises(RuntimeError, match=label.replace("+", r"\+")):
        command.upgrade(config, REVISION)
    assert index_names(database) == set()
    with sqlite3.connect(database) as db:
        assert db.execute("SELECT COUNT(*) FROM incoming_invoices").fetchone() == (2,)
        assert db.execute("SELECT version_num FROM alembic_version").fetchone() == (PREVIOUS,)


def fields_for(product_id, number, ettn, tax_id, supplier):
    return DraftFields(
        supplier_name=supplier, supplier_tax_id=tax_id, invoice_number=number, invoice_date="2026-09-20",
        ettn=ettn, currency="TRY", subtotal="180.00", vat_total="36.00", grand_total="216.00",
        lines=[DraftLine(description="RJ45 Konnektör", quantity=3, unit="Adet", unit_price=60, vat_rate=20,
                         line_total=180, product_id=product_id)],
    ).model_dump(mode="json")


def make_draft(uid, fields):
    return DocumentDraft(
        client_uid=uid, stored_path="yok", original_name=f"{uid}.xml", content_type="application/xml",
        size_bytes=1, sha256="0" * 64, source_kind="ubl_xml", extracted_fields={}, fields=fields, flags={})


@pytest.mark.parametrize("label, first, second", [
    # Yalnız ETTN aynı: tedarikçi/numara farklı olduğundan tek koruma ETTN indeksidir.
    ("ettn", dict(number="F-1", ettn="ETTN-RACE-1", tax_id="1112223334", supplier="Tedarik A"),
     dict(number="F-2", ettn="ETTN-RACE-1", tax_id="5556667778", supplier="Tedarik B")),
    # Yalnız VKN+numara aynı: ad ve ETTN farklı, (tedarikçi, no) kısıtı da yakalamaz.
    ("vkn", dict(number="F-7", ettn="ETTN-A", tax_id="1112223334", supplier="Tedarik A"),
     dict(number="F-7", ettn="ETTN-B", tax_id="1112223334", supplier="Tedarik Anonim")),
])
def test_two_sessions_confirming_same_identity_book_only_once(database, monkeypatch, label, first, second):
    command.upgrade(Config("alembic.ini"), "head")
    url = f"sqlite+aiosqlite:///{database.as_posix()}"

    async def scenario():
        # İki ayrı motor = iki ayrı bağlantı/oturum.
        engines = [create_async_engine(url) for _ in range(2)]
        sessions = [async_sessionmaker(e, expire_on_commit=False) for e in engines]
        try:
            async with sessions[0]() as setup:
                item = Product(name="RJ45 Konnektör", sku="K-1", list_price=100, price_currency="TRY",
                               stock_quantity=5, track_inventory=True)
                setup.add(item)
                await setup.flush()
                drafts = [make_draft(f"race-{n:08d}", fields_for(
                    item.id, d["number"], d["ettn"], d["tax_id"], d["supplier"]))
                    for n, d in enumerate((first, second), start=1)]
                setup.add_all(drafts)
                await setup.commit()
                product_id, draft_ids = item.id, [d.id for d in drafts]

            # Her iki onay da yinelenen kontrolünü bitirdikten sonra yazmaya geçer:
            # yarışı DB indeksi karara bağlar, ön kontrol değil.
            real = purchase_service._duplicate
            arrived, gate = 0, asyncio.Event()

            async def gated(session, fields):
                nonlocal arrived
                found = await real(session, fields)
                arrived += 1
                if arrived == 2:
                    gate.set()
                await asyncio.wait_for(gate.wait(), 10)
                return found
            monkeypatch.setattr(purchase_service, "_duplicate", gated)

            async def confirm(n):
                async with sessions[n]() as session:
                    return await purchase_service.confirm_draft(
                        session, draft_ids[n], DraftConfirm(idempotency_key=f"race-key-{n:04d}"))
            results = await asyncio.gather(confirm(0), confirm(1), return_exceptions=True)
            monkeypatch.setattr(purchase_service, "_duplicate", real)

            winners = [n for n, r in enumerate(results) if isinstance(r, dict)]
            losers = [n for n, r in enumerate(results) if isinstance(r, HTTPException)]
            assert len(winners) == 1 and len(losers) == 1, results
            assert results[losers[0]].status_code == 409
            assert "Kayıt çakışması" in results[losers[0]].detail
            assert arrived == 2

            async def snapshot():
                async with sessions[0]() as session:
                    count = lambda model: session.scalar(select(func.count()).select_from(model))  # noqa: E731
                    loser = await session.get(DocumentDraft, draft_ids[losers[0]])
                    await session.refresh(loser)
                    stock = await session.scalar(select(Product.stock_quantity).where(Product.id == product_id))
                    return (await count(IncomingInvoice), await count(IncomingInvoiceLine),
                            await count(StockMovement), float(stock),
                            loser.status, loser.incoming_invoice_id, loser.confirm_key)
            # Tek fatura, tek kalem, tek stok girişi; kaybeden taslak dokunulmamış.
            assert await snapshot() == (1, 1, 1, 8.0, "draft", None, None)

            # Kazananın ters kaydından sonra kaybeden taslak aynı kimlikle onaylanabilir.
            async with sessions[0]() as session:
                await purchase_service.reverse_draft(
                    session, draft_ids[winners[0]], DraftReverse(reason="Yanlış belge onaylandı"))
            assert await snapshot() == (1, 1, 2, 5.0, "draft", None, None)
            async with sessions[1]() as session:
                again = await purchase_service.confirm_draft(
                    session, draft_ids[losers[0]], DraftConfirm(idempotency_key="retry-key-0001"))
            assert [i["is_active"] for i in again["invoices"]] == [True]
            assert await snapshot() == (2, 2, 3, 8.0, "confirmed", again["invoices"][0]["id"], "retry-key-0001")
        finally:
            for engine in engines:
                await engine.dispose()

    asyncio.run(scenario())
