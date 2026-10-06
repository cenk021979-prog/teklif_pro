from typing import Literal

from pydantic import BaseModel, ConfigDict

from app.core import roles as role_rules


class LoginRequest(BaseModel):
    email: str
    password: str
    device_id: str | None = None
    device_name: str | None = None
    device_type: str | None = None
    app_version: str | None = None
    os_version: str | None = None


class UserResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    email: str
    full_name: str
    phone: str | None = None
    company_name: str | None = None
    username: str | None = None
    roles: list[str] = []
    # Etkin açılış ekranı (seçim yoksa ya da artık yetkisizse sıradaki uygun alan).
    start_screen: str | None = None
    homes: list[str] = []

    @classmethod
    def from_user(cls, user) -> "UserResponse":
        value = cls.model_validate(user)
        value.roles = role_rules.normalize_roles(getattr(user, "roles", None))
        value.start_screen = role_rules.effective_home(user)
        value.homes = role_rules.permitted_homes(user)
        return value


class StartScreenUpdate(BaseModel):
    start_screen: Literal["sales", "service", "accounting", "admin"]


class LoginResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserResponse
