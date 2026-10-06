from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class DocumentUpload(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    client_uid: str = Field(min_length=8, max_length=64, pattern=r"^[A-Za-z0-9_-]+$")
    file_name: str | None = Field(default=None, max_length=255)
    data_base64: str = Field(min_length=4)


class DraftLine(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    description: str = Field(default="", max_length=300)
    quantity: Decimal | None = Field(default=None, ge=0, le=Decimal("1e9"))
    unit: str | None = Field(default=None, max_length=24)
    unit_price: Decimal | None = Field(default=None, ge=0, le=Decimal("1e12"))
    vat_rate: Decimal | None = Field(default=None, ge=0, le=100)
    line_total: Decimal | None = Field(default=None, ge=0, le=Decimal("1e12"))
    product_id: int | None = Field(default=None, gt=0)
    # Satır iskontosu (tutar): miktar × birim fiyat − iskonto = satır tutarı.
    discount_amount: Decimal | None = Field(default=None, ge=0, le=Decimal("1e12"))
    # Birim kuralı: 1 belge birimi = stock_factor stok birimi (boş = 1).
    stock_factor: Decimal | None = Field(default=None, gt=0, le=100000)


class DraftFields(BaseModel):
    """Kullanıcının düzenlediği taslak. Boş alan boş kalır; uydurma yok."""
    model_config = ConfigDict(str_strip_whitespace=True)
    supplier_name: str | None = Field(default=None, max_length=255)
    supplier_tax_id: str | None = Field(default=None, pattern=r"^\d{10,11}$")
    invoice_number: str | None = Field(default=None, max_length=100)
    invoice_date: date | None = None
    ettn: str | None = Field(default=None, max_length=64)
    # Desteklenmeyen para birimi okunursa boş kalır (uydurma TRY yok).
    currency: Literal["TRY", "USD", "EUR"] | None = "TRY"
    subtotal: Decimal | None = Field(default=None, ge=0, le=Decimal("1e12"))
    vat_total: Decimal | None = Field(default=None, ge=0, le=Decimal("1e12"))
    grand_total: Decimal | None = Field(default=None, ge=0, le=Decimal("1e12"))
    # Belge düzeyi iskonto ve KDV tevkifatı (isteğe bağlı). Genel toplam ödenecek
    # tutardır: ara toplam + KDV − tevkifat.
    discount_total: Decimal | None = Field(default=None, ge=0, le=Decimal("1e12"))
    withholding_total: Decimal | None = Field(default=None, ge=0, le=Decimal("1e12"))
    lines: list[DraftLine] = Field(default_factory=list, max_length=500)


class DraftUpdate(BaseModel):
    fields: DraftFields
    # Kullanıcının "kontrol ettim" dediği alanlar; işaretleri kalkar.
    reviewed: list[str] = Field(default_factory=list, max_length=20)


class DraftSummary(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    original_name: str | None
    content_type: str
    source_kind: str
    status: str
    supplier_name: str | None = None
    invoice_number: str | None = None
    grand_total: str | None = None
    currency: str | None = None
    flag_count: int = 0
    created_at: datetime


class DraftResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    client_uid: str
    original_name: str | None
    content_type: str
    size_bytes: int
    source_kind: str
    page_count: int | None
    status: str
    extracted_text: str | None
    extracted_fields: dict
    fields: dict
    flags: dict
    incoming_invoice_id: int | None = None
    confirmed_at: datetime | None = None
    created_at: datetime
    updated_at: datetime


class DraftConfirm(BaseModel):
    """Kullanıcı onayı. Aynı anahtarla tekrar gönderim ikinci kayıt açmaz."""
    model_config = ConfigDict(str_strip_whitespace=True)
    idempotency_key: str = Field(min_length=8, max_length=64, pattern=r"^[A-Za-z0-9_-]+$")
    due_date: date | None = None
    paid: bool = False
    notes: str | None = Field(default=None, max_length=2000)


class DraftReverse(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    reason: str = Field(min_length=3, max_length=500)


class MovementResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    product_id: int
    product_name: str | None = None
    quantity: float
    kind: str
    unit_cost: float | None
    currency: str | None
    incoming_invoice_id: int | None
    reversal_of_id: int | None
    note: str | None
    created_at: datetime


class LedgerInvoice(BaseModel):
    id: int
    supplier: str
    invoice_number: str
    amount: float
    currency: str
    is_active: bool
    reversed_at: datetime | None
    reversal_note: str | None


class DraftLedger(BaseModel):
    """Taslaktan doğan kayıtların izi (ters kayıtlar dahil)."""
    draft: DraftResponse
    invoices: list[LedgerInvoice]
    movements: list[MovementResponse]
    expense_lines: int = 0


class DocumentSettings(BaseModel):
    # Kapalıyken öneri uygulanmaz ve yeni kural çıkarılmaz.
    suggestions_enabled: bool


class RuleToggle(BaseModel):
    is_enabled: bool


class RuleResponse(BaseModel):
    id: int
    supplier_key: str
    kind: str
    source_text: str
    target_product_id: int | None
    target_product_name: str | None
    target_value: str | None
    stock_factor: float | None
    is_enabled: bool
    uses_count: int
    created_from_draft_id: int | None
    last_used_at: datetime | None
    updated_at: datetime


class CorrectionResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)
    id: int
    draft_id: int
    supplier_key: str
    field: str
    extracted_value: object | None
    confirmed_value: object | None
    created_at: datetime
