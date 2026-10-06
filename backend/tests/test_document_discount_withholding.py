"""TP-DOC-DISCOUNT-001: satır/belge iskontosu ve KDV tevkifatı.

Yalnız sentetik UBL-TR XML / metin; gerçek fatura yok.
"""
import sqlite3

import pytest
from alembic import command
from alembic.config import Config

from app.config import get_settings
from app.services import document_extract
from tests.test_document_confirmation import confirm, invoices, product, upload
from tests.test_document_drafts import archive  # noqa: F401  (fixture)
from tests.test_operations_api import client  # noqa: F401  (fixture)

_seq = iter(range(1, 10_000))


def ubl(lines, *, line_ext, tax_excl, vat, tax_incl, payable, allowance=None, withholding=None, vkn='4445556667'):
    n = next(_seq)
    rows = []
    for i, line in enumerate(lines, start=1):
        discount = (f'<cac:AllowanceCharge><cbc:ChargeIndicator>false</cbc:ChargeIndicator>'
                    f'<cbc:Amount currencyID="TRY">{line["discount"]}</cbc:Amount></cac:AllowanceCharge>'
                    if line.get('discount') else '')
        rows.append(
            f'<cac:InvoiceLine><cbc:ID>{i}</cbc:ID><cbc:InvoicedQuantity unitCode="C62">{line["qty"]}</cbc:InvoicedQuantity>'
            f'<cbc:LineExtensionAmount currencyID="TRY">{line["total"]}</cbc:LineExtensionAmount>{discount}'
            f'<cac:TaxTotal><cac:TaxSubtotal><cbc:Percent>{line.get("rate", "20")}</cbc:Percent></cac:TaxSubtotal></cac:TaxTotal>'
            f'<cac:Item><cbc:Name>{line["name"]}</cbc:Name></cac:Item>'
            f'<cac:Price><cbc:PriceAmount currencyID="TRY">{line["price"]}</cbc:PriceAmount></cac:Price></cac:InvoiceLine>')
    withholding_xml = (f'<cac:WithholdingTaxTotal><cbc:TaxAmount currencyID="TRY">{withholding}</cbc:TaxAmount>'
                       f'</cac:WithholdingTaxTotal>' if withholding else '')
    allowance_xml = f'<cbc:AllowanceTotalAmount currencyID="TRY">{allowance}</cbc:AllowanceTotalAmount>' if allowance else ''
    return f'''<?xml version="1.0" encoding="UTF-8"?>
<Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2"
 xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2"
 xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2">
 <cbc:ID>DSC2026{n:09d}</cbc:ID><cbc:UUID>{n:08d}-aaaa-4bbb-8ccc-000000000000</cbc:UUID>
 <cbc:IssueDate>2026-10-01</cbc:IssueDate><cbc:DocumentCurrencyCode>TRY</cbc:DocumentCurrencyCode>
 <cac:AccountingSupplierParty><cac:Party>
  <cac:PartyIdentification><cbc:ID schemeID="VKN">{vkn}</cbc:ID></cac:PartyIdentification>
  <cac:PartyName><cbc:Name>İskonto Tedarik Ltd.</cbc:Name></cac:PartyName>
 </cac:Party></cac:AccountingSupplierParty>
 <cac:TaxTotal><cbc:TaxAmount currencyID="TRY">{vat}</cbc:TaxAmount></cac:TaxTotal>{withholding_xml}
 <cac:LegalMonetaryTotal>
  <cbc:LineExtensionAmount currencyID="TRY">{line_ext}</cbc:LineExtensionAmount>
  <cbc:TaxExclusiveAmount currencyID="TRY">{tax_excl}</cbc:TaxExclusiveAmount>
  <cbc:TaxInclusiveAmount currencyID="TRY">{tax_incl}</cbc:TaxInclusiveAmount>{allowance_xml}
  <cbc:PayableAmount currencyID="TRY">{payable}</cbc:PayableAmount>
 </cac:LegalMonetaryTotal>
 {''.join(rows)}
</Invoice>'''.encode('utf-8')


