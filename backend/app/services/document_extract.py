"""TP-023: fiş/fatura belgesinden düzenlenebilir taslak çıkarımı.

Kurallar:
- Belgedeki metin yalnız VERİDİR; hiçbir koşulda komut olarak yorumlanmaz,
  bir modele/dış servise gönderilmez. Çıkarım yerel ve deterministiktir.
- Bilgi uydurulmaz: bulunamayan alan boş kalır ve ``missing`` işaretlenir;
  tahmine dayanan alan ``uncertain`` işaretlenir. Son karar kullanıcınındır.
- Metinli PDF (pypdf) ile taranmış PDF ayrılır. Taranmış PDF ve fotoğraf için
  yerel OCR motoru yok → tüm alanlar elle girilir (ücretli OCR bağlanmaz).
- e-Fatura/e-Arşiv UBL-TR XML yapısal kaynaktır; değerler doğrudan okunur.
"""
from __future__ import annotations

import io
import re
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from decimal import Decimal, InvalidOperation

MAX_PAGES = 50
MAX_TEXT_CHARS = 200_000
# Sayfa başına bundan az görünür karakter varsa metin katmanı yok sayılır.
MIN_CHARS_PER_PAGE = 40

REQUIRED_FIELDS = ("supplier_name", "invoice_number", "invoice_date", "grand_total")
HEADER_FIELDS = (
    "supplier_name", "supplier_tax_id", "invoice_number", "invoice_date",
    "ettn", "currency", "subtotal", "vat_total", "grand_total",
)


@dataclass
class Extraction:
    source_kind: str  # pdf_text | pdf_scanned | image | ubl_xml
    page_count: int | None
    text: str | None
    fields: dict
    flags: dict = field(default_factory=dict)


def empty_fields() -> dict:
    return {
        "supplier_name": None, "supplier_tax_id": None, "invoice_number": None,
        "invoice_date": None, "ettn": None, "currency": "TRY",
        "subtotal": None, "vat_total": None, "grand_total": None,
        "discount_total": None, "withholding_total": None, "lines": [],
    }


def _flag(flags: dict, name: str, level: str, reason: str) -> None:
    flags[name] = {"level": level, "reason": reason}


def _manual(kind: str, reason: str, page_count: int | None = None, text: str | None = None) -> Extraction:
    flags: dict = {}
    for name in HEADER_FIELDS:
        if name != "currency":
            _flag(flags, name, "missing", reason)
    _flag(flags, "lines", "missing", reason)
    return Extraction(kind, page_count, text, empty_fields(), flags)


# --------------------------------------------------------------------------
# Sayı ve tarih

# Binlik ayırıcı: nokta veya bölünmez/ince boşluk. Düz boşluk ayırıcı sayılmaz
# ("%20 500,00" iki ayrı sayıdır).
_AMOUNT = r"-?\d{1,3}(?:[.\u00a0\u202f]\d{3})+(?:,\d{1,4})?|-?\d+(?:[.,]\d{1,4})?"


def parse_amount(text: str | None) -> Decimal | None:
    """Türkçe (1.234,56) ve İngilizce (1,234.56) yazımı; belirsizse None."""
    if text is None:
        return None
    value = re.sub(r"[^\d,.\-]", "", text.replace(" ", " ").replace(" ", ""))
    if not value or value in {"-", ".", ","}:
        return None
    if "," in value and "." in value:
        if value.rfind(",") > value.rfind("."):
            value = value.replace(".", "").replace(",", ".")
        else:
            value = value.replace(",", "")
    elif "," in value:
        value = value.replace(",", ".") if value.count(",") == 1 else value.replace(",", "")
    elif value.count(".") > 1 or re.fullmatch(r"-?\d{1,3}\.\d{3}", value):
        # 1.234 / 1.234.567 → binlik ayırıcı (para tutarı bağlamı).
        value = value.replace(".", "")
    try:
        return Decimal(value)
    except InvalidOperation:
        return None


_XML_DECIMAL = re.compile(r"[+-]?\d+(?:\.\d+)?")


