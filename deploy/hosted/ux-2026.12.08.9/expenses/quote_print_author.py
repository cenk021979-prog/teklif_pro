"""Store the public print contact alongside each quote when it is created."""
import os

from fastapi import Depends, HTTPException
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.roles import can_access
from app.database import get_session
from app.models.settings import AppSetting


CONTACT_FIELDS = ("full_name", "phone", "email", "company_name")


def stamp_key(code):
    return "quote_preparer_v1_" + code


async def stamp_quote(session, quote):
    from web_pricing import actor

    user = actor.get()
    if user is None or not getattr(user, "id", None):
        return
    profile = await session.get(AppSetting, f"quote_print_contact_v1_{user.id}")
    override = (profile.value or {}) if profile else {}
    contact = {field: override.get(field, getattr(user, field, None)) for field in CONTACT_FIELDS}
    session.add(AppSetting(key=stamp_key(quote.quote_code), value=contact, updated_by_user_id=user.id))


def attach_routes(application):
    from app.routers.auth import get_current_user

    @application.get("/api/v1/quotes/{quote_id}/print-author")
    async def print_author(quote_id: int, session: AsyncSession = Depends(get_session), user=Depends(get_current_user)):
        from app.services.quote_service import get_quote

        if not can_access(user, "/quotes", "GET"):
            raise HTTPException(403, "Teklif görüntüleme yetkisi gerekli.")
        quote = await get_quote(session, quote_id)
        row = await session.get(AppSetting, stamp_key(quote.quote_code))
        contact = row.value if row and isinstance(row.value, dict) else {}
        return dict(
            {field: contact.get(field) for field in CONTACT_FIELDS},
            is_gude_workspace=not bool(os.environ.get("GUDE_TENANT_ID")),
        )
