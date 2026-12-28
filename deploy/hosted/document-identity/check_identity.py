"""Isolated tests for hosted invoice workflow. Run from candidate/backend."""
from types import SimpleNamespace
import asyncio
from sqlalchemy import select
from sqlalchemy.ext.asyncio import create_async_engine,async_sessionmaker
from fastapi import HTTPException
import invoice_workflow as wf, document_reader,local_ocr,receipt_reader
document_reader.install()
local_ocr.install()
wf.install()
receipt_reader.install()
import document_identity as ident
from app.services import document_service as ds, document_extract as ex, purchase_service as ps
from app.models.documents import DocumentDraft
from app.models.accounting import IncomingInvoice
from app.models.stock import IncomingInvoiceLine, StockMovement
from app.models.product import Product
from app.models.corrections import DocumentCorrection,SupplierRule
from app.models.settings import AppSetting
from app.schemas.documents import DraftConfirm,DraftUpdate

FIRM="1111111111"
SELLER="22222222222"
wf.current_company_tax_id.set(FIRM)
SAMPLE=f"""ORNEK LOKANTA
AYSE ORNEK
MERKEZ V.D.:{SELLER}
28-12-2026
FIS NO:0010
YEMEK %10 *110,00
TOPKDV *10,00
TOPLAM *110,00
KREDI KARTI *110,00"""


def parse(text):
    out=ex._from_ocr(text,"image",1)
    receipt_reader.enrich(out,text)
    ident.enrich(out)
    return ds.sanitize(out.fields,out.flags)


def tests():
    for label in ("MERKEZ VD:","MERKEZ V.D. ","MERKEZ VERGİ DAİRESİ ","Vergi Dairesi: MERKEZ\nVKN:","V.D.: MERKEZ "):
        result=ident.extract(label+SELLER)
        assert result["supplier_tax_id"]==SELLER and result["supplier_tax_office"]=="MERKEZ",result
    for label in ("TCKN:","VKN:","VERGİ NO:","VERGİ KİMLİK NO:"):
        assert ident.extract(label+SELLER)["supplier_tax_id"]==SELLER
    assert "supplier_tax_id" not in ident.extract("TEL: 05000000000\nPOS NO: 22222222222")
    assert ident.extract("VKN:1111111111\nVKN:2222222222")["supplier_tax_id"] is None
    parties=ident.extract(f"SATICI: ABC\nA VD: {SELLER}\nALICI: XYZ\nVERGI DAIRESI: MERKEZ\nVKN: {FIRM}")
    assert parties["buyer_name"]=="XYZ" and parties["supplier_tax_id"]==SELLER and parties["buyer_tax_id"]==FIRM
    inline=ident.extract(f"Satıcı: ABC VKN: {SELLER}\nAlıcı: XYZ VKN: {FIRM}")
    assert inline["supplier_name"]=="ABC" and inline["buyer_name"]=="XYZ" and inline["buyer_tax_id"]==FIRM
    xml=f'''<Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2" xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2" xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">
    <cac:AccountingSupplierParty><cac:Party><cac:PartyName><cbc:Name>ABC</cbc:Name></cac:PartyName>
    <cac:PartyIdentification><cbc:ID schemeID="TCKN">{SELLER}</cbc:ID></cac:PartyIdentification>
    <cac:PartyTaxScheme><cac:TaxScheme><cbc:Name>MERKEZ</cbc:Name></cac:TaxScheme></cac:PartyTaxScheme>
    </cac:Party></cac:AccountingSupplierParty>
    <cac:AccountingCustomerParty><cac:Party><cac:PartyName><cbc:Name>XYZ</cbc:Name></cac:PartyName>
    <cac:PartyIdentification><cbc:ID schemeID="VKN">{FIRM}</cbc:ID></cac:PartyIdentification>
    <cac:PartyTaxScheme><cac:TaxScheme><cbc:Name>SAHIL</cbc:Name></cac:TaxScheme></cac:PartyTaxScheme>
    </cac:Party></cac:AccountingCustomerParty></Invoice>'''
    x=ex.extract(xml.encode(),"application/xml").fields
    assert x["buyer_tax_office"]=="SAHIL" and x["supplier_tax_office"]=="MERKEZ" and x["buyer_name"]=="XYZ" and wf.direction(x)=="purchase"
    f=parse(SAMPLE)
    assert f["supplier_person"]=="AYSE ORNEK" and f["supplier_tax_office"]=="MERKEZ"
    d=SimpleNamespace(extracted_text=SAMPLE,content_type="image/jpeg",source_kind="image",extracted_fields=f)
    assert wf.draft_direction(d,f)=="purchase"
    for change in [dict(supplier_tax_id=FIRM),dict(supplier_tax_id=None),dict(buyer_tax_id="3333333333"),dict(document_kind="invoice"),dict(ettn="id")]:
        assert wf.draft_direction(d,dict(f,**change))!="purchase"
    assert wf.draft_direction(d,dict(f,buyer_tax_id=FIRM))=="purchase"
    for text in ("E-FATURA","SATIS FATURASI","ALICI VKN: 12345","FATURA NO: X","ETTN: 1","IADE","ALICI VKN: 3333333333"):
        d.extracted_text=text+"\n"+SAMPLE
        assert wf.draft_direction(d,f)!="purchase",text
    d.source_kind="ubl_xml"
    d.extracted_text=SAMPLE
    assert wf.draft_direction(d,f)!="purchase"
    print("PASS seller/buyer, VD/VKN/TCKN, UBL, invoice, exclusions")


