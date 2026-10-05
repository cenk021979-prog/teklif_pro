from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.schemas.product import (
    ProductCreate,
    ProductImportApplyRequest,
    ProductImportApplyResponse,
    ProductImportPreviewRequest,
    ProductImportPreviewResponse,
    ProductResponse,
    ProductUpdate,
)
from app.services import product_import_service, product_service

router = APIRouter(prefix="/products", tags=["products"])



@router.get("", response_model=list[ProductResponse])
@router.get("/", response_model=list[ProductResponse], include_in_schema=False)
async def get_products(
    q: str | None = None,
    search: str | None = None,
    category: str | None = None,
    sub_category: str | None = None,
    brand: str | None = None,
    product_type: str | None = None,
    is_active: bool = True,
    include_inactive: bool = False,
    skip: int = Query(default=0, ge=0),
    limit: int | None = Query(default=None, ge=1),
    service_material: bool | None = None,
    session: AsyncSession = Depends(get_session),
) -> list[ProductResponse]:
    query_term = q if q is not None else search
    products = await product_service.list_products(
        session=session,
        q=query_term,
        category=category,
        sub_category=sub_category,
        brand=brand,
        product_type=product_type,
        is_active=is_active,
        include_inactive=include_inactive,
        skip=skip,
        limit=limit,
        service_material=service_material,
    )
    return [ProductResponse.model_validate(p) for p in products]


@router.post("", response_model=ProductResponse, status_code=status.HTTP_201_CREATED)
@router.post("/", response_model=ProductResponse, status_code=status.HTTP_201_CREATED, include_in_schema=False)
async def create_new_product(
    payload: ProductCreate,
    session: AsyncSession = Depends(get_session),
) -> ProductResponse:
    product = await product_service.create_product(session, payload)
    return ProductResponse.model_validate(product)


@router.post("/import-preview", response_model=ProductImportPreviewResponse)
async def preview_products_import(
    payload: ProductImportPreviewRequest,
    session: AsyncSession = Depends(get_session),
) -> ProductImportPreviewResponse:
    raw_rows: list[list[str]] = []
    if payload.file_bytes_base64:
        import base64

        file_bytes = base64.b64decode(payload.file_bytes_base64)
        raw_rows = product_import_service.read_xlsx_rows_from_bytes(file_bytes)
    elif payload.rows:
        raw_rows = payload.rows

    parsed_rows, _ = product_import_service.parse_imported_rows(raw_rows)
    report = await product_import_service.preview_catalog_import(session, parsed_rows)
    return ProductImportPreviewResponse.model_validate(report)


@router.post("/import-apply", response_model=ProductImportApplyResponse)
async def apply_products_import(
    payload: ProductImportApplyRequest,
    session: AsyncSession = Depends(get_session),
) -> ProductImportApplyResponse:
    result = await product_import_service.apply_catalog_import(session, payload.items)
    return ProductImportApplyResponse.model_validate(result)


@router.get("/{product_id}", response_model=ProductResponse)
async def get_single_product(
    product_id: int,
    session: AsyncSession = Depends(get_session),
) -> ProductResponse:
    product = await product_service.get_product_by_id(session, product_id)
    return ProductResponse.model_validate(product)


@router.put("/{product_id}", response_model=ProductResponse)
async def update_existing_product(
    product_id: int,
    payload: ProductUpdate,
    session: AsyncSession = Depends(get_session),
) -> ProductResponse:
    product = await product_service.update_product(session, product_id, payload)
    return ProductResponse.model_validate(product)


@router.delete("/{product_id}")
async def deactivate_product(
    product_id: int,
    session: AsyncSession = Depends(get_session),
) -> dict[str, Any]:
    product = await product_service.delete_product(session, product_id)
    return {
        "status": "deactivated",
        "id": product.id,
        "is_active": product.is_active,
    }
