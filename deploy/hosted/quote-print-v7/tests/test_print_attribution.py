"""Synthetic API/ORM checks for print attribution in a fresh company database."""
import asyncio
import importlib.util
import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

import httpx
from fastapi import FastAPI
from sqlalchemy import select
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.database import Base, get_session
from app.models import AppSetting, Customer
from app.routers.auth import get_current_user
from app.schemas.quote import QuoteCreate, QuoteItemCreate
from app.services import quote_service as installed
from quote_print_author import attach_routes, stamp_key
from web_pricing import actor


class Attribution(unittest.IsolatedAsyncioTestCase):
    async def test_snapshots_are_transactional_and_independent_of_viewer(self):
        base = Path(__file__).resolve().parent.parent / 'payload/api/backend'
        spec = importlib.util.spec_from_file_location('candidate_quote_service', base / 'app/services/quote_service.py')
        service = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(service)
        eng = create_async_engine('sqlite+aiosqlite:///:memory:')
        try:
            async with eng.begin() as conn:
                await conn.run_sync(Base.metadata.create_all)
            factory = async_sessionmaker(eng, expire_on_commit=False)
            async with factory() as db:
                customer = Customer(company_name='Fixture')
                profile = AppSetting(key='quote_print_contact_v1_91',
                    value={'full_name':'Printed Seller','phone':'555 000 0000','email':'office@example.test'})
                db.add_all([customer, profile])
                await db.commit()
                seller = SimpleNamespace(id=91,full_name='Private Login Name',company_name='Fixture Co',
                    phone=None,email='login@example.test',roles=['sales'])
                other = SimpleNamespace(id=92,full_name='Different Seller',company_name='Fixture Co',
                    phone=None,email='seller2@example.test',roles=['sales'])
                body = QuoteCreate(customer_id=customer.id,title='Synthetic Quote',exchange_rate=50,
                    items=[QuoteItemCreate(description='Synthetic item',quantity=2,unit_price_usd=250,vat_rate=20)])
                token=actor.set(seller)
                try: q=await service.create_quote(db,body)
                finally: actor.reset(token)
                row=await db.get(AppSetting,stamp_key(q.quote_code))
                self.assertEqual(row.value['full_name'],'Printed Seller')
                self.assertEqual(row.value['email'],'office@example.test')
                self.assertEqual(row.updated_by_user_id,91)
                q.status='sent'
                await db.commit()
                token=actor.set(other)
                try: rev=await service.create_revision(db,q.id)
                finally: actor.reset(token)
                self.assertEqual((await db.get(AppSetting,stamp_key(rev.quote_code))).value['full_name'],'Different Seller')
                legacy=await service.create_quote(db,body)
                self.assertIsNone(await db.get(AppSetting,stamp_key(legacy.quote_code)))
                app=FastAPI();attach_routes(app)
                async def sessions(): yield db
                app.dependency_overrides[get_session]=sessions
                app.dependency_overrides[get_current_user]=lambda:other
                async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app),base_url='http://test') as client:
                    resp=await client.get(f'/api/v1/quotes/{q.id}/print-author')
                    self.assertEqual(resp.status_code,200)
                    self.assertEqual(resp.json()['full_name'],'Printed Seller')
                    self.assertEqual(resp.json()['phone'],'555 000 0000')
                    self.assertNotIn('login@example.test',resp.text)
                    legacy_resp=await client.get(f'/api/v1/quotes/{legacy.id}/print-author')
                    self.assertIsNone(legacy_resp.json()['full_name'])
                    other.roles=['service']
                    self.assertEqual((await client.get(f'/api/v1/quotes/{q.id}/print-author')).status_code,403)
        finally:
            await eng.dispose()
if __name__=='__main__':
    unittest.main()
