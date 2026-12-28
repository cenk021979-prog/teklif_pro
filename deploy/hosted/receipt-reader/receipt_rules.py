"""Company-local, supplier-scoped suggestions learned only on confirmation."""
import json
from datetime import datetime, timezone, date
from decimal import Decimal
from sqlalchemy import select
from app.services import correction_service as cs
from app.models.corrections import SupplierRule
from receipt_vat import suggest, validate_receipt

KIND = "receipt_vat"
CATEGORIES = {"yemek","benzin","hirdavat","el_aleti","malzeme","tamir","servis_ucreti","diger"}


async def rules_for(session, key, sources):
    if not key or not sources:
        return {}
    q = select(SupplierRule).where(SupplierRule.kind == KIND, SupplierRule.supplier_key == key,
                                   SupplierRule.source_text.in_(sources))
    return {r.source_text:r for r in (await session.scalars(q)).all()}


def read(rule):
    try:
        data = json.loads(rule.target_value)
        date.fromisoformat(data["day"])
        if (data["rate"] in ("0","1","10","20") and data["category"] in CATEGORIES
                and isinstance(data["count"],int)):
            return data
    except (ValueError,TypeError,KeyError):
        pass
    return None


async def learn(session, draft, fields, user_id):
    key = cs.supplier_key(fields)
    category = fields.get("expense_category")
    day = fields.get("invoice_date")
    if (not key or category not in CATEGORIES or not day or day < "2023-07-10"
            or validate_receipt(fields) or not await cs.suggestions_enabled(session)):
        return
    rates = {}
    for row in fields["lines"]:
        source = cs.normalize(row["description"])
        if len(source) >= 3:
            rates.setdefault(source,set()).add(str(int(Decimal(str(row["vat_rate"])))))
    rules = await rules_for(session, key, list(rates))
    for source, unique in rates.items():
        if len(unique) != 1:
            continue
        rate = next(iter(unique))
        rule = rules.get(source)
        previous = read(rule) if rule else None
        if rule and (not rule.is_enabled or not previous or previous["day"] > day):
            continue
        if not rule:
            rule = SupplierRule(supplier_key=key, kind=KIND, source_text=source,
                                created_from_draft_id=draft.id)
            session.add(rule)
        same = previous and (previous["rate"],previous["category"]) == (rate,category)
        data = dict(rate=rate,category=category,day=day,by=user_id,
                    count=previous["count"]+1 if same else 1)
        rule.target_value = json.dumps(data, separators=(",",":"))
        rule.updated_at = datetime.now(timezone.utc)


async def apply(session, fields, flags):
    out = dict(fields)
    out["lines"] = [dict(line) for line in fields.get("lines",[])]
    flags = dict(flags)
    day = fields.get("invoice_date")
    if not day or not await cs.suggestions_enabled(session):
        return out, flags
    sources = [cs.normalize(x["description"]) for x in out["lines"]]
    rules = await rules_for(session, cs.supplier_key(fields), sources)
    notes, categories = [], set()
    for i,(line, source) in enumerate(zip(out["lines"], sources),1):
        rule = rules.get(source)
        known = read(rule) if rule and rule.is_enabled else None
        if known and day >= known["day"]:
            rate, cat = known["rate"], known["category"]
            rule.uses_count += 1
            rule.last_used_at = datetime.now(timezone.utc)
            origin = "Önceki onay"
        else:
            item = suggest(line["description"], day)
            if not item:
                continue
            rate, cat, origin = item["vat_rate"], item["category"], "Ürün sözlüğü"
        categories.add(cat)
        # Do not turn uncertain text into a confirmed rate or a stock choice.
        if line.get("vat_rate") is None:
            notes.append(f"{i}. kalem · {origin} %{rate} öneriyor. Belgeden doğrulayın.")
        elif Decimal(str(line["vat_rate"])) != Decimal(rate):
            notes.append(f"{i}. kalem · {origin} %{rate} gösteriyor. Okunan oran farklı.")
    if len(categories)==1 and out.get("expense_category") in (None,"diger"):
        out["expense_category"] = next(iter(categories))
        flags["expense_category"] = {"level":"suggested","reason":"Ürün adına göre önerildi. Kontrol edin."}
    if notes:
        prior = (flags.get("lines") or {}).get("reason","")
        flags["lines"] = {"level":"uncertain","reason":" ".join([*notes[:2],prior])[:800]}
    return out, flags


def install():
    original_apply = cs.apply_suggestions
    original_learn = cs.learn_from_confirmation

    async def propose(session, fields, flags):
        if fields.get("document_kind") != "receipt":
            return await original_apply(session,fields,flags)
        # Reuse approved supplier alias. Never auto-link receipt lines to inventory.
        result, flags = await original_apply(session,dict(fields,lines=[]),flags)
        result["lines"] = fields.get("lines",[])
        return await apply(session,result,flags)

    async def confirmed(session, draft, fields, user_id):
        await original_learn(session,draft,fields,user_id)
        if fields.get("document_kind") == "receipt":
            await learn(session,draft,fields,user_id)

    cs.apply_suggestions, cs.learn_from_confirmation = propose, confirmed
