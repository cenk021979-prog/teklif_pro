"""Real .5 ORM and document reversal route, .6 HTTP handlers, synthetic SQLite only."""
import asyncio
import unittest
from datetime import date, datetime, timezone
from decimal import Decimal
from pathlib import Path
from tempfile import TemporaryDirectory
from types import SimpleNamespace
from unittest.mock import patch
from uuid import uuid4

from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.orm import Session
from sqlalchemy.pool import NullPool

from app.database import Base, get_session
from app.models import DocumentDraft, IncomingInvoice
from app.routers.auth import get_current_user
from app.routers.documents import router as documents_router
from expense_routes import attach_routes

ACCOUNTING = "/api/v1/accounting"


class ExpenseEndpointIntegration(unittest.TestCase):
    def setUp(self):
        temporary = TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        filename = (root / "teklif_pro.db").as_posix()
        self.engine = create_engine("sqlite:///" + filename)
        self.addCleanup(self.engine.dispose)
        Base.metadata.create_all(self.engine)
        async_engine = create_async_engine("sqlite+aiosqlite:///" + filename, poolclass=NullPool)
        self.addCleanup(lambda: asyncio.run(async_engine.dispose()))
        sessions = async_sessionmaker(async_engine, expire_on_commit=False)

        async def test_session():
            async with sessions() as session:
                yield session

        self.user = SimpleNamespace(id=1, roles=["accounting"])
        application = FastAPI()
        application.include_router(documents_router, prefix="/api/v1")
        attach_routes(application, root)
        application.dependency_overrides[get_session] = test_session
        application.dependency_overrides[get_current_user] = lambda: self.user
        self.client = TestClient(application)
        self.addCleanup(self.client.close)

    def receipt(self, day):
        # Persist the actual state produced by an already confirmed .5 receipt.
        with Session(self.engine) as session:
            draft = DocumentDraft(
                client_uid=str(uuid4()), stored_path="synthetic-only", original_name="synthetic.png",
                content_type="image/png", size_bytes=10, sha256="0"*64, source_kind="image",
                extracted_fields={}, fields={"document_kind": "receipt"}, flags={}, status="confirmed",
            )
            session.add(draft)
            session.flush()
            invoice = IncomingInvoice(supplier="Synthetic merchant", invoice_number="TEST-001",
                invoice_date=date.fromisoformat(day), amount=Decimal("100.00"), currency="TRY",
                paid=False, is_active=True, source_draft_id=draft.id)
            session.add(invoice)
            session.flush()
            draft.incoming_invoice_id = invoice.id
            ids = draft.id, invoice.id
            session.commit()
            return ids

    def post(self, name, data, status=201):
        response = self.client.post(ACCOUNTING + "/" + name, json=data)
        self.assertEqual(response.status_code, status, response.text)
        return response.json()

    def period(self, month):
        response = self.client.get(ACCOUNTING + "/monthly-expenses", params={"month": month})
        self.assertEqual(response.status_code, 200, response.text)
        return response.json()

    def options(self, day):
        response = self.client.get(ACCOUNTING + "/settlement-options", params={"on": day})
        self.assertEqual(response.status_code, 200, response.text)
        return response.json()

    def totals(self, report, expected):
        total, = report["totals"]
        self.assertEqual(total["currency"], "TRY")
        columns = ("document_total", "advance_issued", "advance_settled", "advance_balance")
        self.assertEqual(tuple(Decimal(total[key]) for key in columns), expected)

    def advance(self):
        return dict(date="2026-01-23", amount="80", recipient="Synthetic employee",
                    currency="TRY", idempotency_key=str(uuid4()))

    def settlement(self, advance_id, invoice_id):
        return dict(date="2026-02-08", amount="60", advance_id=advance_id,
                    document_id=invoice_id, idempotency_key=str(uuid4()))

    def test_receipt_replay_partial_settlement_and_reversal(self):
        draft, invoice = self.receipt("2026-02-05")
        data = self.advance()
        advance = self.post("cash-advances", data)
        self.assertEqual(self.post("cash-advances", data), advance)
        self.post("cash-advances", dict(data, amount="81"), 409)
        jan = self.period("2026-01")
        self.assertEqual(jan["documents"], [])
        self.totals(jan, (0, 80, 0, 80))

        allocation = self.settlement(advance["id"], invoice)
        first = self.post("advance-settlements", allocation)
        self.assertEqual(self.post("advance-settlements", allocation), first)
        self.post("advance-settlements", dict(allocation, amount="59"), 409)
        self.post("advance-settlements", dict(allocation, amount="21", idempotency_key=str(uuid4())), 409)
        feb = self.period("2026-02")
        self.totals(feb, (100, 0, 60, 20))
        receipt, = feb["documents"]
        self.assertEqual(receipt["document_kind"], "receipt")
        self.assertEqual(Decimal(receipt["open_amount"]), 40)

        with patch("app.services.purchase_service._now", return_value=datetime(2026, 3, 1, 9, tzinfo=timezone.utc)):
            reversal = self.client.post(f"/api/v1/documents/drafts/{draft}/reverse",
                                        json={"reason": "Synthetic duplicate corrected"})
        self.assertEqual(reversal.status_code, 200, reversal.text)
        self.post("advance-settlements", dict(allocation, idempotency_key=str(uuid4())), 409)
        self.totals(self.period("2026-01"), (0, 80, 0, 80))
        self.totals(self.period("2026-02"), (100, 0, 60, 20))
        march = self.period("2026-03")
        self.totals(march, (-100, 0, -60, 80))
        adjustment, = march["documents"]
        self.assertEqual(adjustment["entry_type"], "reversal")
        feb_options = self.options("2026-02-28")
        self.assertEqual(feb_options["documents"], [])
        self.assertEqual(feb_options["advances"][0]["balance"], "20")
        self.assertEqual(self.options("2026-03-01")["advances"][0]["balance"], "80")

    def test_options_include_prior_documents_and_reserve_later_allocations(self):
        _, invoice = self.receipt("2025-12-26")
        initial = self.options("2026-01-01")
        self.assertEqual(initial["advances"], [])
        self.assertEqual(initial["documents"], [dict(id=invoice, date="2025-12-26",
            supplier="Synthetic merchant", number="TEST-001", currency="TRY",
            document_kind="receipt", open_amount="100")])
        advance = self.post("cash-advances", self.advance())
        self.assertEqual(self.options("2025-12-01"), dict(on="2025-12-01", documents=[], advances=[]))
        self.post("advance-settlements", self.settlement(advance["id"], invoice))
        options = self.options("2026-01-31")
        self.assertEqual(options["advances"], [dict(id=advance["id"], recipient="Synthetic employee",
            date="2026-01-23", currency="TRY", balance="20")])
        self.assertEqual(options["documents"][0]["open_amount"], "40")
        self.post("advance-settlements", dict(self.settlement(advance["id"], invoice),
                  date="2026-01-31", amount="20.0001"), 409)
        self.post("advance-settlements", dict(self.settlement(advance["id"], invoice),
                  date="2026-01-31", amount="19.9999"))
        self.assertEqual(self.options("2026-01-31")["advances"][0]["balance"], "0.0001")
        self.post("advance-settlements", dict(self.settlement(advance["id"], invoice),
                  date="2026-01-31", amount="0.0001"))
        self.assertEqual(self.options("2026-01-31")["advances"], [])
        with Session(self.engine) as session:
            session.get(IncomingInvoice, invoice).paid = True
            session.commit()
        self.assertEqual(self.options("2026-01-31")["documents"], [])

    def test_current_open_amount_in_past_period_uses_later_settlement(self):
        _, invoice = self.receipt("2026-01-26")
        advance = self.post("cash-advances", self.advance())
        self.post("advance-settlements", self.settlement(advance["id"], invoice))
        jan = self.period("2026-01")
        self.totals(jan, (100, 80, 0, 80))
        receipt, = jan["documents"]
        self.assertEqual(Decimal(receipt["open_amount"]), 40)
        self.totals(self.period("2026-02"), (0, 0, 60, 20))

    def test_roles_on_all_expense_routes(self):
        self.user.roles = ["sales"]
        self.post("cash-advances", self.advance(), 403)
        self.post("advance-settlements", self.settlement(1, 1), 403)
        response = self.client.get(ACCOUNTING + "/monthly-expenses", params={"month": "2026-01"})
        self.assertEqual(response.status_code, 403)
        self.assertEqual(self.client.get(ACCOUNTING + "/settlement-options?on=2026-01-01").status_code, 403)
        self.user.roles = ["admin"]
        self.assertEqual(self.period("2026-01")["totals"], [])
        self.assertEqual(self.options("2026-01-01")["documents"], [])
        self.assertEqual(self.client.get(ACCOUNTING + "/settlement-options?on=2026-02-30").status_code, 422)


if __name__ == "__main__":
    unittest.main()