def match_all(client, draft, product_id):
    fields = dict(draft['fields'])
    fields['lines'] = [dict(line, product_id=product_id) for line in fields['lines']]
    res = client.patch(f"/api/v1/documents/drafts/{draft['id']}", json={'fields': fields})
    assert res.status_code == 200, res.text
    return res.json()


def test_line_discount_is_read_confirmed_and_costed_net(client, archive):
    raw = ubl([{'name': 'Kamera', 'qty': '3', 'price': '60.00', 'discount': '18.00', 'total': '162.00'}],
              line_ext='162.00', tax_excl='162.00', vat='32.40', tax_incl='194.40', payable='194.40')
    draft = upload(client, raw)
    line = draft['fields']['lines'][0]
    assert (line['discount_amount'], line['line_total'], line['unit_price']) == ('18.00', '162.00', '60.00')
    item = product(client)
    body = confirm(client, match_all(client, draft, item['id'])['id'], key='disc-line-key-01')
    assert body.status_code == 200, body.text
    [move] = body.json()['movements']
    assert (move['quantity'], move['unit_cost']) == (3.0, 54.0)  # 162 / 3: iskontolu net maliyet


def test_document_discount_accepted_in_both_conventions(client, archive):
    # (a) belge düzeyi: kalemler 200, belge iskontosu 20, ara toplam 180
    doc_level = ubl([{'name': 'Switch', 'qty': '2', 'price': '100.00', 'total': '200.00'}],
                    line_ext='200.00', tax_excl='180.00', vat='36.00', tax_incl='216.00', payable='216.00',
                    allowance='20.00')
    draft = upload(client, doc_level)
    assert (draft['fields']['discount_total'], draft['fields']['subtotal']) == ('20.00', '180.00')
    assert draft['flags']['discount_total']['level'] == 'uncertain'
    assert confirm(client, draft['id'], key='disc-doc-key-0001').status_code == 200
    # (b) satırlara dağıtılmış: satır iskontosu 20, toplam iskonto bilgi amaçlı 20
    spread = ubl([{'name': 'Switch', 'qty': '2', 'price': '100.00', 'discount': '20.00', 'total': '180.00'}],
                 line_ext='180.00', tax_excl='180.00', vat='36.00', tax_incl='216.00', payable='216.00',
                 allowance='20.00', vkn='4445556668')
    assert confirm(client, upload(client, spread)['id'], key='disc-doc-key-0002').status_code == 200
    stored = {i['invoice_number']: i for i in invoices(client)}
    assert sorted(i['discount_total'] for i in stored.values()) == [20.0, 20.0]


def test_withholding_makes_grand_total_the_payable_amount(client, archive):
    raw = ubl([{'name': 'Güvenlik hizmeti', 'qty': '10', 'price': '100.00', 'total': '1000.00'}],
              line_ext='1000.00', tax_excl='1000.00', vat='200.00', tax_incl='1200.00', payable='1100.00',
              withholding='100.00')
    draft = upload(client, raw)
    f = draft['fields']
    assert (f['grand_total'], f['withholding_total']) == ('1100.00', '100.00')
    assert 'tevkifat' in draft['flags']['withholding_total']['reason'].lower()
    assert confirm(client, draft['id'], key='withhold-key-0101').status_code == 200
    [invoice] = invoices(client)
    assert (invoice['amount'], invoice['withholding_total']) == (1100.0, 100.0)