def parse_xml_amount(text: str | None) -> Decimal | None:
    """UBL sayısı xs:decimal'dir: nokta YALNIZ ondalık ayırıcıdır (1.234 = 1,234).

    Türkçe görüntü yazımı için ``parse_amount`` kullanılır; XML'de ikisi
    karıştırılmaz. xs:decimal olmayan değer (virgül, binlik ayırıcı) tahminle
    okunmaz, None döner.
    """
    if text is None:
        return None
    value = text.strip()
    if not _XML_DECIMAL.fullmatch(value):
        return None
    return Decimal(value)


def _money(value: Decimal | None) -> str | None:
    return None if value is None else str(value.quantize(Decimal("0.01")))


def _unit_price(value: Decimal | None) -> str | None:
    """Birim fiyat en fazla 4 ondalık korunur (en az 2): 1.234 → '1.234'."""
    if value is None:
        return None
    text = f"{value.quantize(Decimal('0.0001')):f}"
    whole, _, frac = text.partition(".")
    return f"{whole}.{frac.rstrip('0').ljust(2, '0')}"


_DATE = re.compile(r"\b(\d{1,2})[./-](\d{1,2})[./-](\d{4})\b")


def _iso_date(day: str, month: str, year: str) -> str | None:
    d, m, y = int(day), int(month), int(year)
    if not (1 <= d <= 31 and 1 <= m <= 12 and 1990 <= y <= 2100):
        return None
    return f"{y:04d}-{m:02d}-{d:02d}"


# --------------------------------------------------------------------------
# PDF

def extract_pdf(raw: bytes) -> Extraction:
    try:
        from pypdf import PdfReader
        from pypdf.errors import PdfReadError
    except ImportError:  # pragma: no cover - kurulum hatası açık söylenir
        return _manual("pdf_scanned", "PDF okuyucu (pypdf) kurulu değil; alanları elle girin")
    try:
        reader = PdfReader(io.BytesIO(raw))
        if reader.is_encrypted and not reader.decrypt(""):
            return _manual("pdf_scanned", "Şifreli PDF okunamadı; alanları elle girin")
        page_count = len(reader.pages)
        pages = []
        for page in list(reader.pages)[:MAX_PAGES]:
            pages.append(page.extract_text() or "")
    except (PdfReadError, ValueError, KeyError, TypeError, OSError):
        return _manual("pdf_scanned", "PDF yapısı okunamadı; alanları elle girin")
    text = "\n\f\n".join(pages)[:MAX_TEXT_CHARS]
    visible = len(re.sub(r"\s", "", text))
    if visible < MIN_CHARS_PER_PAGE * max(1, len(pages)):
        return _manual(
            "pdf_scanned",
            "Taranmış PDF (metin katmanı yok); yerel OCR yok, alanları elle girin",
            page_count,
            text or None,
        )
    result = parse_invoice_text(text)
    result.page_count = page_count
    if page_count > MAX_PAGES:
        _flag(result.flags, "lines", "uncertain", f"Yalnız ilk {MAX_PAGES} sayfa okundu")
    return result


