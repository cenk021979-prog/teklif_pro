"""TP-024: kullanıcı onayından sonra gelen fatura + kalemler + stok girişi.

Kurallar:
- Hepsi tek veritabanı işleminde yazılır; bir adım bile başarısız olursa
  hiçbir şey kaydedilmez (kısmi başarı başarı gibi gösterilmez).
- Aynı onay anahtarıyla tekrar gönderim aynı sonucu döndürür; aynı fatura
  (ETTN ya da tedarikçi + numara) ikinci kez işlenmez.
- Alış maliyeti ürünün satış/liste fiyatını DEĞİŞTİRMEZ.
- Düzeltme ters kayıtla yapılır; hareketler ve pasif fatura izlenebilir kalır.
- GİB/e-Fatura portalına bağlanılmaz.
"""
from __future__ import annotations

from datetime import datetime, timezone
from decimal import Decimal

from fastapi import HTTPException
from sqlalchemy import func, or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.accounting import IncomingInvoice
from app.models.documents import DocumentDraft
from app.models.product import Product
from app.models.stock import IncomingInvoiceLine, StockMovement
from app.schemas.documents import DraftConfirm, DraftFields, DraftReverse
from app.services import correction_service
from app.services.document_service import get_draft

REQUIRED_LABELS = {
    "supplier_name": "Satıcı",
    "invoice_number": "Fatura no",
    "invoice_date": "Fatura tarihi",
    "grand_total": "Genel toplam",
    "currency": "Para birimi",
}


def _now() -> datetime:
    return datetime.now(timezone.utc)


async def _duplicate(session: AsyncSession, fields: DraftFields) -> IncomingInvoice | None:
    same_number = IncomingInvoice.invoice_number == fields.invoice_number
    if fields.supplier_tax_id:
        same_supplier = or_(
            IncomingInvoice.supplier_tax_id == fields.supplier_tax_id,
            func.lower(IncomingInvoice.supplier) == fields.supplier_name.lower(),
        )
    else:
        same_supplier = func.lower(IncomingInvoice.supplier) == fields.supplier_name.lower()
    conditions = [same_number & same_supplier]
    if fields.ettn:
        conditions.append(IncomingInvoice.ettn == fields.ettn)
    # Ters kayıtla kapanan fatura hariç her kayıt (elle silinmiş olan dahil;
    # DB'de tedarikçi + numara tekildir).
    return await session.scalar(
        select(IncomingInvoice).where(IncomingInvoice.reversed_at.is_(None), or_(*conditions)).limit(1)
    )


# Yuvarlama toleransı (belge para biriminde; bilerek dar):
# - belge düzeyi: ara toplam + KDV = genel toplam için en çok 2 kuruş;
# - kalem toplamları ve KDV: 2 kuruş + kalem başına yarım kuruş (her kalem ayrı yuvarlanır);
# - miktar × birim fiyat = satır tutarı: 2 kuruş + satır tutarının on binde 5'i
#   (birim fiyat belgede yuvarlanmış yazılabilir).
TOTAL_TOLERANCE = Decimal("0.02")
PER_LINE_ROUNDING = Decimal("0.005")
UNIT_PRICE_RATE = Decimal("0.0005")


