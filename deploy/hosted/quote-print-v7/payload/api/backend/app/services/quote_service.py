from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from decimal import Decimal, ROUND_HALF_UP
from typing import Any

try:
    from zoneinfo import ZoneInfo
    APP_TIMEZONE = ZoneInfo("Europe/Istanbul")
except Exception:
    APP_TIMEZONE = timezone(timedelta(hours=3))

from fastapi import HTTPException, status
from sqlalchemy import or_, select, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.customer import Customer
from quote_print_author import stamp_quote
from app.models.quote import Quote, QuoteDailyCounter, QuoteItem
from app.schemas.quote import QuoteCreate, QuoteItemCreate, QuoteUpdate

logger = logging.getLogger(__name__)

DECIMAL_FOUR_PLACES = Decimal("0.0001")

CUSTOMER_SNAPSHOT_FIELDS: tuple[tuple[str, str], ...] = (
    ("customer_company_name", "company_name"),
    ("customer_contact_name", "contact_name"),
    ("customer_phone", "phone"),
    ("customer_address", "address"),
    ("customer_email", "email"),
    ("customer_tax_number", "tax_number"),
    ("customer_tax_office", "tax_office"),
)


def round_money(val: Decimal) -> Decimal:
    return val.quantize(DECIMAL_FOUR_PLACES, rounding=ROUND_HALF_UP)


def _norm_str(val: Any, default: str = "") -> str:
    if val is None:
        return default
    s = str(val).replace("\r\n", "\n").strip()
    if not s:
        return default
    s = "\n".join(line.rstrip() for line in s.split("\n")).strip()
    return s if s else default


def _norm_money(val: Decimal | float | int | str | None) -> str | None:
    if val is None:
        return None
    return str(round_money(Decimal(str(val))))


def _norm_rate(val: Decimal | float | int | str | None) -> str | None:
    if val is None:
        return None
    return str(Decimal(str(val)).quantize(Decimal("0.000001"), rounding=ROUND_HALF_UP))


def _norm_pct(val: Decimal | float | int | str | None) -> str:
    if val is None:
        return "0.00"
    return str(Decimal(str(val)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))


def _norm_dt(val: datetime | str | None) -> str | None:
    if val is None:
        return None
    if isinstance(val, str):
        s = val.strip()
        if not s:
            return None
        if s.endswith("Z"):
            s = s[:-1] + "+00:00"
        try:
            dt = datetime.fromisoformat(s)
        except ValueError:
            return s
    else:
        dt = val
    if dt.tzinfo is not None:
        dt = dt.astimezone(timezone.utc).replace(tzinfo=None)
    return dt.replace(microsecond=0).isoformat()


def _norm_product_code(code: str | None, description: str | None) -> str:
    raw = _norm_str(code)
    if not raw or raw == "-":
        return ""
    if "|" in raw:
        from app.services.hikvision_normalizer import normalize_hikvision

        norm = normalize_hikvision(raw, description=description or "")
        if norm.model:
            return norm.model.strip().upper()
        parts = raw.split("|")
        if len(parts) >= 3 and parts[2].strip():
            return parts[2].strip().upper()
        return ""
    return raw


def _item_snapshot_tuple(item_dict: dict[str, Any]) -> tuple[Any, ...]:
    currency = _norm_str(item_dict.get("price_currency"), default="USD").upper()
    src_unit = item_dict.get("source_unit_price")
    if src_unit is None:
        src_unit = item_dict.get("unit_price_usd")
    src_list = item_dict.get("source_list_price")
    if src_list is None and currency == "USD":
        src_list = item_dict.get("list_price_usd")
    eff_list = src_list if src_list is not None else src_unit
    desc = _norm_str(item_dict.get("description"))
    return (
        _norm_product_code(item_dict.get("product_code"), desc),
        desc,
        _norm_money(item_dict.get("quantity")),
        _norm_str(item_dict.get("unit"), default="Adet"),
        currency,
        _norm_money(eff_list),
        _norm_money(src_unit),
        _norm_money(item_dict.get("source_total_price")),
        _norm_money(item_dict.get("unit_price_usd")),
        _norm_money(item_dict.get("unit_price")),
        _norm_pct(item_dict.get("discount_rate")),
        _norm_pct(item_dict.get("vat_rate")),
        _norm_money(item_dict.get("total_price_usd")),
        _norm_money(item_dict.get("total_price")),
    )