def test_withholding_cannot_exceed_vat_and_totals_must_still_match(client, archive):
    raw = ubl([{'name': 'Hizmet', 'qty': '1', 'price': '1000.00', 'total': '1000.00'}],
              line_ext='1000.00', tax_excl='1000.00', vat='200.00', tax_incl='1200.00', payable='950.00',
              withholding='250.00')
    draft = upload(client, raw)
    res = confirm(client, draft['id'], key='withhold-key-0102')
    assert res.status_code == 422 and 'tevkifat' in res.json()['detail'].lower()
    fields = dict(draft['fields'], withholding_total='100.00')  # 1000 + 200 − 100 = 1100 ≠ 950
    client.patch(f"/api/v1/documents/drafts/{draft['id']}", json={'fields': fields})
    res = confirm(client, draft['id'], key='withhold-key-0103')
    assert res.status_code == 422 and 'ödenecek' in res.json()['detail']
    assert invoices(client) == []


def test_text_pdf_prefers_payable_and_reads_discount_and_withholding():
    text = '\n'.join([
        'ORNEK HIZMET A.S.', 'VKN: 1234567890', 'Fatura No: ABC2026000000777', 'Fatura Tarihi: 02.10.2026',
        '1 Bakim hizmeti 10 Adet 100,00 TL %20 1.000,00 TL',
        'Mal Hizmet Toplam Tutari 1.000,00 TL', 'Toplam Iskonto 0,00 TL', 'Hesaplanan KDV(%20) 200,00 TL',
        'Hesaplanan KDV Tevkifat (5/10) 100,00 TL', 'Vergiler Dahil Toplam Tutar 1.200,00 TL', 'Odenecek Tutar 1.100,00 TL'])
    result = document_extract.parse_invoice_text(text)
    f = result.fields
    assert (f['vat_total'], f['withholding_total'], f['grand_total']) == ('200.00', '100.00', '1100.00')
    assert 'subtotal' not in result.flags or result.flags['subtotal']['level'] != 'uncertain' \
        or 'tevkifat' not in result.flags['subtotal']['reason']
    assert result.flags['withholding_total']['level'] == 'uncertain'
    discount = document_extract.parse_invoice_text('Toplam Iskonto 20,00 TL\nOdenecek Tutar 100,00 TL').fields
    assert discount['discount_total'] == '20.00'
    # "Tevkifata Tabi İşlem Tutarı" matrahtır, tevkifat tutarı sayılmaz.
    base_only = document_extract.parse_invoice_text('Tevkifata Tabi Islem Tutari 1.000,00 TL\nOdenecek Tutar 1.100,00 TL').fields
    assert base_only['withholding_total'] is None


def test_migration_0021_round_trip_keeps_invoices(tmp_path, monkeypatch):
    database = tmp_path / 'disc.sqlite3'
    monkeypatch.setenv('DATABASE_URL', f'sqlite+aiosqlite:///{database.as_posix()}')
    get_settings.cache_clear()
    try:
        config = Config('alembic.ini')
        command.upgrade(config, '0020_invoice_identity_unique')
        with sqlite3.connect(database) as db:
            db.execute("INSERT INTO incoming_invoices(id, supplier, invoice_number, invoice_date, amount, currency, "
                       "paid, is_active, created_at, updated_at) VALUES (1, 'Eski', 'E-1', '2026-09-01', 500, 'TRY', "
                       "0, 1, '2026-09-01', '2026-09-01')")
            db.commit()
        command.upgrade(config, '0021_invoice_discount_withholding')
        with sqlite3.connect(database) as db:
            assert db.execute('SELECT amount, discount_total, withholding_total FROM incoming_invoices').fetchone() == (
                500, None, None)
            assert 'discount_amount' in [r[1] for r in db.execute('PRAGMA table_info(incoming_invoice_lines)')]
        command.downgrade(config, '0020_invoice_identity_unique')
        with sqlite3.connect(database) as db:
            assert 'withholding_total' not in [r[1] for r in db.execute('PRAGMA table_info(incoming_invoices)')]
            assert db.execute('SELECT amount FROM incoming_invoices').fetchone() == (500,)
    finally:
        get_settings.cache_clear()


# --- TP-G14 (Güneş bağımsız incelemesi) sonrası ---------------------------------

