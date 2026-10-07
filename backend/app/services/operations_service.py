"""Operational CRUD with server totals, customer snapshots and soft deletion."""
from __future__ import annotations

from datetime import datetime, timezone
from decimal import Decimal, ROUND_HALF_UP
from uuid import uuid4

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core import roles as role_rules
from app.models.customer import Customer
from app.models.operations import Invoice, InvoiceItem, ServiceRequest, ServiceVisit, ServiceVisitItem
from app.models.product import Product
from app.models.quote import Quote
from app.models.user import User
from app.schemas.operations import (
    SERVICE_RESULT_LABELS, FollowUpCreate, InvoiceCreate, InvoiceUpdate,
    ServiceRequestCreate, ServiceRequestUpdate, VisitCreate, VisitUpdate,
)
from app.services.service_pricing import final_service_total_tl, price_service_v2
from app.services.settings_service import get_standard_fee_try

# v2 serviste sunucu yazar; istemci gönderse de dikkate alınmaz (TP-021).
SERVER_OWNED_V2_FIELDS = {
    "scheduled_date", "actual_date", "status", "technician_name", "duration_minutes",
    "labor_amount_usd", "base_currency", "display_currency",
}


def money(value: Decimal) -> Decimal:
    value = value.quantize(Decimal("0.0001"), rounding=ROUND_HALF_UP)
    if abs(value) >= Decimal("100000000000"):
        raise HTTPException(422, "Hesaplanan tutar desteklenen sınırı aşıyor.")
    return value


async def customer_for(session: AsyncSession, customer_id: int) -> Customer:
    customer = await session.get(Customer, customer_id)
    if customer is None or not customer.is_active:
        raise HTTPException(404, "Aktif müşteri bulunamadı.")
    return customer


def snapshot(record, customer: Customer) -> None:
    for field in ("company_name", "contact_name", "phone", "address"):
        setattr(record, f"customer_{field}", getattr(customer, field))


async def get_record(session: AsyncSession, model, record_id: int, *, include_inactive=False):
    record = await session.get(model, record_id)
    if record is None or (not include_inactive and not record.is_active):
        raise HTTPException(404, "Kayıt bulunamadı.")
    return record


async def list_records(session: AsyncSession, model, *, customer_id=None, status=None, include_inactive=False,
                       **filters):
    statement = select(model)
    if not include_inactive:
        statement = statement.where(model.is_active.is_(True))
    if customer_id is not None:
        statement = statement.where(model.customer_id == customer_id)
    if status is not None:
        statement = statement.where(model.status == status)
    for field, value in filters.items():
        if value is not None:
            statement = statement.where(getattr(model, field) == value)
    return list((await session.scalars(statement.order_by(model.created_at.desc(), model.id.desc()))).all())


async def save(session: AsyncSession, record):
    session.add(record)
    try:
        await session.commit()
    except IntegrityError as exc:
        await session.rollback()
        raise HTTPException(409, "İlişkili kayıt veya belge numarası çakışması.") from exc
    await session.refresh(record)
    return record


async def has_accounting_approval(session: AsyncSession, visit_id: int) -> bool:
    from app.database import Base

    if "accounting_approvals" not in Base.metadata.tables:
        return False
    try:
        from app.models.accounting import AccountingApproval
    except ImportError:
        return False
    return (
        await session.scalar(
            select(AccountingApproval.id).where(AccountingApproval.visit_id == visit_id)
        )
        is not None
    )


async def delete_record(session: AsyncSession, model, record_id: int):
    record = await get_record(session, model, record_id)
    if model is ServiceVisit:
        await session.scalar(select(ServiceVisit).where(ServiceVisit.id == record_id).with_for_update())
        if await has_accounting_approval(session, record_id):
            raise HTTPException(409, "Muhasebe onaylı servis arşivlenemez; kayıt ve fiş korunmalıdır.")
    record.is_active = False
    await save(session, record)
    return {"id": record_id, "is_active": False}


async def check_assignee(session: AsyncSession, user_id: int | None) -> None:
    """Servis talebi yalnız etkin, Servis (ya da Yönetici) yetkili kişiye atanır."""
    if user_id is None:
        return
    user = await session.get(User, user_id)
    if user is None or not user.is_active or not ({"service", "admin"} & set(role_rules.user_roles(user))):
        raise HTTPException(422, "Talep yalnız etkin ve Servis yetkili bir kişiye atanabilir.")


async def create_request(session: AsyncSession, payload: ServiceRequestCreate):
    await customer_for(session, payload.customer_id)
    await check_assignee(session, payload.assigned_user_id)
    return await save(session, ServiceRequest(**payload.model_dump()))