def compute_snapshot_fingerprint(data: dict[str, Any]) -> tuple[Any, ...]:
    """
    Computes a canonical, normalized semantic fingerprint of a quote snapshot.
    Used to guarantee:
    - No-op saves (same commercial content, formatting/whitespace/None-vs-empty differences)
      never create unnecessary revisions.
    - Any real change to customer snapshot, header, terms, currency/rates, VAT visibility,
      or ordered line items creates a new revision.
    """
    items = data.get("items") or []
    return (
        int(data["customer_id"]),
        int(data["service_request_id"]) if data.get("service_request_id") is not None else None,
        _norm_str(data.get("title")),
        _norm_str(data.get("description")),
        _norm_str(data.get("customer_company_name")),
        _norm_str(data.get("customer_contact_name")),
        _norm_str(data.get("customer_phone")),
        _norm_str(data.get("customer_address")),
        _norm_str(data.get("customer_email")),
        _norm_str(data.get("customer_tax_number")),
        _norm_str(data.get("customer_tax_office")),
        _norm_money(data.get("subtotal_usd")),
        _norm_money(data.get("subtotal")),
        _norm_money(data.get("vat_total_usd")),
        _norm_money(data.get("vat_total")),
        _norm_money(data.get("total_amount_usd")),
        _norm_money(data.get("total_amount")),
        _norm_rate(data.get("exchange_rate")),
        _norm_dt(data.get("exchange_rate_date")),
        _norm_str(data.get("exchange_rate_source"), default="TCMB"),
        _norm_rate(data.get("eur_exchange_rate")),
        _norm_dt(data.get("eur_exchange_rate_date")),
        _norm_str(data.get("eur_exchange_rate_source")),
        _norm_str(data.get("base_currency"), default="USD").upper(),
        _norm_str(data.get("display_currency"), default="TRY").upper(),
        bool(data.get("prices_include_vat", True)),
        bool(data.get("show_vat", True)),
        _norm_dt(data.get("issued_at")),
        _norm_dt(data.get("valid_until")),
        _norm_str(data.get("delivery_time")),
        _norm_str(data.get("payment_terms")),
        _norm_str(data.get("terms_and_conditions")),
        _norm_str(data.get("notes")),
        tuple(_item_snapshot_tuple(it) for it in items),
    )


def quote_to_snapshot_dict(quote: Quote) -> dict[str, Any]:
    return {
        "customer_id": quote.customer_id,
        "service_request_id": quote.service_request_id,
        "title": quote.title,
        "description": quote.description,
        "customer_company_name": quote.customer_company_name,
        "customer_contact_name": quote.customer_contact_name,
        "customer_phone": quote.customer_phone,
        "customer_address": quote.customer_address,
        "customer_email": quote.customer_email,
        "customer_tax_number": quote.customer_tax_number,
        "customer_tax_office": quote.customer_tax_office,
        "subtotal_usd": quote.subtotal_usd,
        "subtotal": quote.subtotal,
        "vat_total_usd": quote.vat_total_usd,
        "vat_total": quote.vat_total,
        "total_amount_usd": quote.total_amount_usd,
        "total_amount": quote.total_amount,
        "exchange_rate": quote.exchange_rate,
        "exchange_rate_date": quote.exchange_rate_date,
        "exchange_rate_source": quote.exchange_rate_source,
        "eur_exchange_rate": quote.eur_exchange_rate,
        "eur_exchange_rate_date": quote.eur_exchange_rate_date,
        "eur_exchange_rate_source": quote.eur_exchange_rate_source,
        "base_currency": quote.base_currency,
        "display_currency": quote.display_currency,
        "prices_include_vat": quote.prices_include_vat,
        "show_vat": quote.show_vat,
        "issued_at": quote.issued_at,
        "valid_until": quote.valid_until,
        "delivery_time": quote.delivery_time,
        "payment_terms": quote.payment_terms,
        "terms_and_conditions": quote.terms_and_conditions,
        "notes": quote.notes,
        "items": [
            {
                "product_code": item.product_code,
                "description": item.description,
                "quantity": item.quantity,
                "unit": item.unit,
                "price_currency": item.price_currency,
                "source_list_price": item.source_list_price,
                "source_unit_price": item.source_unit_price,
                "source_total_price": item.source_total_price,
                "unit_price_usd": item.unit_price_usd,
                "list_price_usd": item.list_price_usd,
                "discount_rate": item.discount_rate,
                "unit_price": item.unit_price,
                "vat_rate": item.vat_rate,
                "total_price_usd": item.total_price_usd,
                "total_price": item.total_price,
            }
            for item in quote.items
        ],
    }


