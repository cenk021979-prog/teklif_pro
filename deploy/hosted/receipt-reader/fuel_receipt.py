"""Single-sale Turkish pump receipts. Return draft suggestions only."""
from __future__ import annotations

import re
from datetime import date
from decimal import Decimal, ROUND_HALF_UP

_TR = str.maketrans("İĞÜŞÖÇ", "IGUSOC")
_FUEL = re.compile(r"\b(?:MOTORIN|MAZOT|DIZEL|DIESEL|BENZIN|KURSUNSUZ|LPG|OTOGAZ)\b")
_PUMP = re.compile(r"\b(?:POMPA\s*(?:NO|NUMARA)|UTTS|TAB[.]?\s*NO|TABANCA\s*NO)\b")
_QTY_PRICE = re.compile(
    r"(?<![\d.,])(\d{1,7}(?:[,.]\d{1,4})?)\s*(?:LITRE|LTR|LT|L)\.?\s*[X×*]\s*"
    r"(\d{1,6}[,.]\d{2,4})(?![\d.,])"
)
# Require cents. A dropped decimal separator must not turn kuruş into lira.
_MONEY = re.compile(
    r"(?<![\d.,])((?:\d{1,3}(?:\.\d{3})+|\d{1,12}),\d{2}|\d{1,12}\.\d{2})"
    r"(?:\s*(?:TL|TRY|₺))?$"
)
_VAT_LABEL = re.compile(r"^(?:TOP(?:LAM)?[. ]*)?K[. ]*D[. ]*V\b")
_TOTAL_LABEL = re.compile(r"^(?:GENEL\s*)?TOPLAM\b")
_RATE = re.compile(r"%\s*(\d{1,2})(?![\d.,])|(?<![\d.,])\b(\d{1,2})\s*%(?!\s*\d{1,2}(?![\d.,]))")
_DATE = re.compile(r"\b(\d{1,2})[-./](\d{1,2})[-./](\d{4})\b")
_NEGATIVE = re.compile(r"-\s*\*?\s*\d+[.,]\d\d\s*(?:TL|TRY|₺)?$")
_SPECIAL = re.compile(r"\b(?:TEST|IADE|IPTAL|TRANSFER|Z RAPORU|X RAPORU)\b|FATURASI SONRADAN")
_CENT = Decimal("0.01")


def _round(value: Decimal) -> Decimal:
    return value.quantize(_CENT, rounding=ROUND_HALF_UP)


def _amount(row: str) -> Decimal | None:
    match = _MONEY.search(row)
    if not match:
        return None
    raw = match[1]
    amount = Decimal(raw.replace(".", "").replace(",", ".") if "," in raw else raw)
    return amount if amount <= Decimal("1e12") else None


def _rate_candidates(row: str) -> set[int]:
    return {int(m[1] or m[2]) for m in _RATE.finditer(row)}