async def update_request(session: AsyncSession, record_id: int, payload: ServiceRequestUpdate):
    record = await get_record(session, ServiceRequest, record_id)
    changes = payload.model_dump(exclude_unset=True)
    if "customer_id" in changes and changes["customer_id"] != record.customer_id:
        await customer_for(session, changes["customer_id"])
        linked_visit = await session.scalar(select(ServiceVisit.id).where(ServiceVisit.service_request_id == record.id).limit(1))
        linked_quote = await session.scalar(select(Quote.id).where(Quote.service_request_id == record.id).limit(1))
        if linked_visit is not None or linked_quote is not None or record.follow_up_of_visit_id is not None:
            raise HTTPException(409, "Ziyaret veya teklif bağlantısı olan talebin müşterisi değiştirilemez.")
    if "assigned_user_id" in changes:
        await check_assignee(session, changes["assigned_user_id"])
    for field, value in changes.items():
        setattr(record, field, value)
    return await save(session, record)


async def validate_visit_request(session: AsyncSession, request_id: int | None, customer_id: int):
    if request_id is not None:
        request = await get_record(session, ServiceRequest, request_id)
        if request.customer_id != customer_id:
            raise HTTPException(409, "Servis talebi ve ziyaret aynı müşteriye ait olmalıdır.")


def _item_rate(record: ServiceVisit, currency: str) -> Decimal | None:
    if currency == "TRY":
        return None
    rate = record.exchange_rate if currency == "USD" else record.eur_exchange_rate
    if not rate or rate <= 0:
        # Uydurma kur yok: dövizli kalemde kayıt anının kuru zorunludur.
        raise HTTPException(422, f"{currency} kalem için geçerli {currency}/TRY kuru bulunamadı.")
    return Decimal(rate)


def calculate_visit_v2(record: ServiceVisit, item_data: list[dict] | None = None):
    if item_data is not None:
        record.items = [ServiceVisitItem(**data) for data in item_data]
    if record.charge_type != "paid":
        # Ücretsiz servis: işçilik sıfır; malzemeler kendiliğinden ücretsiz sayılmaz.
        record.labor_amount_try = Decimal(0)
        record.service_discount_rate = Decimal(0)
    lines: list[tuple[Decimal, Decimal]] = []
    for item in record.items:
        currency = (item.price_currency or "USD").upper()
        if item.unit_list_price is None:
            raise HTTPException(422, f"{item.material_name}: birim fiyat (liste) bulunamadı.")
        unit_net = money(Decimal(item.unit_list_price) * (Decimal(100) - Decimal(item.discount_rate or 0)) / Decimal(100))
        rate = _item_rate(record, currency)
        item.price_currency = currency
        item.unit_net_price = unit_net
        item.exchange_rate_used = rate
        lines.append((Decimal(item.quantity), unit_net * rate if rate else unit_net))
    pricing = price_service_v2(
        lines=lines,
        labor_base_try=record.labor_amount_try or Decimal(0),
        service_discount_rate=record.service_discount_rate,
        material_discount_rate=record.material_discount_rate,
        vat_rate=record.vat_rate,
    )
    for item, unit_tl, line_tl in zip(record.items, pricing.line_units_tl, pricing.line_totals_tl):
        item.unit_price = Decimal(unit_tl)
        item.total_price = Decimal(line_tl)
        # USD sütunları v1 içindir; v2'de yalnız USD kalemde anlamlıdır.
        item.unit_price_usd = item.unit_net_price if item.price_currency == "USD" else Decimal(0)
        item.total_price_usd = money(item.unit_price_usd * Decimal(item.quantity))
    record.material_subtotal_try = Decimal(pricing.material_subtotal_tl)
    record.material_discount_try = Decimal(pricing.material_discount_tl)
    record.material_total = Decimal(pricing.material_tl)
    record.labor_discount_try = Decimal(pricing.labor_discount_tl)
    record.labor_amount = Decimal(pricing.labor_tl)
    record.vat_total = Decimal(pricing.vat_tl)
    record.grand_total = Decimal(pricing.grand_total_tl)
    record.material_total_usd = record.labor_amount_usd = Decimal(0)
    record.vat_total_usd = record.grand_total_usd = Decimal(0)


