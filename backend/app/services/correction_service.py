"""TP-025: düzeltme kitaplığı — onaylı örnekler ve tedarikçi kuralları.

- Kurallar yalnız kullanıcının ONAYLADIĞI belgelerden çıkar (taslaktan değil).
- Kural tedarikçiye özeldir (VKN, yoksa normalize ad); başka tedarikçiye
  uygulanmaz. Uygulama tek işletme veritabanıdır; veri dışarı gitmez.
- Öneri taslağı yalnız ön doldurur ve ``suggested`` olarak işaretler; kayıt
  için yine kullanıcı onayı gerekir. Bu bir model eğitimi değildir.
- Ayarla tamamen kapatılabilir; tek tek kural da devre dışı bırakılabilir.
"""
from __future__ import annotations

import re
import unicodedata
from datetime import datetime, timezone
from decimal import Decimal

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.corrections import DocumentCorrection, SupplierRule
from app.models.product import Product
from app.models.settings import AppSetting

SUGGESTIONS_KEY = "documents.suggestions_enabled"
TRACKED_FIELDS = (
    "supplier_name", "supplier_tax_id", "invoice_number", "invoice_date", "ettn",
    "currency", "subtotal", "vat_total", "grand_total", "discount_total", "withholding_total",
)
_TR = str.maketrans("çğıöşüÇĞİÖŞÜ", "cgiosucgiosu")


def normalize(text: str | None) -> str:
    value = (text or "").translate(_TR).lower()
    value = unicodedata.normalize("NFKD", value).encode("ascii", "ignore").decode()
    value = re.sub(r"[^a-z0-9]+", " ", value)
    return re.sub(r"\s+", " ", value).strip()[:300]


def supplier_key(fields: dict) -> str | None:
    tax_id = (fields.get("supplier_tax_id") or "").strip()
    if tax_id:
        return f"vkn:{tax_id}"
    name = normalize(fields.get("supplier_name"))
    return f"ad:{name[:150]}" if name else None


async def suggestions_enabled(session: AsyncSession) -> bool:
    record = await session.get(AppSetting, SUGGESTIONS_KEY)
    return True if record is None or record.value is None else bool(record.value)


async def set_suggestions_enabled(session: AsyncSession, enabled: bool, user_id: int | None) -> bool:
    record = await session.get(AppSetting, SUGGESTIONS_KEY)
    if record is None:
        session.add(AppSetting(key=SUGGESTIONS_KEY, value=enabled, updated_by_user_id=user_id))
    else:
        record.value = enabled
        record.updated_by_user_id = user_id
    await session.commit()
    return enabled


async def _rule(session: AsyncSession, key: str, kind: str, source: str) -> SupplierRule | None:
    return await session.scalar(select(SupplierRule).where(
        SupplierRule.supplier_key == key, SupplierRule.kind == kind, SupplierRule.source_text == source))


async def apply_suggestions(session: AsyncSession, fields: dict, flags: dict) -> tuple[dict, dict]:
    """Yeni taslağa önceki onaylardan öneri uygular (yalnız ön doldurma)."""
    if not await suggestions_enabled(session):
        return fields, flags
    key = supplier_key(fields)
    if key is None:
        return fields, flags
    fields = dict(fields)
    flags = dict(flags)
    now = datetime.now(timezone.utc)

    if key.startswith("vkn:"):
        rule = await _rule(session, key, "supplier_name", "")
        if rule and rule.is_enabled and rule.target_value and rule.target_value != fields.get("supplier_name"):
            fields["supplier_name"] = rule.target_value
            flags["supplier_name"] = {
                "level": "suggested",
                "reason": f"Bu VKN için önceki onaydaki ad önerildi (kural #{rule.id}); kontrol edin",
            }
            rule.uses_count += 1
            rule.last_used_at = now

    matched = 0
    lines = []
    for line in fields.get("lines") or []:
        line = dict(line)
        source = normalize(line.get("description"))
        rule = await _rule(session, key, "product_match", source) if source and line.get("product_id") is None else None
        if rule and rule.is_enabled and rule.target_product_id:
            product = await session.get(Product, rule.target_product_id)
            if product is not None and product.is_active:
                line["product_id"] = product.id
                if rule.stock_factor is not None:
                    line["stock_factor"] = f"{rule.stock_factor.normalize():f}"
                rule.uses_count += 1
                rule.last_used_at = now
                matched += 1
        lines.append(line)
    fields["lines"] = lines
    if matched:
        previous = flags.get("lines")
        reason = f"{matched} kalem önceki onaylardan ürünle eşleştirildi (öneri); kontrol edin"
        if previous:
            reason = f"{previous['reason']}. {reason}"
        flags["lines"] = {"level": "suggested" if not previous else previous["level"], "reason": reason}
    return fields, flags


