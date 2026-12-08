"""Run offline with the staged API modules. No live requests or application data."""
import asyncio
from datetime import date, datetime, timedelta
from decimal import Decimal
from statistics import median, quantiles
from time import perf_counter
from types import SimpleNamespace

from sqlalchemy import event
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from app.database import Base
from app.models import Product, DocumentDraft, IncomingInvoice, AppSetting, Customer
from app.models.stock import IncomingInvoiceLine
from app.schemas.quote import QuoteItemCreate
from purchase_receipt_cost import PREFIX
import web_pricing


async def measure(other_receipts=200, iterations=40):
    engine = create_async_engine('sqlite+aiosqlite:///:memory:')
    queries = 0
    @event.listens_for(engine.sync_engine, 'before_cursor_execute')
    def count(*args):
        nonlocal queries
        queries += 1

    today = date(2026, 11, 1)
    began = datetime(2026, 11, 1)
    try:
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        async with async_sessionmaker(engine, expire_on_commit=False)() as db:
            db.add_all([Product(id=i, sku=f'T-{i}', name=f'Item {i}', price_currency='USD',
                                list_price=Decimal(875), track_inventory=True) for i in (1,2)])
            db.add(Customer(id=1, company_name='Bench'))
            db.add_all([AppSetting(key='web_purchase_markup_1',value={'percent':'20'}),
                        AppSetting(key='web_minimum_sale_1',value={'usd':'420'})])
            for idx in range(1, other_receipts+2):
                pid = 1 if idx == 1 else 2
                db.add(IncomingInvoice(id=idx,invoice_number=f'T-{idx}',supplier='Bench',invoice_date=today,
                                       currency='USD',amount=Decimal(300)))
                db.add(IncomingInvoiceLine(id=idx,invoice_id=idx,line_no=1,description='Item',product_id=pid))
                db.add(DocumentDraft(id=idx,client_uid=f't-{idx}',stored_path='S',size_bytes=1,content_type='application/pdf',
                                     sha256='0'*64,source_kind='pdf_text',extracted_fields={},flags={},fields={},status='confirmed',
                                     incoming_invoice_id=idx,confirmed_at=began+timedelta(minutes=idx)))
                db.add(AppSetting(key=PREFIX+str(idx),value={'rates':{'USD':{'value':'36','date':str(today),'source':'invoice'}},
                                      'lines':{str(idx):{'product_id':pid,'cost_usd':'300'}}}))
            await db.commit()
            row = QuoteItemCreate(product_code='T-1',description='Example',unit_price_usd=Decimal(360))
            role = SimpleNamespace(roles=['sales'],id=14)
            for line_count in (1,20):
                samples, counts = [], []
                for _ in range(iterations+1):
                    queries = 0
                    start = perf_counter()
                    await web_pricing.validate_items(db,1,[row]*line_count,Decimal(40),Decimal(46),role)
                    samples.append((perf_counter()-start)*1000)
                    counts.append(queries)
                samples=samples[1:]
                print(f'unrelated={other_receipts} lines={line_count} n={iterations} '
                      f'p50={median(samples):.2f}ms p95={quantiles(samples,n=100, method="inclusive")[94]:.2f}ms '
                      f'statements={min(counts[1:])}..{max(counts[1:])}')
    finally:
        await engine.dispose()


if __name__ == '__main__':
    asyncio.run(measure())