_LABELS = {
    "invoice_number": r"(?:Fatura|Belge|Fi[sş])\s*(?:No|Numaras[ıi])\s*[:：]?\s*([A-Z0-9][A-Z0-9\-/]{2,29})",
    "invoice_date": r"(?:Fatura|Belge|D[üu]zenleme)\s*Tarihi\s*[:：]?\s*(\d{1,2}[./-]\d{1,2}[./-]\d{4})",
    "ettn": r"ETTN\s*[:：]?\s*([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})",
}
_TAX_ID = re.compile(r"(?:VKN|TCKN|Vergi\s*(?:Kimlik\s*)?(?:No|Numaras[ıi]))\s*[:：]?\s*(\d{10,11})\b", re.I)
_GIB_NUMBER = re.compile(r"\b([A-Z0-9]{3}20\d{2}\d{9})\b")
_UUID = re.compile(r"\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b")
_TOTALS = {
    "subtotal": [r"Mal\s*Hizmet\s*Toplam\s*Tutar[ıi]", r"Ara\s*Toplam", r"KDV\s*Hari[çc]\s*Toplam", r"Toplam\s*Tutar\s*\(KDV\s*Hari[çc]\)"],
    "vat_total": [r"Hesaplanan\s*KDV(?:\s*\(\s*%?\s*\d+(?:[.,]\d+)?\s*\))?", r"Toplam\s*KDV", r"KDV\s*Toplam[ıi]?"],
    # Ödenecek tutar önce: tevkifatlı belgede "Vergiler Dahil" tevkifat düşülmemiş tutardır.
    "grand_total": [r"[ÖO]denecek\s*(?:Net\s*)?Tutar", r"Vergiler\s*Dahil\s*Toplam\s*Tutar", r"Genel\s*Toplam", r"KDV\s*Dahil\s*Toplam"],
    # "İskonto Düşülmüş Toplam" bir ara toplamdır, iskonto tutarı değildir; bilerek yok.
    "discount_total": [r"Toplam\s*[İI]skonto", r"[İI]skonto\s*Toplam[ıi]?", r"Fatura\s*[İI]skontosu", r"Toplam\s*[İI]ndirim"],
    # "Tevkifata Tabi İşlem Tutarı" matrahtır; eşleşmez (Tevkifat + boşluk + Tutar gerekir).
    "withholding_total": [r"(?:Hesaplanan\s*)?KDV\s*Tevkifat[ıi]?(?:\s*Tutar[ıi])?(?:\s*\(\s*%?\s*\d+\s*/\s*\d+\s*\))?",
                          r"Tevkifat\s*Tutar[ıi]", r"Tevkif\s*Edilen\s*KDV",
                          r"Al[ıi]c[ıi]\s*Taraf[ıi]ndan\s*Beyan\s*Edilecek\s*KDV"],
}
_CURRENCY = re.compile(r"\b(TRY|TL|USD|EUR)\b|[₺$€]")


def _amount_after(label: str, text: str) -> list[Decimal]:
    found = []
    for match in re.finditer(label + r"\s*[:：]?\s*(" + _AMOUNT + r")\s*(?:TL|TRY|₺|USD|EUR)?", text, re.I):
        amount = parse_amount(match.group(1))
        if amount is not None:
            found.append(amount)
    return found


