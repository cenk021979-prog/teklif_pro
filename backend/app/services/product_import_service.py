from __future__ import annotations

import io
import json
import re
import xml.etree.ElementTree as ET
import zipfile
from decimal import Decimal
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.product import Product

# Turkish character mapping for case-insensitive matching
_TR_MAP = {
    "İ": "i",
    "I": "ı",
    "Ş": "ş",
    "Ğ": "ğ",
    "Ü": "ü",
    "Ö": "ö",
    "Ç": "ç",
}


def tr_lower(text: str | None) -> str:
    """Safely converts text to Turkish lowercase."""
    if not text:
        return ""
    res = str(text).strip()
    for upper, lower in _TR_MAP.items():
        res = res.replace(upper, lower)
    return res.lower()


def col_letters_to_index(letters: str) -> int:
    """Converts Excel column letters (e.g. 'A', 'Z', 'AA') to a 0-based column index."""
    idx = 0
    for char in letters.upper():
        if "A" <= char <= "Z":
            idx = idx * 26 + (ord(char) - ord("A") + 1)
    return max(0, idx - 1)


def float_tr(text: Any, default: float | None = None) -> float | None:
    """Parses Turkish and international formatted floating point numbers."""
    if text is None:
        return default
    s = str(text).strip().replace(" ", "").replace("₺", "").replace("$", "").replace("€", "")
    if not s:
        return default
    try:
        if "," in s and "." in s:
            # e.g. 1.250,50 -> 1250.50
            s = s.replace(".", "").replace(",", ".")
        elif "," in s:
            # e.g. 1250,50 -> 1250.50
            s = s.replace(",", ".")
        val = float(s)
        return val
    except Exception:
        return default


def read_xlsx_rows_from_bytes(content: bytes) -> list[list[str]]:
    """Dependency-free reader for Excel OpenXML (.xlsx) sheets using standard library."""
    with zipfile.ZipFile(io.BytesIO(content), "r") as z:
        shared: list[str] = []
        if "xl/sharedStrings.xml" in z.namelist():
            root = ET.fromstring(z.read("xl/sharedStrings.xml"))
            ns = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}
            si_nodes = root.findall("m:si", ns)
            if not si_nodes:
                si_nodes = root.findall(".//si")
            for si in si_nodes:
                t_nodes = si.findall(".//m:t", ns)
                if not t_nodes:
                    t_nodes = si.findall(".//t")
                texts = [t.text or "" for t in t_nodes]
                shared.append("".join(texts))

        wb_bytes = z.read("xl/workbook.xml")
        wb = ET.fromstring(wb_bytes)
        ns = {
            "m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main",
            "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
        }
        first_sheet = wb.find("m:sheets/m:sheet", ns)
        if first_sheet is None:
            first_sheet = wb.find(".//sheet")
        if first_sheet is None:
            return []

        rel_id = (
            first_sheet.attrib.get("{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id")
            or first_sheet.attrib.get("r:id")
            or first_sheet.attrib.get("id")
        )

        target = None
        if "xl/_rels/workbook.xml.rels" in z.namelist():
            rels = ET.fromstring(z.read("xl/_rels/workbook.xml.rels"))
            rns = {"r": "http://schemas.openxmlformats.org/package/2006/relationships"}
            rel_nodes = rels.findall("r:Relationship", rns)
            if not rel_nodes:
                rel_nodes = rels.findall(".//Relationship")
            for rel in rel_nodes:
                if rel.attrib.get("Id") == rel_id:
                    target = rel.attrib.get("Target")
                    break

        if not target:
            sheet_file = "xl/worksheets/sheet1.xml"
        else:
            if target.startswith("/"):
                sheet_file = target.lstrip("/")
            else:
                sheet_file = "xl/" + target.lstrip("/") if not target.startswith("xl/") else target
            sheet_file = sheet_file.replace("xl/../", "")

        if sheet_file not in z.namelist():
            # Fallback to first worksheet found
            sheets = [n for n in z.namelist() if n.startswith("xl/worksheets/sheet") and n.endswith(".xml")]
            if not sheets:
                return []
            sheet_file = sheets[0]

        root = ET.fromstring(z.read(sheet_file))
        mns = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main"}
        rows: list[list[str]] = []

        row_nodes = root.findall(".//m:sheetData/m:row", mns)
        if not row_nodes:
            row_nodes = root.findall(".//row")
        for row in row_nodes:
            values: dict[int, str] = {}
            max_col = -1
            cell_nodes = row.findall("m:c", mns)
            if not cell_nodes:
                cell_nodes = row.findall(".//c")
            for c in cell_nodes:
                ref = c.attrib.get("r", "A1")
                match = re.match(r"([A-Za-z]+)", ref)
                if not match:
                    continue
                letters = match.group(1)
                idx = col_letters_to_index(letters)
                max_col = max(max_col, idx)
                cell_type = c.attrib.get("t")
                v = c.find("m:v", mns)
                if v is None:
                    v = c.find("v")
                inline = c.find("m:is/m:t", mns)
                if inline is None:
                    inline = c.find(".//is/t")
                text = ""
                if inline is not None:
                    text = inline.text or ""
                elif v is not None:
                    raw = v.text or ""
                    if cell_type == "s":
                        try:
                            text = shared[int(raw)]
                        except Exception:
                            text = raw
                    elif cell_type == "b":
                        text = "1" if raw == "1" else "0"
                    else:
                        text = raw
                values[idx] = text.strip()

            if max_col >= 0:
                rows.append([values.get(i, "") for i in range(max_col + 1)])

        return rows


