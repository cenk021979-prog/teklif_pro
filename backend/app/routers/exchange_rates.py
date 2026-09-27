from fastapi import APIRouter, HTTPException

from app.services.exchange_rate_service import (
    Currency, ExchangeRateSnapshot, ExchangeRateUnavailable, exchange_rate_service,
)


router = APIRouter(prefix="/exchange-rates", tags=["exchange-rates"])


async def _rate(currency: Currency) -> ExchangeRateSnapshot:
    try:
        return await exchange_rate_service.get_rate(currency)
    except ExchangeRateUnavailable as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc


@router.get("/usd-try", response_model=ExchangeRateSnapshot)
async def get_usd_try() -> ExchangeRateSnapshot:
    return await _rate("USD")


@router.get("/eur-try", response_model=ExchangeRateSnapshot)
async def get_eur_try() -> ExchangeRateSnapshot:
    return await _rate("EUR")
