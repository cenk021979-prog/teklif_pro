"""Cross-check the hosted receipt, list and selling-floor flow in memory."""
import asyncio
from decimal import Decimal as D
from types import SimpleNamespace
from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import async_sessionmaker
from app.database import Base, create_engine
from app.models import Product, DocumentDraft, AppSetting
from app.schemas.documents import DraftConfirm, DraftReverse
from app.schemas.quote import QuoteItemCreate
from app.services import purchase_service
import invoice_workflow, web_pricing
from purchase_receipt_cost import product_history

async def run():
    invoice_workflow.install()
    invoice_workflow.current_company_tax_id.set('9990000000')
    eng=create_engine('sqlite+aiosqlite:///:memory:')
    async with eng.begin() as db:
        await db.run_sync(Base.metadata.create_all)
    try:
        async with async_sessionmaker(eng,expire_on_commit=False)() as s:
            p=Product(sku='SYNTHETIC-READER',name='Fixture reader',price_currency='USD',list_price=D('875'),track_inventory=True)
            q=Product(sku='SYNTHETIC-NOLIST',name='Fixture unpriced',price_currency='USD',track_inventory=True)
            s.add_all([p,q]); await s.flush()
            for prefix,value in [('web_minimum_sale_',{'usd':'420'}),('web_purchase_markup_',{'percent':'20.00'})]:
                s.add(AppSetting(key=prefix+str(p.id),value=value))
            await s.commit()
            async def receipt(seq,product,currency,net,fx):
                fields={'supplier_name':'Synthetic supplier','supplier_tax_id':'9990000001','buyer_tax_id':'9990000000',
                        'invoice_number':'TEST-00'+str(seq),'invoice_date':f'2026-12-0{seq}',
                        'currency':currency,'invoice_usd_rate':str(fx),'subtotal':str(net),'vat_total':'0',
                        'grand_total':str(net),'expense_category':'malzeme','lines':[{'description':product.name,
                          'product_id':product.id,'unit':'Adet','quantity':'1','unit_price':str(net),
                          'line_total':str(net),'vat_rate':'0'}]}
                draft=DocumentDraft(client_uid='inbound-'+str(seq),stored_path='synthetic',content_type='test/xml',
                    size_bytes=1,sha256='f'*64,source_kind='ubl_xml',extracted_fields=fields,fields=fields,flags={})
                s.add(draft); await s.commit()
                body=DraftConfirm(idempotency_key='synthetic-receipt-'+str(seq))
                await purchase_service.confirm_draft(s,draft.id,body)
                await purchase_service.confirm_draft(s,draft.id,body)
                return draft.id
            async def floor(expected):
                for role in ['admin','sales']:
                    for amount,allowed in [(expected-D('.01'),False),(expected,True)]:
                        item=QuoteItemCreate(product_code=p.sku,description=p.name,unit_price_usd=amount)
                        try: await web_pricing.validate_items(s,0,[item],D(51),None,SimpleNamespace(roles=[role]))
                        except HTTPException as err: assert not allowed and err.status_code==422,(role,expected,err.detail)
                        else: assert allowed,(role,amount)
                await s.refresh(p)
                assert p.list_price==875
            await floor(D(420))
            first=await receipt(1,p,'TRY',20000,50)
            await floor(D(480))
            second=await receipt(2,p,'USD',300,51)
            await floor(D(360))
            await receipt(3,q,'USD',44,52)
            await s.refresh(q)
            assert q.list_price is None
            checked=await web_pricing.product_policy(s,q.id)
            assert checked.get('official_list_usd') is None,checked
            history=await product_history(s,p.id,None,20)
            amounts=[D(str(a['unit_cost_usd'])) for a in history['movements']]
            rates=[D(str(a['invoice_usd_rate'])) for a in history['movements']]
            assert amounts==[300,400] and rates==[51,50]
            await purchase_service.reverse_draft(s,second,DraftReverse(reason='Synthetic reversal'))
            await floor(D(480))
            await purchase_service.reverse_draft(s,first,DraftReverse(reason='Synthetic reversal'))
            await floor(D(420))
            await s.refresh(p)
            assert p.stock_quantity==0
            print('PASS: invoice FX and USD receipt history, idempotent replay, fixed list, no default list, both roles, moving floor 420 -> 480 -> 360 -> 480 -> 420, reversals.')
    finally:
        await eng.dispose()
if __name__=='__main__': asyncio.run(run())
