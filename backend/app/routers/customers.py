from __future__ import annotations

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.schemas.customer import CustomerCreate, CustomerResponse, CustomerUpdate
from app.services.customer_service import CustomerService

router = APIRouter(prefix="/customers", tags=["customers"])


@router.get("", response_model=list[CustomerResponse])
@router.get("/", response_model=list[CustomerResponse], include_in_schema=False)
async def get_customers(
    q: str | None = None,
    search: str | None = None,
    skip: int = Query(default=0, ge=0),
    limit: int = Query(default=100, ge=1, le=500),
    include_inactive: bool = False,
    session: AsyncSession = Depends(get_session),
) -> list[CustomerResponse]:
    term = q if q is not None else search
    customers = await CustomerService.list_customers(
        session=session,
        skip=skip,
        limit=limit,
        search=term,
        include_inactive=include_inactive,
    )
    return [CustomerResponse.model_validate(c) for c in customers]


@router.post("", response_model=CustomerResponse, status_code=status.HTTP_201_CREATED)
@router.post("/", response_model=CustomerResponse, status_code=status.HTTP_201_CREATED, include_in_schema=False)
async def create_new_customer(
    payload: CustomerCreate,
    session: AsyncSession = Depends(get_session),
) -> CustomerResponse:
    customer = await CustomerService.create_customer(session, payload)
    return CustomerResponse.model_validate(customer)


@router.get("/{customer_id}", response_model=CustomerResponse)
async def get_single_customer(
    customer_id: int,
    session: AsyncSession = Depends(get_session),
) -> CustomerResponse:
    customer = await CustomerService.get_customer(session, customer_id)
    return CustomerResponse.model_validate(customer)


@router.put("/{customer_id}", response_model=CustomerResponse)
async def update_single_customer(
    customer_id: int,
    payload: CustomerUpdate,
    session: AsyncSession = Depends(get_session),
) -> CustomerResponse:
    customer = await CustomerService.update_customer(session, customer_id, payload)
    return CustomerResponse.model_validate(customer)


@router.delete("/{customer_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_single_customer(
    customer_id: int,
    session: AsyncSession = Depends(get_session),
) -> None:
    await CustomerService.delete_customer(session, customer_id)
