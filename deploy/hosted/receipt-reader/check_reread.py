"""Run the actual re-read handler against a synthetic draft in SQLite memory."""
import os, asyncio, tempfile
from types import SimpleNamespace
from pathlib import Path
from sqlalchemy.ext.asyncio import create_async_engine,async_sessionmaker

temp=tempfile.TemporaryDirectory()
os.environ.update(GUDE_PRODUCTION="1",GUDE_DATA_ROOT=temp.name)
from check_hosted import ex,ds,AppSetting,SupplierRule,text
import web_library
from app.models.documents import DocumentDraft
from app.schemas.documents import DraftUpdate
from fastapi import FastAPI, HTTPException


async def check():
    web_library.install()
    app=FastAPI()
    web_library.attach_routes(app)
    handler=next(r.endpoint for r in app.routes if r.path.endswith("/reread"))
    engine=create_async_engine("sqlite+aiosqlite:///:memory:")
    async with engine.begin() as db:
        for cls in (DocumentDraft,AppSetting,SupplierRule):
            await db.run_sync(cls.__table__.create)
    async def sample(session,draft_id):
        return b"synthetic","image/jpeg"
    app.state.file_archive_service=SimpleNamespace(document_bytes=sample)
    ex._run_ocr=lambda *_: SimpleNamespace(text=text,page_count=1)
    async with async_sessionmaker(engine,expire_on_commit=False)() as session:
        original=ds.sanitize(dict(currency=None,lines=[dict(description="Z NO",vat_rate="33",line_total="120.00")]),{})
        draft=DocumentDraft(client_uid="sample",stored_path="unused",content_type="image/jpeg",
            size_bytes=1,sha256="0"*64,source_kind="image",fields=original,extracted_fields=original,flags={})
        session.add(draft)
        await session.commit()
        payload=DraftUpdate(fields=dict(original,supplier_name="Manuel giriş"))
        result=await handler(draft.id,payload,session,None)
        fields=result.fields
        assert fields["supplier_name"]=="Manuel giriş" and fields["document_kind"]=="receipt"
        assert len(fields["lines"])==1 and fields["lines"][0]["vat_rate"]=="20"
        assert result.incoming_invoice_id is None and result.status=="draft"
        edited=dict(fields,lines=[dict(fields["lines"][0],description="Elle düzeltildi")])
        again=await handler(draft.id,DraftUpdate(fields=edited),session,None)
        assert again.fields["lines"][0]["description"]=="Elle düzeltildi"
        again.status="confirmed"
        await session.commit()
        try:
            await handler(draft.id,payload,session,None)
        except HTTPException as err:
            assert err.status_code==409
        else:
            raise AssertionError("confirmed reread accepted")
    await engine.dispose()
    print("PASS: re-read, preserve supplier & manual item, reject confirmed, no posting")


if __name__=="__main__":
    asyncio.run(check())