def _check_consistency(fields: DraftFields) -> None:
    """Kalem/ara toplam/KDV/tevkifat/ödenecek tutar tutarsızsa onayı reddeder (422).

    Satır iskontosu: miktar × birim fiyat − iskonto = satır tutarı. Belge
    iskontosu iki yazımla kabul edilir: satırlara dağıtılmış (kalem toplamı =
    ara toplam) ya da belge düzeyinde (kalem toplamı − iskonto = ara toplam).
    Genel toplam ödenecek tutardır: ara toplam + KDV − tevkifat.
    """
    hint = " Tutarları belgeye göre düzeltin (iskonto/tevkifat alanları dahil)."
    lines = fields.lines
    for index, line in enumerate(lines, start=1):
        if line.quantity is None or line.unit_price is None or line.line_total is None:
            continue
        gross = line.quantity * line.unit_price
        net = gross - (line.discount_amount or Decimal(0))
        allowed = TOTAL_TOLERANCE + line.line_total * UNIT_PRICE_RATE
        if abs(net - line.line_total) > allowed:
            discount = f" − iskonto {line.discount_amount}" if line.discount_amount else ""
            raise HTTPException(
                422, f"{index}. kalemde miktar × birim fiyat ({gross:.2f}){discount} "
                     f"satır tutarına ({line.line_total}) eşit değil." + hint)
    allowed_lines = TOTAL_TOLERANCE + PER_LINE_ROUNDING * len(lines)
    totals = [line.line_total for line in lines]
    discount_total = fields.discount_total or Decimal(0)
    line_sum = sum((t for t in totals if t is not None), Decimal(0))
    base_ratio = Decimal(1)
    if lines and all(total is not None for total in totals) and fields.subtotal is not None:
        spread = abs(line_sum - fields.subtotal) <= allowed_lines
        document_level = discount_total and abs(line_sum - discount_total - fields.subtotal) <= allowed_lines
        if not (spread or document_level):
            discount = f" − belge iskontosu {discount_total}" if discount_total else ""
            raise HTTPException(
                422, f"Kalem toplamı ({line_sum}){discount} ara toplama ({fields.subtotal}) eşit değil." + hint)
        if document_level and not spread and line_sum:
            base_ratio = fields.subtotal / line_sum  # belge iskontosu KDV matrahını orantılı düşürür
    rates = [line.vat_rate for line in lines]
    if (lines and fields.vat_total is not None and all(total is not None for total in totals)
            and all(rate is not None for rate in rates)):
        expected = sum((total * rate / 100 for total, rate in zip(totals, rates)), Decimal(0)) * base_ratio
        allowed_vat = allowed_lines + (Decimal("0.01") * len(set(rates)) if base_ratio != 1 else 0)
        if abs(expected - fields.vat_total) > allowed_vat:
            raise HTTPException(
                422, f"Kalem KDV'leri toplamı ({expected:.2f}) KDV toplamına ({fields.vat_total}) eşit değil." + hint)
    withholding = fields.withholding_total or Decimal(0)
    if fields.vat_total is not None and withholding > fields.vat_total + TOTAL_TOLERANCE:
        raise HTTPException(422, f"KDV tevkifatı ({withholding}) KDV toplamından ({fields.vat_total}) büyük olamaz." + hint)
    if fields.subtotal is not None and fields.vat_total is not None:
        if abs(fields.subtotal + fields.vat_total - withholding - fields.grand_total) > TOTAL_TOLERANCE:
            part = f" − tevkifat ({withholding})" if withholding else ""
            raise HTTPException(
                422, f"Ara toplam ({fields.subtotal}) + KDV ({fields.vat_total}){part} ödenecek tutara "
                     f"({fields.grand_total}) eşit değil." + hint)


async def _validate(session: AsyncSession, fields: DraftFields) -> dict[int, Product]:
    missing = [label for name, label in REQUIRED_LABELS.items() if getattr(fields, name) in (None, "")]
    if missing:
        raise HTTPException(422, f"Onay için eksik alanlar: {', '.join(missing)}.")
    _check_consistency(fields)
    products: dict[int, Product] = {}
    for index, line in enumerate(fields.lines, start=1):
        if not line.description:
            raise HTTPException(422, f"{index}. kalemin açıklaması boş.")
        if line.product_id is None:
            continue
        if line.quantity is None or line.quantity <= 0:
            raise HTTPException(422, f"{index}. kalem stoğa girecek; miktar sıfırdan büyük olmalı.")
        product = await session.get(Product, line.product_id)
        if product is None or not product.is_active:
            raise HTTPException(422, f"{index}. kalemin eşleştirildiği ürün bulunamadı.")
        products[line.product_id] = product
    return products


async def ledger(session: AsyncSession, draft: DocumentDraft) -> dict:
    invoices = (await session.scalars(
        select(IncomingInvoice).where(IncomingInvoice.source_draft_id == draft.id).order_by(IncomingInvoice.id)
    )).all()
    invoice_ids = [invoice.id for invoice in invoices]
    rows = (await session.execute(
        select(StockMovement, Product.name)
        .join(Product, Product.id == StockMovement.product_id)
        .where(StockMovement.incoming_invoice_id.in_(invoice_ids or [-1]))
        .order_by(StockMovement.id)
    )).all()
    expense_lines = 0
    if draft.incoming_invoice_id is not None:
        expense_lines = await session.scalar(
            select(func.count()).select_from(IncomingInvoiceLine).where(
                IncomingInvoiceLine.invoice_id == draft.incoming_invoice_id,
                IncomingInvoiceLine.product_id.is_(None),
            )
        ) or 0
    return {
        "draft": draft,
        "invoices": [
            {"id": i.id, "supplier": i.supplier, "invoice_number": i.invoice_number,
             "amount": float(i.amount), "currency": i.currency, "is_active": i.is_active,
             "reversed_at": i.reversed_at, "reversal_note": i.reversal_note}
            for i in invoices
        ],
        "movements": [
            {"id": m.id, "product_id": m.product_id, "product_name": name, "quantity": float(m.quantity),
             "kind": m.kind, "unit_cost": None if m.unit_cost is None else float(m.unit_cost),
             "currency": m.currency, "incoming_invoice_id": m.incoming_invoice_id,
             "reversal_of_id": m.reversal_of_id, "note": m.note, "created_at": m.created_at}
            for m, name in rows
        ],
        "expense_lines": expense_lines,
    }


