from __future__ import annotations

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.routers.auth import get_current_user
from app.schemas.documents import CorrectionResponse, DocumentSettings, RuleResponse, RuleToggle
from app.services import correction_service as service

# TP-025 düzeltme kitaplığı: kurallar görünür, kapatılabilir, silinebilir.
router = APIRouter(prefix="/documents", tags=["document-rules"])


@router.get("/settings", response_model=DocumentSettings)
async def get_settings(session: AsyncSession = Depends(get_session)):
    return DocumentSettings(suggestions_enabled=await service.suggestions_enabled(session))


@router.put("/settings", response_model=DocumentSettings)
async def update_settings(payload: DocumentSettings, session: AsyncSession = Depends(get_session),
                          user=Depends(get_current_user)):
    enabled = await service.set_suggestions_enabled(session, payload.suggestions_enabled, getattr(user, "id", None))
    return DocumentSettings(suggestions_enabled=enabled)


@router.get("/rules", response_model=list[RuleResponse])
async def list_rules(supplier_key: str | None = None, session: AsyncSession = Depends(get_session)):
    return await service.list_rules(session, supplier_key)


@router.patch("/rules/{rule_id}", response_model=RuleResponse)
async def toggle_rule(rule_id: int, payload: RuleToggle, session: AsyncSession = Depends(get_session)):
    return await service.set_rule_enabled(session, rule_id, payload.is_enabled)


@router.delete("/rules/{rule_id}")
async def delete_rule(rule_id: int, session: AsyncSession = Depends(get_session)):
    return await service.delete_rule(session, rule_id)


@router.get("/corrections", response_model=list[CorrectionResponse])
async def list_corrections(limit: int = Query(default=50, ge=1, le=500),
                           session: AsyncSession = Depends(get_session)):
    return await service.list_corrections(session, limit)
