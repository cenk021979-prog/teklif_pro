"""Advance ledger stored inside the authenticated company's existing SQLite database."""

import sqlite3
from contextlib import closing
from datetime import datetime, timezone
from decimal import Decimal
from zoneinfo import ZoneInfo

from monthly_expense_report import month_bounds, report


class Conflict(ValueError):
    pass


def units(value):
    return int(Decimal(str(value)) * 10000)


def as_amount(value):
    return format(Decimal(value) / 10000, "f")


ISTANBUL = ZoneInfo("Europe/Istanbul")


def local_day(timestamp):
    if not timestamp:
        return None
    instant = datetime.fromisoformat(timestamp)
    if instant.tzinfo is None:
        instant = instant.replace(tzinfo=timezone.utc)
    return instant.astimezone(ISTANBUL).date().isoformat()


def connect(path):
    db = sqlite3.connect(path.resolve().as_uri() + "?mode=rw", uri=True, timeout=10)
    db.row_factory = sqlite3.Row
    db.create_function("expense_local_day", 1, local_day, deterministic=True)
    db.execute("PRAGMA foreign_keys=ON")
    return db


def schema(db):
    db.execute("""CREATE TABLE IF NOT EXISTS cash_advances (
        id INTEGER PRIMARY KEY, idempotency_key TEXT UNIQUE NOT NULL,
        date TEXT NOT NULL, recipient TEXT NOT NULL, currency TEXT NOT NULL,
        amount_units INTEGER NOT NULL CHECK(amount_units>0), created_by INTEGER NOT NULL)""")
    db.execute("""CREATE TABLE IF NOT EXISTS advance_settlements (
        id INTEGER PRIMARY KEY, idempotency_key TEXT UNIQUE NOT NULL,
        date TEXT NOT NULL, advance_id INTEGER NOT NULL REFERENCES cash_advances(id),
        document_id INTEGER NOT NULL REFERENCES incoming_invoices(id),
        amount_units INTEGER NOT NULL CHECK(amount_units>0), created_by INTEGER NOT NULL)""")
    db.execute("""CREATE TRIGGER IF NOT EXISTS protect_settled_expense
        BEFORE UPDATE OF amount,currency,invoice_date,is_active ON incoming_invoices
        WHEN EXISTS(SELECT 1 FROM advance_settlements WHERE document_id=OLD.id)
        AND (NEW.currency<>OLD.currency OR
             round(NEW.amount*10000)<(SELECT sum(amount_units) FROM advance_settlements WHERE document_id=OLD.id)
             OR NEW.invoice_date>(SELECT min(date) FROM advance_settlements WHERE document_id=OLD.id)
             OR (NEW.is_active=0 AND NEW.reversed_at IS NULL))
        BEGIN SELECT RAISE(ABORT,'settled_expense_conflict'); END""")
    for column in ("advance_id", "document_id"):
        db.execute(f"CREATE INDEX IF NOT EXISTS ix_advance_settlements_{column} ON advance_settlements({column})")


# All committed allocations reserve funds, including later-dated settlements.
# A reversed document releases its allocation on its Istanbul reversal day.
ADVANCE_ALLOCATION_SOURCE = """FROM advance_settlements s JOIN incoming_invoices i
    ON i.id=s.document_id AND (i.is_active=1 OR expense_local_day(i.reversed_at)>:on)"""


def settlement_options(path, on):
    with closing(connect(path)) as db, db:
        db.execute("PRAGMA query_only=ON")
        db.execute("BEGIN")
        ledger = db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='cash_advances'").fetchone()
        advances, documents = [], []
        if ledger:
            advances = [dict(id=row["id"], date=row["date"], recipient=row["recipient"],
                             currency=row["currency"], balance=as_amount(row["available"]))
                        for row in db.execute(f"""
                WITH allocated AS (
                    SELECT s.advance_id,sum(s.amount_units) AS used {ADVANCE_ALLOCATION_SOURCE}
                    GROUP BY s.advance_id)
                SELECT a.id,a.date,a.recipient,a.currency,a.amount_units-coalesce(t.used,0) AS available
                FROM cash_advances a LEFT JOIN allocated t ON t.advance_id=a.id
                WHERE a.date<=:on AND a.amount_units>coalesce(t.used,0) ORDER BY a.date,a.id""", {"on": on})]
        used = "coalesce(t.used,0)" if ledger else "0"
        allocations = """LEFT JOIN (SELECT document_id,sum(amount_units) AS used
            FROM advance_settlements GROUP BY document_id) t ON t.document_id=i.id""" if ledger else ""
        for row in db.execute(f"""
            SELECT i.id,i.invoice_date AS date,i.supplier,i.invoice_number AS number,i.currency,i.amount,{used} AS used,
                   CASE WHEN json_valid(d.fields) AND json_extract(d.fields,'$.document_kind')='receipt'
                        THEN 'receipt' ELSE 'invoice' END AS document_kind
            FROM incoming_invoices i LEFT JOIN document_drafts d ON d.id=i.source_draft_id {allocations}
            WHERE i.is_active=1 AND i.reversed_at IS NULL AND i.paid=0 AND i.invoice_date<=:on
            ORDER BY i.invoice_date,i.id""", {"on": on}):
            available = units(row["amount"]) - row["used"]
            if available > 0:
                item = dict(row)
                del item["amount"], item["used"]
                documents.append(dict(item, open_amount=as_amount(available)))
        return dict(on=on, advances=advances, documents=documents)


