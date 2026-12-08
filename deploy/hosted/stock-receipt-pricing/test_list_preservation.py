"""In-memory functional checks for stock cost and explicit catalogue list pricing."""
import datetime as dt
from decimal import Decimal as D
import importlib.util
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from fastapi import FastAPI, HTTPException
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from app.database import Base
from app.models import Product, IncomingInvoice, DocumentDraft, AppSetting, Customer
from app.models.stock import IncomingInvoiceLine
from app.schemas.product import ProductUpdate
from app.schemas.quote import QuoteItemCreate
import web_pricing as pricing
import purchase_receipt_cost as receipts


def service(name):
    path = Path(__file__).parent / 'app' / 'services' / (name + '.py')
    if not path.exists():
        return __import__('app.services.' + name, fromlist=[name])
    spec = importlib.util.spec_from_file_location('test_' + name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Prices(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        engine = create_async_engine('sqlite+aiosqlite:///:memory:')
        async with engine.begin() as connection:
            await connection.run_sync(Base.metadata.create_all)
        self.db = async_sessionmaker(engine, expire_on_commit=False)()
        self.addAsyncCleanup(engine.dispose)
        self.addAsyncCleanup(self.db.close)
        self.product = Product(id=1, sku='TEST-1', name='Model A', track_inventory=True, list_price=D('875'), price_currency='USD')
        self.other = Product(id=2, sku='TEST-2', name='Model B', track_inventory=True)
        self.admin = SimpleNamespace(roles=['admin'], id=17)
        self.sales = SimpleNamespace(roles=['sales'], id=18)
        self.db.add_all([self.product, self.other, Customer(id=1, company_name='Example'),
                         AppSetting(key='web_purchase_markup_1', value={'percent':'20.00'}),
                         AppSetting(key='web_minimum_sale_1', value={'usd':'420.00'}),
                         AppSetting(key='web_official_list_1', value={'usd':'800.00'})])
        await self.db.commit()
        app = FastAPI()
        pricing.attach_routes(app)
        self.endpoints = {r.endpoint.__name__:r.endpoint for r in app.routes}

    async def receipt(self, n, pid, *costs):
        date = dt.date(2026, 1, n)
        self.db.add(IncomingInvoice(id=n, supplier='Example', invoice_number=f'X-{n}',
                                    invoice_date=date, amount=D('1'), currency='TRY'))
        self.db.add(DocumentDraft(id=n, incoming_invoice_id=n, client_uid=f'X-{n}', stored_path='S', size_bytes=1,
                            content_type='application/pdf', sha256='0'*64, source_kind='pdf_text', extracted_fields={},
                            flags={}, fields={'lines':[], 'invoice_date':'1999-02-01'}, status='confirmed',
                            confirmed_at=dt.datetime(2026, 2, n)))
        posted = {}
        for i,c in enumerate(costs):
            idx = n * 10 + i
            self.db.add(IncomingInvoiceLine(id=idx, invoice_id=n, line_no=i+1, description='Example', product_id=pid))
            posted[str(idx)] = {'product_id':pid,'cost_usd':c}
        self.db.add(AppSetting(key=receipts.PREFIX + str(n), value={'rates':{'USD':{
            'value':'36.5000','date':date.isoformat(),'source':'invoice'}},'lines':posted}))
        await self.db.commit()

    async def validate(self, amount, role, **line):
        item = QuoteItemCreate(product_code='TEST-1', description='Model A', unit_price_usd=D(amount), **line)
        await pricing.validate_items(self.db, 1, [item], D('50'), D('57'), role)

    async def test_floor_moves_both_ways_roles_discount_and_reversals(self):
        self.assertEqual((await pricing.product_policy(self.db, 1))['minimum_sale_usd'],'420.00')
        await self.receipt(1,1,'400.00')
        for kind in ('retail','dealer'):
            await self.db.merge(AppSetting(key='web_customer_kind_1',value={'kind':kind}))
            await self.db.commit()
            for role in (self.sales,self.admin):
                await self.validate('480.00',role)
                with self.assertRaises(HTTPException):
                    await self.validate('479.99',role)
                await self.validate('0',role,list_price_usd=D('960'),discount_rate=D('50'))
                with self.assertRaises(HTTPException):
                    await self.validate('0',role,list_price_usd=D('960'),discount_rate=D('50.01'))
        await self.receipt(2,1,'300.001')
        await self.receipt(3,2,'511')
        with patch.object(receipts,'confirmed_cost_rows',wraps=receipts.confirmed_cost_rows) as read:
            p=await pricing.product_policy(self.db,1)
        self.assertEqual(read.await_count,1)
        self.assertEqual((p['minimum_sale_usd'],p['invoice_date'],p['rate_source'],p['invoice_usd_rate']),
                         ('360.01','2026-01-02','invoice','36.5000'))
        self.assertEqual(D(p['official_list_usd']),D('875'))
        for n,min_expected in ((2,'480.00'),(1,'420.00')):
            invoice=await self.db.get(IncomingInvoice,n)
            invoice.reversed_at=dt.datetime.now(dt.timezone.utc)
            await self.db.commit()
            self.assertEqual((await pricing.product_policy(self.db,1))['minimum_sale_usd'],min_expected)
        self.assertEqual(self.product.list_price,D('875'))
        self.assertEqual((await self.db.get(AppSetting,'web_official_list_1')).value['usd'],'800.00')

    async def test_ambiguous_free_and_below_minimum_list(self):
        for n,costs in enumerate((('200','300'),('0',),('1000',)),1):
            await self.receipt(n,1,*costs)
            for role in (self.sales,self.admin):
                with self.assertRaises(HTTPException) as exc:
                    await self.validate('1300',role)
                self.assertEqual(exc.exception.status_code,422)
        self.assertEqual(self.product.list_price,D('875'))
        private=await self.endpoints['get_policy'](1,self.db,self.admin)
        self.assertIn('1200.00',private['reason'])
        self.assertFalse(private['ready'])

    async def test_missing_list_and_manual_admin_entry(self):
        await self.receipt(1,2,'100')
        p=await pricing.purchase_policy(self.db,2)
        self.assertIsNone(p['official_list_usd'])
        self.assertIsNone(p['retail']['list_usd'])
        sale=self.endpoints['sale_price']
        with self.assertRaises(HTTPException) as exc:
            await sale(2,1,self.db,self.sales)
        self.assertEqual(exc.exception.status_code,422)
        self.assertIsNone(self.other.list_price)
        set_list=self.endpoints['set_list']
        with self.assertRaises(HTTPException) as exc:
            await set_list(2,pricing.OfficialListUpdate(usd='190'),self.db,self.sales)
        self.assertEqual(exc.exception.status_code,403)
        await set_list(2,pricing.OfficialListUpdate(usd='190'),self.db,self.admin)
        self.assertEqual(self.other.list_price,D('190'))
        self.assertEqual(D((await sale(2,1,self.db,self.sales))['default_usd']), D('190'))
        await service('product_service').update_product(self.db,2,ProductUpdate(list_price=None))
        self.assertIsNone((await pricing.purchase_policy(self.db,2))['official_list_usd'])

    async def test_native_lists_and_explicit_catalog_import(self):
        self.product.list_price, self.product.price_currency=D('26000'),'TRY'
        await self.db.commit()
        await self.receipt(1,1,'300')
        sale=self.endpoints['sale_price']
        response=await sale(1,1,self.db,self.sales,True,D('50'),D('57'))
        self.assertTrue(response['preserve_native_list'])
        self.assertEqual(D(response['default_usd']),D('520'))
        await self.endpoints['set_list'](1,pricing.OfficialListUpdate(usd='592'),self.db,self.admin)
        self.assertEqual((self.product.list_price,self.product.price_currency),(D('26000'),'TRY'))
        apply=service('product_import_service').apply_catalog_import
        common={'_existing_id':1,'sku':'TEST-1','name':'Model A'}
        await apply(self.db,[{'status':'GÜNCELLENECEK','payload':dict(common,brand='A',list_price=None,price_currency='USD')}])
        self.assertEqual((self.product.list_price,self.product.price_currency),(D('26000'),'TRY'))
        await apply(self.db,[{'status':'GÜNCELLENECEK','payload':dict(common,list_price=400,price_currency='EUR')}])
        self.assertEqual((self.product.list_price,self.product.price_currency),(D('400'),'EUR'))
        response=await sale(1,1,self.db,self.sales,True,D('50'),D('57'))
        self.assertEqual(D(response['default_usd']),D('456'))


if __name__ == '__main__':
    unittest.main()