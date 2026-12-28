"""Türkçe perakende fişleri için yalnızca düzenlenebilir gider önerileri."""
from __future__ import annotations

import re
from decimal import Decimal, ROUND_HALF_UP

_TR = str.maketrans("ÇĞİÖŞÜ", "CGIOSU")
_MONEY = r"(?:\d{1,3}(?:\.\d{3}){1,3},\d{2}|\d{1,12}[.,]\d{2})"
_END = re.compile(r"(?:(?P<star>\*)|(?<![\w.,\-]))\s*₺?\s*(?P<amount>" + _MONEY + r")\s*(?:TL|TRY|₺)?$")
_RATE = re.compile(r"(?:%\s*(\d{1,2})(?![\d.,])|(?<![\w.,])(\d{1,2})\s*%)$")
_QTY = re.compile(r"^(\d{1,6}(?:[.,]\d{1,3})?)\s*(ADET|AD|KG|GR|LT|MT|M)?\s*[X×]\s*\*?(" + _MONEY + r")(?:\s|$)", re.I)
_SKIP = re.compile(
    r"^(?:KDV|MATRAH|ARA\s*TOP|TOP|GENEL TOP|ODEME|ODENEN|ODENECEK|KREDI|K[. ]*KART|KART|"
    r"NAKIT|PARA USTU|BANKA|YEMEK KART|Z NO|EKU|PLU NO|POS|FIS|TARIH|SAAT|ADRES|VKN|MERSIS|"
    r"TEL\b|KASIYER|TAHSILAT|PUAN|INDIRIM|ISKONTO|KUPON|BONUS|BAKIYE|YUVARLAMA)"
)
_CATEGORIES = (
    ("yemek", r"\b(?:LOKANTA|KAFE|CAFE|RESTORAN|RESTAURANT|YEMEK|KEBAP|DONER|PIZZA|CORBA)\w*"),
    ("hirdavat", r"\b(?:HIRDAVAT|NALBUR|VIDA|DUBEL|CIVATA|CIVI|SOMUN|SILIKON)\w*"),
    ("el_aleti", r"\b(?:MATKAP|PENSE|TORNAVIDA|CEKIC)\w*"),
    ("tamir", r"\b(?:TAMIR|ONARIM)\w*"),
    ("servis_ucreti", r"\b(?:SERVIS UCRETI|SERVIS BEDELI|TEKNIK SERVIS)\b"),
    ("malzeme", r"\b(?:KABLO|KONNEKTOR|BUAT|CAT6|ANAHTAR PRIZ)\w*"),
)
_CENT = Decimal("0.01")


def _decimal(value):
    return Decimal(value.replace(".", "").replace(",", ".") if "," in value else value)


def _amount(value):
    return f"{value:.2f}" if value is not None else None


def _category(text):
    return next((key for key, pattern in _CATEGORIES if re.search(pattern, text)), "diger")


def _line(name, gross, rate, qty):
    count, unit = qty if qty else (Decimal(1), "Kalem")
    net = vat = price = None
    if rate is not None:
        vat = (gross * rate / (100 + rate)).quantize(_CENT, ROUND_HALF_UP)
        net = gross - vat
        if count and net / count <= Decimal("1e12"):
            whole, frac = f"{net / count:.8f}".split(".")
            price = whole + "." + frac.rstrip("0").ljust(2, "0")
    return dict(description=name, quantity=f"{count:f}", unit=unit,
                unit_price=price, line_total=_amount(net), vat_amount=_amount(vat),
                vat_rate=str(rate) if rate is not None else None, product_id=None)


