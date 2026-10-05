from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.models.accounting import IncomingInvoice
from app.schemas.accounting import (
    AccountingServiceResponse, ApprovalCreate, ApprovalResponse, BalanceResponse, Currency,
    IncomingInvoiceCreate, IncomingInvoiceResponse, MovementResponse, PaymentCreate,
)
from app.services import accounting_service as service
from app.services.operations_service import delete_record, get_record

router = APIRouter(prefix="/accounting", tags=["accounting"])


@router.get("/services", response_model=list[AccountingServiceResponse])
async def services(session: AsyncSession = Depends(get_session)):
    return await service.list_services(session)


@router.post("/services/{visit_id}/approve", response_model=ApprovalResponse)
async def approve(visit_id: int, payload: ApprovalCreate, session: AsyncSession = Depends(get_session)):
    return await service.approve_service(session, visit_id, payload)


@router.get("/approvals/{approval_id}", response_model=ApprovalResponse)
async def approval(approval_id: int, session: AsyncSession = Depends(get_session)):
    return await service.approval_for(session, approval_id)


@router.get("/balances", response_model=list[BalanceResponse])
async def balances(session: AsyncSession = Depends(get_session)):
    return await service.list_balances(session)


@router.get("/movements", response_model=list[MovementResponse])
async def movements(customer_id: int | None = Query(default=None, gt=0), currency: Currency | None = None, session: AsyncSession = Depends(get_session)):
    return await service.list_movements(session, customer_id, currency)


@router.post("/payments", response_model=MovementResponse, status_code=201)
async def payment(payload: PaymentCreate, session: AsyncSession = Depends(get_session)):
    return await service.create_payment(session, payload)


@router.get("/incoming-invoices", response_model=list[IncomingInvoiceResponse])
async def incoming(include_inactive: bool = False, session: AsyncSession = Depends(get_session)):
    return await service.list_incoming(session, include_inactive)


@router.post("/incoming-invoices", response_model=IncomingInvoiceResponse, status_code=201)
async def create_incoming(payload: IncomingInvoiceCreate, session: AsyncSession = Depends(get_session)):
    return await service.create_incoming(session, payload)


@router.get("/incoming-invoices/{invoice_id}", response_model=IncomingInvoiceResponse)
async def get_incoming(invoice_id: int, session: AsyncSession = Depends(get_session)):
    return await get_record(session, IncomingInvoice, invoice_id)


@router.put("/incoming-invoices/{invoice_id}", response_model=IncomingInvoiceResponse)
async def update_incoming(invoice_id: int, payload: IncomingInvoiceCreate, session: AsyncSession = Depends(get_session)):
    return await service.update_incoming(session, invoice_id, payload)


@router.delete("/incoming-invoices/{invoice_id}")
async def delete_incoming(invoice_id: int, session: AsyncSession = Depends(get_session)):
    invoice = await get_record(session, IncomingInvoice, invoice_id)
    if invoice.source_draft_id is not None:
        # Stok hareketi doğurmuş olabilir; silme yerine ters kayıt izlenebilir.
        raise HTTPException(409, "Belgeden onaylanan fatura silinemez; belge taslağından ters kayıt yapın.")
    return await delete_record(session, IncomingInvoice, invoice_id)
