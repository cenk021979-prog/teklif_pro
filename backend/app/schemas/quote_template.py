from datetime import datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.schemas.product import ProductResponse


class QuoteTemplateRow(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    product_code: str | None = Field(default=None, max_length=100)
    description: str = Field(min_length=1, max_length=5000)
    quantity: Decimal = Field(gt=0, le=1_000_000_000, max_digits=14, decimal_places=4)
    unit: str = Field(default="Adet", min_length=1, max_length=50)
    list_price_usd: Decimal = Field(ge=0, max_digits=15, decimal_places=4)
    price_currency: Literal["USD", "EUR", "TRY"] = "USD"
    source_list_price: Decimal | None = Field(default=None, ge=0, max_digits=15, decimal_places=4)
    discount_rate: Decimal = Field(default=Decimal("0"), ge=0, le=100, max_digits=5, decimal_places=2)
    vat_rate: Decimal = Field(default=Decimal("20"), ge=0, le=100, max_digits=5, decimal_places=2)

    @model_validator(mode="after")
    def native_price_required(self):
        if self.price_currency != "USD" and self.source_list_price is None:
            raise ValueError("Döviz şablonunda özgün liste fiyatı gereklidir.")
        return self

    @field_validator("product_code", mode="before")
    @classmethod
    def clean_code(cls, value):
        return value.strip() or None if isinstance(value, str) else value


class QuoteTemplateCreate(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    title: str = Field(min_length=1, max_length=255)
    rows: list[QuoteTemplateRow] = Field(min_length=1, max_length=500)


class QuoteTemplateResponse(QuoteTemplateCreate):
    model_config = ConfigDict(from_attributes=True)

    id: int
    is_active: bool
    created_at: datetime
    updated_at: datetime


class QuoteTemplatePreviewRow(QuoteTemplateRow):
    product: ProductResponse | None = None
    source_unit_price: float | None = None
    unit_price_usd: float
    price_source: Literal["catalog", "snapshot", "manual_conversion"]


class QuoteTemplatePreview(BaseModel):
    title: str
    rows: list[QuoteTemplatePreviewRow]
    warnings: list[str]
