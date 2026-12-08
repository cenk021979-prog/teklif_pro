"""Mounted by production_app in each company worker and the main company."""
from datetime import date as Date
from uuid import UUID

from fastapi import Depends, HTTPException, Query
from pydantic import Field

from app.core.roles import user_roles
from app.routers.auth import get_current_user
from app.schemas.accounting import Amount, Currency, Payload
from expense_ledger import Conflict, monthly, record, settlement_options


class Advance(Payload):
    idempotency_key: UUID
    date: Date
    recipient: str = Field(min_length=1, max_length=255)
    amount: Amount
    currency: Currency


class Settlement(Payload):
    idempotency_key: UUID
    date: Date
    advance_id: int = Field(gt=0)
    document_id: int = Field(gt=0)
    amount: Amount


def accountant(user=Depends(get_current_user)):
    if not user_roles(user) & {"admin", "accounting"}:
        raise HTTPException(403, "Muhasebe yetkisi gerekli.")
    return user


def attach_routes(application, root):
    path = root / "teklif_pro.db"

    def save(kind, payload, user):
        try:
            return record(path, kind, payload.model_dump(mode="json"), user.id)
        except Conflict as exc:
            raise HTTPException(409, str(exc)) from exc

    @application.post("/api/v1/accounting/cash-advances", status_code=201)
    def advance(payload: Advance, user=Depends(accountant)):
        return save("advance", payload, user)

    @application.post("/api/v1/accounting/advance-settlements", status_code=201)
    def settle(payload: Settlement, user=Depends(accountant)):
        return save("settlement", payload, user)

    @application.get("/api/v1/accounting/monthly-expenses")
    def period(month: str = Query(pattern=r"^[0-9]{4}-(0[1-9]|1[0-2])$"), user=Depends(accountant)):
        try:
            return monthly(path, month)
        except ValueError as exc:
            raise HTTPException(422, "Geçersiz ay.") from exc

    @application.get("/api/v1/accounting/settlement-options")
    def options(on: Date, user=Depends(accountant)):
        return settlement_options(path, on.isoformat())
