from __future__ import annotations

from datetime import datetime
from decimal import Decimal
from typing import Any

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator


def _strip_or_none(value: Any) -> Any:
    if isinstance(value, str):
        cleaned = value.strip()
        return cleaned if cleaned else None
    return value


def _normalize_string_list(value: Any) -> Any:
    if value is None:
        return None
    if isinstance(value, str):
        cleaned = value.strip()
        if not cleaned:
            return None
        if cleaned.startswith("[") and cleaned.endswith("]"):
            try:
                import json
                parsed = json.loads(cleaned)
                if isinstance(parsed, list):
                    items = [str(x).strip() for x in parsed if str(x).strip()]
                    return items if items else None
            except Exception:
                pass
            try:
                import ast
                parsed = ast.literal_eval(cleaned)
                if isinstance(parsed, (list, tuple, set)):
                    items = [str(x).strip() for x in parsed if str(x).strip()]
                    return items if items else None
            except Exception:
                pass
            cleaned = cleaned[1:-1].strip()
            if not cleaned:
                return None
        items = [part.strip() for part in cleaned.split(",") if part.strip()]
        return items if items else None
    if isinstance(value, (list, tuple, set)):
        items = [str(x).strip() for x in value if str(x).strip()]
        return items if items else None
    return value


class ProductBase(BaseModel):
    name: str = Field(..., min_length=1, max_length=240)
    product_type: str = Field(default="inventory", max_length=32)
    barcode: str | None = Field(default=None, max_length=120)
    category: str | None = Field(default=None, max_length=120)
    sub_category: str | None = Field(default=None, max_length=120)
    device_type: str | None = Field(default=None, max_length=120)
    technology: str | None = Field(default=None, max_length=120)
    brand: str | None = Field(default=None, max_length=120)
    display_name: str | None = Field(default=None, max_length=300)
    offer_description: str | None = None
    supplier: str | None = Field(default=None, max_length=160)
    tags: list[str] | None = None
    match_codes: list[str] | None = None
    unit: str = Field(default="Adet", max_length=32)
    list_price: Decimal | None = None
    service_price_usd: Decimal = Field(default=Decimal("0"))
    site_price_usd: Decimal = Field(default=Decimal("0"))
    price_currency: str = Field(default="USD", max_length=3)
    vat_rate: Decimal = Field(default=Decimal("20"))
    track_inventory: bool = True
    is_service_material: bool = False
    stock_quantity: Decimal = Field(default=Decimal("0"))
    reorder_level: Decimal = Field(default=Decimal("0"))
    description: str | None = None
    image_url: str | None = Field(default=None, max_length=500)
    source_image_path: str | None = Field(default=None, max_length=500)
    source_pdf: str | None = Field(default=None, max_length=500)
    source_page: int | None = None
    import_source: str | None = Field(default=None, max_length=80)
    legacy_key: str | None = Field(default=None, max_length=64)
    is_active: bool = True

    @field_validator(
        "barcode",
        "category",
        "sub_category",
        "device_type",
        "technology",
        "brand",
        "display_name",
        "offer_description",
        "supplier",
        "description",
        "image_url",
        "source_image_path",
        "source_pdf",
        "import_source",
        "legacy_key",
        mode="before",
    )
    @classmethod
    def clean_nullable_strings(cls, v: Any) -> Any:
        return _strip_or_none(v)

    @field_validator("name", mode="before")
    @classmethod
    def clean_name(cls, v: Any) -> Any:
        if isinstance(v, str):
            v = v.strip()
            if not v:
                raise ValueError("Ürün adı boş veya yalnız boşluktan oluşamaz.")
        return v

    @field_validator("product_type", "unit", "price_currency", mode="before")
    @classmethod
    def clean_required_strings(cls, v: Any) -> Any:
        if isinstance(v, str):
            v = v.strip()
            if not v:
                raise ValueError("Alan boş bırakılamaz.")
        return v

    @field_validator("tags", "match_codes", mode="before")
    @classmethod
    def clean_tags_match_codes(cls, v: Any) -> Any:
        return _normalize_string_list(v)


class ProductCreate(ProductBase):
    sku: str | None = Field(default=None, max_length=80)

    @field_validator("sku", mode="before")
    @classmethod
    def clean_sku(cls, v: Any) -> Any:
        return _strip_or_none(v)


