from fastapi import APIRouter, Depends, Header, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import create_access_token, verify_access_token
from app.database import get_session
from app.core import roles as role_rules
from app.schemas.auth import LoginRequest, LoginResponse, StartScreenUpdate, UserResponse
from app.services.auth_service import AuthService

router = APIRouter(prefix="/auth", tags=["auth"])


async def get_current_user(
    authorization: str | None = Header(default=None),
    session: AsyncSession = Depends(get_session),
):
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Giriş yapmanız gerekiyor",
            headers={"WWW-Authenticate": "Bearer"},
        )
    token = authorization.split(" ", 1)[1].strip()
    user_id = verify_access_token(token)
    if user_id is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Oturum süresi dolmuş veya geçersiz",
            headers={"WWW-Authenticate": "Bearer"},
        )
    service = AuthService(session)
    user = await service.get_by_id(user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Kullanıcı bulunamadı",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return user


@router.post("/login", response_model=LoginResponse)
async def login(
    payload: LoginRequest,
    session: AsyncSession = Depends(get_session),
) -> LoginResponse:
    service = AuthService(session)
    user = await service.authenticate(
        identifier=payload.email.strip(),
        password=payload.password,
    )
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Geçersiz kullanıcı adı veya şifre",
        )
    token = create_access_token(user.id)
    return LoginResponse(
        access_token=token,
        token_type="bearer",
        user=UserResponse.from_user(user),
    )


@router.get("/me", response_model=UserResponse)
async def me(current_user=Depends(get_current_user)) -> UserResponse:
    return UserResponse.from_user(current_user)


@router.put("/me/start-screen", response_model=UserResponse)
async def set_start_screen(
    payload: StartScreenUpdate,
    current_user=Depends(get_current_user),
    session: AsyncSession = Depends(get_session),
) -> UserResponse:
    """Açılış ekranı yalnız kişinin yetkili olduğu alanlardan seçilir."""
    if payload.start_screen not in role_rules.permitted_homes(current_user):
        raise HTTPException(status_code=403, detail="Bu alan için yetkiniz yok; açılış olarak seçilemez.")
    current_user.start_screen = payload.start_screen
    await session.commit()
    await session.refresh(current_user)
    return UserResponse.from_user(current_user)


@router.post("/logout")
async def logout() -> dict[str, str]:
    return {"status": "ok"}
