from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from decimal import Decimal, ROUND_HALF_UP

try:
    from zoneinfo import ZoneInfo
    APP_TIMEZONE = ZoneInfo("Europe/Istanbul")
except Exception:
    APP_TIMEZONE = timezone(timedelta(hours=3))

from fastapi import HTTPException, status
from sqlalchemy import or_, select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.quote import Quote, QuoteDailyCounter, QuoteItem
from app.schemas.quote import QuoteCreate, QuoteItemCreate, QuoteUpdate

logger = logging.getLogger(__name__)

DECIMAL_FOUR_PLACES = Decimal("0.0001")


def round_money(val: Decimal) -> Decimal:
    return val.quantize(DECIMAL_FOUR_PLACES, rounding=ROUND_HALF_UP)


def calculate_canonical_totals(
    items: list[QuoteItemCreate], exchange_rate: Decimal | None
) -> dict[str, Any]:
    """
    Computes canonical financial totals from item snapshots.
    Preserves precision with Decimal and avoids floating-point inaccuracies.
    """
    total_subtotal_usd = Decimal("0")
    total_vat_usd = Decimal("0")

    calculated_items: list[dict[str, Any]] = []

    for item in items:
        qty = Decimal(str(item.quantity))
        price_usd = Decimal(str(item.unit_price_usd))
        vat_rate = Decimal(str(item.vat_rate))

        item_sub_usd = round_money(qty * price_usd)
        item_vat_usd = round_money(item_sub_usd * (vat_rate / Decimal("100")))
        item_total_usd = item_sub_usd + item_vat_usd

        if exchange_rate and exchange_rate > 0:
            rate = Decimal(str(exchange_rate))
            item_unit_try = round_money(price_usd * rate)
            item_total_try = round_money(item_total_usd * rate)
        else:
            item_unit_try = Decimal("0")
            item_total_try = Decimal("0")

        total_subtotal_usd += item_sub_usd
        total_vat_usd += item_vat_usd

        calculated_items.append(
            {
                "product_code": item.product_code,
                "description": item.description,
                "quantity": qty,
                "unit": item.unit,
                "unit_price_usd": price_usd,
                "unit_price": item_unit_try,
                "vat_rate": vat_rate,
                "total_price_usd": item_total_usd,
                "total_price": item_total_try,
            }
        )

    total_amount_usd = total_subtotal_usd + total_vat_usd

    if exchange_rate and exchange_rate > 0:
        rate = Decimal(str(exchange_rate))
        total_subtotal_try = round_money(total_subtotal_usd * rate)
        total_vat_try = round_money(total_vat_usd * rate)
        total_amount_try = round_money(total_amount_usd * rate)
    else:
        total_subtotal_try = Decimal("0")
        total_vat_try = Decimal("0")
        total_amount_try = Decimal("0")

    return {
        "items": calculated_items,
        "subtotal_usd": total_subtotal_usd,
        "subtotal": total_subtotal_try,
        "vat_total_usd": total_vat_usd,
        "vat_total": total_vat_try,
        "total_amount_usd": total_amount_usd,
        "total_amount": total_amount_try,
    }


async def generate_next_quote_code_base(session: AsyncSession) -> str:
    """
    Atomically generates the next daily sequence number using quote_daily_counters.
    Deterministic format: GUDE{YYMMDD}{SEQ} starting at 1001 each day in Europe/Istanbul timezone.
    Uses atomic UPSERT with RETURNING for PostgreSQL and SQLite (>= 3.35).
    """
    now_tz = datetime.now(APP_TIMEZONE)
    day_prefix = now_tz.strftime("%y%m%d")

    stmt = text(
        """
        INSERT INTO quote_daily_counters (day_prefix, last_seq)
        VALUES (:day_prefix, 1001)
        ON CONFLICT (day_prefix)
        DO UPDATE SET last_seq = quote_daily_counters.last_seq + 1
        RETURNING last_seq
        """
    )
    result = await session.execute(stmt, {"day_prefix": day_prefix})
    seq = result.scalar_one()
    return f"GUDE{day_prefix}{seq}"