class ProductUpdate(BaseModel):
    name: str | None = Field(default=None, max_length=240)
    product_type: str | None = Field(default=None, max_length=32)
    sku: str | None = Field(default=None, max_length=80)
    barcode: str | None = Field(default=None, max_length=120)
    category: str | None = Field(default=None, max_length=120)
    sub_category: str | None = Field(default=None, max_length=120)
    device_type: str | None = Field(default=None, max_length=120)
    technology: str | None = Field(default=None, max_length=120)
    brand: str | None = Field(default=None, max_length=120)
    display_name: str | None = Field(default=None, max_length=300)
    offer_description: str | None = None
    supplier: str | None = Field(default=None, max_length=160)
    tags: list[str] | None = None
    match_codes: list[str] | None = None
    unit: str | None = Field(default=None, max_length=32)
    list_price: Decimal | None = None
    service_price_usd: Decimal | None = None
    site_price_usd: Decimal | None = None
    price_currency: str | None = Field(default=None, max_length=3)
    vat_rate: Decimal | None = None
    track_inventory: bool | None = None
    is_service_material: bool | None = None
    stock_quantity: Decimal | None = None
    reorder_level: Decimal | None = None
    description: str | None = None
    image_url: str | None = Field(default=None, max_length=500)
    source_image_path: str | None = Field(default=None, max_length=500)
    source_pdf: str | None = Field(default=None, max_length=500)
    source_page: int | None = None
    import_source: str | None = Field(default=None, max_length=80)
    legacy_key: str | None = Field(default=None, max_length=64)
    is_active: bool | None = None

    @field_validator(
        "barcode",
        "category",
        "sub_category",
        "device_type",
        "technology",
        "brand",
        "display_name",
        "offer_description",
        "supplier",
        "description",
        "image_url",
        "source_image_path",
        "source_pdf",
        "import_source",
        "legacy_key",
        mode="before",
    )
    @classmethod
    def clean_nullable_update_strings(cls, v: Any) -> Any:
        return _strip_or_none(v)

    @field_validator("tags", "match_codes", mode="before")
    @classmethod
    def clean_update_tags_match_codes(cls, v: Any) -> Any:
        return _normalize_string_list(v)

    @model_validator(mode="after")
    def validate_non_nullable_fields_not_set_to_none(self) -> ProductUpdate:
        non_nullable_fields = {
            "name": "Ürün adı",
            "product_type": "Ürün tipi",
            "unit": "Birim",
            "service_price_usd": "Hizmet fiyatı",
            "site_price_usd": "Site fiyatı",
            "price_currency": "Para birimi",
            "vat_rate": "KDV oranı",
            "track_inventory": "Stok takibi",
            "stock_quantity": "Stok miktarı",
            "reorder_level": "Kritik stok seviyesi",
            "is_active": "Aktiflik durumu",
        }
        for field_name, label in non_nullable_fields.items():
            if field_name in self.model_fields_set and getattr(self, field_name) is None:
                raise ValueError(f"{label} null olarak güncellenemez.")

        # SKU kontrolü: Gönderildiyse null, boş string veya yalnız boşluk olamaz
        if "sku" in self.model_fields_set:
            sku_val = self.sku
            if sku_val is None or not (isinstance(sku_val, str) and sku_val.strip()):
                raise ValueError("SKU null veya boş olarak güncellenemez.")
            self.sku = sku_val.strip()

        if "name" in self.model_fields_set and self.name is not None:
            name_val = self.name.strip()
            if not name_val:
                raise ValueError("Ürün adı boş olamaz.")
            self.name = name_val

        return self


class ProductResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    product_type: str
    sku: str
    barcode: str | None = None
    category: str | None = None
    sub_category: str | None = None
    device_type: str | None = None
    technology: str | None = None
    brand: str | None = None
    display_name: str | None = None
    offer_description: str | None = None
    supplier: str | None = None
    tags: list[str] | None = None
    match_codes: list[str] | None = None
    unit: str = "Adet"
    list_price: float | None = None
    service_price_usd: float = 0.0
    site_price_usd: float = 0.0
    price_currency: str = "USD"
    vat_rate: float = 20.0
    track_inventory: bool = True
    is_service_material: bool = False
    stock_quantity: float = 0.0
    reorder_level: float = 0.0
    description: str | None = None
    image_url: str | None = None
    source_image_path: str | None = None
    source_pdf: str | None = None
    source_page: int | None = None
    import_source: str | None = None
    legacy_key: str | None = None
    is_active: bool = True
    created_at: datetime
    updated_at: datetime
    model_code: str | None = None

    @field_validator("tags", "match_codes", mode="before")
    @classmethod
    def clean_response_tags_match_codes(cls, v: Any) -> Any:
        return _normalize_string_list(v)

    @model_validator(mode="after")
    def populate_model_code(self) -> ProductResponse:
        from app.services.hikvision_normalizer import normalize_hikvision
        norm = normalize_hikvision(self.name, description=self.description, brand=self.brand)
        if norm.model:
            self.model_code = norm.model
        elif self.sku and "|" not in self.sku:
            self.model_code = self.sku
        else:
            self.model_code = self.name
        return self


class ProductImportRowPreview(BaseModel):
    row_number: int
    status: str
    sku: str
    name: str
    category: str | None = None
    brand: str | None = None
    sub_category: str | None = None
    old_price: float | None = None
    new_price: float | None = None
    currency: str = "USD"
    changes: list[str] = Field(default_factory=list)
    error_message: str | None = None
    payload: dict[str, Any] = Field(default_factory=dict)


class ProductImportPreviewRequest(BaseModel):
    file_bytes_base64: str | None = None
    filename: str | None = None
    rows: list[list[str]] | None = None


class ProductImportPreviewResponse(BaseModel):
    total_rows: int
    eklenecek_count: int
    guncellenecek_count: int
    atlanacak_count: int
    hatali_count: int
    cakisan_count: int
    rows: list[ProductImportRowPreview] = Field(default_factory=list)


class ProductImportApplyRequest(BaseModel):
    items: list[dict[str, Any]] = Field(default_factory=list)


class ProductImportApplyResponse(BaseModel):
    success: bool
    message: str
    added_count: int
    updated_count: int
    unchanged_count: int
    failed_count: int