def _with_tax_subtotals(raw, subtotals):
    """Kök TaxTotal'a TaxSubtotal (TaxTypeCode) ekler: [(kod, tutar), ...]."""
    body = ''.join(
        f'<cac:TaxSubtotal><cbc:TaxAmount currencyID="TRY">{amount}</cbc:TaxAmount><cac:TaxCategory><cac:TaxScheme>'
        f'<cbc:TaxTypeCode>{code}</cbc:TaxTypeCode></cac:TaxScheme></cac:TaxCategory></cac:TaxSubtotal>'
        for code, amount in subtotals)
    head, tail = raw.split(b'</cbc:TaxAmount></cac:TaxTotal>', 1)
    return head + b'</cbc:TaxAmount>' + body.encode() + b'</cac:TaxTotal>' + tail


def test_vat_is_read_from_kdv_subtotals_and_other_taxes_are_flagged():
    raw = ubl([{'name': 'Yakıt', 'qty': '1', 'price': '1000.00', 'total': '1000.00'}],
              line_ext='1000.00', tax_excl='1000.00', vat='250.00', tax_incl='1250.00', payable='1250.00')
    result = document_extract.extract_ubl(_with_tax_subtotals(raw, [('0015', '200.00'), ('0071', '50.00')]))
    assert result.fields['vat_total'] == '200.00'  # ÖTV (0071) KDV'ye eklenmez
    assert 'KDV dışı vergi' in result.flags['vat_total']['reason']


def test_second_tax_total_is_not_summed_twice():
    raw = ubl([{'name': 'Kablo', 'qty': '1', 'price': '100.00', 'total': '100.00'}],
              line_ext='100.00', tax_excl='100.00', vat='20.00', tax_incl='120.00', payable='120.00')
    doubled = raw.replace(b'<cac:LegalMonetaryTotal>',
                          b'<cac:TaxTotal><cbc:TaxAmount currencyID="USD">0.50</cbc:TaxAmount></cac:TaxTotal>'
                          b'<cac:LegalMonetaryTotal>')
    result = document_extract.extract_ubl(doubled)
    assert result.fields['vat_total'] == '20.00'
    assert 'birden çok vergi toplamı' in result.flags['vat_total']['reason']


def test_more_turkish_labels_from_review():
    text = 'Fatura Iskontosu 20,00 TL\nTevkif Edilen KDV 100,00 TL\nOdenecek Net Tutar 1.080,00 TL'
    f = document_extract.parse_invoice_text(text).fields
    assert (f['discount_total'], f['withholding_total'], f['grand_total']) == ('20.00', '100.00', '1080.00')



@pytest.mark.parametrize('lines,kw', [
    # Güneş'in tutarlı senaryoları (TP-G14 scenarios): satır iskontosu, belge iskontosu, tevkifat 5/10.
    ([{'name': 'A', 'qty': '2', 'price': '500.00', 'discount': '100.00', 'total': '900.00'}],
     dict(line_ext='900.00', tax_excl='900.00', vat='180.00', tax_incl='1080.00', payable='1080.00')),
    ([{'name': 'B', 'qty': '1', 'price': '1000.00', 'total': '1000.00'}],
     dict(line_ext='1000.00', tax_excl='900.00', vat='180.00', tax_incl='1080.00', payable='1080.00', allowance='100.00')),
    ([{'name': 'C', 'qty': '1', 'price': '1000.00', 'total': '1000.00'}],
     dict(line_ext='1000.00', tax_excl='1000.00', vat='200.00', tax_incl='1200.00', payable='1100.00', withholding='100.00')),
])
def test_independent_review_scenarios_confirm(client, archive, lines, kw):
    draft = upload(client, ubl(lines, **kw))
    res = confirm(client, draft['id'], key=f"g14-scenario-{draft['id']:04d}")
    assert res.status_code == 200, res.text
