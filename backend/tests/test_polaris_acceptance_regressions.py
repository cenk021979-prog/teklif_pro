"""Polaris kabul regresyonları (TP-DEV-005-FIX01); yalnız sentetik girdi/geçici DB.

İlk üç test bağımsız inceleme dosyasından (test_polaris_acceptance_regressions.py)
aynen alınmıştır; sonrakiler düzeltmelerin sınırlarını ve statik bulguları sınar.
"""
import asyncio
import base64
from datetime import date
from decimal import Decimal

import pytest
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.database import Base
from app.models.accounting import IncomingInvoice
from app.schemas.documents import DocumentUpload, DraftConfirm
from app.services import document_extract, document_service, purchase_service
from tests.test_document_confirmation import confirm, upload
from tests.test_document_drafts import UBL, archive  # noqa: F401
from tests.test_operations_api import client  # noqa: F401


def test_ubl_dot_is_decimal_and_price_precision_is_preserved():
    raw = UBL.replace(b'>60.00<', b'>1.234<')
    fields = document_extract.extract_ubl(raw).fields
    assert Decimal(fields['lines'][0]['unit_price']) == Decimal('1.234')


def test_confirm_rejects_inconsistent_totals(client, archive):
    draft = upload(client, UBL)
    fields = dict(draft['fields'], grand_total='1.00')
    updated = client.patch(f"/api/v1/documents/drafts/{draft['id']}", json={'fields': fields})
    assert updated.status_code == 200
    response = confirm(client, draft['id'], key='polaris-total-key-0001')
    assert response.status_code == 422, response.text


def test_stale_discard_cannot_overwrite_confirmed_state(tmp_path, archive, monkeypatch):
    async def run():
        engine = create_async_engine(f'sqlite+aiosqlite:///{(tmp_path / "race.db").as_posix()}')
        sessions = async_sessionmaker(engine, expire_on_commit=False)
        async with engine.begin() as con:
            await con.run_sync(Base.metadata.create_all)
        async with sessions() as initial:
            draft = await document_service.upload(initial, DocumentUpload(
                client_uid='polaris-race-document', file_name='synthetic.xml',
                data_base64=base64.b64encode(UBL).decode()))
            tid = draft.id
        original = document_service.get_draft
        async with sessions() as stale, sessions() as approving:
            async def interrupted_read(session, draft_id):
                item = await original(session, draft_id)
                # A read draft; B confirms and commits before A writes.
                await purchase_service.confirm_draft(approving, draft_id,
                    DraftConfirm(idempotency_key='polaris-race-key-0001'))
                return item
            monkeypatch.setattr(document_service, 'get_draft', interrupted_read)
            try:
                result = await document_service.discard_draft(stale, tid)
            except Exception as exc:
                assert getattr(exc, 'status_code', None) == 409
                await stale.rollback()
            else:
                assert result.status == 'confirmed', 'Confirmed ledger was left behind a discarded draft'
        await engine.dispose()
    asyncio.run(run())


# --- FIX01 ek hedef testleri -------------------------------------------------

def test_xml_numbers_are_xsd_decimal_not_turkish_display():
    assert document_extract.parse_xml_amount('1.234') == Decimal('1.234')
    assert document_extract.parse_xml_amount(' 1234.50 ') == Decimal('1234.50')
    assert document_extract.parse_xml_amount('1,234') is None  # xs:decimal değil; tahmin yok
    assert document_extract.parse_xml_amount('1.234,56') is None
    assert document_extract.parse_amount('1.234') == Decimal('1234')  # görüntü yazımı değişmedi


def test_unit_price_keeps_up_to_four_decimals_with_two_minimum():
    price = document_extract._unit_price
    assert [price(Decimal(v)) for v in ('60', '1.234', '1.23456', '0.5')] == ['60.00', '1.234', '1.2346', '0.50']


def test_totals_tolerance_is_narrow_and_explicit(client, archive):
    draft = upload(client, UBL)
    path = f"/api/v1/documents/drafts/{draft['id']}"
    too_far = client.patch(path, json={'fields': dict(draft['fields'], grand_total='216.05')})
    assert too_far.status_code == 200
    assert confirm(client, draft['id'], key='tol-key-0000001').status_code == 422
    within = client.patch(path, json={'fields': dict(draft['fields'], grand_total='216.02')})
    assert within.status_code == 200
    assert confirm(client, draft['id'], key='tol-key-0000002').status_code == 200


def test_line_total_and_vat_inconsistency_is_rejected_with_correction_hint(client, archive):
    draft = upload(client, UBL)
    path = f"/api/v1/documents/drafts/{draft['id']}"
    bad_line = dict(draft['fields'], lines=[dict(draft['fields']['lines'][0], quantity='4')])
    client.patch(path, json={'fields': bad_line})
    res = confirm(client, draft['id'], key='line-key-0000001')
    assert res.status_code == 422 and '1. kalemde' in res.json()['detail']
    bad_vat = dict(draft['fields'], vat_total='20.00', grand_total='200.00')
    client.patch(path, json={'fields': bad_vat})
    res = confirm(client, draft['id'], key='line-key-0000002')
    assert res.status_code == 422 and 'KDV' in res.json()['detail']


