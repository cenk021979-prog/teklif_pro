from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Body, Depends, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.schemas.quote import (
    QuoteCreate,
    QuoteResponse,
    QuoteStatusUpdate,
    QuoteUpdate,
)
from app.services import quote_service

router = APIRouter(prefix="/quotes", tags=["quotes"])


@router.post(
    "",
    response_model=QuoteResponse,
    status_code=status.HTTP_201_CREATED,
    include_in_schema=False,
)
@router.post(
    "/",
    response_model=QuoteResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_quote_endpoint(
    payload: QuoteCreate,
    session: AsyncSession = Depends(get_session),
) -> Any:
    return await quote_service.create_quote(session, payload)


@router.get(
    "",
    response_model=list[QuoteResponse],
    status_code=status.HTTP_200_OK,
    include_in_schema=False,
)
@router.get(
    "/",
    response_model=list[QuoteResponse],
    status_code=status.HTTP_200_OK,
)
async def list_quotes_endpoint(
    include_inactive: bool = Query(default=False),
    customer_id: int | None = Query(default=None),
    quote_status: str | None = Query(default=None, alias="status"),
    session: AsyncSession = Depends(get_session),
) -> Any:
    return await quote_service.list_quotes(
        session,
        include_inactive=include_inactive,
        customer_id=customer_id,
        quote_status=quote_status,
    )


@router.get(
    "/{id}",
    response_model=QuoteResponse,
    status_code=status.HTTP_200_OK,
)
async def get_quote_endpoint(
    id: int,
    include_inactive: bool = Query(default=False),
    session: AsyncSession = Depends(get_session),
) -> Any:
    return await quote_service.get_quote(session, id, include_inactive=include_inactive)


@router.put(
    "/{id}",
    response_model=QuoteResponse,
    status_code=status.HTTP_200_OK,
)
async def update_quote_endpoint(
    id: int,
    payload: QuoteUpdate,
    session: AsyncSession = Depends(get_session),
) -> Any:
    return await quote_service.update_quote(session, id, payload)


@router.patch(
    "/{id}/status",
    response_model=QuoteResponse,
    status_code=status.HTTP_200_OK,
)
async def update_quote_status_endpoint(
    id: int,
    payload: QuoteStatusUpdate,
    session: AsyncSession = Depends(get_session),
) -> Any:
    return await quote_service.update_quote_status(session, id, payload.status)


@router.post(
    "/{id}/revisions",
    response_model=QuoteResponse,
    status_code=status.HTTP_201_CREATED,
)
async def create_revision_endpoint(
    id: int,
    payload: QuoteUpdate | None = Body(default=None),
    session: AsyncSession = Depends(get_session),
) -> Any:
    return await quote_service.create_revision(session, id, payload)


@router.get(
    "/{id}/revisions",
    response_model=list[QuoteResponse],
    status_code=status.HTTP_200_OK,
)
async def get_revision_chain_endpoint(
    id: int,
    session: AsyncSession = Depends(get_session),
) -> Any:
    return await quote_service.get_revision_chain(session, id)


@router.delete(
    "/{id}",
    status_code=status.HTTP_200_OK,
)
async def delete_quote_endpoint(
    id: int,
    session: AsyncSession = Depends(get_session),
) -> Any:
    return await quote_service.delete_quote(session, id)