async def _resolve_customer_snapshot(
    session: AsyncSession, customer_id: int, explicit: dict[str, Any]
) -> dict[str, str | None]:
    result: dict[str, str | None] = {
        quote_field: explicit.get(quote_field)
        for quote_field, _ in CUSTOMER_SNAPSHOT_FIELDS
    }
    if all(v is not None for v in result.values()):
        return result

    customer = await session.get(Customer, customer_id)
    if customer is not None:
        for quote_field, cust_field in CUSTOMER_SNAPSHOT_FIELDS:
            if result.get(quote_field) is None:
                result[quote_field] = getattr(customer, cust_field, None)
    return result


def calculate_canonical_totals(
    items: list[QuoteItemCreate], exchange_rate: Decimal | None, eur_exchange_rate: Decimal | None = None
) -> dict[str, Any]:
    """
    Computes canonical financial totals from item snapshots.
    Preserves precision with Decimal and avoids floating-point inaccuracies.
    """
    zero = Decimal("0")
    subtotal_usd = vat_usd = zero
    native_groups: dict[str, dict[str, Decimal]] = {}
    calculated_items = []
    for item in items:
        currency = item.price_currency
        if currency != "USD" and (not exchange_rate or exchange_rate <= 0):
            raise HTTPException(422, "Döviz satırları için geçerli USD/TRY kuru gereklidir.")
        if currency == "EUR" and (not eur_exchange_rate or eur_exchange_rate <= 0):
            raise HTTPException(422, "EUR satırları için geçerli EUR/TRY kuru gereklidir.")
        native_list = item.source_list_price
        if currency == "USD" and native_list is None:
            native_list = item.list_price_usd
        native_unit = item.source_unit_price
        if native_unit is None:
            native_unit = item.unit_price_usd
        if native_list is not None:
            native_unit = round_money(native_list * (Decimal(1) - item.discount_rate / 100))
        native_sub = round_money(item.quantity * native_unit)
        native_vat = round_money(native_sub * item.vat_rate / 100)
        native_total = native_sub + native_vat
        rate_try = {"USD": exchange_rate or zero, "EUR": eur_exchange_rate or zero, "TRY": Decimal(1)}[currency]
        factor_usd = Decimal(1) if currency == "USD" else rate_try / exchange_rate
        # Convert saved native amounts, not a repeatedly rounded converted unit price.
        sub_usd = round_money(native_sub * factor_usd)
        tax_usd = round_money(native_vat * factor_usd)
        subtotal_usd += sub_usd
        vat_usd += tax_usd
        group = native_groups.setdefault(currency, {"subtotal": zero, "vat": zero, "rate": rate_try})
        group["subtotal"] += native_sub
        group["vat"] += native_vat
        calculated_items.append({
            "product_code": item.product_code, "description": item.description,
            "quantity": item.quantity, "unit": item.unit,
            "price_currency": currency, "source_list_price": native_list,
            "source_unit_price": native_unit, "source_total_price": native_total,
            "unit_price_usd": round_money(native_unit * factor_usd),
            "list_price_usd": round_money(native_list * factor_usd) if native_list is not None else None,
            "discount_rate": item.discount_rate,
            "unit_price": round_money(native_unit * rate_try), "vat_rate": item.vat_rate,
            "total_price_usd": sub_usd + tax_usd,
            "total_price": round_money(native_total * rate_try),
        })
    subtotal_try = sum((round_money(g["subtotal"] * g["rate"]) for g in native_groups.values()), zero)
    vat_try = sum((round_money(g["vat"] * g["rate"]) for g in native_groups.values()), zero)
    total_try = sum((round_money((g["subtotal"] + g["vat"]) * g["rate"]) for g in native_groups.values()), zero)
    return {
        "items": calculated_items, "subtotal_usd": subtotal_usd, "subtotal": subtotal_try,
        "vat_total_usd": vat_usd, "vat_total": vat_try,
        "total_amount_usd": subtotal_usd + vat_usd, "total_amount": total_try,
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
    if any(item.price_currency == "EUR" for item in payload.items):
        if payload.eur_exchange_rate_date is None or not payload.eur_exchange_rate_source:
            raise HTTPException(422, "EUR kur tarihi ve kaynağı gereklidir.")
    if payload.status is not None and payload.status != "draft":
        raise HTTPException(
            status_code=422,
            detail="Yeni teklif doğrudan taslak dışı bir durumda oluşturulamaz.",
        )

    quote_code_base = await generate_next_quote_code_base(session)
    quote_code = f"{quote_code_base}-R0"

    totals = calculate_canonical_totals(payload.items, payload.exchange_rate, payload.eur_exchange_rate)
    customer_snap = await _resolve_customer_snapshot(
        session,
        payload.customer_id,
        {
            "customer_company_name": payload.customer_company_name,
            "customer_contact_name": payload.customer_contact_name,
            "customer_phone": payload.customer_phone,
            "customer_address": payload.customer_address,
            "customer_email": payload.customer_email,
            "customer_tax_number": payload.customer_tax_number,
            "customer_tax_office": payload.customer_tax_office,
        },
    )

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
        customer_company_name=customer_snap["customer_company_name"],
        customer_contact_name=customer_snap["customer_contact_name"],
        customer_phone=customer_snap["customer_phone"],
        customer_address=customer_snap["customer_address"],
        customer_email=customer_snap["customer_email"],
        customer_tax_number=customer_snap["customer_tax_number"],
        customer_tax_office=customer_snap["customer_tax_office"],
        subtotal_usd=totals["subtotal_usd"],
        subtotal=totals["subtotal"],
        vat_total_usd=totals["vat_total_usd"],
        vat_total=totals["vat_total"],
        total_amount_usd=totals["total_amount_usd"],
        total_amount=totals["total_amount"],
        exchange_rate=payload.exchange_rate,
        eur_exchange_rate=payload.eur_exchange_rate,
        eur_exchange_rate_date=payload.eur_exchange_rate_date,
        eur_exchange_rate_source=payload.eur_exchange_rate_source,
        exchange_rate_date=payload.exchange_rate_date,
        exchange_rate_source=payload.exchange_rate_source,
        base_currency=payload.base_currency,
        display_currency=payload.display_currency,
        prices_include_vat=payload.prices_include_vat,
        show_vat=payload.show_vat,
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
            price_currency=item_data["price_currency"],
            source_list_price=item_data["source_list_price"],
            source_unit_price=item_data["source_unit_price"],
            source_total_price=item_data["source_total_price"],
            description=item_data["description"],
            quantity=item_data["quantity"],
            unit=item_data["unit"],
            unit_price_usd=item_data["unit_price_usd"],
            list_price_usd=item_data["list_price_usd"],
            discount_rate=item_data["discount_rate"],
            unit_price=item_data["unit_price"],
            vat_rate=item_data["vat_rate"],
            total_price_usd=item_data["total_price_usd"],
            total_price=item_data["total_price"],
        )
        quote.items.append(item)

    session.add(quote)
    try:
        await stamp_quote(session, quote)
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


