from datetime import date, datetime
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, model_validator

Currency = Literal["USD", "TRY", "EUR"]
ChargeType = Literal["paid", "free", "warranty", "maintenance", "contract"]
Amount = Annotated[Decimal, Field(gt=0, max_digits=15, decimal_places=4)]
Rate = Annotated[Decimal, Field(gt=0, max_digits=15, decimal_places=6)]


class Payload(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True, allow_inf_nan=False)


class ApprovalCreate(Payload):
    # TP-019D: servis cari kaydı yalnız TL final servis bedeliyle yapılır.
    currency: Currency = "TRY"
    eur_per_usd: Rate | None = None
    conversion_note: str | None = Field(default=None, max_length=1000)


class PaymentCreate(Payload):
    customer_id: int = Field(gt=0)
    amount: Amount
    currency: Currency
    note: str | None = Field(default=None, max_length=2000)
    idempotency_key: UUID


class IncomingInvoiceCreate(Payload):
    supplier: str = Field(min_length=1, max_length=255)
    invoice_number: str = Field(min_length=1, max_length=100)
    invoice_date: date
    due_date: date | None = None
    amount: Amount
    currency: Currency = "TRY"
    paid: bool = False
    notes: str | None = Field(default=None, max_length=5000)

    @model_validator(mode="after")
    def validate_dates(self):
        if self.due_date is not None and self.due_date < self.invoice_date:
            raise ValueError("Vade tarihi fatura tarihinden önce olamaz.")
        return self


class ApprovalResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    visit_id: int
    customer_id: int
    customer_name: str
    service_code: str
    charge_type: str
    currency: str
    amount: float
    eur_per_usd: float | None
    conversion_note: str | None
    visit_snapshot: dict
    created_at: datetime


class AccountingServiceResponse(BaseModel):
    visit_id: int
    service_code: str
    customer_id: int
    customer_name: str
    charge_type: str
    grand_total_usd: float
    grand_total: float
    has_exchange_rate: bool
    completed_date: datetime
    approval: ApprovalResponse | None = None


class MovementResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    customer_id: int
    customer_name: str
    approval_id: int | None
    idempotency_key: str
    kind: str
    amount: float
    currency: str
    note: str | None
    created_at: datetime


class BalanceResponse(BaseModel):
    customer_id: int
    customer_name: str
    currency: str
    debit_total: float
    payment_total: float
    balance: float


class IncomingInvoiceResponse(IncomingInvoiceCreate):
    model_config = ConfigDict(from_attributes=True)
    id: int
    amount: float
    is_active: bool
    # TP-024: belgeden onaylanan faturada dolu.
    supplier_tax_id: str | None = None
    discount_total: float | None = None
    withholding_total: float | None = None
    source_draft_id: int | None = None
    reversed_at: datetime | None = None
    reversal_note: str | None = None
    created_at: datetime
    updated_at: datetime
