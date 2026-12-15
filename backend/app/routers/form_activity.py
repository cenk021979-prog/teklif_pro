"""Same login, database and edit permissions as the underlying forms."""
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Path, Response

from app.core.roles import can_access
from app.database import get_session
from app.routers.auth import get_current_user
from app.services.form_activity import record_open, top_forms

Kind = Literal["quotes", "visits"]


def editor(kind: Kind, user=Depends(get_current_user)):
    if not can_access(user, "/" + kind, "PUT"):
        raise HTTPException(403, "Bu formu düzenleme yetkiniz yok.")
    return kind


router = APIRouter(prefix="/form-activity", tags=["form-activity"])


@router.get("/{kind}")
async def ranking(response: Response, kind=Depends(editor), session=Depends(get_session)):
    response.headers["Cache-Control"] = "no-store"
    return await top_forms(session, kind)


@router.post("/{kind}/{record_id}", status_code=204)
async def opened(record_id: int = Path(gt=0, le=9223372036854775807),
                 kind=Depends(editor), session=Depends(get_session)):
    if not await record_open(session, kind, record_id):
        raise HTTPException(404, "Etkin kayıt bulunamadı.")
    return Response(status_code=204)