async def create_quote(session: AsyncSession, payload: QuoteCreate) -> Quote:
    if payload.status is not None and payload.status != "draft":
        raise HTTPException(
            status_code=422,
            detail="Yeni teklif doğrudan taslak dışı bir durumda oluşturulamaz.",
        )

    quote_code_base = await generate_next_quote_code_base(session)
    quote_code = f"{quote_code_base}-R0"

    totals = calculate_canonical_totals(payload.items, payload.exchange_rate)

    quote = Quote(
        quote_code_base=quote_code_base,
        quote_code=quote_code,
        revision_number=0,
        root_quote_id=None,
        parent_quote_id=None,
        customer_id=payload.customer_id,
        service_request_id=payload.service_request_id,
        title=payload.title,
        description=payload.description,
        customer_company_name=payload.customer_company_name,
        customer_contact_name=payload.customer_contact_name,
        customer_phone=payload.customer_phone,
        customer_address=payload.customer_address,
        customer_email=payload.customer_email,
        customer_tax_number=payload.customer_tax_number,
        customer_tax_office=payload.customer_tax_office,
        subtotal_usd=totals["subtotal_usd"],
        subtotal=totals["subtotal"],
        vat_total_usd=totals["vat_total_usd"],
        vat_total=totals["vat_total"],
        total_amount_usd=totals["total_amount_usd"],
        total_amount=totals["total_amount"],
        exchange_rate=payload.exchange_rate,
        exchange_rate_date=payload.exchange_rate_date,
        exchange_rate_source=payload.exchange_rate_source,
        base_currency=payload.base_currency,
        display_currency=payload.display_currency,
        prices_include_vat=payload.prices_include_vat,
        status="draft",
        issued_at=payload.issued_at,
        valid_until=payload.valid_until,
        delivery_time=payload.delivery_time,
        payment_terms=payload.payment_terms,
        terms_and_conditions=payload.terms_and_conditions,
        notes=payload.notes,
        is_active=True,
    )

    for item_data in totals["items"]:
        item = QuoteItem(
            product_code=item_data["product_code"],
            description=item_data["description"],
            quantity=item_data["quantity"],
            unit=item_data["unit"],
            unit_price_usd=item_data["unit_price_usd"],
            unit_price=item_data["unit_price"],
            vat_rate=item_data["vat_rate"],
            total_price_usd=item_data["total_price_usd"],
            total_price=item_data["total_price"],
        )
        quote.items.append(item)

    session.add(quote)
    try:
        await session.commit()
    except IntegrityError as exc:
        await session.rollback()
        logger.error(f"Quote creation collision: {exc}")
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Teklif kodu çakışması meydana geldi. Lütfen tekrar deneyin.",
        )

    await session.refresh(quote)
    return quote


async def get_quote(
    session: AsyncSession, quote_id: int, include_inactive: bool = False
) -> Quote:
    stmt = select(Quote).where(Quote.id == quote_id)
    if not include_inactive:
        stmt = stmt.where(Quote.is_active.is_(True))

    result = await session.execute(stmt)
    quote = result.scalar_one_or_none()
    if not quote:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Teklif bulunamadı",
        )
    return quote


async def list_quotes(
    session: AsyncSession,
    include_inactive: bool = False,
    customer_id: int | None = None,
    quote_status: str | None = None,
) -> list[Quote]:
    stmt = select(Quote)
    if not include_inactive:
        stmt = stmt.where(Quote.is_active.is_(True))
    if customer_id is not None:
        stmt = stmt.where(Quote.customer_id == customer_id)
    if quote_status is not None:
        stmt = stmt.where(Quote.status == quote_status)

    stmt = stmt.order_by(Quote.created_at.desc())
    result = await session.execute(stmt)
    return list(result.scalars().all())


async def update_quote(
    session: AsyncSession, quote_id: int, payload: QuoteUpdate
) -> Quote:
    quote = await get_quote(session, quote_id)

    if quote.status != "draft":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Gönderilmiş veya nihai durumdaki tekliflerin içeriği doğrudan değiştirilemez. Lütfen yeni bir revizyon oluşturun.",
        )

    update_data = payload.model_dump(exclude_unset=True)

    items_payload = update_data.pop("items", None)

    for field, value in update_data.items():
        if hasattr(quote, field) and value is not None:
            setattr(quote, field, value)

    if items_payload is not None:
        items_to_calc = [QuoteItemCreate(**it) for it in items_payload]
        effective_rate = quote.exchange_rate
        totals = calculate_canonical_totals(items_to_calc, effective_rate)

        quote.subtotal_usd = totals["subtotal_usd"]
        quote.subtotal = totals["subtotal"]
        quote.vat_total_usd = totals["vat_total_usd"]
        quote.vat_total = totals["vat_total"]
        quote.total_amount_usd = totals["total_amount_usd"]
        quote.total_amount = totals["total_amount"]

        quote.items.clear()
        for item_data in totals["items"]:
            item = QuoteItem(
                product_code=item_data["product_code"],
                description=item_data["description"],
                quantity=item_data["quantity"],
                unit=item_data["unit"],
                unit_price_usd=item_data["unit_price_usd"],
                unit_price=item_data["unit_price"],
                vat_rate=item_data["vat_rate"],
                total_price_usd=item_data["total_price_usd"],
                total_price=item_data["total_price"],
            )
            quote.items.append(item)

    await session.commit()
    await session.refresh(quote)
    return quote


