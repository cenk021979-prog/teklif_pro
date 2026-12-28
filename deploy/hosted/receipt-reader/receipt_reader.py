"""Receipt post-processing shared by upload, OCR and draft re-read."""
import re
from datetime import date
from fuel_receipt import parse_fuel
from retail_receipt import parse_retail
from receipt_vat import suggest, validate_receipt


def flag(flags, key, message):
    flags[key] = {"level": "uncertain", "reason": message}


def enrich(result, text):
    if "\f" in text.strip():
        return result
    fuel = parse_fuel(text)
    data = fuel if fuel is not None else parse_retail(text)
    if data is None:
        return result
    fields, flags = result.fields, result.flags
    method = data.pop("_method")
    warnings = data.pop("_warnings")
    data.update(document_kind="receipt", discount_total=None, withholding_total=None,
                gross_subtotal=None)
    if not data.get("expense_description") and fuel is None:
        data["expense_description"] = " · ".join(row["description"] for row in data["lines"][:3])[:500] or None
    if m := re.search(r"(?i)\bfi[şs]\s*(?:no|numara)\.?\s*[:#]?\s*(\d{1,24})\b", text):
        data["invoice_number"] = m[1]
    if m := re.search(r"\b(\d{1,2})[./-](\d{1,2})[./-](\d{4})\b", text):
        try:
            data["invoice_date"] = date(int(m[3]), int(m[2]), int(m[1])).isoformat()
        except ValueError:
            data["invoice_date"] = None
            warnings.append("Fiş tarihini kontrol edin.")
    if m := re.search(r"(?<![\d:])([01]\d|2[0-3]):([0-5]\d)\b", text):
        data["invoice_time"] = m[0]
    fields.update(data)
    for name in data:
        if data[name] not in (None, "", []):
            flag(flags, name, "Fişten okundu. Belgeyle karşılaştırın.")
    for row in data["lines"]:
        guess = suggest(row["description"], fields.get("invoice_date"))
        if guess and str(row.get("vat_rate")) != guess["vat_rate"]:
            warnings.append(f'{guess["name"]} için beklenen oran %{guess["vat_rate"]}. Belgeyi kontrol edin.')
    if fuel is not None and not data["lines"] and data["currency"] == "TRY":
        for line in text.splitlines():
            guess = suggest(line, fields.get("invoice_date"))
            if guess and guess["category"] == "benzin":
                warnings.append("Yakıt için %20 önerisi ayrıca doğrulanmalı.")
                break
    note = "Akaryakıt fişi" if fuel is not None else "Gider fişi"
    flag(flags, "lines", " ".join([note + " · " + method + ".", *warnings[:3],
                                  *validate_receipt(fields)[:1]])[:600])
    return result


def install():
    from app.services import document_extract as ex
    if getattr(ex.extract, "_receipts", False):
        return
    original = ex.extract

    def extract(raw, content_type):
        result = original(raw, content_type)
        if content_type != "application/xml" and result.text and (result.page_count or 1) == 1:
            enrich(result, result.text)
        return result
    extract._receipts = True
    ex.extract = extract
    from receipt_rules import install as rules
    rules()