def calculate_visit(record: ServiceVisit, item_data: list[dict] | None = None):
    if record.pricing_version == 2:
        return calculate_visit_v2(record, item_data)
    rate = record.exchange_rate or Decimal(0)
    if item_data is not None:
        record.items = [ServiceVisitItem(**data) for data in item_data]
    material = Decimal(0)
    for item in record.items:
        item.total_price_usd = money(item.quantity * item.unit_price_usd)
        item.unit_price = money(item.unit_price_usd * rate)
        item.total_price = money(item.total_price_usd * rate)
        material += item.total_price_usd
    record.material_total_usd = money(material)
    record.material_total = money(material * rate)
    record.labor_amount = money(record.labor_amount_usd * rate)
    subtotal = material + record.labor_amount_usd
    record.vat_total_usd = money(subtotal * record.vat_rate / Decimal(100))
    record.vat_total = money(record.vat_total_usd * rate)
    record.grand_total_usd = money(subtotal + record.vat_total_usd)
    # TP-019D: grand_total = müşteriye ve cariye giden tek servis bedeli
    # (50 TL'ye yuvarlanmış final TL). Ham TL karşılığı saklanmaz.
    record.grand_total = Decimal(final_service_total_tl(
        items=record.items,
        exchange_rate=rate,
        vat_rate=record.vat_rate,
        raw_material_try=record.material_total,
        raw_labor_try=record.labor_amount,
        raw_vat_try=record.vat_total,
        raw_grand_try=record.grand_total_usd * rate,
    ))


_ITEM_DEFAULTS = {
    "product_code": None, "quantity": Decimal(1), "unit_price_usd": Decimal(0),
    "product_id": None, "price_currency": "USD", "unit_list_price": None, "discount_rate": Decimal(0),
}


def _pick(data: dict, keys: tuple[str, ...]) -> dict:
    # PUT gövdesi exclude_unset ile gelir; gönderilmeyen alan şema varsayılanını alır.
    return {k: data.get(k, _ITEM_DEFAULTS.get(k)) for k in keys}


def _v1_item(data: dict) -> dict:
    # Eski form yalnız USD birim fiyat gönderir; v2 alanları v1 kalemde yok sayılır.
    return _pick(data, ("product_code", "material_name", "quantity", "unit_price_usd"))


def _v2_item(data: dict) -> dict:
    return _pick(data, (
        "product_id", "product_code", "material_name", "quantity",
        "price_currency", "unit_list_price", "discount_rate", "unit",
    ))


def catalog_service_price(product: Product) -> tuple[str, Decimal]:
    """Servis formunun katalog fiyatı (Flutter ``ServiceMaterialSelection``):
    liste fiyatı kendi para biriminde, yoksa servis USD fiyatı."""
    currency = (product.price_currency or "").upper()
    if product.list_price and product.list_price > 0 and currency in ("USD", "EUR", "TRY"):
        return currency, Decimal(product.list_price)
    return "USD", Decimal(product.service_price_usd or 0)


async def lock_catalog_prices(session: AsyncSession, items: list[dict], keep: dict | None = None) -> None:
    """Katalog kalemin fiyatı elle değiştirilemez; personel yalnız iskonto verir.

    Düzenlemede formda zaten olan ürün kayıt anındaki fiyatını korur (snapshot).
    Katalogda fiyatı olmayan ürün ve katalog dışı kalem fiyatı serbesttir.
    """
    ids = {item["product_id"] for item in items if item.get("product_id")}
    if not ids:
        return
    products = {p.id: p for p in (await session.scalars(select(Product).where(Product.id.in_(ids)))).all()}
    for item in items:
        product_id = item.get("product_id")
        if not product_id:
            continue
        if keep and product_id in keep:
            item["price_currency"], item["unit_list_price"] = keep[product_id]
            continue
        product = products.get(product_id)
        if product is None:
            item["product_id"] = None  # katalogda yok: katalog dışı kalem sayılır
            continue
        currency, price = catalog_service_price(product)
        if price > 0:
            item["price_currency"], item["unit_list_price"] = currency, price


def _follow_up_request(visit: ServiceVisit, payload: FollowUpCreate) -> ServiceRequest:
    label = SERVICE_RESULT_LABELS.get(visit.service_result or "", "Takip")
    return ServiceRequest(
        customer_id=visit.customer_id,
        title=payload.title or f"Takip: {visit.service_code} · {label}",
        description=payload.reason,
        status="new",
        priority=payload.priority,
        location=visit.customer_address,
        scheduled_date=payload.scheduled_date,
        follow_up_of_visit_id=visit.id,
        needed_parts=payload.needed_parts,
        assigned_user_id=payload.assigned_user_id,
    )


