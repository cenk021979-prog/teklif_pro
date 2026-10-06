from __future__ import annotations

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.models.operations import Invoice, ServiceRequest, ServiceVisit
from app.routers.auth import get_current_user
from app.schemas.operations import (
    FollowUpCreate, InvoiceCreate, InvoiceResponse, InvoiceUpdate,
    ServiceRequestCreate, ServiceRequestResponse, ServiceRequestUpdate,
    VisitCreate, VisitResponse, VisitUpdate,
)
from app.services import operations_service as service

router = APIRouter(tags=["operations"])


@router.get("/service-requests", response_model=list[ServiceRequestResponse], include_in_schema=False)
@router.get("/service-requests/", response_model=list[ServiceRequestResponse])
async def list_requests(customer_id: int | None = None, status: str | None = None, include_inactive: bool = False,
                        follow_up_of_visit_id: int | None = None, assigned_user_id: int | None = None,
                        session: AsyncSession = Depends(get_session)):
    return await service.list_records(session, ServiceRequest, customer_id=customer_id, status=status,
                                      include_inactive=include_inactive, follow_up_of_visit_id=follow_up_of_visit_id,
                                      assigned_user_id=assigned_user_id)


@router.post("/service-requests", response_model=ServiceRequestResponse, status_code=201, include_in_schema=False)
@router.post("/service-requests/", response_model=ServiceRequestResponse, status_code=201)
async def create_request(payload: ServiceRequestCreate, session: AsyncSession = Depends(get_session)):
    return await service.create_request(session, payload)


@router.get("/service-requests/{id}", response_model=ServiceRequestResponse)
async def get_request(id: int, include_inactive: bool = False, session: AsyncSession = Depends(get_session)):
    return await service.get_record(session, ServiceRequest, id, include_inactive=include_inactive)


@router.put("/service-requests/{id}", response_model=ServiceRequestResponse)
async def update_request(id: int, payload: ServiceRequestUpdate, session: AsyncSession = Depends(get_session)):
    return await service.update_request(session, id, payload)


@router.delete("/service-requests/{id}")
async def delete_request(id: int, session: AsyncSession = Depends(get_session)):
    return await service.delete_record(session, ServiceRequest, id)


@router.get("/visits", response_model=list[VisitResponse], include_in_schema=False)
@router.get("/visits/", response_model=list[VisitResponse])
async def list_visits(customer_id: int | None = None, status: str | None = None, include_inactive: bool = False, session: AsyncSession = Depends(get_session)):
    return await service.list_records(session, ServiceVisit, customer_id=customer_id, status=status, include_inactive=include_inactive)


@router.post("/visits", response_model=VisitResponse, status_code=201, include_in_schema=False)
@router.post("/visits/", response_model=VisitResponse, status_code=201)
async def create_visit(payload: VisitCreate, session: AsyncSession = Depends(get_session), user=Depends(get_current_user)):
    # Teknisyen istemciden değil, doğrulanmış oturumdan gelir (TP-021).
    return await service.create_visit(session, payload, user)


@router.get("/visits/{id}", response_model=VisitResponse)
async def get_visit(id: int, include_inactive: bool = False, session: AsyncSession = Depends(get_session)):
    return await service.get_record(session, ServiceVisit, id, include_inactive=include_inactive)


@router.put("/visits/{id}", response_model=VisitResponse)
async def update_visit(id: int, payload: VisitUpdate, session: AsyncSession = Depends(get_session)):
    return await service.update_visit(session, id, payload)


@router.post("/visits/{id}/follow-up", response_model=ServiceRequestResponse, status_code=201)
async def create_follow_up(id: int, payload: FollowUpCreate, session: AsyncSession = Depends(get_session)):
    """Kapanmış servisten yeni takip talebi (eski servise bağlı)."""
    return await service.create_follow_up(session, id, payload)


@router.delete("/visits/{id}")
async def delete_visit(id: int, session: AsyncSession = Depends(get_session)):
    return await service.delete_record(session, ServiceVisit, id)


@router.get("/invoices", response_model=list[InvoiceResponse], include_in_schema=False)
@router.get("/invoices/", response_model=list[InvoiceResponse])
async def list_invoices(customer_id: int | None = None, status: str | None = None, include_inactive: bool = False, session: AsyncSession = Depends(get_session)):
    return await service.list_records(session, Invoice, customer_id=customer_id, status=status, include_inactive=include_inactive)


@router.post("/invoices", response_model=InvoiceResponse, status_code=201, include_in_schema=False)
@router.post("/invoices/", response_model=InvoiceResponse, status_code=201)
async def create_invoice(payload: InvoiceCreate, session: AsyncSession = Depends(get_session)):
    return await service.create_invoice(session, payload)


@router.post("/invoices/from-quote/{quote_id}", response_model=InvoiceResponse, status_code=201)
async def invoice_from_quote(quote_id: int, session: AsyncSession = Depends(get_session)):
    return await service.create_invoice_from_quote(session, quote_id)


@router.get("/invoices/{id}", response_model=InvoiceResponse)
async def get_invoice(id: int, include_inactive: bool = False, session: AsyncSession = Depends(get_session)):
    return await service.get_record(session, Invoice, id, include_inactive=include_inactive)


@router.put("/invoices/{id}", response_model=InvoiceResponse)
async def update_invoice(id: int, payload: InvoiceUpdate, session: AsyncSession = Depends(get_session)):
    return await service.update_invoice(session, id, payload)


@router.delete("/invoices/{id}")
async def delete_invoice(id: int, session: AsyncSession = Depends(get_session)):
    return await service.delete_record(session, Invoice, id)
