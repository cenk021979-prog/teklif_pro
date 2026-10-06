"""Korumalı uçlarda yetki kapısı: yol + yöntem → app.core.roles.MODULE_RULES."""
from __future__ import annotations

from fastapi import Depends, HTTPException, Request

from app.config import get_settings
from app.core.roles import can_access
from app.routers.auth import get_current_user


async def module_guard(request: Request, user=Depends(get_current_user)):
    path = request.url.path
    prefix = get_settings().api_prefix.rstrip("/")
    if prefix and path.startswith(prefix):
        path = path[len(prefix):] or "/"
    if not can_access(user, path, request.method):
        raise HTTPException(status_code=403, detail="Bu bölüm için yetkiniz yok.")
    return user
