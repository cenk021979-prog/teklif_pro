from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, model_validator
from app.schemas.quote import QuoteResponse

ProjectStatus = Literal["draft", "in_progress", "completed", "cancelled"]


class ProjectCreate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    customer_id: int = Field(gt=0)
    title: str = Field(min_length=1, max_length=255)
    description: str | None = None
    status: ProjectStatus = "draft"


class ProjectUpdate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    customer_id: int | None = Field(default=None, gt=0)
    title: str | None = Field(default=None, min_length=1, max_length=255)
    description: str | None = None
    status: ProjectStatus | None = None
    is_active: bool | None = None

    @model_validator(mode="after")
    def required_values(self):
        for name in {"customer_id", "title", "status", "is_active"} & self.model_fields_set:
            if getattr(self, name) is None:
                raise ValueError(f"{name} null olamaz.")
        return self


class ProjectQuoteAttach(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    quote_id: int = Field(gt=0)
    section_title: str = Field(min_length=1, max_length=255)


class ProjectQuoteUpdate(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True)
    section_title: str = Field(min_length=1, max_length=255)


class ProjectQuoteOrder(BaseModel):
    quote_ids: list[int]


class ProjectQuoteResponse(BaseModel):
    id: int
    quote_id: int
    section_title: str
    sort_order: int
    quote_code: str
    quote_title: str
    quote_status: str
    quote_is_active: bool
    included_in_totals: bool
    total_amount_usd: float
    total_amount: float
    has_exchange_rate: bool


class ProjectResponse(BaseModel):
    id: int
    customer_id: int
    customer_company_name: str
    title: str
    description: str | None
    status: str
    is_active: bool
    created_at: datetime
    updated_at: datetime
    sections: list[ProjectQuoteResponse]
    total_amount_usd: float
    total_amount: float
    included_quote_count: int
    excluded_quote_count: int
    missing_exchange_rate_count: int
    totals_note: str


class ProjectDocumentSection(BaseModel):
    section_title: str
    quote: QuoteResponse


class ProjectDocumentResponse(BaseModel):
    project: ProjectResponse
    sections: list[ProjectDocumentSection]
