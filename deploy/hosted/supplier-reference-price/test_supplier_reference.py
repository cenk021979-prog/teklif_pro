"""HTTP-in-process + in-memory SQLite tests. Run with backend requirements + httpx."""
import datetime
import hashlib
import importlib.util
import os
import sys
import unittest
from decimal import Decimal
from pathlib import Path
from types import ModuleType, SimpleNamespace
from unittest.mock import patch

import httpx
from fastapi import FastAPI
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from app.database import Base, get_session
from app.models import AppSetting, Customer, DocumentDraft, IncomingInvoice, Product
from app.routers.auth import get_current_user


def unexpected(*args, **kwargs):
    raise AssertionError("Unexpected invoice helper invocation")


source = Path(os.environ["TEKLIFPRO_PRICING_FIXTURE"]).resolve()
if hashlib.sha256(source.read_bytes()).hexdigest() != "571e4a51684fc8f978c3c5077f4edaa1a26ec7b21c717add36c9738756c0c1a0":
    raise ValueError("Expected the 2026.12.08.4 pricing fixture")
sys.path.insert(0, str(source.parent))
for name, symbols in {"invoice_workflow": ("cost_preview", "direction"),
                      "pricing_policy": ("price_limits",)}.items():
    if importlib.util.find_spec(name) is None:
        module = ModuleType(name)
        for symbol in symbols:
            setattr(module, symbol, unexpected)
        sys.modules[name] = module

spec = importlib.util.spec_from_file_location("pricing_fixture", source)
pricing = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pricing)


class SupplierReference(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.engine = create_async_engine("sqlite+aiosqlite:///:memory:")
        async with self.engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        self.session = async_sessionmaker(self.engine, expire_on_commit=False)()
        self.addAsyncCleanup(self.engine.dispose)
        self.addAsyncCleanup(self.session.close)
        self.session.add_all([
            Product(id=1, sku="SYN-A", name="Synthetic product"),
            Product(id=2, sku="SYN-B", name="Other synthetic product"),
            Customer(id=1, company_name="Synthetic customer"),
            AppSetting(key="web_supplier_reference_1", value={"usd": "73.25"}),
        ])
        await self.session.commit()
        self.role = "admin"
        app = FastAPI()
        pricing.attach_routes(app)
        async def get_user():
            return SimpleNamespace(roles=[self.role], id=17)
        async def db_session():
            yield self.session
        app.dependency_overrides.update({get_session: db_session, get_current_user: get_user})
        self.http = httpx.AsyncClient(transport=httpx.ASGITransport(app=app), base_url="http://offline")
        self.addAsyncCleanup(self.http.aclose)

    async def get(self, suffix, expected=200):
        response = await self.http.get("/api/v1/pricing/" + suffix)
        self.assertEqual(response.status_code, expected, response.text)
        return response.json()

    async def test_private_reference_without_invoice(self):
        for self.role in ("admin", "accounting"):
            row = await self.get("products/1")
            self.assertEqual(row["supplier_reference_usd"], 73.25)
            self.assertFalse(row["ready"])
            self.assertNotIn("cost_usd", row)
            self.assertNotIn("source_draft_id", row)
            self.assertIn(pricing.NO_PURCHASE, row["reason"])
            self.assertIn("73.25 USD", row["reason"])
            self.assertEqual(row["can_edit"], self.role == "admin")
        for self.role in ("sales", "service"):
            await self.get("products/1", 403)

    async def test_public_sale_and_private_range(self):
        self.role = "sales"
        error = await self.get("sale/1?customer_id=1", 422)
        self.assertEqual(error["detail"], pricing.NO_PURCHASE)
        self.session.add_all([AppSetting(key="web_official_list_1", value={"usd": "144.00"}),
                              AppSetting(key="web_minimum_sale_1", value={"usd": "96.00"})])
        await self.session.commit()
        for self.role in ("sales", "admin"):
            result = await self.get("sale/1?customer_id=1")
            self.assertEqual(result, {"kind": "retail", "min_usd": "96.00", "max_usd": "144.00",
                                      "default_usd": "144.00"})
        result = await self.get("products/1")
        self.assertEqual(result["supplier_reference_usd"], 73.25)
        self.assertIn("96.00–144.00 USD", result["reason"])
        self.assertIn("73.25 USD", result["reason"])
        self.assertFalse(result["ready"])

    async def test_confirmed_invoice_retains_actual_cost_and_provenance(self):
        date = datetime.date(2026, 1, 1)
        self.session.add(IncomingInvoice(id=1, supplier="Synthetic supplier", invoice_number="SYN-1",
                                         invoice_date=date, amount=Decimal("81"), currency="USD"))
        self.session.add(DocumentDraft(id=1, incoming_invoice_id=1, client_uid="SYN", stored_path="SYN",
            size_bytes=1, content_type="application/pdf", sha256="0"*64, source_kind="pdf_text", extracted_fields={}, flags={},
            fields={"invoice_date": date.isoformat(), "invoice_usd_rate": "1"}, status="confirmed"))
        await self.session.commit()
        # The fixture supplies the invoice parsing helpers only. Real purchase_policy
        # still loads the confirmed invoice and constructs the cost and provenance.
        band = {"min_usd":"90", "max_usd":"100", "conflict":False}
        with patch.object(pricing, "direction", return_value="purchase"), \
             patch.object(pricing, "cost_preview", return_value=[{"product_id":1, "cost_usd":"81.00"}]), \
             patch.object(pricing, "price_limits", return_value=band):
            result = await self.get("products/1")
            self.assertTrue(result["ready"])
            self.assertEqual(result["supplier_reference_usd"], 73.25)
            self.assertEqual(result["cost_usd"], "81.00")
            self.assertEqual(result["source_draft_id"], 1)
            self.assertEqual(result["invoice_date"], date.isoformat())
            self.assertNotIn("reason", result)
            self.role = "sales"
            sale = await self.get("sale/1?customer_id=1")
            self.assertEqual(sale, {"kind":"retail", "min_usd":"90", "max_usd":"100", "default_usd":"100"})

    async def test_setting_absence_or_malformed_values(self):
        expected = {"product_id": 2, "ready": False, "reason": pricing.NO_PURCHASE,
                    "official_list_usd": None, "can_edit": True}
        self.assertEqual(await self.get("products/2"), expected)
        for value in (None, {"usd": None}, {"usd": "abc"}, {"usd": -1}):
            await self.session.merge(AppSetting(key="web_supplier_reference_2", value=value))
            await self.session.commit()
            self.assertEqual(await self.get("products/2"), expected)


if __name__ == "__main__":
    unittest.main()
