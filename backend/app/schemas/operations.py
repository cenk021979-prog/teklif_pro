"""JSON contracts used by the existing Flutter operational screens."""
from __future__ import annotations

from datetime import datetime
from decimal import Decimal
from typing import Annotated, ClassVar, Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator

RequestStatus = Literal["new", "quoted", "in_progress", "completed", "cancelled"]
VisitStatus = Literal["scheduled", "in_progress", "completed", "cancelled"]
ChargeType = Literal["paid", "free", "warranty", "maintenance", "contract"]
InvoiceStatus = Literal["draft", "sent", "paid", "overdue", "cancelled"]
Priority = Literal["low", "normal", "high", "urgent"]
Money = Annotated[Decimal, Field(ge=0, max_digits=15, decimal_places=4)]
Quantity = Annotated[Decimal, Field(gt=0, max_digits=14, decimal_places=4)]
Rate = Annotated[Decimal, Field(gt=0, max_digits=15, decimal_places=6)]
Vat = Annotated[Decimal, Field(ge=0, le=100, decimal_places=2)]
Percent = Annotated[Decimal, Field(ge=0, le=100, decimal_places=2)]
Currency = Literal["USD", "EUR", "TRY"]
Title = Annotated[str, Field(min_length=1, max_length=255)]
# Her servis kapanır; sonuç bu listeden seçilir (karar kaydı 2026-10-06).
ServiceResult = Literal[
    "done", "parts_needed", "customer_absent", "customer_declined",
    "no_action", "revisit_needed", "other",
]
SERVICE_RESULT_LABELS = {
    "done": "İşlem tamamlandı",
    "parts_needed": "Parça gerekli",
    "customer_absent": "Müşteri yerinde yoktu",
    "customer_declined": "Müşteri işlemi istemedi",
    "no_action": "Sorun tespit edildi / işlem yapılmadı",
    "revisit_needed": "Tekrar ziyaret gerekli",
    "other": "Diğer",
}
# Yalnız bu sonuçlarda servis formundan takip talebi açılabilir.
FOLLOW_UP_RESULTS = {"parts_needed", "revisit_needed"}


class Payload(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, allow_inf_nan=False)


class PartialPayload(Payload):
    non_nullable: ClassVar[set[str]] = set()

    @model_validator(mode="after")
    def reject_explicit_null(self):
        for name in self.non_nullable & self.model_fields_set:
            if getattr(self, name) is None:
                raise ValueError(f"{name} null olamaz.")
        return self


class ServiceRequestCreate(Payload):
    customer_id: int = Field(gt=0)
    title: Title
    description: str | None = None
    status: RequestStatus = "new"
    priority: Priority = "normal"
    location: str | None = None
    scheduled_date: datetime | None = None
    needed_parts: str | None = None
    assigned_user_id: int | None = Field(default=None, gt=0)


class ServiceRequestUpdate(PartialPayload):
    non_nullable = {"customer_id", "title", "status", "priority"}
    customer_id: int | None = Field(default=None, gt=0)
    title: Title | None = None
    description: str | None = None
    status: RequestStatus | None = None
    priority: Priority | None = None
    location: str | None = None
    scheduled_date: datetime | None = None
    needed_parts: str | None = None
    assigned_user_id: int | None = Field(default=None, gt=0)


class FollowUpCreate(Payload):
    """Eski servise bağlı yeni servis talebi (parça / tekrar ziyaret)."""
    title: Title | None = None
    reason: str | None = None  # neden tekrar gidiliyor
    needed_parts: str | None = None
    assigned_user_id: int | None = Field(default=None, gt=0)
    scheduled_date: datetime | None = None
    priority: Priority = "normal"


class VisitItemCreate(Payload):
    product_code: str | None = Field(default=None, max_length=100)
    material_name: str = Field(min_length=1)
    quantity: Quantity = Decimal(1)
    unit_price_usd: Money = Decimal(0)
    # TP-021 (pricing_version=2): katalog fiyatının kayıt anındaki snapshot'ı.
    product_id: int | None = Field(default=None, gt=0)
    price_currency: Currency = "USD"
    unit_list_price: Money | None = None
    discount_rate: Percent = Decimal(0)
    unit: str | None = Field(default=None, max_length=32)


class VisitCreate(Payload):
    customer_id: int = Field(gt=0)
    service_request_id: int | None = Field(default=None, gt=0)
    # v1 formu gönderir; v2'de sunucu kayıt anını yazar.
    scheduled_date: datetime | None = None
    actual_date: datetime | None = None
    duration_minutes: int | None = Field(default=None, ge=0)
    status: VisitStatus = "scheduled"
    charge_type: ChargeType = "paid"
    complaint: str | None = None
    technician_name: str | None = Field(default=None, max_length=255)
    notes: str | None = None
    technician_notes: str | None = None
    labor_amount_usd: Money = Decimal(0)
    vat_rate: Vat = Decimal(20)
    exchange_rate: Rate | None = None
    exchange_rate_date: datetime | None = None
    exchange_rate_source: str | None = Field(default="TCMB", max_length=50)
    base_currency: Literal["USD"] = "USD"
    display_currency: Literal["TRY"] = "TRY"
    items: list[VisitItemCreate] = Field(default_factory=list)
    pricing_version: Literal[1, 2] = 1
    labor_amount_try: Money = Decimal(0)
    service_discount_rate: Percent = Decimal(0)
    material_discount_rate: Percent = Decimal(0)
    eur_exchange_rate: Rate | None = None
    eur_exchange_rate_date: datetime | None = None
    service_result: ServiceResult | None = None
    result_note: str | None = None
    follow_up: FollowUpCreate | None = None

    @model_validator(mode="after")
    def v1_needs_schedule(self):
        if self.pricing_version == 1 and self.scheduled_date is None:
            raise ValueError("scheduled_date zorunludur.")
        if self.pricing_version == 2 and self.service_result is None:
            raise ValueError("Servis sonucu zorunludur.")
        if self.service_result == "other" and not self.result_note:
            raise ValueError("Servis sonucu 'Diğer' ise açıklama yazılmalıdır.")
        if self.follow_up is not None and self.service_result not in FOLLOW_UP_RESULTS:
            raise ValueError("Takip talebi yalnız 'Parça gerekli' veya 'Tekrar ziyaret gerekli' sonucunda açılır.")
        return self