# Mapping of recognized header names to canonical model field keys
HEADER_SYNONYMS: dict[str, list[str]] = {
    "category": ["ana bölüm", "kategori", "bölüm", "category"],
    "brand": ["marka", "brand"],
    "sub_category": ["sistem", "alt kategori", "sub_category", "system_type", "sistem tipi"],
    "device_type": ["ürün tipi", "cihaz tipi", "product_type", "device_type", "tip"],
    "sku": ["model", "ürün kodu / model", "ürün kodu", "sku", "model/sku", "parça kodu"],
    "name": ["kullanıcı dostu ad", "ürün adı", "ad", "name", "display_name", "tanım"],
    "description": ["açıklama", "açıklama / teknik detay", "teknik açıklama", "description"],
    "offer_description": ["teklif kısa açıklaması", "kısa açıklama", "offer_description"],
    "supplier": ["tedarikçi", "supplier", "firma"],
    "unit": ["birim", "unit", "ölçü birimi"],
    "list_price": ["fiyat", "liste fiyatı", "birim fiyat", "list_price", "price"],
    "price_currency": ["para birimi", "para", "döviz", "currency", "price_currency"],
    "vat_rate": ["kdv", "kdv (%)", "kdv oranı", "vat_rate"],
    "barcode": ["barkod", "barcode"],
    "tags": ["etiketler", "tags", "etiket"],
    "match_codes": ["eşleştirme kodları", "match_codes", "eşleşme"],
    "image_url": ["resim", "görsel", "image", "image_url", "fotoğraf"],
}


def _match_header_key(header_col: str) -> str | None:
    norm = tr_lower(header_col)
    for canonical, synonyms in HEADER_SYNONYMS.items():
        for syn in synonyms:
            if norm == syn:
                return canonical
    return None