def parse_invoice_text(text: str) -> Extraction:
    """Metinli PDF'in metninden başlık, toplam ve (aritmetiği tutan) kalemler."""
    fields = empty_fields()
    flags: dict = {}

    for name, pattern in _LABELS.items():
        match = re.search(pattern, text, re.I)
        if match:
            value = match.group(1)
            if name == "invoice_date":
                parts = re.split(r"[./-]", value)
                value = _iso_date(*parts)
            fields[name] = value
    if fields["invoice_number"] is None:
        gib = _GIB_NUMBER.search(text)
        if gib:
            fields["invoice_number"] = gib.group(1)
            _flag(flags, "invoice_number", "uncertain", "Etiketsiz okundu (GİB numara biçimi)")
    if fields["invoice_date"] is None:
        date = _DATE.search(text)
        if date and _iso_date(*date.groups()):
            fields["invoice_date"] = _iso_date(*date.groups())
            _flag(flags, "invoice_date", "uncertain", "Belgedeki ilk tarih alındı")
    if fields["ettn"] is None:
        uid = _UUID.search(text)
        if uid:
            fields["ettn"] = uid.group(0)
            _flag(flags, "ettn", "uncertain", "Etiketsiz UUID")

    tax_ids = list(dict.fromkeys(m.group(1) for m in _TAX_ID.finditer(text)))
    if tax_ids:
        fields["supplier_tax_id"] = tax_ids[0]
        if len(tax_ids) > 1:
            _flag(flags, "supplier_tax_id", "uncertain", "Belgede birden fazla VKN/TCKN var; ilki alındı")

    # Satıcı adı: VKN satırından önceki ilk anlamlı satır (her zaman tahmin).
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    supplier = None
    for index, line in enumerate(lines):
        if _TAX_ID.search(line):
            for candidate in reversed(lines[max(0, index - 4):index]):
                if len(candidate) >= 3 and not re.search(r"\d{5,}|Tel|Fax|@|www\.|Adres|Vergi", candidate, re.I):
                    supplier = candidate[:200]
                    break
            break
    if supplier is None and lines:
        supplier = lines[0][:200]
    fields["supplier_name"] = supplier
    if supplier:
        _flag(flags, "supplier_name", "uncertain", "Satıcı adı konumdan tahmin edildi; kontrol edin")

    currency = _CURRENCY.search(text)
    if currency:
        token = currency.group(0)
        fields["currency"] = {"TL": "TRY", "₺": "TRY", "$": "USD", "€": "EUR"}.get(token, token)

    for name, labels in _TOTALS.items():
        values: list[Decimal] = []
        for label in labels:
            values = _amount_after(label, text)
            if values:
                break
        if not values:
            continue
        if name == "vat_total" and len(values) > 1:
            # Birden çok KDV oranı: satırlar toplanır.
            fields[name] = _money(sum(values, Decimal("0")))
            _flag(flags, name, "uncertain", f"{len(values)} KDV satırı toplandı")
        else:
            fields[name] = _money(values[-1] if name == "grand_total" else values[0])

    subtotal, vat, grand = (parse_amount(fields[k]) for k in ("subtotal", "vat_total", "grand_total"))
    withholding = parse_amount(fields["withholding_total"]) or Decimal(0)
    if subtotal is not None and vat is not None and grand is not None:
        if abs(subtotal + vat - withholding - grand) > Decimal("0.05"):
            for name in ("subtotal", "vat_total", "grand_total"):
                _flag(flags, name, "uncertain", "Ara toplam + KDV − tevkifat ödenecek tutarı tutmuyor")
    for name, label in (("discount_total", "İskonto"), ("withholding_total", "KDV tevkifatı")):
        if fields[name] is not None:
            _flag(flags, name, "uncertain", f"{label} metinden okundu; belgeyle karşılaştırın")

    fields["lines"] = _guess_lines(lines)
    if fields["lines"]:
        line_sum = sum((parse_amount(line["line_total"]) or Decimal(0) for line in fields["lines"]), Decimal(0))
        if subtotal is not None and abs(line_sum - subtotal) <= Decimal("0.05"):
            _flag(flags, "lines", "uncertain", "Kalemler metinden çıkarıldı; toplam tutuyor, açıklamaları kontrol edin")
        else:
            _flag(flags, "lines", "uncertain", "Kalemler metinden çıkarıldı; toplam tutmuyor, eksik/fazla kalem olabilir")
    else:
        _flag(flags, "lines", "missing", "Kalemler otomatik okunamadı; elle ekleyin")

    for name in HEADER_FIELDS:
        if fields.get(name) in (None, "") and name not in flags and name != "currency":
            _flag(flags, name, "missing", "Belgede bulunamadı")
    return Extraction("pdf_text", None, text, fields, flags)


_LINE_NUMBER = re.compile(r"(?<![\w.,])(" + _AMOUNT + r")(?![\w.,])")
_UNITS = r"(?:Adet|ADET|Ad\.?|AD|Kg|KG|kg|Mt|MT|m|Metre|Paket|PK|Kutu|Lt|LT|Takım|Set|Saat)"


def _guess_lines(lines: list[str]) -> list[dict]:
    """Yalnız miktar × birim fiyat ≈ satır tutarı olan satırlar önerilir.

    Aritmetiği tutmayan satır önerilmez (uydurma kalem yok).
    """
    results = []
    for line in lines:
        numbers = [(m.start(), parse_amount(m.group(1))) for m in _LINE_NUMBER.finditer(line)]
        numbers = [(pos, n) for pos, n in numbers if n is not None and n > 0]
        if len(numbers) < 3:
            continue
        candidates = []
        for i in range(len(numbers)):
            for j in range(i + 1, len(numbers)):
                for k in range(j + 1, len(numbers)):
                    qty, price, total = numbers[i][1], numbers[j][1], numbers[k][1]
                    if qty > 10000 or total < price:
                        continue
                    if abs(qty * price - total) > Decimal("0.02") + total * Decimal("0.0005"):
                        continue
                    start = numbers[i][0]
                    description = re.sub(r"^\s*\d{1,3}[.)\s]+", "", line[:start]).strip(" -:|")
                    if len(description) >= 2:
                        candidates.append((k, j, start, description, qty, price, total))
        if not candidates:
            continue
        # Satır tutarı genelde en sağdadır (sıra no × uzunluk = KDV oranı gibi
        # rastlantısal eşleşmeler elenir).
        _, _, start, description, qty, price, total = max(candidates, key=lambda c: (c[0], c[1]))
        unit_match = re.search(_UNITS, line[start:])
        vat_rate = None
        vat_match = re.search(r"%\s*(\d{1,2})\b(?![.,]\d)|(?<![\d.,])\b(\d{1,2})\s*%", line)
        if vat_match:
            vat_rate = vat_match.group(1) or vat_match.group(2)
        results.append({
            "description": description[:300],
            "quantity": f"{qty.normalize():f}",
            "unit": unit_match.group(0) if unit_match else None,
            "unit_price": _money(price),
            "vat_rate": vat_rate,
            "line_total": _money(total),
            "product_id": None,
        })
    return results