async def create_follow_up(session: AsyncSession, visit_id: int, payload: FollowUpCreate) -> ServiceRequest:
    """Kapanmış servisten sonradan takip talebi ("Bu servisten yeni takip talebi oluştur")."""
    visit = await get_record(session, ServiceVisit, visit_id)
    if visit.status != "completed":
        raise HTTPException(409, "Takip talebi yalnız kapanmış servisten açılır.")
    # Sonuç sınırı yok (müşteri sonradan arayabilir); ama aynı servisten
    # ikinci açık takip talebi açılmaz (çift tıklama / mükerrer talep).
    open_follow_up = await session.scalar(select(ServiceRequest.id).where(
        ServiceRequest.follow_up_of_visit_id == visit.id, ServiceRequest.is_active.is_(True),
        ServiceRequest.status.in_(("new", "quoted", "in_progress"))).limit(1))
    if open_follow_up is not None:
        raise HTTPException(409, "Bu servisten açılmış açık bir takip talebi zaten var.")
    await check_assignee(session, payload.assigned_user_id)
    return await save(session, _follow_up_request(visit, payload))


async def create_visit(session: AsyncSession, payload: VisitCreate, user=None):
    customer = await customer_for(session, payload.customer_id)
    await validate_visit_request(session, payload.service_request_id, payload.customer_id)
    follow_up = payload.follow_up
    if follow_up is not None:
        await check_assignee(session, follow_up.assigned_user_id)
    if payload.pricing_version == 2:
        values = payload.model_dump(exclude={"items", "follow_up"} | SERVER_OWNED_V2_FIELDS)
        now = datetime.now(timezone.utc)
        record = ServiceVisit(**values, service_code=f"pending-{uuid4().hex}", items=[])
        # Gerçekleşen servis: kayıt anı ve giriş yapan teknisyen sunucudan gelir.
        record.status = "completed"
        record.scheduled_date = now
        record.actual_date = now
        record.technician_user_id = getattr(user, "id", None)
        record.technician_name = (getattr(user, "full_name", None) or getattr(user, "username", None))
        record.standard_fee_try = await get_standard_fee_try(session)
        snapshot(record, customer)
        items = [_v2_item(item.model_dump()) for item in payload.items]
        await lock_catalog_prices(session, items)
        calculate_visit(record, items)
        session.add(record)
        await session.flush()
        record.service_code = f"SRV{datetime.now(timezone.utc):%y%m%d}-{record.id:06d}"
        if follow_up is not None:
            # Servis kapanır; takip talebi aynı işlemde eski servise bağlanır.
            session.add(_follow_up_request(record, follow_up))
        return await save(session, record)
    values = payload.model_dump(exclude={"items", "labor_amount_try", "service_discount_rate",
                                         "material_discount_rate", "eur_exchange_rate", "eur_exchange_rate_date",
                                         "follow_up"})
    record = ServiceVisit(**values, service_code=f"pending-{uuid4().hex}", items=[])
    snapshot(record, customer)
    calculate_visit(record, [_v1_item(item.model_dump()) for item in payload.items])
    session.add(record)
    await session.flush()
    record.service_code = f"SRV{datetime.now(timezone.utc):%y%m%d}-{record.id:06d}"
    if follow_up is not None and record.status == "completed":
        session.add(_follow_up_request(record, follow_up))
    return await save(session, record)


async def update_visit(session: AsyncSession, record_id: int, payload: VisitUpdate):
    record = await get_record(session, ServiceVisit, record_id)
    await session.scalar(select(ServiceVisit).where(ServiceVisit.id == record_id).with_for_update())
    changes = payload.model_dump(exclude_unset=True)
    if await has_accounting_approval(session, record_id):
        raise HTTPException(409, "Muhasebe onaylı servis değiştirilemez; onay fişi korunmalıdır.")
    if record.status == "completed" and "service_result" in changes and changes["service_result"] is None:
        raise HTTPException(422, "Tamamlanmış servisin sonucu boş bırakılamaz.")
    customer_id = changes.get("customer_id", record.customer_id)
    request_id = changes.get("service_request_id", record.service_request_id)
    if customer_id != record.customer_id:
        snapshot(record, await customer_for(session, customer_id))
    if customer_id != record.customer_id or "service_request_id" in changes:
        await validate_visit_request(session, request_id, customer_id)
    items = changes.pop("items", None)
    result = changes.get("service_result", record.service_result)
    note = changes.get("result_note", record.result_note)
    if result == "other" and not note:
        raise HTTPException(422, "Servis sonucu 'Diğer' ise açıklama yazılmalıdır.")
    if record.pricing_version == 2:
        # İlk kayıt zamanı, teknisyen, durum ve standart bedel snapshot'ı korunur.
        for field in SERVER_OWNED_V2_FIELDS:
            changes.pop(field, None)
        if items is not None:
            items = [_v2_item(item) for item in items]
            keep = {item.product_id: (item.price_currency, item.unit_list_price)
                    for item in record.items if item.product_id and item.unit_list_price is not None}
            await lock_catalog_prices(session, items, keep)
    else:
        for field in ("labor_amount_try", "service_discount_rate", "material_discount_rate",
                      "eur_exchange_rate", "eur_exchange_rate_date"):
            changes.pop(field, None)
        items = [_v1_item(item) for item in items] if items is not None else None
    for field, value in changes.items():
        setattr(record, field, value)
    calculate_visit(record, items)
    return await save(session, record)


