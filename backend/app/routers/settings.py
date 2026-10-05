from __future__ import annotations

from decimal import Decimal
from typing import Annotated

from fastapi import APIRouter, Depends
from pydantic import BaseModel, Field
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.routers.auth import get_current_user
from app.services import settings_service

router = APIRouter(prefix="/settings", tags=["settings"])


class ServiceSettings(BaseModel):
    # KDV hariç standart servis bedeli; yeni ücretli servislerin başlangıç değeri.
    standard_fee_try: Annotated[Decimal, Field(ge=0, le=1_000_000, decimal_places=2)]


class ServiceSettingsResponse(BaseModel):
    standard_fee_try: float


@router.get("/service", response_model=ServiceSettingsResponse)
async def get_service_settings(session: AsyncSession = Depends(get_session)):
    return ServiceSettingsResponse(standard_fee_try=float(await settings_service.get_standard_fee_try(session)))


@router.put("/service", response_model=ServiceSettingsResponse)
async def update_service_settings(
    payload: ServiceSettings,
    session: AsyncSession = Depends(get_session),
    user=Depends(get_current_user),
):
    value = await settings_service.set_standard_fee_try(session, payload.standard_fee_try, getattr(user, "id", None))
    return ServiceSettingsResponse(standard_fee_try=float(value))