def parse_imported_rows(raw_rows: list[list[str]]) -> tuple[list[dict[str, Any]], list[str]]:
    """Finds the header row, maps columns, and parses data rows into standardized dicts."""
    if not raw_rows:
        return [], ["Excel dosyasında satır bulunamadı."]

    header_index = -1
    col_mapping: dict[int, str] = {}

    for idx, row in enumerate(raw_rows):
        cleaned_cells = [c.strip() for c in row if c.strip()]
        if not cleaned_cells:
            continue
        mapped: dict[int, str] = {}
        for c_idx, cell in enumerate(row):
            key = _match_header_key(cell)
            if key:
                mapped[c_idx] = key
        # Check if row looks like a header (must have at least category or sku or name)
        canonical_keys = set(mapped.values())
        if "category" in canonical_keys or "sku" in canonical_keys or "list_price" in canonical_keys:
            header_index = idx
            col_mapping = mapped
            break

    if header_index == -1 or not col_mapping:
        return [], ["Şablon başlıkları (Ana Bölüm/Kategori, Model/SKU, Fiyat vb.) bulunamadı."]

    parsed_rows: list[dict[str, Any]] = []
    errors: list[str] = []

    for row_idx, row in enumerate(raw_rows[header_index + 1 :], start=header_index + 2):
        # Ignore completely empty rows or instruction notes
        if not any(c.strip() for c in row):
            continue
        first_cell = row[0].strip() if row else ""
        if first_cell.startswith("NOT:") or first_cell.startswith("Not:"):
            continue

        row_data: dict[str, Any] = {
            "_row_number": row_idx,
            "category": None,
            "brand": None,
            "sub_category": None,
            "device_type": None,
            "sku": None,
            "name": None,
            "display_name": None,
            "description": None,
            "offer_description": None,
            "supplier": None,
            "unit": "Adet",
            "list_price": None,
            "price_currency": "USD",
            "vat_rate": 20.0,
            "barcode": None,
            "tags": None,
            "match_codes": None,
            "image_url": None,
        }

        raw_price_str = None
        for c_idx, key in col_mapping.items():
            if c_idx < len(row):
                val = row[c_idx].strip()
                if not val:
                    continue
                if key == "list_price":
                    raw_price_str = val
                elif key == "vat_rate":
                    pv = float_tr(val, None)
                    if pv is not None:
                        row_data["vat_rate"] = pv
                elif key == "price_currency":
                    row_data["price_currency"] = val.upper()
                elif key == "tags":
                    parts = [p.strip() for p in val.replace(";", ",").split(",") if p.strip()]
                    row_data["tags"] = parts if parts else None
                elif key == "match_codes":
                    parts = [p.strip() for p in val.replace(";", ",").split(",") if p.strip()]
                    row_data["match_codes"] = parts if parts else None
                else:
                    row_data[key] = val

        # Model / Name / SKU fallback
        model = row_data.get("sku")
        friendly_name = row_data.get("name")

        if not model and friendly_name:
            model = friendly_name
            row_data["sku"] = model
        if not friendly_name and model:
            friendly_name = model
            row_data["name"] = friendly_name
            row_data["display_name"] = friendly_name
        elif friendly_name:
            row_data["display_name"] = friendly_name

        category = row_data.get("category")
        if not category and not model:
            # Skip noise lines
            continue

        if not category:
            errors.append(f"Satır {row_idx}: Kategori (Ana Bölüm) boş.")
            row_data["_error"] = "Kategori (Ana Bölüm) boş"
        elif not model:
            errors.append(f"Satır {row_idx}: Model / SKU boş.")
            row_data["_error"] = "Model / SKU boş"

        if raw_price_str:
            parsed_price = float_tr(raw_price_str, None)
            if parsed_price is None:
                errors.append(f"Satır {row_idx}: Fiyat okunamadı ({raw_price_str}).")
                row_data["_error"] = f"Fiyat okunamadı: {raw_price_str}"
            else:
                row_data["list_price"] = parsed_price

        parsed_rows.append(row_data)

    return parsed_rows, errors