def record(path, kind, payload, actor):
    table = {"advance": "cash_advances", "settlement": "advance_settlements"}[kind]
    values = dict(payload)
    values["amount_units"] = units(values.pop("amount"))
    with closing(connect(path)) as db, db:
        db.execute("BEGIN IMMEDIATE")
        schema(db)
        existing = db.execute(f"SELECT * FROM {table} WHERE idempotency_key=?", (values["idempotency_key"],)).fetchone()
        if existing:
            if any(existing[key] != value for key, value in values.items()) or existing["created_by"] != actor:
                raise Conflict("Bu işlem anahtarı başka bir kayıt için kullanılmış.")
            return {"id": existing["id"]}
        if kind == "settlement":
            advance = db.execute("SELECT * FROM cash_advances WHERE id=?", (values["advance_id"],)).fetchone()
            document = db.execute("""SELECT amount,currency,paid,invoice_date FROM incoming_invoices
                WHERE id=? AND is_active=1 AND reversed_at IS NULL""", (values["document_id"],)).fetchone()
            if not advance or not document or document["paid"]:
                raise Conflict("Açık belge ve geçerli avans gerekli.")
            if advance["currency"] != document["currency"] or values["date"] < max(advance["date"], document["invoice_date"]):
                raise Conflict("Para birimi veya mahsup tarihi uygun değil.")
            allocated = db.execute(f"""SELECT coalesce(sum(s.amount_units),0) {ADVANCE_ALLOCATION_SOURCE}
                WHERE s.advance_id=:id""", {"on": values["date"], "id": advance["id"]}).fetchone()[0]
            used = db.execute("SELECT coalesce(sum(amount_units),0) FROM advance_settlements WHERE document_id=?",
                              (values["document_id"],)).fetchone()[0]
            if values["amount_units"] > min(advance["amount_units"]-allocated, units(document["amount"])-used):
                raise Conflict("Tutar belge veya avans bakiyesini aşıyor.")
        values["created_by"] = actor
        columns = ",".join(values)
        placeholders = ",".join("?" for _ in values)
        cursor = db.execute(f"INSERT INTO {table} ({columns}) VALUES ({placeholders})", tuple(values.values()))
        return {"id": cursor.lastrowid}


def monthly(path, month):
    start, end = month_bounds(month)
    with closing(connect(path)) as db, db:
        db.execute("BEGIN")
        db.execute("PRAGMA query_only=ON")
        docs = db.execute("""SELECT i.id,invoice_date AS date,supplier,invoice_number AS number,
            currency,amount,paid,expense_local_day(reversed_at) AS reversed_on,
            CASE WHEN json_valid(d.fields) AND json_extract(d.fields,'$.document_kind')='receipt'
                 THEN 'receipt' ELSE 'invoice' END AS document_kind
            FROM incoming_invoices i LEFT JOIN document_drafts d ON d.id=i.source_draft_id
            WHERE (is_active=1 OR reversed_at IS NOT NULL) AND
            (invoice_date>=? AND invoice_date<? OR expense_local_day(reversed_at)>=? AND expense_local_day(reversed_at)<?)
            ORDER BY invoice_date,i.id""", (start,end,start,end))
        documents = []
        for raw in docs:
            row = dict(raw)
            reversal = row.pop("reversed_on")
            row["paid"] = bool(row["paid"])
            if start <= row["date"] < end:
                documents.append(dict(row, entry_type="purchase", reversed=bool(reversal)))
            if reversal and start <= reversal < end:
                documents.append(dict(row, date=reversal, amount=-Decimal(str(row["amount"])),
                                      entry_type="reversal", reversed=True))
        documents.sort(key=lambda row: (row["date"], row["id"], row["entry_type"]))
        advances, settlements = [], []
        current_allocations = {}
        if db.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='cash_advances'").fetchone():
            current_allocations = {
                row["document_id"]: Decimal(row["allocated"]) / 10000 for row in db.execute("""
                    SELECT s.document_id,sum(s.amount_units) AS allocated
                    FROM advance_settlements s JOIN incoming_invoices i ON i.id=s.document_id
                    WHERE i.invoice_date>=? AND i.invoice_date<? AND i.is_active=1 AND i.reversed_at IS NULL
                    GROUP BY s.document_id""", (start,end))
            }
            for row in db.execute("SELECT id,date,recipient,currency,amount_units FROM cash_advances WHERE date<? ORDER BY date,id", (end,)):
                item = dict(row)
                item["amount"] = as_amount(item.pop("amount_units"))
                advances.append(item)
            for row in db.execute("""SELECT s.advance_id,s.document_id,s.date,a.currency,s.amount_units,expense_local_day(i.reversed_at) AS reversed_on
                FROM advance_settlements s JOIN cash_advances a ON a.id=s.advance_id
                JOIN incoming_invoices i ON i.id=s.document_id
                WHERE s.date<? AND (i.is_active=1 OR i.reversed_at IS NOT NULL)
                """, (end,)):
                item = dict(row)
                item["amount"] = as_amount(item.pop("amount_units"))
                reversal = item.pop("reversed_on")
                settlements.append(item)
                if reversal and reversal < end:
                    settlements.append(dict(item, date=reversal, amount=-Decimal(item["amount"])))
    result = report(month, documents, advances, settlements)
    for row in result["documents"]:
        row["open_amount"] = str(0 if row["paid"] or row["reversed"] else max(Decimal(0), Decimal(row["amount"]) - current_allocations.get(row["id"], Decimal(0))))
    return result
