"""Send a document to accounting without granting access to the archive."""
from hashlib import sha256
from typing import Literal
from fastapi import Depends, HTTPException
from pydantic import ConfigDict, Field
from app.core.roles import user_roles
from app.database import get_session
from app.routers.auth import get_current_user
from app.schemas.documents import DocumentUpload
from app.services import document_service

PATH = "/api/v1/staff-documents"
LABELS = {"service":"Servis", "sales":"Satış"}


class Submission(DocumentUpload):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
    department: Literal["sales","service"]
    note: str = Field(default="", max_length=160)


def annotate(fields, payload, user):
    if not isinstance(payload, Submission):
        return fields
    label = LABELS[payload.department]
    who = getattr(user,"full_name",None) or getattr(user,"username",None) or f"#{user.id}"
    title = f"{label} · {' '.join(who.split())[:70]}"
    parts = [title, " ".join(payload.note.split()), fields.get("expense_description")]
    return dict(fields, expense_description=" · ".join(p for p in parts if p)[:500])


async def submit(payload: Submission, user=Depends(get_current_user), session=Depends(get_session)):
    roles = user_roles(user)
    if not user.id or (payload.department not in roles and "admin" not in roles):
        raise HTTPException(403,"Bu bölüm için yükleme yetkiniz yok.")
    if len(payload.data_base64) > 4*((document_service.MAX_DOCUMENT_BYTES+2)//3):
        raise HTTPException(413,"Dosya 15 MB sınırını aşıyor.")
    # Scope retries to this authenticated employee, submission and file.
    key = sha256(f"{user.id}:{payload.client_uid}:".encode())
    key.update(payload.data_base64.encode())
    name = (payload.file_name or "belge").replace("\\","/").split("/")[-1]
    name = " ".join(name.split()) or "belge"
    upload = payload.model_copy(update={"client_uid":"field_"+key.hexdigest()[:56],
                                        "file_name":name})
    try:
        record = await document_service.upload(session, upload, user)
    except HTTPException as exc:
        if exc.status_code==409:
            raise HTTPException(409,"Belge daha önce gönderilmiş olabilir. Muhasebeyle kontrol edin.") from None
        if exc.status_code in (413,415,422):
            raise HTTPException(exc.status_code,"Dosya boyutunu ve türünü kontrol edin.") from None
        raise
    if record.uploaded_by_user_id!=user.id or record.status=="discarded":
        raise HTTPException(409,"Gönderim doğrulanamadı. Muhasebeyle kontrol edin.")
    return {"received":True}


def attach(app):
    app.add_api_route(PATH,submit,methods=["POST"],status_code=201,tags=["staff-documents"])
