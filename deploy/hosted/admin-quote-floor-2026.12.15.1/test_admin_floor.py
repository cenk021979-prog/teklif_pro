"""Exercise published quote endpoints against an isolated in-memory database."""
import unittest
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch

import httpx
from fastapi import Depends, FastAPI
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.core import permissions
from app.database import Base, get_session
from app.models import AppSetting, Customer, Product, Quote
from app.routers.auth import get_current_user
from app.routers.quotes import router
from pricing_policy import price_limits
import web_pricing as pricing


class AdminFloorTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        pricing.install()
        engine = create_async_engine('sqlite+aiosqlite:///:memory:')
        self.addAsyncCleanup(engine.dispose)
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        self.sessions = async_sessionmaker(engine, expire_on_commit=False)
        async with self.sessions() as db:
            customer = Customer(company_name='Synthetic customer')
            product = Product(name='Synthetic reader', sku='SYN-A', match_codes=['ALIAS-A'],
                              list_price=200, price_currency='USD', track_inventory=True)
            db.add_all([customer, product])
            await db.flush()
            self.customer_id, self.product_id = customer.id, product.id
            db.add(AppSetting(key=f'{pricing.MINIMUM_PREFIX}{product.id}', value={'usd': '120.00'}))
            await db.commit()
        self.user = SimpleNamespace(id=5, roles=['admin'])
        async def session():
            async with self.sessions() as db:
                yield db
        async def current_user():
            return self.user
        app = FastAPI()
        app.include_router(router, prefix='/api/v1', dependencies=[Depends(permissions.module_guard)])
        app.dependency_overrides[get_current_user] = current_user
        app.dependency_overrides[get_session] = session
        self.client = httpx.AsyncClient(transport=httpx.ASGITransport(app=app),
                                        base_url='http://synthetic.test')
        self.addAsyncCleanup(self.client.aclose)

    def item(self, price='119.99', code='SYN-A', **extra):
        return dict(product_code=code, description='Synthetic reader', unit_price_usd=price, **extra)

    def body(self, *items):
        return dict(customer_id=self.customer_id, title='Synthetic draft', exchange_rate=40,
                    items=list(items))

    async def call(self, method, path='', data=None, expected=201):
        response = await self.client.request(method, '/api/v1/quotes/' + path, json=data)
        self.assertEqual(response.status_code, expected, response.text)
        return response.json()

    async def saved_count(self):
        async with self.sessions() as db:
            return await db.scalar(select(func.count()).select_from(Quote))

    async def status(self, quote_id, status):
        async with self.sessions() as db:
            quote = await db.get(Quote, quote_id)
            quote.status = status
            await db.commit()

    async def setting(self, key, value):
        async with self.sessions() as db:
            row = await db.get(AppSetting, key)
            if row is None:
                db.add(AppSetting(key=key, value=value))
            else:
                row.value = value
            await db.commit()

    async def test_create_discount_currency_alias_and_boundary(self):
        quote = await self.call('POST', data=self.body(
            self.item(code='ALIAS-A', list_price_usd=150, discount_rate=21),
            self.item('0', price_currency='TRY', source_unit_price='4760'),
            self.item('120'), self.item('125')))
        warnings = quote['pricing_warnings']
        self.assertEqual(len(warnings), 2)
        for warning, line, effective in zip(warnings, [1, 2], ['118,50 USD', '119,00 USD']):
            for part in (f'{line}. kalem', 'Synthetic reader', effective, '120,00 USD', 'KDV hariç'):
                self.assertIn(part, warning)
        self.assertEqual([row['unit_price_usd'] for row in quote['items']], [118.5, 119, 120, 125])
        reloaded = await self.call('GET', str(quote['id']), expected=200)
        self.assertEqual(reloaded['pricing_warnings'], [])
        self.assertEqual(reloaded['items'], quote['items'])

    async def test_update_and_revision_forms_keep_immutable_prices_and_support_retry(self):
        base = await self.call('POST', data=self.body(self.item('130')))
        edit = {'items': [self.item('119')]}
        for method, suffix, success in [('PUT', '', 200), ('POST', '/revisions', 201)]:
            revision = await self.call(method, str(base['id']) + suffix, edit, success)
            self.assertEqual(revision['revision_number'], 1)
            self.assertEqual(revision['parent_quote_id'], base['id'])
            self.assertIn('119,00 USD', revision['pricing_warnings'][0])
        self.assertEqual(await self.saved_count(), 2)
        original = await self.call('GET', str(base['id']), expected=200)
        self.assertEqual(original['items'][0]['unit_price_usd'], 130)
        await self.status(revision['id'], 'sent')
        clone = await self.call('POST', f"{revision['id']}/revisions")
        self.assertEqual(clone['items'][0]['unit_price_usd'], 119)
        self.assertEqual(clone['pricing_warnings'], revision['pricing_warnings'])
        await self.status(clone['id'], 'accepted')
        await self.call('PUT', str(clone['id']), {'items': [self.item('110')]}, 409)
        await self.call('POST', f"{clone['id']}/revisions", expected=409)
        self.assertEqual(await self.saved_count(), 3)

    async def test_non_admin_unchanged_for_all_writes_and_no_other_role_access(self):
        below = await self.call('POST', data=self.body(self.item()))
        await self.status(below['id'], 'sent')
        self.user.roles = ['sales']
        forged = dict(self.body(self.item()), roles=['admin'], pricing_warnings=[])
        await self.call('POST', data=forged, expected=422)
        await self.call('PUT', str(below['id']), {'items': [self.item()]}, 422)
        await self.call('POST', f"{below['id']}/revisions", {'items': [self.item()]}, 422)
        await self.call('POST', f"{below['id']}/revisions", expected=422)
        self.assertEqual(await self.saved_count(), 1)
        equal = await self.call('POST', data=self.body(self.item('120')))
        self.assertEqual(equal['pricing_warnings'], [])
        await self.call('POST', data=self.body(self.item('201')), expected=422)
        for role in ['accounting', 'service']:
            self.user.roles = [role]
            await self.call('POST', data=self.body(self.item()), expected=403)
        self.assertEqual(await self.saved_count(), 2)

    async def test_customer_band_pricing_without_explicit_floor(self):
        await self.setting(f'{pricing.MINIMUM_PREFIX}{self.product_id}', {'usd': None})
        purchase = dict(ready=True, cost_usd='100', official_list_usd='200',
                        dealer=price_limits('100', 'dealer', '200'),
                        retail=price_limits('100', 'retail', '200'))
        with patch.object(pricing, 'purchase_policy', AsyncMock(return_value=purchase)):
            retail = await self.call('POST', data=self.body(self.item('115')))
            self.assertIn('150,00 USD', retail['pricing_warnings'][0])
            await self.setting(f'web_customer_kind_{self.customer_id}', {'kind': 'dealer'})
            dealer = await self.call('POST', data=self.body(self.item('115')))
            self.assertEqual(dealer['pricing_warnings'], [])
            self.user.roles = ['sales']
            await self.call('POST', data=self.body(self.item('109')), expected=422)
        self.user.roles = ['admin']
        unknown = await self.call('POST', data=self.body(self.item('1'), self.item('1', 'MANUAL')))
        self.assertEqual(unknown['pricing_warnings'], [])

    async def test_markup_and_independent_invalid_policy_errors(self):
        await self.setting(f'{pricing.MARKUP_PREFIX}{self.product_id}', {'percent': '30'})
        purchase = dict(ready=True, cost_usd='100', official_list_usd='200')
        with patch.object(pricing, 'purchase_policy', AsyncMock(return_value=purchase)):
            quote = await self.call('POST', data=self.body(self.item('125')))
            self.assertIn('130,00 USD', quote['pricing_warnings'][0])
            self.user.roles = ['sales']
            await self.call('POST', data=self.body(self.item('125')), expected=422)
            purchase['official_list_usd'] = '115'
            await self.call('POST', data=self.body(self.item('125')), expected=422)
            self.user.roles = ['admin']
            conflicted = await self.call('POST', data=self.body(self.item('125')))
            self.assertIn('130,00 USD', conflicted['pricing_warnings'][0])
            # This exception applies only when the actual offer is below its known floor.
            for price in ['130', '135']:
                await self.call('POST', data=self.body(self.item(price)), expected=422)
            purchase.update(ready=False, cost_usd=None, reason='invalid purchase')
            await self.call('POST', data=self.body(self.item('125')), expected=422)
        latest = await self.call('PUT', str(quote['id']), {'title': 'New title'}, 200)
        self.assertEqual(latest['pricing_warnings'], [])
        self.assertEqual(latest['items'][0]['unit_price_usd'], 125)


if __name__ == '__main__':
    unittest.main()
