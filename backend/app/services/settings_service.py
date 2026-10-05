"""Sunucu ayarları: standart servis bedeli vb. (TP-021)."""
from __future__ import annotations

from decimal import Decimal

from sqlalchemy.ext.asyncio import AsyncSession

from app.models.settings import AppSetting

STANDARD_FEE_KEY = "service.standard_fee_try"
# Migration 0015 da bu değerle başlatır; ayar yoksa (ör. eski test DB) kullanılır.
DEFAULT_STANDARD_FEE_TRY = Decimal(2500)


async def get_standard_fee_try(session: AsyncSession) -> Decimal:
    record = await session.get(AppSetting, STANDARD_FEE_KEY)
    if record is None or record.value is None:
        return DEFAULT_STANDARD_FEE_TRY
    return Decimal(str(record.value))


async def set_standard_fee_try(session: AsyncSession, value: Decimal, user_id: int | None) -> Decimal:
    record = await session.get(AppSetting, STANDARD_FEE_KEY)
    stored = str(value.normalize()) if value != value.to_integral_value() else int(value)
    if record is None:
        session.add(AppSetting(key=STANDARD_FEE_KEY, value=stored, updated_by_user_id=user_id))
    else:
        record.value = stored
        record.updated_by_user_id = user_id
    await session.commit()
    return await get_standard_fee_try(session)
