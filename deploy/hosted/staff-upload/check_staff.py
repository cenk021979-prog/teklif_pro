"""Run against a staged backend. No customer database or cloud storage."""
import asyncio,base64,tempfile
from pathlib import Path
from types import SimpleNamespace
from fastapi import FastAPI,Depends
import httpx
from sqlalchemy import select
from sqlalchemy.ext.asyncio import create_async_engine,async_sessionmaker
import document_reader,local_ocr,invoice_workflow,receipt_reader
document_reader.install()
local_ocr.install()
invoice_workflow.install()
receipt_reader.install()
from app.models.documents import DocumentDraft
from app.models.settings import AppSetting
from app.models.corrections import SupplierRule
from app.core.permissions import module_guard
from app.routers.auth import get_current_user
from app.routers.documents import router
from app.database import get_session
from app.services import document_service,document_extract
from staff_upload import PATH,attach

SAMPLE="""TEST MARKET
FIS NO:012
PENSE %20 *120,00
TOPKDV *20,00
TOPLAM *120,00
K.KARTI *120,00""".replace("TEST MARKET","NALBUR MARKET")


async def test(path):
    engine=create_async_engine("sqlite+aiosqlite:///:memory:")
    async with engine.begin() as db:
        for cls in (DocumentDraft,AppSetting,SupplierRule):
            await db.run_sync(cls.__table__.create)
    factory=async_sessionmaker(engine,expire_on_commit=False)
    async def use_test_db():
        async with factory() as session:
            yield session
    app=FastAPI()
    attach(app)
    app.include_router(router,prefix="/api/v1",dependencies=[Depends(module_guard)])
    app.dependency_overrides[get_session]=use_test_db
    document_service.document_root=lambda:path
    document_extract._run_ocr=lambda *_:SimpleNamespace(text=SAMPLE,page_count=1)
    data=base64.b64encode(b"\xff\xd8\xffsample").decode()
    body=dict(data_base64=data,client_uid="demo-12345",file_name="sample.jpg",
              note="Depo malzemesi",department="service")
    drafts="/api/v1/documents/drafts"
    user=SimpleNamespace(roles=["service"],id=17,full_name="Test Kullanıcı")
    async with httpx.AsyncClient(transport=httpx.ASGITransport(app=app),base_url="http://test") as client:
        assert (await client.post(PATH,json=body)).status_code==401
        app.dependency_overrides[get_current_user]=lambda:user
        first=await client.post(PATH,json=body)
        assert first.status_code==201 and first.json()=={"received":True},first.text[:200]
        assert (await client.post(PATH,json=body)).json()=={"received":True}
        assert (await client.get(PATH)).status_code==405
        assert (await client.post(PATH,json=dict(body,department="sales"))).status_code==403
        assert (await client.post(PATH,json=dict(body,uploaded_by_user_id=2))).status_code==422
        assert (await client.post(PATH,json=dict(body,data_base64="QUJDRA=="))).status_code==415
        for role in ("service","sales"):
            user.roles=[role]
            for method,p in [("GET",""),("GET","/1"),("GET","/1/content"),("POST","/1/confirm"),
                             ("PATCH","/1"),("POST","/1/reverse"),("POST","/1/discard")]:
                assert (await client.request(method,drafts+p)).status_code==403,(role,p)
        user.id=21
        again=await client.post(PATH,json=dict(body,department="sales"))
        assert again.status_code==409 and "taslak #" not in again.text
        xml=b'<?xml version="1.0"?><Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"></Invoice>'
        sales=dict(body,department="sales",client_uid="test-sales",note="",file_name="belge.xml",
                   data_base64=base64.b64encode(xml).decode())
        r=await client.post(PATH,json=sales)
        assert r.status_code==201,r.text[:120]
        user.roles=[]
        assert (await client.post(PATH,json=sales)).status_code==403
        user.roles=["accounting"]
        listed=await client.get(drafts)
        assert listed.status_code==200 and len(listed.json())==2,listed.text[:140]
        async with factory() as db:
            rows=(await db.scalars(select(DocumentDraft).order_by(DocumentDraft.id))).all()
            assert len(rows)==2
            assert [x.uploaded_by_user_id for x in rows]==[17,21]
            assert all(x.status=="draft" and not x.incoming_invoice_id for x in rows)
            assert all((path/x.stored_path).exists() for x in rows)
            assert "Depo malzemesi" in rows[0].fields["expense_description"]
            assert "Satış" in rows[1].fields["expense_description"]
            assert rows[0].fields["document_kind"]=="receipt" and rows[0].fields["vat_total"]=="20.00"
            assert all(x.get("product_id") is None for d in rows for x in d.fields["lines"])
    await engine.dispose()
    print("PASS: service photo, sales XML, restricted response, notes, draft, retry, duplicate, permissions, accounting")


if __name__=="__main__":
    with tempfile.TemporaryDirectory() as directory:
        asyncio.run(test(Path(directory)))