async def _fetch_family_chain_desc(session: AsyncSession, chain_root_id: int) -> list[Quote]:
    chain_stmt = (
        select(Quote)
        .where(or_(Quote.id == chain_root_id, Quote.root_quote_id == chain_root_id))
        .order_by(Quote.revision_number.desc())
        .execution_options(populate_existing=True)
    )
    chain_res = await session.execute(chain_stmt)
    return list(chain_res.scalars().all())


async def update_quote(
    session: AsyncSession, quote_id: int, payload: QuoteUpdate
) -> Quote:
    """
    TP-015C Immutable Quote Revision & Snapshot Update:
    - Never mutates an existing saved Quote or QuoteItem row in place.
    - If the normalized candidate snapshot is identical to `source`, returns `source` (no-op).
    - If the normalized candidate snapshot is identical to the latest revision in the family
      (e.g., duplicate click / client retry of the same edit on R0), returns `latest` without
      creating R2.
    - Otherwise creates a new revision with `revision_number = max(revision in family) + 1`,
      `root_quote_id = chain_root_id`, and `parent_quote_id = source.id`.
    """
    source = await get_quote(session, quote_id)

    if source.status == "accepted":
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Kabul edilmiş teklifler ticari geçmiş olarak değiştirilemez ve revize edilemez.",
        )

    update_data = payload.model_dump(exclude_unset=True)
    if not update_data:
        return source

    cand_customer_id = (
        update_data["customer_id"]
        if update_data.get("customer_id") is not None
        else source.customer_id
    )
    cand_service_request_id = (
        update_data["service_request_id"]
        if "service_request_id" in update_data
        else source.service_request_id
    )
    cand_title = (
        update_data["title"]
        if update_data.get("title") is not None
        else source.title
    )
    cand_description = (
        update_data["description"]
        if "description" in update_data
        else source.description
    )

    if cand_customer_id != source.customer_id:
        explicit_cust = {
            qf: update_data.get(qf)
            for qf, _ in CUSTOMER_SNAPSHOT_FIELDS
        }
        cust_snap = await _resolve_customer_snapshot(session, cand_customer_id, explicit_cust)
    else:
        cust_snap = {
            qf: (
                update_data[qf]
                if qf in update_data and update_data[qf] is not None
                else getattr(source, qf)
            )
            for qf, _ in CUSTOMER_SNAPSHOT_FIELDS
        }

    cand_issued_at = (
        update_data["issued_at"]
        if "issued_at" in update_data
        else source.issued_at
    )
    if (
        source.issued_at is None
        and "issued_at" in update_data
        and _norm_dt(cand_issued_at) == _norm_dt(source.created_at)
    ):
        cand_issued_at = None

    cand_valid_until = (
        update_data["valid_until"]
        if "valid_until" in update_data
        else source.valid_until
    )
    cand_delivery_time = (
        update_data["delivery_time"]
        if "delivery_time" in update_data
        else source.delivery_time
    )
    cand_payment_terms = (
        update_data["payment_terms"]
        if "payment_terms" in update_data
        else source.payment_terms
    )
    cand_terms_and_conditions = (
        update_data["terms_and_conditions"]
        if "terms_and_conditions" in update_data
        else source.terms_and_conditions
    )
    cand_notes = (
        update_data["notes"]
        if "notes" in update_data
        else source.notes
    )
    cand_prices_include_vat = (
        update_data["prices_include_vat"]
        if update_data.get("prices_include_vat") is not None
        else source.prices_include_vat
    )
    cand_show_vat = (
        update_data["show_vat"]
        if update_data.get("show_vat") is not None
        else source.show_vat
    )

    cand_exchange_rate = (
        update_data["exchange_rate"]
        if update_data.get("exchange_rate") is not None
        else source.exchange_rate
    )
    cand_exchange_rate_date = (
        update_data["exchange_rate_date"]
        if "exchange_rate_date" in update_data
        else source.exchange_rate_date
    )
    if (
        source.exchange_rate_date is None
        and "exchange_rate_date" in update_data
        and _norm_dt(cand_exchange_rate_date) == _norm_dt(source.created_at)
    ):
        cand_exchange_rate_date = None

    cand_exchange_rate_source = (
        update_data["exchange_rate_source"]
        if update_data.get("exchange_rate_source") is not None
        else source.exchange_rate_source
    )
    cand_eur_exchange_rate = (
        update_data["eur_exchange_rate"]
        if update_data.get("eur_exchange_rate") is not None
        else source.eur_exchange_rate
    )
    cand_eur_exchange_rate_date = (
        update_data["eur_exchange_rate_date"]
        if "eur_exchange_rate_date" in update_data
        else source.eur_exchange_rate_date
    )
    if (
        source.eur_exchange_rate_date is None
        and "eur_exchange_rate_date" in update_data
        and _norm_dt(cand_eur_exchange_rate_date) == _norm_dt(source.created_at)
    ):
        cand_eur_exchange_rate_date = None

    cand_eur_exchange_rate_source = (
        update_data["eur_exchange_rate_source"]
        if update_data.get("eur_exchange_rate_source") is not None
        else source.eur_exchange_rate_source
    )
    cand_base_currency = (
        update_data["base_currency"]
        if update_data.get("base_currency") is not None
        else source.base_currency
    )
    cand_display_currency = (
        update_data["display_currency"]
        if update_data.get("display_currency") is not None
        else source.display_currency
    )

    items_payload = update_data.get("items")
    if items_payload is not None:
        items_to_calc = [
            QuoteItemCreate(**it) if isinstance(it, dict) else it
            for it in items_payload
        ]
    else:
        items_to_calc = [
            QuoteItemCreate(
                product_code=item.product_code,
                description=item.description,
                quantity=item.quantity,
                unit=item.unit,
                unit_price_usd=item.unit_price_usd,
                list_price_usd=item.list_price_usd,
                price_currency=item.price_currency,
                source_list_price=item.source_list_price,
                source_unit_price=item.source_unit_price,
                discount_rate=item.discount_rate,
                vat_rate=item.vat_rate,
            )
            for item in source.items
        ]

    if any(item.price_currency == "EUR" for item in items_to_calc):
        if cand_eur_exchange_rate_date is None or not cand_eur_exchange_rate_source:
            raise HTTPException(422, "EUR kur tarihi ve kaynağı gereklidir.")

    totals = calculate_canonical_totals(
        items_to_calc, cand_exchange_rate, cand_eur_exchange_rate
    )

    candidate_snapshot: dict[str, Any] = {
        "customer_id": cand_customer_id,
        "service_request_id": cand_service_request_id,
        "title": cand_title,
        "description": cand_description,
        "customer_company_name": cust_snap["customer_company_name"],
        "customer_contact_name": cust_snap["customer_contact_name"],
        "customer_phone": cust_snap["customer_phone"],
        "customer_address": cust_snap["customer_address"],
        "customer_email": cust_snap["customer_email"],
        "customer_tax_number": cust_snap["customer_tax_number"],
        "customer_tax_office": cust_snap["customer_tax_office"],
        "subtotal_usd": totals["subtotal_usd"],
        "subtotal": totals["subtotal"],
        "vat_total_usd": totals["vat_total_usd"],
        "vat_total": totals["vat_total"],
        "total_amount_usd": totals["total_amount_usd"],
        "total_amount": totals["total_amount"],
        "exchange_rate": cand_exchange_rate,
        "exchange_rate_date": cand_exchange_rate_date,
        "exchange_rate_source": cand_exchange_rate_source,
        "eur_exchange_rate": cand_eur_exchange_rate,
        "eur_exchange_rate_date": cand_eur_exchange_rate_date,
        "eur_exchange_rate_source": cand_eur_exchange_rate_source,
        "base_currency": cand_base_currency,
        "display_currency": cand_display_currency,
        "prices_include_vat": cand_prices_include_vat,
        "show_vat": cand_show_vat,
        "issued_at": cand_issued_at,
        "valid_until": cand_valid_until,
        "delivery_time": cand_delivery_time,
        "payment_terms": cand_payment_terms,
        "terms_and_conditions": cand_terms_and_conditions,
        "notes": cand_notes,
        "items": totals["items"],
    }

    source_fp = compute_snapshot_fingerprint(quote_to_snapshot_dict(source))
    target_fp = compute_snapshot_fingerprint(candidate_snapshot)

    # 1. No-op check: if nothing semantically changed on the opened revision, return it untouched.
    if target_fp == source_fp:
        return source

    # 2. Fetch revision family to determine max(revision_number) and check duplicate/retry.
    chain_root_id = source.root_quote_id if source.root_quote_id is not None else source.id
    chain = await _fetch_family_chain_desc(session, chain_root_id)
    latest = chain[0]

    # Duplicate/retry check: if the latest revision in the family already has the exact same
    # snapshot fingerprint (e.g. double-click save on R0 after R1 was just created), return latest.
    latest_fp = compute_snapshot_fingerprint(quote_to_snapshot_dict(latest))
    if target_fp == latest_fp:
        return latest

    next_rev_no = latest.revision_number + 1
    new_quote_code = f"{source.quote_code_base}-R{next_rev_no}"

    new_quote = Quote(
        quote_code_base=source.quote_code_base,
        quote_code=new_quote_code,
        revision_number=next_rev_no,
        root_quote_id=chain_root_id,
        parent_quote_id=source.id,
        customer_id=cand_customer_id,
        service_request_id=cand_service_request_id,
        title=cand_title,
        description=cand_description,
        customer_company_name=cust_snap["customer_company_name"],
        customer_contact_name=cust_snap["customer_contact_name"],
        customer_phone=cust_snap["customer_phone"],
        customer_address=cust_snap["customer_address"],
        customer_email=cust_snap["customer_email"],
        customer_tax_number=cust_snap["customer_tax_number"],
        customer_tax_office=cust_snap["customer_tax_office"],
        subtotal_usd=totals["subtotal_usd"],
        subtotal=totals["subtotal"],
        vat_total_usd=totals["vat_total_usd"],
        vat_total=totals["vat_total"],
        total_amount_usd=totals["total_amount_usd"],
        total_amount=totals["total_amount"],
        exchange_rate=cand_exchange_rate,
        eur_exchange_rate=cand_eur_exchange_rate,
        eur_exchange_rate_date=cand_eur_exchange_rate_date,
        eur_exchange_rate_source=cand_eur_exchange_rate_source,
        exchange_rate_date=cand_exchange_rate_date,
        exchange_rate_source=cand_exchange_rate_source,
        base_currency=cand_base_currency,
        display_currency=cand_display_currency,
        prices_include_vat=cand_prices_include_vat,
        show_vat=cand_show_vat,
        status="draft",
        issued_at=cand_issued_at,
        valid_until=cand_valid_until,
        delivery_time=cand_delivery_time,
        payment_terms=cand_payment_terms,
        terms_and_conditions=cand_terms_and_conditions,
        notes=cand_notes,
        is_active=True,
    )

    for item_data in totals["items"]:
        item = QuoteItem(
            product_code=item_data["product_code"],
            price_currency=item_data["price_currency"],
            source_list_price=item_data["source_list_price"],
            source_unit_price=item_data["source_unit_price"],
            source_total_price=item_data["source_total_price"],
            description=item_data["description"],
            quantity=item_data["quantity"],
            unit=item_data["unit"],
            unit_price_usd=item_data["unit_price_usd"],
            list_price_usd=item_data["list_price_usd"],
            discount_rate=item_data["discount_rate"],
            unit_price=item_data["unit_price"],
            vat_rate=item_data["vat_rate"],
            total_price_usd=item_data["total_price_usd"],
            total_price=item_data["total_price"],
        )
        new_quote.items.append(item)

    session.add(new_quote)
    try:
        await stamp_quote(session, new_quote)
        await session.commit()
    except IntegrityError as exc:
        await session.rollback()
        chain_after = await _fetch_family_chain_desc(session, chain_root_id)
        if chain_after:
            latest_after = chain_after[0]
            latest_after_fp = compute_snapshot_fingerprint(
                quote_to_snapshot_dict(latest_after)
            )
            if target_fp == latest_after_fp:
                return latest_after
        logger.error(f"Revision creation collision on update_quote: {exc}")
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Aynı teklif için eşzamanlı revizyon oluşturma çakışması. Lütfen sayfayı yenileyip tekrar deneyin.",
        )

    await session.refresh(new_quote)
    return new_quote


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


