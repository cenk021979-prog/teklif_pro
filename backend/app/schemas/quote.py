from __future__ import annotations

from datetime import datetime
from decimal import Decimal
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, field_serializer, model_validator


class QuoteItemBase(BaseModel):
    product_code: str | None = None
    description: str
    quantity: Decimal = Field(default=Decimal("1.0"), ge=0)
    unit: str = Field(default="Adet")
    unit_price_usd: Decimal = Field(default=Decimal("0.0"), ge=0)
    list_price_usd: Decimal | None = Field(default=None, ge=0, max_digits=15, decimal_places=4)
    price_currency: Literal["USD", "EUR", "TRY"] = "USD"
    source_list_price: Decimal | None = Field(default=None, ge=0, max_digits=15, decimal_places=4)
    source_unit_price: Decimal | None = Field(default=None, ge=0, max_digits=15, decimal_places=4)
    discount_rate: Decimal = Field(default=Decimal("0"), ge=0, le=100, decimal_places=2)
    vat_rate: Decimal = Field(default=Decimal("20.0"), ge=0)
    show_image: bool = True

    @model_validator(mode="after")
    def discount_requires_list_price(self):
        if self.price_currency != "USD" and self.source_list_price is None and self.source_unit_price is None:
            raise ValueError("Döviz satırında özgün para birimi fiyatı gereklidir.")
        if self.discount_rate and self.source_list_price is None and (self.price_currency != "USD" or self.list_price_usd is None):
            raise ValueError("İskonto için liste fiyatı gereklidir.")
        return self


class QuoteItemCreate(QuoteItemBase):
    pass


class QuoteItemResponse(QuoteItemBase):
    source_total_price: Decimal | None = None
    id: int
    quote_id: int
    unit_price: Decimal
    total_price_usd: Decimal
    total_price: Decimal
    created_at: datetime

    model_config = ConfigDict(from_attributes=True)

    @field_serializer(
        "quantity",
        "source_list_price", "source_unit_price", "source_total_price",
        "unit_price_usd",
        "list_price_usd",
        "discount_rate",
        "unit_price",
        "vat_rate",
        "total_price_usd",
        "total_price",
        mode="plain",
    )
    def serialize_decimal_as_float(self, value: Decimal | None) -> float | None:
        if value is None:
            return None
        return float(value)

    display_product_code: str | None = None

    @model_validator(mode="after")
    def populate_display_code(self) -> QuoteItemResponse:
        if not self.product_code:
            self.display_product_code = None
        elif "|" in self.product_code:
            from app.services.hikvision_normalizer import normalize_hikvision
            norm = normalize_hikvision(self.product_code, description=self.description)
            if norm.model:
                self.display_product_code = norm.model
            else:
                parts = self.product_code.split("|")
                if len(parts) >= 3 and parts[2].strip():
                    self.display_product_code = parts[2].strip().upper()
                else:
                    self.display_product_code = None
        else:
            self.display_product_code = self.product_code
        return self


class QuoteCreate(BaseModel):
    customer_id: int
    title: str
    description: str | None = None
    service_request_id: int | None = None

    # Customer snapshot fields
    customer_company_name: str | None = None
    customer_contact_name: str | None = None
    customer_phone: str | None = None
    customer_address: str | None = None
    customer_email: str | None = None
    customer_tax_number: str | None = None
    customer_tax_office: str | None = None

    # Lifecycle & Terms
    status: str | None = None
    issued_at: datetime | None = None
    valid_until: datetime | None = None
    delivery_time: str | None = None
    payment_terms: str | None = None
    terms_and_conditions: str | None = None
    prices_include_vat: bool = True
    show_vat: bool = True
    notes: str | None = None

    # Currency & Rate
    exchange_rate: Decimal | None = Field(default=None, gt=0, max_digits=15, decimal_places=6)
    eur_exchange_rate: Decimal | None = Field(default=None, gt=0, max_digits=15, decimal_places=6)
    eur_exchange_rate_date: datetime | None = None
    eur_exchange_rate_source: str | None = Field(default=None, max_length=100)
    exchange_rate_date: datetime | None = None
    exchange_rate_source: str | None = "TCMB"
    base_currency: Literal["USD"] = "USD"
    display_currency: Literal["TRY"] = "TRY"

    # Line items
    items: list[QuoteItemCreate] = []


class QuoteUpdate(BaseModel):
    customer_id: int | None = None
    title: str | None = None
    description: str | None = None
    service_request_id: int | None = None

    # Customer snapshot fields
    customer_company_name: str | None = None
    customer_contact_name: str | None = None
    customer_phone: str | None = None
    customer_address: str | None = None
    customer_email: str | None = None
    customer_tax_number: str | None = None
    customer_tax_office: str | None = None

    # Lifecycle & Terms
    issued_at: datetime | None = None
    valid_until: datetime | None = None
    delivery_time: str | None = None
    payment_terms: str | None = None
    terms_and_conditions: str | None = None
    prices_include_vat: bool | None = None
    show_vat: bool | None = None
    notes: str | None = None

    # Currency & Rate
    exchange_rate: Decimal | None = Field(default=None, gt=0, max_digits=15, decimal_places=6)
    eur_exchange_rate: Decimal | None = Field(default=None, gt=0, max_digits=15, decimal_places=6)
    eur_exchange_rate_date: datetime | None = None
    eur_exchange_rate_source: str | None = Field(default=None, max_length=100)
    exchange_rate_date: datetime | None = None
    exchange_rate_source: str | None = None
    base_currency: Literal["USD"] | None = None
    display_currency: Literal["TRY"] | None = None

    # Line items
    items: list[QuoteItemCreate] | None = None


class QuoteStatusUpdate(BaseModel):
    status: str


class QuoteResponse(BaseModel):
    id: int
    quote_code_base: str
    quote_code: str
    revision_number: int
    root_quote_id: int | None
    parent_quote_id: int | None
    customer_id: int
    service_request_id: int | None
    title: str
    description: str | None

    # Customer Snapshot
    customer_company_name: str | None
    customer_contact_name: str | None
    customer_phone: str | None
    customer_address: str | None
    customer_email: str | None
    customer_tax_number: str | None
    customer_tax_office: str | None

    # Financials
    subtotal_usd: Decimal
    subtotal: Decimal
    vat_total_usd: Decimal
    vat_total: Decimal
    total_amount_usd: Decimal
    total_amount: Decimal
    exchange_rate: Decimal | None
    eur_exchange_rate: Decimal | None = None
    eur_exchange_rate_date: datetime | None = None
    eur_exchange_rate_source: str | None = None
    exchange_rate_date: datetime | None
    exchange_rate_source: str | None
    base_currency: str
    display_currency: str
    prices_include_vat: bool
    show_vat: bool = True

    # Lifecycle & Terms
    status: str
    issued_at: datetime | None
    valid_until: datetime | None
    delivery_time: str | None
    payment_terms: str | None
    terms_and_conditions: str | None
    notes: str | None

    # Audit & Status
    is_active: bool
    locked_at: datetime | None
    created_at: datetime
    updated_at: datetime

    items: list[QuoteItemResponse]
    pricing_warnings: list[str] = Field(default_factory=list)

    model_config = ConfigDict(from_attributes=True)

    @field_serializer(
        "subtotal_usd",
        "subtotal",
        "vat_total_usd",
        "vat_total",
        "total_amount_usd",
        "total_amount",
        "exchange_rate", "eur_exchange_rate",
        mode="plain",
    )
    def serialize_decimal_as_float(self, value: Decimal | None) -> float | None:
        if value is None:
            return None
        return float(value)