async def preview_catalog_import(
    session: AsyncSession,
    parsed_rows: list[dict[str, Any]],
) -> dict[str, Any]:
    """Evaluates parsed Excel rows against the existing database without modifying anything (dry-run)."""
    # Load existing products for comparison
    stmt = select(Product)
    result = await session.execute(stmt)
    existing_products: list[Product] = list(result.scalars().all())

    by_sku: dict[str, Product] = {}
    by_barcode: dict[str, Product] = {}
    by_cat_name: dict[tuple[str, str], Product] = {}

    for p in existing_products:
        if p.sku:
            by_sku[tr_lower(p.sku)] = p
        if p.barcode:
            by_barcode[p.barcode.strip()] = p
        cat_key = (tr_lower(p.category), tr_lower(p.name))
        by_cat_name[cat_key] = p
        if p.display_name:
            cat_disp_key = (tr_lower(p.category), tr_lower(p.display_name))
            by_cat_name[cat_disp_key] = p

    preview_items: list[dict[str, Any]] = []
    counts = {
        "EKLENECEK": 0,
        "GÜNCELLENECEK": 0,
        "ATLANACAK": 0,
        "HATALI": 0,
        "ÇAKIŞAN": 0,
    }

    for row in parsed_rows:
        rn = row.get("_row_number", 0)
        sku = (row.get("sku") or "").strip()
        name = (row.get("name") or "").strip()
        category = (row.get("category") or "").strip()
        barcode = (row.get("barcode") or "").strip()
        err = row.get("_error")

        if err:
            counts["HATALI"] += 1
            preview_items.append({
                "row_number": rn,
                "status": "HATALI",
                "sku": sku,
                "name": name,
                "category": category,
                "brand": row.get("brand"),
                "sub_category": row.get("sub_category"),
                "old_price": None,
                "new_price": row.get("list_price"),
                "currency": row.get("price_currency", "USD"),
                "changes": [],
                "error_message": err,
                "payload": row,
            })
            continue

        # Look up existing product
        existing: Product | None = None
        sku_key = tr_lower(sku)
        if sku_key in by_sku:
            existing = by_sku[sku_key]
        else:
            cat_pair = (tr_lower(category), tr_lower(name))
            if cat_pair in by_cat_name:
                existing = by_cat_name[cat_pair]

        # Conflict checks
        if existing and barcode and existing.barcode and existing.barcode != barcode:
            if barcode in by_barcode and by_barcode[barcode].id != existing.id:
                counts["ÇAKIŞAN"] += 1
                preview_items.append({
                    "row_number": rn,
                    "status": "ÇAKIŞAN",
                    "sku": sku,
                    "name": name,
                    "category": category,
                    "brand": row.get("brand"),
                    "sub_category": row.get("sub_category"),
                    "old_price": float(existing.list_price) if existing.list_price is not None else None,
                    "new_price": row.get("list_price"),
                    "currency": row.get("price_currency", "USD"),
                    "changes": [],
                    "error_message": f"Barkod ({barcode}) başka bir ürünle (SKU: {by_barcode[barcode].sku}) çakışıyor.",
                    "payload": row,
                })
                continue

        if not existing:
            # Check if barcode conflicts with an existing product
            if barcode and barcode in by_barcode:
                counts["ÇAKIŞAN"] += 1
                preview_items.append({
                    "row_number": rn,
                    "status": "ÇAKIŞAN",
                    "sku": sku,
                    "name": name,
                    "category": category,
                    "brand": row.get("brand"),
                    "sub_category": row.get("sub_category"),
                    "old_price": None,
                    "new_price": row.get("list_price"),
                    "currency": row.get("price_currency", "USD"),
                    "changes": [],
                    "error_message": f"Barkod ({barcode}) mevcut ürünle (SKU: {by_barcode[barcode].sku}) çakışıyor.",
                    "payload": row,
                })
                continue

            counts["EKLENECEK"] += 1
            preview_items.append({
                "row_number": rn,
                "status": "EKLENECEK",
                "sku": sku,
                "name": name,
                "category": category,
                "brand": row.get("brand"),
                "sub_category": row.get("sub_category"),
                "old_price": None,
                "new_price": row.get("list_price"),
                "currency": row.get("price_currency", "USD"),
                "changes": ["Yeni ürün olarak kataloğa eklenecek"],
                "error_message": None,
                "payload": row,
            })
        else:
            # Existing product found, compare fields
            changes: list[str] = []
            old_lp = float(existing.list_price) if existing.list_price is not None else None
            new_lp = row.get("list_price")

            if (old_lp is None) != (new_lp is None):
                changes.append(f"Liste Fiyatı: {old_lp or 'Boş'} -> {new_lp or 'Boş'}")
            elif old_lp is not None and new_lp is not None and abs(old_lp - new_lp) > 0.0001:
                changes.append(f"Liste Fiyatı: {old_lp:.2f} -> {new_lp:.2f}")

            new_curr = row.get("price_currency", "USD").upper()
            if existing.price_currency and existing.price_currency.upper() != new_curr:
                changes.append(f"Para Birimi: {existing.price_currency} -> {new_curr}")

            # String fields
            str_comparisons = [
                ("brand", "Marka"),
                ("display_name", "Kullanıcı Dostu Ad"),
                ("sub_category", "Sistem / Alt Kategori"),
                ("device_type", "Ürün Tipi / Cihaz Tipi"),
                ("supplier", "Tedarikçi"),
                ("unit", "Birim"),
                ("offer_description", "Teklif Açıklaması"),
                ("description", "Açıklama"),
            ]
            for field_key, label in str_comparisons:
                old_val = str(getattr(existing, field_key) or "").strip()
                new_val = str(row.get(field_key) or "").strip()
                if new_val and old_val != new_val:
                    changes.append(f"{label} güncellenecek")

            new_img = str(row.get("image_url") or "").strip()
            old_img = str(existing.image_url or "").strip()
            if new_img and new_img != old_img:
                changes.append("Görsel güncellenecek")

            if changes:
                counts["GÜNCELLENECEK"] += 1
                status_val = "GÜNCELLENECEK"
            else:
                counts["ATLANACAK"] += 1
                status_val = "ATLANACAK"

            # Attach existing ID to payload for reliable update
            row["_existing_id"] = existing.id
            preview_items.append({
                "row_number": rn,
                "status": status_val,
                "sku": existing.sku,
                "name": existing.name,
                "category": existing.category,
                "brand": row.get("brand") or existing.brand,
                "sub_category": row.get("sub_category") or existing.sub_category,
                "old_price": old_lp,
                "new_price": new_lp,
                "currency": new_curr,
                "changes": changes,
                "error_message": None,
                "payload": row,
            })

    return {
        "total_rows": len(parsed_rows),
        "eklenecek_count": counts["EKLENECEK"],
        "guncellenecek_count": counts["GÜNCELLENECEK"],
        "atlanacak_count": counts["ATLANACAK"],
        "hatali_count": counts["HATALI"],
        "cakisan_count": counts["ÇAKIŞAN"],
        "rows": preview_items,
    }


