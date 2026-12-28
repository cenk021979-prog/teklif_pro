"""Fiş KDV denetimi. Sözlük yalnız öneri üretir, kaydı değiştirmez."""
from __future__ import annotations

import re
import unicodedata
from datetime import date, datetime
from decimal import Decimal

_CHANGE = date(2023, 7, 10)
_CURRENT = {0, 1, 10, 20}
_OLD = {0, 1, 8, 18}
_TOL = Decimal("0.02")
# Sol tarafta virgül veya nokta varsa kuruşları oran olarak tüketme.
_LEFT = re.compile(r"(?<![\w.,])([0-9]{1,2})([^\S\r\n]*)%")
_RIGHT = re.compile(r"%([^\S\r\n]*)([0-9]{1,2})(?!\w|[.,]\d)")


def extract_rate(line: str) -> str | None:
    """Açık, tek anlamlı güncel fiş oranını bul. Farklı yüzdeler varsa bırak."""
    candidates = {}
    for match in _LEFT.finditer(line):
        candidates[match.end()-1] = [(len(match[2]), int(match[1]))]
    for match in _RIGHT.finditer(line):
        candidates.setdefault(match.start(), []).append((len(match[1]), int(match[2])))
    rates = set()
    for choices in candidates.values():
        # “20% 1” ve “1 %20” örneklerinde bitişik yazım önceliklidir.
        for space, rate in choices:
            if not space or all(gap for gap, _ in choices):
                rates.add(rate)
    if len(rates) == 1 and rates <= _CURRENT:
        return str(rates.pop())
    return None


def _day(value) -> date | None:
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    if isinstance(value, str):
        for fmt in ("%Y-%m-%d", "%d.%m.%Y", "%d-%m-%Y", "%d/%m/%Y"):
            try:
                return datetime.strptime(value.strip(), fmt).date()
            except ValueError:
                pass
    return None


_RULES = (
    (r"\b(?:motorin|mazot|diesel|dizel)\b", "Motorin", "benzin"),
    (r"\b(?:benzin|kursunsuz 9[58])\b", "Benzin", "benzin"),
    (r"\bcat\s*6a?\b", "Cat6 kablo", "malzeme"),
    (r"\b(?:poe\s*switch|switch\s*poe)\b", "PoE switch", "malzeme"),
)


def suggest(description: str, invoice_date: str | None) -> dict | None:
    """Eşleme fatura tarihine ve satırdaki ürüne dayanır, satıcı adına dayanmaz."""
    day = _day(invoice_date)
    if day is None or day < _CHANGE or not description:
        return None
    ascii_text = unicodedata.normalize("NFKD", description.lower().replace("ı", "i"))
    text = re.sub("[^a-z0-9]+", " ", ascii_text.encode("ascii", "ignore").decode())
    found = [(name, category) for pattern, name, category in _RULES if re.search(pattern, text)]
    if len(found) != 1:
        return None
    name, category = found[0]
    if category == "benzin" and re.search(
        r"\b(?:istasyon\w*|market|katki\w*|filtre\w*|pompa\w*|yag\w*|motoru|depo\w*|enjektor\w*|arac\w*)\b", text
    ):
        return None
    return {"name": name, "category": category, "vat_rate": "20"}


def _number(value) -> Decimal | None:
    """Alanlar API biçiminde, binlik ayracı olmadan gelir."""
    raw = str(value).strip()
    if not re.fullmatch(r"[0-9]{1,13}(?:[.,][0-9]{1,16})?", raw):
        return None
    number = Decimal(raw.replace(",", "."))
    return number if number <= 10**12 else None


def validate_receipt(fields: dict) -> list[str]:
    """Olağan TL fişinin KDV hariç satırlarını, KDV ve brüt tutarla denetle."""
    if fields.get("currency") not in (None, "TRY"):
        return ["Bu kontrol yalnız TL fişleri içindir. Para birimini kontrol edin."]
    if fields.get("withholding_total") is not None and _number(fields["withholding_total"]) != 0:
        return ["Tevkifatlı belgeyi fatura ekranından kontrol edin."]
    errors = []
    net, tax, gross = (_number(fields.get(key)) for key in ("subtotal", "vat_total", "grand_total"))
    for label, amount in (("Ara toplam", net), ("KDV toplamı", tax), ("Genel toplam", gross)):
        if amount is None:
            errors.append(f"{label} eksik veya geçersiz.")
    if gross is not None and not gross:
        errors.append("Genel toplam sıfırdan büyük olmalı.")
    if None not in (net, tax, gross) and abs(net + tax - gross) > _TOL:
        errors.append(f"Ara toplam ({net:.2f}) ile KDV ({tax:.2f}) genel toplamı ({gross:.2f}) vermiyor.")
    lines = fields.get("lines")
    if not isinstance(lines, list) or not lines:
        return errors + ["Fişteki ürün veya hizmet kalemlerini ekleyin."]
    day = _day(fields.get("invoice_date"))
    allowed = _OLD if day and day < _CHANGE else _CURRENT
    values = []
    for index, row in enumerate(lines, 1):
        line = row if isinstance(row, dict) else {}
        base = _number(line.get("line_total"))
        rate = _number(line.get("vat_rate"))
        amount = _number(line.get("vat_amount"))
        if base is None:
            errors.append(f"{index}. kalemin KDV hariç tutarı eksik veya geçersiz.")
        if rate not in allowed:
            errors.append(f"{index}. kalemin KDV oranı eksik veya belge tarihine uygun değil.")
        if base is None or rate not in allowed:
            continue
        expected = base * rate / 100
        if line.get("vat_amount") is not None and (amount is None or abs(amount - expected) > _TOL):
            errors.append(f"{index}. kalemde %{rate} için beklenen KDV {expected:.2f} TL. KDV tutarını kontrol edin.")
        values.append((base, expected, rate))
    if len(values) != len(lines) or None in (net, tax, gross):
        return errors
    tolerance = _TOL + len(lines) * Decimal("0.005")
    bases = sum(v[0] for v in values)
    expected_tax = sum(v[1] for v in values)
    discount = _number(fields.get("discount_total"))
    if abs(bases - net) > tolerance:
        if discount and bases and abs(bases - discount - net) <= tolerance:
            expected_tax = expected_tax * net / bases
        else:
            errors.append(f"Satır toplamı ({bases:.2f}) ara toplamla ({net:.2f}) uyuşmuyor.")
    if abs(expected_tax - tax) > tolerance:
        errors.append(f"Satırlardan hesaplanan KDV ({expected_tax:.2f}) fiş KDV’siyle ({tax:.2f}) uyuşmuyor.")
    elif len({v[2] for v in values}) == 1:
        rate = values[0][2]
        included = gross * rate / (100 + rate)
        if abs(included - tax) > tolerance:
            errors.append(f"Genel toplamın içindeki %{rate} KDV ({included:.2f}) fişle uyuşmuyor.")
    return errors