def test_withholding_document_is_read_flagged_and_recorded_as_payable(client, archive):
    # FIX01 ara koruması ("tevkifatlı belgeyi reddet") TP-DOC-DISCOUNT-001 ile desteğe çevrildi:
    # tevkifat okunur, işaretlenir; onayda ödenecek tutar = ara toplam + KDV − tevkifat denetlenir.
    raw = UBL.replace(
        b'<cac:LegalMonetaryTotal>',
        b'<cac:WithholdingTaxTotal><cbc:TaxAmount currencyID="TRY">18.00</cbc:TaxAmount></cac:WithholdingTaxTotal>'
        b'<cac:LegalMonetaryTotal>').replace(b'>216.00</cbc:PayableAmount>', b'>198.00</cbc:PayableAmount>')
    draft = upload(client, raw)
    assert draft['fields']['withholding_total'] == '18.00' and draft['fields']['grand_total'] == '198.00'
    assert draft['flags']['withholding_total']['level'] == 'uncertain'
    res = confirm(client, draft['id'], key='withhold-key-0001')
    assert res.status_code == 200, res.text
    assert client.get(f"/api/v1/documents/drafts/{draft['id']}").json()['status'] == 'confirmed'


def test_discard_and_patch_work_on_open_drafts_but_not_confirmed(client, archive):
    other = upload(client, UBL)
    assert client.patch(f"/api/v1/documents/drafts/{other['id']}", json={'fields': other['fields']}).status_code == 200
    assert client.post(f"/api/v1/documents/drafts/{other['id']}/discard").status_code == 200
    draft = upload(client, UBL.replace(b'GIB2026000000042', b'GIB2026000000099').replace(
        b'11111111-2222', b'11111111-9999'))
    assert confirm(client, draft['id'], key='disc-key-0000001').status_code == 200
    assert client.patch(f"/api/v1/documents/drafts/{draft['id']}", json={'fields': draft['fields']}).status_code == 409
    assert client.post(f"/api/v1/documents/drafts/{draft['id']}/discard").status_code == 409
    assert client.get(f"/api/v1/documents/drafts/{draft['id']}").json()['status'] == 'confirmed'


def test_service_price_contract_net_unit_rounds_to_4dp_before_tl_math():
    """1.1126 USD, %9 iskonto, kur 40, 100 adet, işçilik 2500, KDV %20 → 7900 (Flutter ile aynı)."""
    from app.services.operations_service import money
    from app.services.service_pricing import price_service_v2
    net = money(Decimal('1.1126') * (Decimal(100) - Decimal(9)) / Decimal(100))
    assert net == Decimal('1.0125')
    priced = price_service_v2(lines=[(Decimal(100), net * Decimal(40))], labor_base_try=Decimal(2500),
                              service_discount_rate=Decimal(0), material_discount_rate=Decimal(0),
                              vat_rate=Decimal(20))
    assert (priced.line_units_tl, priced.material_tl, priced.vat_tl, priced.grand_total_tl) == ((41,), 4100, 1320, 7900)


def _invoice(**values):
    base = dict(supplier='A', invoice_number='N-1', invoice_date=date(2026, 10, 1), amount=Decimal('1'), currency='TRY')
    return IncomingInvoice(**{**base, **values})


@pytest.mark.parametrize('first, second', [
    (dict(ettn='e-1'), dict(supplier='B', invoice_number='N-2', ettn='e-1')),
    (dict(supplier_tax_id='1112223334'), dict(supplier='B', supplier_tax_id='1112223334')),
])
def test_db_blocks_same_ettn_or_taxid_number_even_with_other_supplier_name(tmp_path, first, second):
    async def run():
        engine = create_async_engine(f'sqlite+aiosqlite:///{(tmp_path / "ident.db").as_posix()}')
        sessions = async_sessionmaker(engine, expire_on_commit=False)
        async with engine.begin() as con:
            await con.run_sync(Base.metadata.create_all)
        async with sessions() as one, sessions() as two:
            one.add(_invoice(**first))
            await one.commit()
            two.add(_invoice(**second))
            with pytest.raises(IntegrityError):
                await two.commit()
            await two.rollback()
            # Ters kayıtla kapanan fatura kimliği tekrar kullanabilir.
            await one.execute(IncomingInvoice.__table__.update().values(reversed_at=date(2026, 10, 2)))
            await one.commit()
            two.add(_invoice(**second))
            await two.commit()
        await engine.dispose()
    asyncio.run(run())
