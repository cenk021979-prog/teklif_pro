from decimal import Decimal
from uuid import uuid4

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.accounting import AccountingApproval, AccountMovement, IncomingInvoice
from app.models.operations import ServiceVisit
from app.schemas.accounting import (
    AccountingServiceResponse, ApprovalCreate, ApprovalResponse, BalanceResponse,
    IncomingInvoiceCreate, PaymentCreate,
)
from app.schemas.operations import VisitResponse
from app.services.operations_service import customer_for, get_record, save


async def list_services(session: AsyncSession):
    visits = (await session.scalars(select(ServiceVisit).where(ServiceVisit.status == "completed", ServiceVisit.is_active.is_(True)).order_by(ServiceVisit.id.desc()))).all()
    approvals = {a.visit_id: a for a in (await session.scalars(select(AccountingApproval))).all()}
    return [AccountingServiceResponse(
        visit_id=v.id, service_code=v.service_code, customer_id=v.customer_id,
        customer_name=v.customer_company_name or f"Müşteri #{v.customer_id}",
        charge_type=v.charge_type, grand_total_usd=float(v.grand_total_usd), grand_total=float(v.grand_total),
        # v2: kurlar kayıtta doğrulandı ve kalemlerde saklı; TL kalemde kur gerekmez.
        has_exchange_rate=bool(v.pricing_version == 2 or (v.exchange_rate and v.exchange_rate > 0)),
        completed_date=v.actual_date or v.scheduled_date,
        approval=ApprovalResponse.model_validate(approvals[v.id]) if v.id in approvals else None,
    ) for v in visits]


def _check_approval_replay(record: AccountingApproval, payload: ApprovalCreate):
    if record.currency != payload.currency or record.eur_per_usd != payload.eur_per_usd or record.conversion_note != payload.conversion_note:
        raise HTTPException(409, "Bu servis farklı muhasebe bilgileriyle onaylanmış; mevcut fişi görüntüleyin.")
    return record


async def approve_service(session: AsyncSession, visit_id: int, payload: ApprovalCreate):
    existing = await session.scalar(select(AccountingApproval).where(AccountingApproval.visit_id == visit_id))
    if existing is not None:
        return _check_approval_replay(existing, payload)
    visit = await session.scalar(select(ServiceVisit).where(ServiceVisit.id == visit_id).with_for_update())
    if visit is None or not visit.is_active:
        raise HTTPException(404, "Servis bulunamadı.")
    if visit.status != "completed":
        raise HTTPException(409, "Yalnız tamamlanan servis muhasebeye onaylanabilir.")
    # TP-019D: servisin tek gerçek bedeli müşteri belgesindeki final TL
    # tutarıdır; cariye başka para birimi veya ham tutar yazılmaz.
    if payload.currency != "TRY":
        raise HTTPException(422, "Servis cari kaydı yalnız TL final servis bedeliyle yapılır.")
    amount = Decimal(0)
    if visit.pricing_version == 2:
        # TP-021: kesinleşmiş final TL; ücretsiz serviste de malzeme bedeli olabilir.
        amount = visit.grand_total
    elif visit.charge_type == "paid":
        if not visit.exchange_rate or visit.exchange_rate <= 0:
            raise HTTPException(409, "Servis bedeli için serviste kayıtlı geçerli USD/TRY kuru bulunmalıdır.")
        amount = visit.grand_total
    record = AccountingApproval(
        visit_id=visit.id, customer_id=visit.customer_id,
        customer_name=visit.customer_company_name or f"Müşteri #{visit.customer_id}",
        service_code=visit.service_code, charge_type=visit.charge_type,
        currency=payload.currency, amount=amount, eur_per_usd=payload.eur_per_usd,
        conversion_note=payload.conversion_note,
        visit_snapshot=VisitResponse.model_validate(visit).model_dump(mode="json"),
    )
    session.add(record)
    try:
        await session.flush()
        if amount > 0:
            session.add(AccountMovement(customer_id=record.customer_id, customer_name=record.customer_name,
                approval_id=record.id, idempotency_key=str(uuid4()), kind="service_debit",
                amount=amount, currency=record.currency, note=f"{record.service_code} servis muhasebe onayı"))
        await session.commit()
    except IntegrityError as exc:
        await session.rollback()
        existing = await session.scalar(select(AccountingApproval).where(AccountingApproval.visit_id == visit_id))
        if existing is not None:
            return _check_approval_replay(existing, payload)
        raise HTTPException(409, "Muhasebe onayı kaydedilemedi; işlem bütünüyle geri alındı.") from exc
    await session.refresh(record)
    return record


