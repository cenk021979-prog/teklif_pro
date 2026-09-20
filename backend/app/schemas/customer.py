from __future__ import annotations

from datetime import datetime
from pydantic import BaseModel, ConfigDict, Field, computed_field, model_validator


class CustomerBase(BaseModel):
    company_name: str = Field(..., min_length=1, max_length=255)
    contact_name: str | None = Field(default=None, max_length=255)
    phone: str | None = Field(default=None, max_length=50)
    email: str | None = Field(default=None, max_length=255)
    address: str | None = None
    city: str | None = Field(default=None, max_length=100)
    tax_number: str | None = Field(default=None, max_length=50)
    tax_office: str | None = Field(default=None, max_length=100)
    notes: str | None = None

    @model_validator(mode="before")
    @classmethod
    def handle_full_name_alias(cls, data: dict) -> dict:
        if isinstance(data, dict):
            if "company_name" not in data and "full_name" in data:
                data["company_name"] = data["full_name"]
        return data


class CustomerCreate(CustomerBase):
    pass


class CustomerUpdate(BaseModel):
    company_name: str | None = Field(default=None, min_length=1, max_length=255)
    contact_name: str | None = Field(default=None, max_length=255)
    phone: str | None = Field(default=None, max_length=50)
    email: str | None = Field(default=None, max_length=255)
    address: str | None = None
    city: str | None = Field(default=None, max_length=100)
    tax_number: str | None = Field(default=None, max_length=50)
    tax_office: str | None = Field(default=None, max_length=100)
    notes: str | None = None
    is_active: bool | None = None

    @model_validator(mode="before")
    @classmethod
    def handle_full_name_alias(cls, data: dict) -> dict:
        if isinstance(data, dict):
            if "company_name" not in data and "full_name" in data:
                data["company_name"] = data["full_name"]
        return data


class CustomerResponse(CustomerBase):
    id: int
    is_active: bool
    created_at: datetime
    updated_at: datetime

    @computed_field
    @property
    def full_name(self) -> str:
        return self.company_name

    model_config = ConfigDict(from_attributes=True)