def parse_fuel(text: str) -> dict | None:
    """Recognise pump context, then reconcile one fuel sale against receipt totals.

    Never use the payment row as a sale or create a stock match. Incomplete
    receipts replace generic guessed lines with a reviewable empty draft.
    """
    rows = [" ".join(r.upper().translate(_TR).split()) for r in (text or "").splitlines() if r.strip()]
    fuel_rows = [r for r in rows if _FUEL.search(r)]
    qty_prices = [m for r in rows for m in _QTY_PRICE.finditer(r)]
    pump = any(_PUMP.search(r) for r in rows)
    if not (fuel_rows and qty_prices or pump and (fuel_rows or qty_prices)):
        return None
    if any(re.search(r"\b(?:ETTN|FATURA NO|E[ -]?(?:FATURA|ARSIV))\b", r) for r in rows):
        return None

    warnings = []
    out = dict(expense_category="benzin", currency="TRY", subtotal=None, vat_total=None,
               grand_total=None, lines=[], _warnings=warnings, _method="Kontrol gerekli")

    def review(reason):
        warnings.append(reason)
        return out

    if any(_SPECIAL.search(r) for r in rows):
        return review("Test, iade, iptal, rapor veya özel işlem olabilir. Gider kaydı oluşturmayın.")
    if any(re.search(r"\b(?:USD|EUR|GBP|DOLAR|EURO)\b|[$€£]", r) for r in rows):
        out["currency"] = None
        return review("Pompa fişinin para birimini kontrol edin.")

    if any(_NEGATIVE.search(r) for r in rows):
        return review("Negatif tutar veya indirim bulundu. Belgeyi kontrol edin.")
    for r in rows:
        if found := _DATE.search(r):
            try:
                day = date(int(found[3]), int(found[2]), int(found[1]))
            except ValueError:
                return review("Fiş tarihi okunamadı. Tarih ve vergi oranını kontrol edin.")
            if day < date(2023, 7, 10):
                return review("Eski tarihli fişin geçerli vergi oranını kontrol edin.")
            break

    taxes = [r for r in rows if _VAT_LABEL.match(r)]
    totals = [r for r in rows if _TOTAL_LABEL.match(r) and not _VAT_LABEL.match(r)]
    products = [r for r in fuel_rows if _amount(r) is not None and not _QTY_PRICE.search(r)]
    if len(totals) != 1 or (gross := _amount(totals[0])) is None or gross <= 0:
        return review("Tek bir geçerli TOPLAM tutarı bulunamadı. Ödeme satırını kontrol edin.")
    out["grand_total"] = f"{gross:.2f}"
    if len(taxes) > 1 or len(products) != 1 or len(qty_prices) != 1:
        return review("Tek yakıt kalemi ve litre × fiyat bilgisi doğrulanamadı. Kalemleri kontrol edin.")
    product = products[0]
    if re.search(r"\b(?:FILTRE|KATKI|POMPA|ISTASYON|YAG|ENJEKTOR)\w*", product):
        return review("Ürünün yakıt olduğundan emin olun.")
    if _amount(product) != gross:
        return review("Yakıt tutarı ile fiş toplamı farklı. Ek ürün, iskonto ve ödeme satırlarını kontrol edin.")
    rates = {rate for row in rows for rate in _rate_candidates(row)}
    if any(r != product and not _VAT_LABEL.match(r) and _amount(r) is not None
           and "%" in r for r in rows):
        return review("Ek ürün veya indirim bulundu. Belgeyi kontrol edin.")
    if len(rates) > 1:
        return review("Birden fazla oran görüldü. KDV oranlarını kalem bazında kontrol edin.")

    qty, price = (Decimal(s.replace(",", ".")) for s in qty_prices[0].groups())
    difference = abs(_round(qty * price) - gross)
    if min(qty, price) <= 0 or difference > Decimal("0.02") + gross * Decimal("0.0005"):
        return review("Litre × fiyat ile fiş toplamı uyuşmuyor. Miktar ve fiyatı kontrol edin.")
    if difference:
        delta = f"{difference:.2f}".replace(".", ",")
        warnings.append(f"Litre × fiyat ile fiş toplamı arasında {delta} TL fark var. Fiş toplamı korundu.")

    tax = _amount(taxes[0]) if taxes else None
    if taxes and tax is None:
        return review("KDV tutarı okunamadı. Kuruş ayırıcısını kontrol edin.")
    if tax is not None:
        if not 0 < tax < gross:
            return review("KDV tutarı geçersiz veya istisna olabilir. Kontrol edin.")
        out["vat_total"] = f"{tax:.2f}"
    # 20% is a corroborated candidate only, never an unconditional station default.
    if rates and rates != {20}:
        return review("Okunan oran beklenen yakıt KDV oranından farklı. Belge tarihini ve oranı kontrol edin.")
    printed = any(_rate_candidates(r) for r in [product, *taxes])
    if not printed and tax is None:
        return review("Yakıt için %20 KDV önerisi var. Oran ve vergi tutarı okunamadı, teyit edin.")
    expected_tax = _round(gross * 20 / 120)
    if tax is None:
        tax = expected_tax
        warnings.append("KDV tutarı yazılı oran ve fiş toplamından hesaplandı. Tutarı kontrol edin.")
    elif abs(tax - expected_tax) > _CENT or abs((gross - tax) * 20 / 100 - tax) > 2 * _CENT:
        return review("KDV tutarı, %20 oranı ve fiş toplamı birbiriyle uyuşmuyor. Kontrol edin.")
    if tax <= 0 or (not printed and _round(gross * 10 / 110) >= tax - _CENT):
        return review("Tutarlar tek bir KDV oranını doğrulamak için yetersiz.")

    net = gross - tax
    label = product[:_MONEY.search(product).start()].rstrip(" *₺")
    name = re.sub(r"(?:%\s*20|\b20\s*%)$", "", label)
    name = name.strip(" :-")[:100]
    if "%" in name or not _FUEL.search(name):
        return review("Yakıt satırında oran ve ürün adını kontrol edin.")
    net_price = (net / qty).quantize(Decimal("0.000001"), rounding=ROUND_HALF_UP)
    if net_price <= 0 or net_price > Decimal("1e12"):
        return review("Birim fiyat doğrulanamadı.")
    out.update(
        subtotal=f"{net:.2f}", vat_total=f"{tax:.2f}",
        _method="Fişte yazılı" if printed else "Tutardan hesaplandı",
        expense_description=f"Akaryakıt · {name} · {qty} LT × {price} TL (KDV dahil)".replace(".", ","),
        lines=[dict(description=name, quantity=str(qty), unit="LT", unit_price=str(net_price),
                    vat_rate="20", vat_amount=f"{tax:.2f}", line_total=f"{net:.2f}", product_id=None)],
    )
    return out
