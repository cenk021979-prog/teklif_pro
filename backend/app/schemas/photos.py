from __future__ import annotations

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class PhotoCreate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    # İstemcinin ürettiği kimlik: yeniden gönderimde mükerrer kayıt oluşmaz.
    client_uid: str = Field(min_length=8, max_length=64, pattern=r"^[A-Za-z0-9_-]+$")
    file_name: str | None = Field(default=None, max_length=255)
    caption: str | None = Field(default=None, max_length=500)
    data_base64: str = Field(min_length=4)
    # "camera" = uygulamada çekildi, "gallery" = galeriden eklendi.
    source: Literal["camera", "gallery"] | None = None


class PhotoUpdate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    caption: str | None = Field(default=None, max_length=500)


class PhotoResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    visit_id: int
    client_uid: str
    stored_path: str
    original_name: str | None
    content_type: str
    size_bytes: int
    caption: str | None
    created_at: datetime
    source: str | None = None