async def confirm_copy(f,text,raw=None):
    engine=create_async_engine("sqlite+aiosqlite:///:memory:")
    async with engine.begin() as db:
        for model in (DocumentDraft,IncomingInvoice,IncomingInvoiceLine,StockMovement,Product,SupplierRule,DocumentCorrection,AppSetting):
            await db.run_sync(model.__table__.create)
    async with async_sessionmaker(engine,expire_on_commit=False)() as session:
        draft=DocumentDraft(status="draft",fields=f,extracted_fields=raw or f,extracted_text=text,flags={},
                            source_kind="image",stored_path="fixture",client_uid="fixture",content_type="image/jpeg",size_bytes=10,sha256="0"*64)
        session.add(draft)
        await session.commit()
        before=DraftUpdate(fields={k:v for k,v in f.items() if k not in ident.NEW_FIELDS})
        doc=await ds.update_draft(session,draft.id,before)
        assert doc.fields["supplier_tax_office"]==f["supplier_tax_office"]
        request=DraftConfirm(idempotency_key="test-key-12345")
        for changed in [dict(f,buyer_tax_id="3333333333"),dict(f,document_kind="invoice"),dict(f,vat_total="90000.00")]:
            draft.fields=changed
            await session.flush()
            try:
                await ps.confirm_draft(session,draft.id,request)
            except HTTPException as e:
                assert e.status_code==422
            else:
                raise AssertionError("invalid document posted")
        draft.fields=f
        await session.commit()
        await session.refresh(draft)
        for _ in range(2):
            await ps.confirm_draft(session,draft.id,request)
        invoices=(await session.scalars(select(IncomingInvoice))).all()
        from decimal import Decimal
        assert len(invoices)==1 and Decimal(str(invoices[0].amount))==Decimal(f["grand_total"]), (len(invoices),invoices[0].amount)
        assert invoices[0].is_active and invoices[0].reversed_at is None and invoices[0].source_draft_id==draft.id
        assert not (await session.scalars(select(StockMovement))).all()
        suggested,_=await ident.fill_approved(session,dict(f,supplier_person=None,supplier_tax_office=None),{})
        assert suggested["supplier_tax_office"]==f["supplier_tax_office"]
        other,_=await ident.fill_approved(session,dict(f,supplier_tax_id="5555555555",supplier_tax_office=None),{})
        assert not other["supplier_tax_office"]
        specified,_=await ident.fill_approved(session,dict(f,supplier_tax_office="YENI"),{})
        assert specified["supplier_tax_office"]=="YENI"
    await engine.dispose()
    print("PASS memory only: update, reject, confirm, retry, no stock, exact seller suggestions")


if __name__=="__main__":
    tests()
    asyncio.run(confirm_copy(parse(SAMPLE),SAMPLE))
