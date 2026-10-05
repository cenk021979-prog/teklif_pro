from __future__ import annotations

from fastapi import APIRouter, Depends
from fastapi.responses import FileResponse
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.routers.auth import get_current_user
from app.schemas.documents import (
    DocumentUpload, DraftConfirm, DraftLedger, DraftResponse, DraftReverse, DraftSummary, DraftUpdate,
)
from app.services import document_service as service
from app.services import purchase_service

router = APIRouter(prefix="/documents/drafts", tags=["document-drafts"])


@router.get("", response_model=list[DraftSummary])
async def list_drafts(status: str | None = None, session: AsyncSession = Depends(get_session)):
    return await service.list_drafts(session, status)


@router.post("", response_model=DraftResponse, status_code=201)
async def upload(payload: DocumentUpload, session: AsyncSession = Depends(get_session),
                 user=Depends(get_current_user)):
    return await service.upload(session, payload, user)


@router.get("/{draft_id}", response_model=DraftResponse)
async def get_draft(draft_id: int, session: AsyncSession = Depends(get_session)):
    return await service.get_draft(session, draft_id)


@router.patch("/{draft_id}", response_model=DraftResponse)
async def update_draft(draft_id: int, payload: DraftUpdate, session: AsyncSession = Depends(get_session)):
    return await service.update_draft(session, draft_id, payload)


@router.post("/{draft_id}/discard", response_model=DraftResponse)
async def discard_draft(draft_id: int, session: AsyncSession = Depends(get_session)):
    return await service.discard_draft(session, draft_id)


@router.post("/{draft_id}/confirm", response_model=DraftLedger)
async def confirm_draft(draft_id: int, payload: DraftConfirm, session: AsyncSession = Depends(get_session),
                        user=Depends(get_current_user)):
    return await purchase_service.confirm_draft(session, draft_id, payload, user)


@router.post("/{draft_id}/reverse", response_model=DraftLedger)
async def reverse_draft(draft_id: int, payload: DraftReverse, session: AsyncSession = Depends(get_session),
                        user=Depends(get_current_user)):
    return await purchase_service.reverse_draft(session, draft_id, payload, user)


@router.get("/{draft_id}/ledger", response_model=DraftLedger)
async def draft_ledger(draft_id: int, session: AsyncSession = Depends(get_session)):
    return await purchase_service.ledger(session, await service.get_draft(session, draft_id))


@router.get("/{draft_id}/content")
async def draft_content(draft_id: int, session: AsyncSession = Depends(get_session)):
    path, content_type = await service.draft_file(session, draft_id)
    return FileResponse(path, media_type=content_type)
