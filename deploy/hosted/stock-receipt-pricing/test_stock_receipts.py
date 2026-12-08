"""Stock receipt integration checks: real app services, synthetic SQLite, no network."""
import asyncio
from datetime import date
from decimal import Decimal
from types import SimpleNamespace
from unittest import IsolatedAsyncioTestCase, main
from unittest.mock import AsyncMock, patch
from urllib.error import HTTPError

from fastapi import FastAPI, HTTPException
import httpx
from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.database import Base, get_session
from app.models import DocumentDraft, Product, StockMovement, IncomingInvoice, AppSetting
from app.routers.auth import get_current_user
from app.schemas.documents import DraftConfirm, DraftReverse
from app.services import purchase_service
import invoice_workflow as flow
import purchase_invoice_fx as fx
from purchase_receipt_cost import product_history, confirmed_cost_rows

flow.install()


class TestReceipts(IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.engine = create_async_engine('sqlite+aiosqlite:///:memory:')
        async with self.engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        self.s = async_sessionmaker(self.engine, expire_on_commit=False)()
        self.addAsyncCleanup(self.engine.dispose)
        self.addAsyncCleanup(self.s.close)
        flow.current_company_tax_id.set('2222222222')
        self.code = 'SYN-STOCK'
        self.prod = Product(sku=self.code,name='Synthetic item',list_price=Decimal('595'))
        self.s.add(self.prod)
        await self.s.commit()

    async def draft(self, label='A', currency='TRY', usd='45', eur=None):
        fields = {'supplier_name':'Synthetic Supplier','supplier_tax_id':'1111111111','buyer_tax_id':'2222222222',
                  'invoice_number':'SYN-'+label,'invoice_date':'2025-05-10','grand_total':'450','currency':currency,
                  'subtotal':'450','vat_total':'0','discount_total':'50','expense_category':'malzeme',
                  'lines':[{'description':'product','product_id':self.prod.id,'quantity':'2','stock_factor':'2',
                            'unit':'box','unit_price':'200','line_total':'400','vat_rate':0},
                           {'description':'freight','quantity':1,'unit_price':'100','line_total':'100','vat_rate':0}]}
        if usd is not None: fields['invoice_usd_rate'] = usd
        if eur is not None: fields['invoice_eur_rate'] = eur
        draft = DocumentDraft(client_uid='syn-uid-'+label, stored_path='synthetic.pdf',content_type='application/pdf',
                     size_bytes=1,sha256='a'*64,source_kind='pdf',fields=fields,extracted_fields=fields.copy(),flags={})
        self.s.add(draft)
        await self.s.commit()
        return draft

    async def post(self,d, key='samplekey0'):
        return await purchase_service.confirm_draft(self.s,d.id,DraftConfirm(idempotency_key=key))

    async def test_fx_cost_immutable_replay_and_reversal(self):
        a=await self.draft()
        result=await self.post(a)
        row=result['movements'][0]
        self.assertEqual((Decimal(row['unit_cost_usd']),Decimal(row['net_unit_cost']),row['invoice_usd_rate'],row['rate_source']),
                         (Decimal(2),Decimal(90),'45','invoice'))
        self.assertEqual(len((await self.post(a))['movements']),1)
        self.assertEqual(await self.s.scalar(select(func.count(StockMovement.id))),1)
        self.assertEqual(Decimal((await confirmed_cost_rows(self.s,a))[0]['cost_usd']), Decimal(2))
        await purchase_service.reverse_draft(self.s,a.id,DraftReverse(reason='Synthetic correction'))
        a.fields=dict(a.fields,invoice_usd_rate='30')
        await self.s.commit()
        await self.post(a,'samplekey1')
        hist=await product_history(self.s,self.prod.id,None,2)
        original=await product_history(self.s,self.prod.id,hist['next_before_id'],2)
        self.assertEqual([Decimal(r['unit_cost_usd']) for r in hist['movements']+original['movements']],
                         [Decimal(3),Decimal(2),Decimal(2)])
        self.assertEqual({r['invoice_number'] for r in hist['movements']+original['movements']},{'SYN-A'})
        await self.s.refresh(self.prod)
        self.assertEqual((self.prod.stock_quantity,self.prod.list_price),(Decimal(4),Decimal(595)))

    async def test_usd_eur_and_history_access(self):
        a=await self.draft('B','USD','45')
        usd=await self.post(a,'samplekeyusd')
        self.assertEqual(Decimal(usd['movements'][0]['unit_cost_usd']),90)
        b=await self.draft('C','EUR','45',None)
        with patch.object(fx,'_lookup',return_value=('2025-05-09',{'USD':'48','EUR':'54'})):
            eur=await self.post(b,'samplekeyeur')
        line=eur['movements'][0]
        self.assertEqual(Decimal(line['unit_cost_usd']),108)
        self.assertEqual((line['rate_source'],line['eur_rate_date'],line['eur_rate_source']),('invoice','2025-05-09','TCMB'))
        app=FastAPI()
        flow.attach_routes(app)
        role=['sales']
        app.dependency_overrides[get_session]=lambda:self.s
        app.dependency_overrides[get_current_user]=lambda:SimpleNamespace(roles=role)
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app),base_url='http://local') as http:
            url=f'/api/v1/pricing/products/{self.prod.id}/purchases?limit=1'
            self.assertEqual((await http.get(url)).status_code,403)
            role[:]=['accounting']
            res=await http.get(url)
            self.assertEqual(res.status_code,200,res.text)
            self.assertEqual(Decimal(str(res.json()['movements'][0]['unit_cost_usd'])),108)
            self.assertIsInstance(res.json()['next_before_id'],int)

    async def test_rate_failure_leaves_everything_pending(self):
        d=await self.draft('D',usd=None)
        with patch.object(fx,'_lookup',side_effect=OSError('offline')):
            with self.assertRaises(HTTPException) as failure: await self.post(d)
        self.assertEqual(failure.exception.status_code,422)
        await self.s.refresh(d)
        self.assertEqual(d.status,'draft')
        self.assertEqual(await self.s.scalar(select(func.count(StockMovement.id))),0)
        self.assertEqual(await self.s.scalar(select(func.count(IncomingInvoice.id))),0)
        self.assertEqual(await self.s.scalar(select(func.count(AppSetting.key))),0)

    async def test_weekend_bank_holiday_uses_previous_valid_bulletin(self):
        calls=[]
        def pub(day):
            calls.append(day.isoformat())
            if day==date(2025,5,9): raise HTTPError('dummy',404,'not published',{},None)
            return {'USD':'40','EUR':'45'}
        with patch.object(fx,'_published',side_effect=pub):
            rates=await fx.receipt_rates({'invoice_date':'2025-05-10','currency':'TRY'})
        self.assertEqual(calls,['2025-05-09','2025-05-08'])
        self.assertEqual(rates['USD'],{'value':'40','date':'2025-05-08','source':'TCMB'})
        with patch.object(fx,'_published',side_effect=OSError('offline')) as failed:
            with self.assertRaises(ValueError): await fx.receipt_rates({'invoice_date':'2025-05-10','currency':'EUR'})
            self.assertEqual(failed.call_count,1)
        self.assertEqual(flow.cost_preview({'currency':'USD','lines':[{'quantity':2,'line_total':10}]})[0]['cost_usd'],'5')


if __name__=='__main__':
    main()