async def create_revision(
    session: AsyncSession, quote_id: int, payload: QuoteUpdate | None = None
) -> Quote:
    if payload is not None:
        return await update_quote(session, quote_id, payload)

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

    # Determine chain root and next revision number using max(revision_number) + 1
    chain_root_id = source.root_quote_id if source.root_quote_id is not None else source.id
    chain = await _fetch_family_chain_desc(session, chain_root_id)
    latest = chain[0]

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
        eur_exchange_rate=source.eur_exchange_rate,
        eur_exchange_rate_date=source.eur_exchange_rate_date,
        eur_exchange_rate_source=source.eur_exchange_rate_source,
        exchange_rate_date=source.exchange_rate_date,
        exchange_rate_source=source.exchange_rate_source,
        base_currency=source.base_currency,
        display_currency=source.display_currency,
        prices_include_vat=source.prices_include_vat,
        show_vat=source.show_vat,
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
            price_currency=item.price_currency,
            source_list_price=item.source_list_price,
            source_unit_price=item.source_unit_price,
            source_total_price=item.source_total_price,
            description=item.description,
            quantity=item.quantity,
            unit=item.unit,
            unit_price_usd=item.unit_price_usd,
            list_price_usd=item.list_price_usd,
            discount_rate=item.discount_rate,
            unit_price=item.unit_price,
            vat_rate=item.vat_rate,
            total_price_usd=item.total_price_usd,
            total_price=item.total_price,
        )
        new_quote.items.append(cloned_item)

    session.add(new_quote)
    try:
        await stamp_quote(session, new_quote)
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