class VisitUpdate(PartialPayload):
    non_nullable = {"customer_id", "scheduled_date", "status", "charge_type", "labor_amount_usd", "vat_rate", "base_currency", "display_currency", "items"}
    customer_id: int | None = Field(default=None, gt=0)
    service_request_id: int | None = Field(default=None, gt=0)
    scheduled_date: datetime | None = None
    actual_date: datetime | None = None
    duration_minutes: int | None = Field(default=None, ge=0)
    status: VisitStatus | None = None
    charge_type: ChargeType | None = None
    complaint: str | None = None
    technician_name: str | None = Field(default=None, max_length=255)
    notes: str | None = None
    technician_notes: str | None = None
    labor_amount_usd: Money | None = None
    vat_rate: Vat | None = None
    exchange_rate: Rate | None = None
    exchange_rate_date: datetime | None = None
    exchange_rate_source: str | None = Field(default=None, max_length=50)
    base_currency: Literal["USD"] | None = None
    display_currency: Literal["TRY"] | None = None
    items: list[VisitItemCreate] | None = None
    labor_amount_try: Money | None = None
    service_discount_rate: Percent | None = None
    material_discount_rate: Percent | None = None
    eur_exchange_rate: Rate | None = None
    eur_exchange_rate_date: datetime | None = None
    service_result: ServiceResult | None = None
    result_note: str | None = None


class InvoiceItemCreate(Payload):
    description: str = Field(min_length=1)
    quantity: Quantity = Decimal(1)
    unit_price: Money = Decimal(0)


class InvoiceCreate(Payload):
    customer_id: int = Field(gt=0)
    title: Title
    status: InvoiceStatus = "draft"
    due_date: datetime | None = None
    notes: str | None = None
    items: list[InvoiceItemCreate] = Field(default_factory=list)


class InvoiceUpdate(PartialPayload):
    non_nullable = {"customer_id", "title", "status", "items"}
    customer_id: int | None = Field(default=None, gt=0)
    title: Title | None = None
    status: InvoiceStatus | None = None
    due_date: datetime | None = None
    notes: str | None = None
    items: list[InvoiceItemCreate] | None = None


class Response(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int


class AuditResponse(Response):
    is_active: bool
    created_at: datetime
    updated_at: datetime


class ServiceRequestResponse(AuditResponse):
    customer_id: int
    title: str
    description: str | None
    status: str
    priority: str
    location: str | None
    scheduled_date: datetime | None
    follow_up_of_visit_id: int | None = None
    needed_parts: str | None = None
    assigned_user_id: int | None = None


class CustomerSnapshotResponse(AuditResponse):
    customer_id: int
    customer_company_name: str | None
    customer_contact_name: str | None
    customer_phone: str | None
    customer_address: str | None


class VisitItemResponse(Response):
    product_code: str | None
    material_name: str
    quantity: float
    unit_price_usd: float
    unit_price: float
    total_price_usd: float
    total_price: float
    product_id: int | None = None
    price_currency: str = "USD"
    unit_list_price: float | None = None
    discount_rate: float = 0
    unit_net_price: float | None = None
    exchange_rate_used: float | None = None
    unit: str | None = None


class VisitResponse(CustomerSnapshotResponse):
    service_request_id: int | None
    service_code: str
    scheduled_date: datetime
    actual_date: datetime | None
    duration_minutes: int | None
    status: str
    charge_type: str
    complaint: str | None
    technician_name: str | None
    notes: str | None
    technician_notes: str | None
    labor_amount_usd: float
    labor_amount: float
    vat_rate: float
    material_total_usd: float
    material_total: float
    vat_total_usd: float
    vat_total: float
    grand_total_usd: float
    grand_total: float
    exchange_rate: float | None
    exchange_rate_date: datetime | None
    exchange_rate_source: str | None
    base_currency: str
    display_currency: str
    items: list[VisitItemResponse]
    pricing_version: int = 1
    labor_amount_try: float = 0
    standard_fee_try: float | None = None
    service_discount_rate: float = 0
    material_discount_rate: float = 0
    material_subtotal_try: float = 0
    material_discount_try: float = 0
    labor_discount_try: float = 0
    eur_exchange_rate: float | None = None
    eur_exchange_rate_date: datetime | None = None
    technician_user_id: int | None = None
    service_result: str | None = None
    result_note: str | None = None


class InvoiceItemResponse(Response):
    description: str
    quantity: float
    unit_price: float
    total_price: float


class InvoiceResponse(CustomerSnapshotResponse):
    quote_id: int | None
    invoice_number: str
    title: str
    status: str
    due_date: datetime | None
    total_amount: float
    notes: str | None
    currency: str
    exchange_rate: float | None
    exchange_rate_date: datetime | None
    exchange_rate_source: str | None
    items: list[InvoiceItemResponse]
