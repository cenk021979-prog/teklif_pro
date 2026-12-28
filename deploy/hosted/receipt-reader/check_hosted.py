"""Offline checks in staged backend. No customer data or external connections."""
import asyncio
from types import SimpleNamespace
from sqlalchemy.ext.asyncio import create_async_engine, async_sessionmaker
from sqlalchemy import select
import document_reader, local_ocr, invoice_workflow, receipt_reader
document_reader.install()
local_ocr.install()
invoice_workflow.install()
receipt_reader.install()

from app.services import document_extract as ex, document_service as ds, purchase_service as ps
from app.services import correction_service as cs
from app.models.corrections import SupplierRule, DocumentCorrection
from app.models.settings import AppSetting
from receipt_vat import validate_receipt
from receipt_rotation import _score

text = """DENEME AKARYAKIT
15-12-2026 10:35
FIS NO:0010
UTTS POMPA NO:03
2,00 LT X 60,00
MOTORIN %20 *120,00
KDV *20,00
TOPLAM *120,00
K.KARTI *120,00"""


def sample():
    out=receipt_reader.enrich(ex.parse_invoice_text(text),text)
    fields=ds.sanitize(out.fields,out.flags)
    assert len(fields["lines"])==1 and not validate_receipt(fields)
    assert fields["invoice_number"]=="0010" and fields["invoice_date"]=="2026-12-15"
    assert fields["document_kind"]=="receipt"
    ps._check_consistency(ds.DraftFields.model_validate(fields))
    fields.update(supplier_tax_id="1111111111",supplier_name="Test",expense_category="hirdavat")
    fields["lines"][0]["description"]="Deneme ürünü"
    return fields


async def check():
    assert _score(text)>=11
    for rate in ("20","18","8","1"):
        lines=ex._guess_lines(["Test 1 120,00 120,00 333,33 %"+rate])
        assert lines[0]["vat_rate"]==rate,lines
    old=ex.parse_invoice_text("E-FATURA NO: 000001\nTOPLAM 120,00")
    before=dict(old.fields)
    assert receipt_reader.enrich(old,old.text).fields==before
    f=sample()
    engine=create_async_engine("sqlite+aiosqlite:///:memory:")
    async with engine.begin() as db:
        for cls in (SupplierRule,DocumentCorrection,AppSetting):
            await db.run_sync(cls.__table__.create)
    async with async_sessionmaker(engine,expire_on_commit=False)() as session:
        draft=SimpleNamespace(id=7,extracted_fields=f)
        await cs.learn_from_confirmation(session,draft,f,1)
        await session.flush()
        rule=await session.scalar(select(SupplierRule).where(SupplierRule.kind=="receipt_vat"))
        assert rule and rule.is_enabled
        fresh=dict(f,expense_category="diger",lines=[dict(f["lines"][0],vat_rate=None)])
        fields,flags=await cs.apply_suggestions(session,fresh,{})
        assert fields["expense_category"]=="hirdavat" and "%20" in flags["lines"]["reason"]
        assert fields["lines"][0]["product_id"] is None and fields["lines"][0]["vat_rate"] is None
        assert fresh["expense_category"]=="diger"
        other=dict(fresh,supplier_tax_id="2222222222")
        assert (await cs.apply_suggestions(session,other,{}))[0]["expense_category"]=="diger"
        rule.is_enabled=False
        assert (await cs.apply_suggestions(session,fresh,{}))[0]["expense_category"]=="diger"
        await session.rollback()
        assert await session.scalar(select(SupplierRule)) is None
    await engine.dispose()
    print("PASS: receipt, legacy VAT, invoice, confirmation, supplier isolation, disable, rollback")


if __name__=="__main__":
    asyncio.run(check())