async def learn_from_confirmation(session: AsyncSession, draft, fields: dict, user_id: int | None) -> None:
    """Onay işleminin içinde çağrılır: örnekleri kaydeder, kuralları günceller."""
    key = supplier_key(fields)
    if key is None:
        return
    extracted = draft.extracted_fields or {}
    for name in TRACKED_FIELDS:
        if extracted.get(name) != fields.get(name):
            session.add(DocumentCorrection(draft_id=draft.id, supplier_key=key, field=name,
                                           extracted_value=extracted.get(name), confirmed_value=fields.get(name)))
    if (extracted.get("lines") or []) != (fields.get("lines") or []):
        session.add(DocumentCorrection(draft_id=draft.id, supplier_key=key, field="lines",
                                       extracted_value=extracted.get("lines"), confirmed_value=fields.get("lines")))

    if not await suggestions_enabled(session):
        return  # kapalıyken yeni kural çıkarılmaz; örnekler iz olarak kalır
    now = datetime.now(timezone.utc)
    if key.startswith("vkn:") and fields.get("supplier_name"):
        rule = await _rule(session, key, "supplier_name", "")
        if rule is None:
            session.add(SupplierRule(supplier_key=key, kind="supplier_name", source_text="",
                                     target_value=fields["supplier_name"], created_from_draft_id=draft.id))
        elif rule.target_value != fields["supplier_name"]:
            rule.target_value = fields["supplier_name"]  # son onay geçerli
            rule.updated_at = now
    for line in fields.get("lines") or []:
        source = normalize(line.get("description"))
        if not source or line.get("product_id") is None:
            continue
        factor = line.get("stock_factor")
        factor = Decimal(str(factor)) if factor not in (None, "") else None
        rule = await _rule(session, key, "product_match", source)
        if rule is None:
            session.add(SupplierRule(supplier_key=key, kind="product_match", source_text=source,
                                     target_product_id=line["product_id"], stock_factor=factor,
                                     created_from_draft_id=draft.id))
        elif rule.target_product_id != line["product_id"] or rule.stock_factor != factor:
            rule.target_product_id = line["product_id"]
            rule.stock_factor = factor
            rule.updated_at = now
        await session.flush()


async def list_rules(session: AsyncSession, key: str | None = None) -> list[dict]:
    query = select(SupplierRule, Product.name).outerjoin(Product, Product.id == SupplierRule.target_product_id)
    if key:
        query = query.where(SupplierRule.supplier_key == key)
    rows = (await session.execute(query.order_by(SupplierRule.supplier_key, SupplierRule.id))).all()
    return [
        {"id": r.id, "supplier_key": r.supplier_key, "kind": r.kind, "source_text": r.source_text,
         "target_product_id": r.target_product_id, "target_product_name": name,
         "target_value": r.target_value,
         "stock_factor": None if r.stock_factor is None else float(r.stock_factor),
         "is_enabled": r.is_enabled, "uses_count": r.uses_count,
         "created_from_draft_id": r.created_from_draft_id, "last_used_at": r.last_used_at,
         "updated_at": r.updated_at}
        for r, name in rows
    ]


async def set_rule_enabled(session: AsyncSession, rule_id: int, enabled: bool) -> dict:
    rule = await session.get(SupplierRule, rule_id)
    if rule is None:
        raise HTTPException(404, "Kural bulunamadı.")
    rule.is_enabled = enabled
    await session.commit()
    return next(r for r in await list_rules(session, rule.supplier_key) if r["id"] == rule_id)


async def delete_rule(session: AsyncSession, rule_id: int) -> dict:
    rule = await session.get(SupplierRule, rule_id)
    if rule is None:
        raise HTTPException(404, "Kural bulunamadı.")
    await session.delete(rule)
    await session.commit()
    return {"id": rule_id, "deleted": True}


async def list_corrections(session: AsyncSession, limit: int = 50) -> list[DocumentCorrection]:
    rows = await session.scalars(select(DocumentCorrection).order_by(DocumentCorrection.id.desc()).limit(limit))
    return list(rows.all())
