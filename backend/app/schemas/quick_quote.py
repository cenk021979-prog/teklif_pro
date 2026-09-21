from __future__ import annotations

from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StrictBool, model_validator

from app.schemas.product import ProductResponse
from tools.quick_quote_calculator import TemplateId


Quantity = Annotated[int, Field(strict=True, ge=0, le=10000)]


class QuickQuoteRequest(BaseModel):
    model_config = ConfigDict(extra="forbid", allow_inf_nan=False)

    template_id: TemplateId
    camera_qty: Quantity = 4
    monitor_qty: Quantity = 1
    entrance_qty: Quantity = 1
    console_qty: Quantity = 0
    detector_qty: Quantity = 4
    keypad_qty: Quantity = 1
    siren_qty: Quantity = 1
    button_qty: Quantity = 1
    recording_days: float = Field(default=30, strict=True, gt=0, le=3650)
    resolution: Literal["2 MP", "4 MP", "5 MP", "6 MP", "8 MP"] = "4 MP"
    codec: Literal["H.265+", "H.265", "H.264"] = "H.265+"
    recording_ratio: float = Field(default=1, strict=True, gt=0, le=1)
    manual_bitrate_mbps: float | None = Field(default=None, strict=True, gt=0, le=1000)
    disk_capacity_tb: float | None = Field(default=None, strict=True, gt=0, le=100)
    poe_ports: Annotated[int, Field(strict=True)] = 8
    include_recorder: StrictBool = True
    include_hdd: StrictBool = True
    include_poe_switch: StrictBool = True
    include_spiral: StrictBool = False
    include_channel: StrictBool = False

    @model_validator(mode="after")
    def validate_configuration(self) -> QuickQuoteRequest:
        if self.poe_ports not in (4, 6, 8, 16):
            raise ValueError("PoE port sayısı 4, 6, 8 veya 16 olmalıdır.")
        if self.template_id in (TemplateId.ANALOG_CAMERA, TemplateId.IP_CAMERA) and not self.camera_qty:
            raise ValueError("Kamera adedi en az 1 olmalıdır.")
        if self.template_id in (TemplateId.TWO_WIRE_INTERCOM, TemplateId.IP_INTERCOM, TemplateId.SIP_INTERCOM):
            endpoints = self.monitor_qty + self.entrance_qty
            if self.template_id != TemplateId.TWO_WIRE_INTERCOM:
                endpoints += self.console_qty
            if not endpoints:
                raise ValueError("En az bir interkom ucu gereklidir.")
        return self


class QuickQuoteTemplateResponse(BaseModel):
    template_id: TemplateId
    display_name: str
    category: str
    supports_poe: bool
    supports_storage: bool


class QuickQuoteSummary(BaseModel):
    requested_days: float | None = None
    effective_days: float | None = None
    bitrate_mbps: float | None = None
    storage_tb: float | None = None
    disk_capacity_tb: float | None = None
    disk_count: int = 0
    network_mbps: float | None = None
    switch_speed_mbps: int | None = None
    switch_count: int = 0


class QuickQuoteLine(BaseModel):
    key: str
    label: str
    quantity: float
    unit: str
    candidates: list[ProductResponse]
    recommended_product_id: int | None = None


class QuickQuotePreview(BaseModel):
    template_id: TemplateId
    title: str
    summary: QuickQuoteSummary
    warnings: list[str]
    lines: list[QuickQuoteLine]
