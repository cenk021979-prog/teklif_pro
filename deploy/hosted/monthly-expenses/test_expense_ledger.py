import sqlite3
from contextlib import closing
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from tempfile import TemporaryDirectory

from expense_ledger import Conflict, monthly, record


def database(path):
    with closing(sqlite3.connect(path)) as db, db:
        db.execute("""CREATE TABLE incoming_invoices(id INTEGER PRIMARY KEY, invoice_date TEXT,
            supplier TEXT, invoice_number TEXT,currency TEXT,amount NUMERIC,paid INTEGER,
            is_active INTEGER,reversed_at TEXT,source_draft_id INTEGER)""")
        db.execute("CREATE TABLE document_drafts (id INTEGER PRIMARY KEY,fields TEXT)")
        db.execute("INSERT INTO document_drafts VALUES (3,?)", ('{"document_kind":"receipt"}',))
        db.execute("INSERT INTO incoming_invoices VALUES(1,'2026-12-01','TEST','T-1','TRY',70,0,1,NULL,3)")


class LedgerTests(unittest.TestCase):
    def setUp(self):
        self.directory = TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / "test.db"
        database(self.path)
        self.advance = dict(date="2026-11-30", recipient="TEST", amount="80", currency="TRY", idempotency_key="test-a")
        self.settlement = dict(date="2026-12-01", advance_id=1, document_id=1, amount="50", idempotency_key="test-b")

    def test_read_existing_and_replay(self):
        self.assertEqual(monthly(self.path, "2026-12")["documents"][0]["open_amount"], "70")
        with ThreadPoolExecutor(4) as pool:
            self.assertEqual(list(pool.map(lambda _: record(self.path, "advance", self.advance, 1), range(4))), [{"id":1}]*4)
        for _ in range(2):
            self.assertEqual(record(self.path, "settlement", self.settlement, 1), {"id":1})
        with self.assertRaises(Conflict):
            record(self.path, "settlement", dict(self.settlement, amount="9"), 1)
        report = monthly(self.path, "2026-12")
        self.assertEqual(report["documents"][0]["open_amount"], "20")
        self.assertEqual(report["documents"][0]["document_kind"], "receipt")
        self.assertEqual(report["totals"], [dict(currency="TRY", document_total="70", advance_issued="0",
                         advance_settled="50", advance_balance="30")])

    def test_overallocation_and_isolation(self):
        record(self.path, "advance", self.advance, 1)
        def settle(key):
            try:
                return record(self.path, "settlement", dict(self.settlement,idempotency_key=key), 1)["id"]
            except Conflict:
                return None
        with ThreadPoolExecutor(2) as pool:
            self.assertEqual(set(pool.map(settle, ["1","2"])), {1,None})
        other = Path(self.directory.name) / "other.db"
        database(other)
        self.assertEqual(monthly(other,"2026-12")["advances"], [])
        with self.assertRaises(Conflict):
            record(other, "settlement", self.settlement, 1)

    def test_currency_date_and_reversal(self):
        record(self.path, "advance", self.advance, 1)
        with self.assertRaises(Conflict):
            record(self.path, "settlement", dict(self.settlement, date="2026-11-20"), 1)
        with closing(sqlite3.connect(self.path)) as db, db:
            db.execute("UPDATE incoming_invoices SET currency='USD'")
        with self.assertRaises(Conflict):
            record(self.path, "settlement", self.settlement, 1)
        with closing(sqlite3.connect(self.path)) as db, db:
            db.execute("UPDATE incoming_invoices SET currency='TRY'")
        record(self.path, "settlement", self.settlement, 1)
        with closing(sqlite3.connect(self.path)) as db, db:
            db.execute("UPDATE incoming_invoices SET is_active=0,reversed_at='2026-12-31 21:15:00'")
        self.assertEqual(monthly(self.path, "2026-12")["advances"][0]["balance"], "30")
        january = monthly(self.path, "2027-01")
        self.assertEqual(january["documents"][0]["date"], "2027-01-01")
        self.assertEqual(january["advances"][0]["balance"], "80")
        self.assertEqual(january["totals"][0]["document_total"], "-70")
        self.assertEqual(january["totals"][0]["advance_settled"], "-50")
        self.assertEqual(january["documents"][0]["entry_type"], "reversal")




    def test_legacy_edits_keep_settled_invoice_consistent(self):
        record(self.path, "advance", self.advance, 1)
        record(self.path, "settlement", self.settlement, 1)
        with closing(sqlite3.connect(self.path)) as db:
            for edit in ("SET amount=49", "SET is_active=0", "SET currency='EUR'"):
                with self.assertRaisesRegex(sqlite3.IntegrityError, "settled_expense_conflict"):
                    db.execute("UPDATE incoming_invoices " + edit + " WHERE id=1")
                db.rollback()
            db.execute("UPDATE incoming_invoices SET paid=1 WHERE id=1")
            db.commit()
        self.assertEqual(monthly(self.path, "2026-12")["documents"][0]["open_amount"], "0")

    def test_later_settlement_closes_current_open_amount_in_past_report(self):
        record(self.path, "advance", self.advance, 1)
        record(self.path, "settlement", dict(self.settlement, amount="70", date="2027-01-07"), 1)
        december = monthly(self.path, "2026-12")
        self.assertEqual(december["totals"][0]["advance_settled"], "0")
        self.assertEqual(december["totals"][0]["advance_balance"], "80")
        self.assertEqual(december["documents"][0]["settled"], "0")
        self.assertEqual(december["documents"][0]["open_amount"], "0")
        self.assertEqual(monthly(self.path,"2027-01")["totals"][0]["advance_settled"], "70")