async def confirm_draft(session: AsyncSession, draft_id: int, payload: DraftConfirm, user=None) -> dict:
    draft = await get_draft(session, draft_id)
    if draft.status == "confirmed" and draft.confirm_key == payload.idempotency_key:
        return await ledger(session, draft)  # tekrar gönderim: aynı sonuç
    if draft.status != "draft":
        state = "onaylanmış" if draft.status == "confirmed" else "vazgeçilmiş"
        raise HTTPException(409, f"Taslak {state}; tekrar onaylanamaz.")
    fields = DraftFields.model_validate(draft.fields)
    if payload.due_date and fields.invoice_date and payload.due_date < fields.invoice_date:
        raise HTTPException(422, "Vade tarihi fatura tarihinden önce olamaz.")
    products = await _validate(session, fields)
    duplicate = await _duplicate(session, fields)
    if duplicate is not None:
        state = "" if duplicate.is_active else ", silinmiş"
        raise HTTPException(
            409, f"Bu fatura zaten kayıtlı (gelen fatura #{duplicate.id}{state}); ikinci kez işlenmedi.")

    user_id = getattr(user, "id", None)
    now = _now()
    try:
        # Koşullu geçiş: iki eşzamanlı onaydan yalnız biri ilerler.
        moved = await session.execute(
            update(DocumentDraft)
            .where(DocumentDraft.id == draft_id, DocumentDraft.status == "draft")
            .values(status="confirmed", confirm_key=payload.idempotency_key,
                    confirmed_at=now, confirmed_by_user_id=user_id)
            .execution_options(synchronize_session=False)
        )
        if moved.rowcount != 1:
            raise HTTPException(409, "Taslak başka bir işlemle onaylandı; sayfayı yenileyin.")
        invoice = IncomingInvoice(
            supplier=fields.supplier_name, invoice_number=fields.invoice_number,
            invoice_date=fields.invoice_date, due_date=payload.due_date, amount=fields.grand_total,
            currency=fields.currency, paid=payload.paid, notes=payload.notes,
            supplier_tax_id=fields.supplier_tax_id, ettn=fields.ettn,
            subtotal=fields.subtotal, vat_total=fields.vat_total, source_draft_id=draft_id,
            discount_total=fields.discount_total, withholding_total=fields.withholding_total,
        )
        session.add(invoice)
        await session.flush()
        for number, line in enumerate(fields.lines, start=1):
            row = IncomingInvoiceLine(
                invoice_id=invoice.id, line_no=number, description=line.description,
                quantity=line.quantity, unit=line.unit, unit_cost=line.unit_price,
                vat_rate=line.vat_rate, line_total=line.line_total, product_id=line.product_id,
                discount_amount=line.discount_amount,
            )
            session.add(row)
            await session.flush()
            product = products.get(line.product_id) if line.product_id else None
            if product is None or not product.track_inventory:
                continue
            # Birim kuralı: 1 Kutu = 305 m gibi; maliyet stok birimine bölünür.
            factor = line.stock_factor or Decimal(1)
            stock_qty = (line.quantity * factor).quantize(Decimal("0.001"))
            # Alış maliyeti net birimdir (satır iskontosu düşülmüş): satır tutarı / miktar.
            net_unit = (line.line_total / line.quantity if line.line_total is not None and line.quantity
                        else line.unit_price)
            unit_cost = None if net_unit is None else (net_unit / factor).quantize(Decimal("0.0001"))
            note = f"{fields.supplier_name} {fields.invoice_number}"
            if factor != 1:
                note += f" · {line.quantity:f} {line.unit or 'birim'} × {factor.normalize():f}"
            session.add(StockMovement(
                product_id=product.id, quantity=stock_qty, kind="purchase",
                unit_cost=unit_cost, currency=fields.currency,
                incoming_invoice_id=invoice.id, invoice_line_id=row.id,
                note=note, created_by_user_id=user_id,
            ))
            # Yalnız stok miktarı değişir; satış/liste fiyatına dokunulmaz.
            await session.execute(
                update(Product).where(Product.id == product.id)
                .values(stock_quantity=Product.stock_quantity + stock_qty)
                .execution_options(synchronize_session=False)
            )
        await session.execute(
            update(DocumentDraft).where(DocumentDraft.id == draft_id)
            .values(incoming_invoice_id=invoice.id)
            .execution_options(synchronize_session=False)
        )
        # TP-025: onaylı örnek ve tedarikçi kuralları aynı işlemde.
        await correction_service.learn_from_confirmation(
            session, draft, fields.model_dump(mode="json"), user_id)
        await session.commit()
    except IntegrityError as exc:
        await session.rollback()
        raise HTTPException(409, "Kayıt çakışması; hiçbir değişiklik yapılmadı.") from exc
    except BaseException:
        await session.rollback()
        raise
    await session.refresh(draft)
    return await ledger(session, draft)