async def apply_catalog_import(
    session: AsyncSession,
    items: list[dict[str, Any]],
) -> dict[str, Any]:
    """Atomically commits valid EKLENECEK and GÜNCELLENECEK rows to the database."""
    added = 0
    updated = 0
    unchanged = 0

    try:
        for item in items:
            status_val = item.get("status")
            payload = item.get("payload") or {}

            if status_val == "ATLANACAK":
                unchanged += 1
                continue

            if status_val not in ("EKLENECEK", "GÜNCELLENECEK"):
                continue

            sku = (payload.get("sku") or "").strip()
            name = (payload.get("name") or "").strip()
            if not name and sku:
                name = sku

            lp_val = payload.get("list_price")
            list_price_dec = Decimal(str(lp_val)) if lp_val is not None else None
            vat_val = payload.get("vat_rate", 20.0)
            vat_dec = Decimal(str(vat_val)) if vat_val is not None else Decimal("20")

            if status_val == "EKLENECEK":
                product = Product(
                    name=name,
                    sku=sku,
                    barcode=payload.get("barcode") or None,
                    category=payload.get("category") or None,
                    sub_category=payload.get("sub_category") or None,
                    device_type=payload.get("device_type") or None,
                    brand=payload.get("brand") or None,
                    display_name=payload.get("display_name") or name,
                    description=payload.get("description") or None,
                    offer_description=payload.get("offer_description") or None,
                    supplier=payload.get("supplier") or None,
                    unit=payload.get("unit") or "Adet",
                    list_price=list_price_dec,
                    price_currency=(payload.get("price_currency") or "USD").upper(),
                    vat_rate=vat_dec,
                    tags=payload.get("tags") or None,
                    match_codes=payload.get("match_codes") or None,
                    image_url=payload.get("image_url") or None,
                    product_type="inventory",
                    is_active=True,
                    track_inventory=True,
                )
                session.add(product)
                added += 1

            elif status_val == "GÜNCELLENECEK":
                existing_id = payload.get("_existing_id")
                product = None
                if existing_id:
                    product = await session.get(Product, existing_id)
                if not product and sku:
                    stmt = select(Product).where(Product.sku == sku)
                    res = await session.execute(stmt)
                    product = res.scalar_one_or_none()

                if product:
                    if lp_val is not None:
                        product.list_price = list_price_dec
                    if payload.get("price_currency"):
                        product.price_currency = payload["price_currency"].upper()
                    if payload.get("brand"):
                        product.brand = payload["brand"]
                    if payload.get("display_name"):
                        product.display_name = payload["display_name"]
                    if payload.get("description"):
                        product.description = payload["description"]
                    if payload.get("offer_description"):
                        product.offer_description = payload["offer_description"]
                    if payload.get("supplier"):
                        product.supplier = payload["supplier"]
                    if payload.get("unit"):
                        product.unit = payload["unit"]
                    if payload.get("barcode"):
                        product.barcode = payload["barcode"]
                    if payload.get("sub_category"):
                        product.sub_category = payload["sub_category"]
                    if payload.get("device_type"):
                        product.device_type = payload["device_type"]
                    if payload.get("image_url"):
                        product.image_url = payload["image_url"]
                    if payload.get("tags"):
                        product.tags = payload["tags"]
                    if payload.get("match_codes"):
                        product.match_codes = payload["match_codes"]
                    updated += 1

        await session.commit()
        return {
            "success": True,
            "message": f"Katalog aktarımı tamamlandı. Yeni: {added}, Güncellenen: {updated}, Değişmeyen: {unchanged}",
            "added_count": added,
            "updated_count": updated,
            "unchanged_count": unchanged,
            "failed_count": 0,
        }
    except Exception as e:
        await session.rollback()
        return {
            "success": False,
            "message": f"İçe aktarma sırasında veritabanı hatası: {str(e)}",
            "added_count": 0,
            "updated_count": 0,
            "unchanged_count": 0,
            "failed_count": len(items),
        }
