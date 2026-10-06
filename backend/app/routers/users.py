"""Kullanıcılar ve yetkiler (Yönetici) + servis ataması için teknisyen listesi."""
from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core import roles as role_rules
from app.database import get_session
from app.models.user import User
from app.routers.auth import get_current_user

router = APIRouter(prefix="/users", tags=["users"])


class UserAdminResponse(BaseModel):
    id: int
    username: str
    email: str
    full_name: str
    is_active: bool
    roles: list[str]
    start_screen: str | None


class UserAdminUpdate(BaseModel):
    roles: list[str] | None = Field(default=None, max_length=4)
    is_active: bool | None = None


class TechnicianResponse(BaseModel):
    id: int
    full_name: str


def _view(user: User) -> UserAdminResponse:
    return UserAdminResponse(
        id=user.id, username=user.username, email=user.email, full_name=user.full_name,
        is_active=user.is_active, roles=role_rules.normalize_roles(user.roles),
        start_screen=role_rules.effective_home(user))


@router.get("", response_model=list[UserAdminResponse])
async def list_users(session: AsyncSession = Depends(get_session)):
    users = (await session.scalars(select(User).order_by(User.id))).all()
    return [_view(user) for user in users]


@router.get("/technicians", response_model=list[TechnicianResponse])
async def technicians(session: AsyncSession = Depends(get_session)):
    """Servis takibi atanabilecek etkin kişiler (Servis ya da Yönetici yetkili)."""
    users = (await session.scalars(select(User).where(User.is_active.is_(True)).order_by(User.full_name))).all()
    return [TechnicianResponse(id=u.id, full_name=u.full_name) for u in users
            if {"service", "admin"} & set(role_rules.normalize_roles(u.roles))]


@router.patch("/{user_id}", response_model=UserAdminResponse)
async def update_user(user_id: int, payload: UserAdminUpdate,
                      session: AsyncSession = Depends(get_session), current=Depends(get_current_user)):
    user = await session.get(User, user_id)
    if user is None:
        raise HTTPException(404, "Kullanıcı bulunamadı.")
    roles = role_rules.normalize_roles(user.roles)
    if payload.roles is not None:
        unknown = {str(r).strip().lower() for r in payload.roles} - set(role_rules.ROLES)
        if unknown:
            raise HTTPException(422, "Bilinmeyen yetki: " + ", ".join(sorted(unknown)))
        roles = role_rules.normalize_roles(payload.roles)
        if not roles:
            raise HTTPException(422, "Kullanıcıda en az bir yetki olmalı.")
    active = user.is_active if payload.is_active is None else payload.is_active
    if user.id == getattr(current, "id", None) and not active:
        raise HTTPException(409, "Kendi hesabınızı pasifleştiremezsiniz.")
    if "admin" in role_rules.normalize_roles(user.roles) and ("admin" not in roles or not active):
        others = (await session.scalars(select(User).where(User.is_active.is_(True), User.id != user.id))).all()
        if not any("admin" in role_rules.normalize_roles(o.roles) for o in others):
            raise HTTPException(409, "Son etkin Yönetici kaldırılamaz; önce başka bir kişiye Yönetici yetkisi verin.")
    user.roles = roles
    user.is_active = active
    if user.start_screen and user.start_screen not in role_rules.permitted_homes(user):
        user.start_screen = None  # artık yetkisiz açılış seçimi düşer
    await session.commit()
    await session.refresh(user)
    return _view(user)