async def reverse_draft(session: AsyncSession, draft_id: int, payload: DraftReverse, user=None) -> dict:
    draft = await get_draft(session, draft_id)
    if draft.status != "confirmed" or draft.incoming_invoice_id is None:
        raise HTTPException(409, "Yalnız onaylanmış taslak ters kayıtla düzeltilebilir.")
    invoice = await session.get(IncomingInvoice, draft.incoming_invoice_id)
    user_id = getattr(user, "id", None)
    now = _now()
    try:
        moved = await session.execute(
            update(DocumentDraft)
            .where(DocumentDraft.id == draft_id, DocumentDraft.status == "confirmed",
                   DocumentDraft.incoming_invoice_id == invoice.id)
            .values(status="draft", incoming_invoice_id=None, confirm_key=None,
                    confirmed_at=None, confirmed_by_user_id=None)
            .execution_options(synchronize_session=False)
        )
        if moved.rowcount != 1:
            raise HTTPException(409, "Taslak başka bir işlemle değişti; sayfayı yenileyin.")
        reversed_ids = select(StockMovement.reversal_of_id).where(StockMovement.reversal_of_id.is_not(None))
        movements = (await session.scalars(
            select(StockMovement).where(
                StockMovement.incoming_invoice_id == invoice.id,
                StockMovement.kind == "purchase",
                StockMovement.id.not_in(reversed_ids),
            )
        )).all()
        for movement in movements:
            session.add(StockMovement(
                product_id=movement.product_id, quantity=-movement.quantity, kind="purchase_reversal",
                unit_cost=movement.unit_cost, currency=movement.currency,
                incoming_invoice_id=invoice.id, invoice_line_id=movement.invoice_line_id,
                reversal_of_id=movement.id, note=payload.reason, created_by_user_id=user_id,
            ))
            await session.execute(
                update(Product).where(Product.id == movement.product_id)
                .values(stock_quantity=Product.stock_quantity - movement.quantity)
                .execution_options(synchronize_session=False)
            )
        invoice.is_active = False
        invoice.reversed_at = now
        invoice.reversal_note = payload.reason
        # Tedarikçi + numara DB'de tekildir; düzeltilmiş fatura aynı numarayla
        # yeniden onaylanabilsin diye kapanan kayıt işaretlenir (silinmez).
        suffix = f" (ters #{invoice.id})"
        invoice.invoice_number = invoice.invoice_number[: 100 - len(suffix)] + suffix
        await session.commit()
    except IntegrityError as exc:
        await session.rollback()
        raise HTTPException(409, "Ters kayıt çakıştı; hiçbir değişiklik yapılmadı.") from exc
    except BaseException:
        await session.rollback()
        raise
    await session.refresh(draft)
    return await ledger(session, draft)


def invoice_is_from_document(invoice: IncomingInvoice) -> bool:
    return invoice.source_draft_id is not None


LOCKED_FIELDS = ("supplier", "invoice_number", "invoice_date", "amount", "currency")


def check_manual_edit(invoice: IncomingInvoice, values: dict) -> None:
    """Belgeden gelen faturada tutar/kimlik alanları elle değiştirilemez."""
    if not invoice_is_from_document(invoice):
        return
    for name in LOCKED_FIELDS:
        old, new = getattr(invoice, name), values.get(name)
        if isinstance(old, Decimal) or isinstance(new, Decimal):
            changed = Decimal(str(old)) != Decimal(str(new))
        else:
            changed = old != new
        if changed:
            raise HTTPException(
                409, "Belgeden onaylanan faturanın tutar ve kimlik bilgileri burada değiştirilemez; "
                     "belge taslağından ters kayıt yapıp düzeltin.")
