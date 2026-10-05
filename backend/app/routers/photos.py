from __future__ import annotations

from fastapi import APIRouter, Depends
from fastapi.responses import FileResponse
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.routers.auth import get_current_user
from app.schemas.photos import PhotoCreate, PhotoResponse, PhotoUpdate
from app.services import photo_service as service

router = APIRouter(prefix="/visits/{visit_id}/photos", tags=["service-photos"])


@router.get("", response_model=list[PhotoResponse])
async def list_photos(visit_id: int, session: AsyncSession = Depends(get_session)):
    return await service.list_photos(session, visit_id)


@router.post("", response_model=PhotoResponse, status_code=201)
async def add_photo(visit_id: int, payload: PhotoCreate, session: AsyncSession = Depends(get_session),
                    user=Depends(get_current_user)):
    return await service.add_photo(session, visit_id, payload, user)


@router.patch("/{photo_id}", response_model=PhotoResponse)
async def update_photo(visit_id: int, photo_id: int, payload: PhotoUpdate,
                       session: AsyncSession = Depends(get_session)):
    return await service.update_photo(session, visit_id, photo_id, payload)


@router.delete("/{photo_id}")
async def remove_photo(visit_id: int, photo_id: int, session: AsyncSession = Depends(get_session)):
    return await service.remove_photo(session, visit_id, photo_id)


@router.get("/{photo_id}/content")
async def photo_content(visit_id: int, photo_id: int, session: AsyncSession = Depends(get_session)):
    path, content_type = await service.photo_file(session, visit_id, photo_id)
    return FileResponse(path, media_type=content_type)