def parse_retail(text: str) -> dict | None:
    """Reject non-receipts. Never infer a tax rate from the shop name."""
    rows = [" ".join(s.split()) for s in (text or "").splitlines() if s.strip()]
    norm = [s.upper().translate(_TR) for s in rows]
    body = "\n".join(norm)
    if not re.search(r"\b(?:FIS\s*(?:NO|NUMARA)|SATIS FISI|EKU\s*NO)\b", body):
        return None
    if re.search(r"\b(?:FATURA\w*|E[- ]?ARSIV|ETTN|UTTS|POMPA|MOTORIN|BENZIN|OTOGAZ|LPG|"
                 r"IADE|IPTAL|TEST|BILGI FISI|Z RAPORU|USD|EUR|GBP|DOLAR|EURO)\b|[$€£]", body):
        return None

    totals, taxes, items = set(), set(), []
    warnings = []
    qty = None
    reduction = False
    for raw, row in zip(rows, norm):
        if len(row) > 512:
            qty = None
            continue
        if re.match(r"^(?:ISKONTO|INDIRIM|KUPON|YUVARLAMA)\b", row) or re.search(r"-\s*\*?\d+[.,]\d\d$", row):
            reduction = True
            qty = None
            continue
        q = _QTY.match(row)
        if q:
            qty = (_decimal(q[1]), q[2] or "Adet", _decimal(q[3]))
            raw, row = raw[q.end():].strip(), row[q.end():].strip()
            if not row:
                continue
        current, qty = qty, None
        end = _END.search(row)
        if not end:
            continue
        amount = _decimal(end["amount"])
        label = row[:end.start()].strip(" :=")
        if re.fullmatch(r"(?:GENEL\s*)?TOP(?:LAM)?|ODENECEK(?: TUTAR)?", label):
            totals.add(amount)
            continue
        if re.fullmatch(r"(?:TOP(?:LAM)?\s*)?KDV(?: TUTARI)?", label):
            taxes.add(amount)
            continue
        if totals or taxes or _SKIP.match(label) or not amount:
            continue
        match = _RATE.search(label)
        if not match and not end["star"]:
            continue
        name_len = match.start() if match else len(label)
        name = raw[:name_len].strip(" :=")
        if not re.search("[A-Z]{2}", label[:name_len]) or "%" in name or len(name) > 300:
            continue
        rate = int(match[1] or match[2]) if match else None
        if rate not in (0, 1, 10, 20):
            rate = None
        if current and (not current[0] or abs(current[0] * current[2] - amount) > Decimal("0.02")):
            warnings.append("Miktar ile birim fiyat çarpımı uyuşmuyor. Fişi kontrol edin.")
            current = None
        items.append((name, amount, rate, current[:2] if current else None))

    if not totals:
        return None
    grand = next(iter(totals)) if len(totals) == 1 else None
    tax = next(iter(taxes)) if len(taxes) == 1 else None
    if not grand:
        warnings.append("Fiş toplamı belirsiz. Genel toplamı kontrol edin.")
    if len(taxes) > 1 or (tax is not None and grand is not None and tax >= grand):
        warnings.append("Fişteki KDV toplamını kontrol edin.")
        tax = None
    if reduction or not items or len(items) > 500 or sum(x[1] for x in items) != grand:
        warnings.append("Kalemler fiş toplamıyla doğrulanamadı. İndirim ve eksik satırları kontrol edin.")
        items = []
    lines = [_line(*item) for item in items]
    if any(x["vat_rate"] is None for x in lines):
        warnings.append("KDV oranı eksik veya belirsiz. Net tutarları belgeye göre tamamlayın.")
    elif lines:
        calculated = sum(Decimal(x["vat_amount"]) for x in lines)
        if not taxes:
            tax = calculated
            warnings.append("KDV toplamı kalemlerden hesaplandı. Belgeyle karşılaştırın.")
        elif tax is not None and abs(calculated - tax) > Decimal("0.02"):
            warnings.append("Kalemlerin KDV tutarları fişteki KDV toplamıyla uyuşmuyor.")
    subtotal = grand - tax if grand and tax is not None else None
    return dict(currency="TRY", expense_category=_category(body), lines=lines,
                grand_total=_amount(grand), vat_total=_amount(tax), subtotal=_amount(subtotal),
                discount_total=None, withholding_total=None, _warnings=warnings,
                _method="Perakende fişi · satır bazında KDV kontrolü")