def calculate_invoice(record: Invoice, item_data: list[dict]):
    record.items = [InvoiceItem(**data, total_price=money(data["quantity"] * data["unit_price"])) for data in item_data]
    record.total_amount = money(sum((item.total_price for item in record.items), Decimal(0)))


async def number_invoice(session: AsyncSession, record: Invoice):
    session.add(record)
    await session.flush()
    record.invoice_number = f"FAT{datetime.now(timezone.utc):%y%m%d}-{record.id:06d}"


async def create_invoice(session: AsyncSession, payload: InvoiceCreate):
    customer = await customer_for(session, payload.customer_id)
    record = Invoice(**payload.model_dump(exclude={"items"}), invoice_number=f"pending-{uuid4().hex}")
    snapshot(record, customer)
    calculate_invoice(record, [item.model_dump() for item in payload.items])
    await number_invoice(session, record)
    return await save(session, record)


async def update_invoice(session: AsyncSession, record_id: int, payload: InvoiceUpdate):
    record = await get_record(session, Invoice, record_id)
    changes = payload.model_dump(exclude_unset=True)
    if "customer_id" in changes and changes["customer_id"] != record.customer_id:
        if record.quote_id is not None:
            raise HTTPException(409, "Tekliften oluşan faturanın müşterisi değiştirilemez.")
        snapshot(record, await customer_for(session, changes["customer_id"]))
    items = changes.pop("items", None)
    for field, value in changes.items():
        setattr(record, field, value)
    if items is not None:
        calculate_invoice(record, items)
    return await save(session, record)


async def invoice_for_quote(session: AsyncSession, quote_id: int) -> Invoice | None:
    record = await session.scalar(select(Invoice).where(Invoice.quote_id == quote_id))
    if record is not None and not record.is_active:
        raise HTTPException(409, "Bu teklifin arşivlenmiş faturası var; ikinci fatura oluşturulamaz.")
    return record


async def create_invoice_from_quote(session: AsyncSession, quote_id: int):
    existing = await invoice_for_quote(session, quote_id)
    if existing is not None:
        return existing
    quote = await get_record(session, Quote, quote_id)
    customer = await customer_for(session, quote.customer_id)
    if quote.display_currency != "TRY" or not quote.exchange_rate or quote.exchange_rate <= 0:
        raise HTTPException(409, "Fatura için teklifin geçerli USD/TRY kur snapshotı bulunmalıdır.")
    record = Invoice(
        customer_id=quote.customer_id, quote_id=quote.id,
        invoice_number=f"pending-{uuid4().hex}", title=quote.title,
        status="draft", notes=quote.notes, currency="TRY",
        exchange_rate=quote.exchange_rate, exchange_rate_date=quote.exchange_rate_date,
        exchange_rate_source=quote.exchange_rate_source,
        total_amount=quote.total_amount, items=[],
    )
    snapshot(record, customer)
    # Use the quote's saved customer and financial data, never current catalog prices.
    for field in ("company_name", "contact_name", "phone", "address"):
        value = getattr(quote, f"customer_{field}")
        if value is not None:
            setattr(record, f"customer_{field}", value)
    for item in quote.items:
        record.items.append(InvoiceItem(
            description=item.description, quantity=item.quantity,
            unit_price=money(item.total_price / item.quantity) if item.quantity else Decimal(0),
            total_price=item.total_price,
        ))
    try:
        await number_invoice(session, record)
        return await save(session, record)
    except (IntegrityError, HTTPException) as exc:
        await session.rollback()
        existing = await invoice_for_quote(session, quote_id)
        if existing is not None:
            return existing
        if isinstance(exc, HTTPException):
            raise
        raise HTTPException(409, "Teklif faturası eşzamanlı oluşturuldu; listeyi yenileyin.") from exc