async def approval_for(session: AsyncSession, approval_id: int):
    record = await session.get(AccountingApproval, approval_id)
    if record is None:
        raise HTTPException(404, "Muhasebe fişi bulunamadı.")
    return record


def _check_payment_replay(record: AccountMovement, payload: PaymentCreate):
    if (record.kind, record.customer_id, record.amount, record.currency, record.note) != ("payment", payload.customer_id, payload.amount, payload.currency, payload.note):
        raise HTTPException(409, "İşlem anahtarı farklı bir tahsilatta kullanılmış.")
    return record


async def create_payment(session: AsyncSession, payload: PaymentCreate):
    key = str(payload.idempotency_key)
    existing = await session.scalar(select(AccountMovement).where(AccountMovement.idempotency_key == key))
    if existing is not None:
        return _check_payment_replay(existing, payload)
    customer = await customer_for(session, payload.customer_id)
    record = AccountMovement(customer_id=customer.id, customer_name=customer.company_name,
        idempotency_key=key, kind="payment", amount=payload.amount, currency=payload.currency, note=payload.note)
    session.add(record)
    try:
        await session.commit()
    except IntegrityError as exc:
        await session.rollback()
        existing = await session.scalar(select(AccountMovement).where(AccountMovement.idempotency_key == key))
        if existing is not None:
            return _check_payment_replay(existing, payload)
        raise HTTPException(409, "Tahsilat kaydedilemedi; işlem geri alındı.") from exc
    await session.refresh(record)
    return record


async def list_movements(session: AsyncSession, customer_id: int | None = None, currency: str | None = None):
    query = select(AccountMovement)
    if customer_id is not None:
        query = query.where(AccountMovement.customer_id == customer_id)
    if currency is not None:
        query = query.where(AccountMovement.currency == currency)
    return list((await session.scalars(query.order_by(AccountMovement.id.desc()))).all())


async def list_balances(session: AsyncSession):
    totals: dict[tuple[int, str], dict] = {}
    for movement in reversed(await list_movements(session)):
        key = (movement.customer_id, movement.currency)
        row = totals.setdefault(key, dict(customer_id=movement.customer_id, customer_name=movement.customer_name,
            currency=movement.currency, debit_total=Decimal(0), payment_total=Decimal(0)))
        row["customer_name"] = movement.customer_name
        row["debit_total" if movement.kind == "service_debit" else "payment_total"] += movement.amount
    return [BalanceResponse(**row, balance=row["debit_total"] - row["payment_total"])
            for _, row in sorted(totals.items())]


async def list_incoming(session: AsyncSession, include_inactive=False):
    query = select(IncomingInvoice)
    if not include_inactive:
        query = query.where(IncomingInvoice.is_active.is_(True))
    return list((await session.scalars(query.order_by(IncomingInvoice.invoice_date.desc(), IncomingInvoice.id.desc()))).all())


async def create_incoming(session: AsyncSession, payload: IncomingInvoiceCreate):
    return await save(session, IncomingInvoice(**payload.model_dump()))


async def update_incoming(session: AsyncSession, invoice_id: int, payload: IncomingInvoiceCreate):
    record = await get_record(session, IncomingInvoice, invoice_id)
    from app.services.purchase_service import check_manual_edit
    check_manual_edit(record, payload.model_dump())
    for key, value in payload.model_dump().items():
        setattr(record, key, value)
    return await save(session, record)
