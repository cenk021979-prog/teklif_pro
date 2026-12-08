"""Synthetic in-memory SQLite integration checks for optional quote floors."""
import unittest
from decimal import Decimal as D
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch

from fastapi import FastAPI, HTTPException
from pydantic import ValidationError
from sqlalchemy.ext.asyncio import create_async_engine, async_sessionmaker
from app.models.product import Product
from app.models.settings import AppSetting
from app.schemas.quote import QuoteItemCreate, QuoteUpdate
from app.services import quote_service
import web_pricing as pricing


class FloorTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.engine = create_async_engine("sqlite+aiosqlite:///:memory:")
        async with self.engine.begin() as conn:
            for table in (Product.__table__, AppSetting.__table__):
                await conn.run_sync(table.create)
        self.session = async_sessionmaker(self.engine, expire_on_commit=False)()
        self.product = Product(name="Sample reader", sku="X-A", match_codes=["MODEL-A"])
        self.session.add(self.product)
        await self.session.flush()
        self.session.add(AppSetting(key=f"{pricing.MINIMUM_PREFIX}{self.product.id}", value={"usd": "120.00"}))
        await self.session.commit()
        context = patch.object(pricing, "purchase_policy", new_callable=AsyncMock)
        self.purchase = context.start()
        self.addCleanup(context.stop)
        self.purchase.return_value = {"ready": False, "reason": pricing.NO_PURCHASE, "official_list_usd": "240.00"}
        self.admin = SimpleNamespace(roles=["admin"], id=1)
        self.sales = SimpleNamespace(roles=["sales"], id=2)

    async def asyncTearDown(self):
        await self.session.close()
        await self.engine.dispose()

    def line(self, code="X-A", amount="120", **kwargs):
        return QuoteItemCreate(product_code=code, description="Synthetic", unit_price_usd=D(amount), **kwargs)

    async def check(self, line, user=None):
        await pricing.validate_items(self.session, 1, [line], D(40), D(48), user or self.sales)

    async def reject(self, line, user=None):
        with self.assertRaises(HTTPException) as failure:
            await self.check(line, user)
        self.assertEqual(failure.exception.status_code, 422)

    async def test_roles_customer_types_limits_and_aliases(self):
        for kind in ("retail", "dealer"):
            with patch.object(pricing, "customer_kind", AsyncMock(return_value=kind)):
                for user in (self.admin, self.sales):
                    for code in ("X-A", " x-a ", "MODEL-A"):
                        await self.reject(self.line(code, "119.99"), user)
                        await self.check(self.line(code), user)
                await self.check(self.line(amount="240"))
                await self.reject(self.line(amount="240.01"))
                await self.check(self.line(amount="400"), self.admin)

    async def test_effective_price(self):
        for user in (self.admin, self.sales):
            await self.reject(self.line(list_price_usd=200, discount_rate=41), user)
            await self.check(self.line(list_price_usd=200, discount_rate=40), user)
            await self.reject(self.line(price_currency="TRY", source_unit_price=4799), user)
            await self.check(self.line(price_currency="TRY", source_unit_price=4800), user)
            await self.reject(self.line(price_currency="EUR", source_unit_price=99), user)
            await self.check(self.line(price_currency="EUR", source_unit_price=100), user)

    async def test_cost_conflicts_and_unconfigured(self):
        original = {"ready": True, "cost_usd": "120", "retail": {"min_usd": "180", "max_usd": "240", "conflict": False},
                    "dealer": {"min_usd": "132", "max_usd": "156", "conflict": False}}
        self.purchase.return_value = original
        await self.reject(self.line(amount="175"))
        with patch.object(pricing, "customer_kind", AsyncMock(return_value="dealer")):
            await self.check(self.line(amount="156"))
            await self.reject(self.line(amount="157"))
        self.assertIs(pricing.apply_minimum(original, None), original)
        self.assertTrue(pricing.apply_minimum(original, "160")["dealer"]["conflict"])
        self.assertFalse(pricing.apply_minimum({"ready":False, "reason":"ambiguous", "official_list_usd":"240"}, "120")["ready"])
        await self.check(self.line("Unknown", "1"), self.admin)
        await self.reject(self.line("Unknown", "1"))
        self.product.track_inventory = False
        await self.session.flush()
        await self.reject(self.line(amount="119"))
        await self.reject(self.line(amount="119"), self.admin)
        self.session.add(Product(sku="LABOUR", name="Unconfigured service", track_inventory=False))
        await self.session.flush()
        await self.check(self.line("LABOUR", "1"))

    async def test_policy_endpoint_and_sale_preview(self):
        app = FastAPI()
        pricing.attach_routes(app)
        routes = {(r.path, next(iter(r.methods))):r.endpoint for r in app.routes if r.path.startswith("/api/v1/pricing/")}
        path = "/api/v1/pricing/products/{product_id}"
        change = routes[path + "/minimum", "PUT"]
        with self.assertRaises(HTTPException) as failure:
            await change(self.product.id, pricing.MinimumUpdate(usd="1"), self.session, self.sales)
        self.assertEqual(failure.exception.status_code, 403)
        with self.assertRaises(ValidationError):
            pricing.MinimumUpdate(usd="119.999")
        admin_view = await change(self.product.id, pricing.MinimumUpdate(usd="120"), self.session, self.admin)
        self.assertFalse(admin_view["ready"])
        self.assertIn("120", admin_view["reason"])
        with patch.object(self.session, "get", wraps=self.session.get) as get:
            from app.models.customer import Customer
            async def lookup(model, key):
                if model is Customer:
                    return object()
                return await get._mock_wraps(model, key)
            get.side_effect = lookup
            for kind in ("retail", "dealer"):
                with patch.object(pricing, "customer_kind", AsyncMock(return_value=kind)):
                    result = await routes["/api/v1/pricing/sale/{product_id}", "GET"](self.product.id, 1, self.session, self.sales)
                    self.assertEqual((D(result["min_usd"]), D(result["max_usd"])), (D(120), D(240)))
        await change(self.product.id, pricing.MinimumUpdate(usd=None), self.session, self.admin)
        await self.check(self.line(amount="1"), self.admin)

    async def test_quote_edits_and_revisions(self):
        from app.core import permissions
        source = SimpleNamespace(items=[self.line(amount="119")], customer_id=1, exchange_rate=D(40), eur_exchange_rate=D(48))
        with patch.object(permissions, "module_guard"), patch.object(quote_service, "get_quote", AsyncMock(return_value=source)), \
             patch.object(quote_service, "create_quote", AsyncMock()), patch.object(quote_service, "update_quote", AsyncMock()), \
             patch.object(quote_service, "create_revision", AsyncMock()):
            quote_service.create_quote._web_pricing = False
            pricing.install()
            token = pricing.actor.set(self.admin)
            try:
                for operation in (quote_service.create_quote(self.session, source),
                                  quote_service.update_quote(self.session, 1, QuoteUpdate(items=source.items)),
                                  quote_service.create_revision(self.session, 1, QuoteUpdate(items=source.items)),
                                  quote_service.create_revision(self.session, 1)):
                    with self.assertRaises(HTTPException) as failure:
                        await operation
                    self.assertEqual(failure.exception.status_code, 422)
                await quote_service.update_quote(self.session, 1, QuoteUpdate(title="History"))
            finally:
                pricing.actor.reset(token)


if __name__ == "__main__":
    unittest.main()