async def update_quote_status(
    session: AsyncSession, quote_id: int, new_status: str
) -> Quote:
    quote = await get_quote(session, quote_id)

    curr = quote.status
    target = new_status

    allowed_transitions = {
        "draft": ["sent", "expired"],
        "sent": ["accepted", "rejected", "expired"],
    }

    if curr not in allowed_transitions or target not in allowed_transitions[curr]:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Geçersiz durum geçişi: '{curr}' durumundan '{target}' durumuna geçilemez.",
        )

    quote.status = target
    if target == "sent" and quote.locked_at is None:
        quote.locked_at = datetime.now(timezone.utc)

    await session.commit()
    await session.refresh(quote)
    return quote


async def create_revision(session: AsyncSession, quote_id: int) -> Quote:
    source = await get_quote(session, quote_id, include_inactive=True)

    if source.status == "draft":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Taslak durumundaki teklif doğrudan düzenlenebilir; yeni revizyon açılamaz.",
        )
    if source.status == "accepted":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Kabul edilmiş teklifler ticari geçmiş olarak değiştirilemez ve revize edilemez.",
        )

    # Allowed: sent, rejected, expired
    if source.status not in ["sent", "rejected", "expired"]:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"'{source.status}' durumundaki tekliften yeni revizyon açılamaz.",
        )

    # Determine chain root
    chain_root_id = source.root_quote_id if source.root_quote_id is not None else source.id

    # Retrieve all revisions in the chain regardless of is_active to determine latest
    chain_stmt = (
        select(Quote)
        .where(or_(Quote.id == chain_root_id, Quote.root_quote_id == chain_root_id))
        .order_by(Quote.revision_number.desc())
    )
    chain_res = await session.execute(chain_stmt)
    chain = list(chain_res.scalars().all())

    latest = chain[0]

    # No-branching rule: Can only branch from current latest revision
    if source.id != latest.id:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Yalnızca zincirin en son revizyonu üzerinden yeni revizyon oluşturulabilir.",
        )

    next_rev_no = latest.revision_number + 1
    new_quote_code = f"{source.quote_code_base}-R{next_rev_no}"

    new_quote = Quote(
        quote_code_base=source.quote_code_base,
        quote_code=new_quote_code,
        revision_number=next_rev_no,
        root_quote_id=chain_root_id,
        parent_quote_id=source.id,
        customer_id=source.customer_id,
        service_request_id=source.service_request_id,
        title=source.title,
        description=source.description,
        customer_company_name=source.customer_company_name,
        customer_contact_name=source.customer_contact_name,
        customer_phone=source.customer_phone,
        customer_address=source.customer_address,
        customer_email=source.customer_email,
        customer_tax_number=source.customer_tax_number,
        customer_tax_office=source.customer_tax_office,
        subtotal_usd=source.subtotal_usd,
        subtotal=source.subtotal,
        vat_total_usd=source.vat_total_usd,
        vat_total=source.vat_total,
        total_amount_usd=source.total_amount_usd,
        total_amount=source.total_amount,
        exchange_rate=source.exchange_rate,
        exchange_rate_date=source.exchange_rate_date,
        exchange_rate_source=source.exchange_rate_source,
        base_currency=source.base_currency,
        display_currency=source.display_currency,
        prices_include_vat=source.prices_include_vat,
        status="draft",
        issued_at=source.issued_at,
        valid_until=source.valid_until,
        delivery_time=source.delivery_time,
        payment_terms=source.payment_terms,
        terms_and_conditions=source.terms_and_conditions,
        notes=source.notes,
        is_active=True,
    )

    for item in source.items:
        cloned_item = QuoteItem(
            product_code=item.product_code,
            description=item.description,
            quantity=item.quantity,
            unit=item.unit,
            unit_price_usd=item.unit_price_usd,
            unit_price=item.unit_price,
            vat_rate=item.vat_rate,
            total_price_usd=item.total_price_usd,
            total_price=item.total_price,
        )
        new_quote.items.append(cloned_item)

    session.add(new_quote)
    try:
        await session.commit()
    except IntegrityError as exc:
        await session.rollback()
        logger.error(f"Revision creation collision: {exc}")
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Aynı teklif için eşzamanlı revizyon oluşturma çakışması. Lütfen sayfayı yenileyip tekrar deneyin.",
        )

    await session.refresh(new_quote)
    return new_quote


async def get_revision_chain(session: AsyncSession, quote_id: int) -> list[Quote]:
    source = await get_quote(session, quote_id, include_inactive=True)
    chain_root_id = source.root_quote_id if source.root_quote_id is not None else source.id

    stmt = (
        select(Quote)
        .where(or_(Quote.id == chain_root_id, Quote.root_quote_id == chain_root_id))
        .order_by(Quote.revision_number.asc())
    )
    res = await session.execute(stmt)
    return list(res.scalars().all())


async def delete_quote(session: AsyncSession, quote_id: int) -> dict[str, Any]:
    quote = await get_quote(session, quote_id)
    quote.is_active = False
    await session.commit()
    return {"status": "ok", "message": "Teklif arşivlendi", "id": quote_id}