# --------------------------------------------------------------------------
# UBL-TR XML (e-Fatura / e-Arşiv)

_NS = {
    "cbc": "urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2",
    "cac": "urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2",
}


def looks_like_xml(raw: bytes) -> bool:
    head = raw[:512].lstrip(b"\xef\xbb\xbf \t\r\n")
    return head.startswith(b"<?xml") or head.startswith(b"<Invoice") or b"<Invoice" in raw[:2048]


def extract_ubl(raw: bytes) -> Extraction:
    # Dış varlık / DTD kabul edilmez (XXE ve "billion laughs" koruması).
    if re.search(rb"<!DOCTYPE|<!ENTITY", raw[:65536], re.I):
        return _manual("ubl_xml", "XML içinde DOCTYPE/ENTITY var; güvenlik için okunmadı, elle girin")
    try:
        root = ET.fromstring(raw)
    except ET.ParseError:
        return _manual("ubl_xml", "XML okunamadı; alanları elle girin")
    if not root.tag.endswith("Invoice"):
        return _manual("ubl_xml", "UBL fatura (Invoice) değil; alanları elle girin")

    def text(path: str, node=root) -> str | None:
        found = node.find(path, _NS)
        return found.text.strip() if found is not None and found.text else None

    fields = empty_fields()
    flags: dict = {}
    supplier = root.find("cac:AccountingSupplierParty/cac:Party", _NS)
    if supplier is not None:
        name = text("cac:PartyName/cbc:Name", supplier)
        if not name:
            first = text("cac:Person/cbc:FirstName", supplier)
            family = text("cac:Person/cbc:FamilyName", supplier)
            name = " ".join(part for part in (first, family) if part) or None
        fields["supplier_name"] = name
        for ident in supplier.findall("cac:PartyIdentification/cbc:ID", _NS):
            if (ident.get("schemeID") or "").upper() in {"VKN", "TCKN"} and ident.text:
                fields["supplier_tax_id"] = ident.text.strip()
                break
    fields["invoice_number"] = text("cbc:ID")
    fields["ettn"] = text("cbc:UUID")
    fields["invoice_date"] = text("cbc:IssueDate")
    fields["currency"] = text("cbc:DocumentCurrencyCode") or "TRY"
    totals = root.find("cac:LegalMonetaryTotal", _NS)
    if totals is not None:
        fields["subtotal"] = _money(parse_xml_amount(text("cbc:TaxExclusiveAmount", totals) or text("cbc:LineExtensionAmount", totals)))
        fields["grand_total"] = _money(parse_xml_amount(text("cbc:PayableAmount", totals) or text("cbc:TaxInclusiveAmount", totals)))
    # KDV = kök TaxTotal içindeki TaxTypeCode 0015 alt toplamları. TaxAmount ÖTV gibi
    # diğer vergileri de içerebilir; birden çok TaxTotal varsa toplanmaz (mükerrer olabilir).
    vat_total, vat_seen, other_tax = Decimal("0"), False, False
    tax_totals = root.findall("cac:TaxTotal", _NS)
    for tax in tax_totals[:1]:
        for sub in tax.findall("cac:TaxSubtotal", _NS):
            code = text("cac:TaxCategory/cac:TaxScheme/cbc:TaxTypeCode", sub)
            amount = parse_xml_amount(text("cbc:TaxAmount", sub))
            if code == "0015" and amount is not None:
                vat_total += amount
                vat_seen = True
            elif code and amount:
                other_tax = True
    if not vat_seen and tax_totals:
        amount = parse_xml_amount(text("cbc:TaxAmount", tax_totals[0]))
        if amount is not None:
            vat_total, vat_seen = amount, True
    fields["vat_total"] = _money(vat_total) if vat_seen else None
    if other_tax:
        _flag(flags, "vat_total", "uncertain", "KDV dışı vergi (ÖTV vb.) var; desteklenmiyor, tutarları belgeye göre düzeltin")
    if len(tax_totals) > 1:
        _flag(flags, "vat_total", "uncertain", "Belgede birden çok vergi toplamı var; ilki alındı, kontrol edin")

    line_charge = False
    for line in root.findall("cac:InvoiceLine", _NS):
        qty_node = line.find("cbc:InvoicedQuantity", _NS)
        # Satır iskontosu: ChargeIndicator=false olan AllowanceCharge tutarları.
        discount = Decimal(0)
        for item in line.findall("cac:AllowanceCharge", _NS):
            if (text("cbc:ChargeIndicator", item) or "").lower() == "false":
                discount += parse_xml_amount(text("cbc:Amount", item)) or Decimal(0)
            else:
                line_charge = True  # satır artırımı: aşağıda işaretlenir
        fields["lines"].append({
            "description": (text("cac:Item/cbc:Name", line) or text("cac:Item/cbc:Description", line) or "")[:300],
            "quantity": qty_node.text.strip() if qty_node is not None and qty_node.text else None,
            "unit": qty_node.get("unitCode") if qty_node is not None else None,
            "unit_price": _unit_price(parse_xml_amount(text("cac:Price/cbc:PriceAmount", line))),
            "vat_rate": text("cac:TaxTotal/cac:TaxSubtotal/cbc:Percent", line),
            "line_total": _money(parse_xml_amount(text("cbc:LineExtensionAmount", line))),
            "product_id": None,
            "discount_amount": _money(discount) if discount else None,
        })
    for name in HEADER_FIELDS:
        if fields.get(name) in (None, "") and name != "currency":
            _flag(flags, name, "missing", "XML'de bulunamadı")
    if not fields["lines"]:
        _flag(flags, "lines", "missing", "XML'de kalem yok")
    # İskonto ve KDV tevkifatı okunur, işaretlenir; onayda tutarlılık denetimi
    # (purchase_service) bunları hesaba katar. Artırım (charge) desteklenmez.
    withholding, withholding_seen = Decimal(0), False
    for item in root.findall("cac:WithholdingTaxTotal", _NS):
        amount = parse_xml_amount(text("cbc:TaxAmount", item))
        if amount is not None:
            withholding += amount
            withholding_seen = True
    if withholding_seen:
        fields["withholding_total"] = _money(withholding)
        _flag(flags, "withholding_total", "uncertain",
              "KDV tevkifatı okundu; ödenecek tutar tevkifat düşülmüş tutardır, kontrol edin")
    if totals is not None:
        allowance = parse_xml_amount(text("cbc:AllowanceTotalAmount", totals))
        if allowance:
            fields["discount_total"] = _money(allowance)
            _flag(flags, "discount_total", "uncertain", "Belge iskontosu okundu; kalem ve ara toplamla kontrol edin")
    charge = parse_xml_amount(text("cbc:ChargeTotalAmount", totals)) if totals is not None else None
    if charge or line_charge:
        _flag(flags, "subtotal", "uncertain", "Artırım (ek ücret) var; desteklenmiyor, tutarları belgeye göre düzeltin")
    return Extraction("ubl_xml", 1, None, fields, flags)


def extract(raw: bytes, content_type: str) -> Extraction:
    if content_type == "application/pdf":
        return extract_pdf(raw)
    if content_type == "application/xml":
        return extract_ubl(raw)
    return _manual("image", "Fotoğraf: yerel OCR motoru yok; alanları belgeye bakarak elle girin")
