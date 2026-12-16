from __future__ import annotations

from datetime import datetime, timezone
from decimal import Decimal

from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, Numeric, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base


class QuoteDailyCounter(Base):
    __tablename__ = "quote_daily_counters"

    day_prefix: Mapped[str] = mapped_column(String(6), primary_key=True)
    last_seq: Mapped[int] = mapped_column(Integer, nullable=False, default=1000)


class Quote(Base):
    __tablename__ = "quotes"
    __table_args__ = (
        UniqueConstraint("quote_code", name="uq_quotes_quote_code"),
        UniqueConstraint("root_quote_id", "revision_number", name="uq_quotes_root_revision"),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    quote_code_base: Mapped[str] = mapped_column(String(50), nullable=False, index=True)
    quote_code: Mapped[str] = mapped_column(String(60), nullable=False, unique=True, index=True)
    revision_number: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    root_quote_id: Mapped[int | None] = mapped_column(
        ForeignKey("quotes.id", ondelete="RESTRICT"), nullable=True, index=True
    )
    parent_quote_id: Mapped[int | None] = mapped_column(
        ForeignKey("quotes.id", ondelete="SET NULL"), nullable=True
    )
    customer_id: Mapped[int] = mapped_column(Integer, nullable=False, index=True)
    service_request_id: Mapped[int | None] = mapped_column(Integer, nullable=True)
    title: Mapped[str] = mapped_column(String(255), nullable=False)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)

    # Customer Snapshot Fields
    customer_company_name: Mapped[str | None] = mapped_column(String(255), nullable=True)
    customer_contact_name: Mapped[str | None] = mapped_column(String(255), nullable=True)
    customer_phone: Mapped[str | None] = mapped_column(String(50), nullable=True)
    customer_address: Mapped[str | None] = mapped_column(Text, nullable=True)
    customer_email: Mapped[str | None] = mapped_column(String(255), nullable=True)
    customer_tax_number: Mapped[str | None] = mapped_column(String(50), nullable=True)
    customer_tax_office: Mapped[str | None] = mapped_column(String(100), nullable=True)

    # Financials & Currency (NUMERIC / Decimal)
    subtotal_usd: Mapped[Decimal] = mapped_column(
        Numeric(15, 4), nullable=False, default=Decimal("0")
    )
    subtotal: Mapped[Decimal] = mapped_column(
        Numeric(15, 4), nullable=False, default=Decimal("0")
    )
    vat_total_usd: Mapped[Decimal] = mapped_column(
        Numeric(15, 4), nullable=False, default=Decimal("0")
    )
    vat_total: Mapped[Decimal] = mapped_column(
        Numeric(15, 4), nullable=False, default=Decimal("0")
    )
    total_amount_usd: Mapped[Decimal] = mapped_column(
        Numeric(15, 4), nullable=False, default=Decimal("0")
    )
    total_amount: Mapped[Decimal] = mapped_column(
        Numeric(15, 4), nullable=False, default=Decimal("0")
    )
    exchange_rate: Mapped[Decimal | None] = mapped_column(Numeric(15, 6), nullable=True)
    eur_exchange_rate: Mapped[Decimal | None] = mapped_column(Numeric(15, 6))
    eur_exchange_rate_date: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    eur_exchange_rate_source: Mapped[str | None] = mapped_column(String(100))
    exchange_rate_date: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    exchange_rate_source: Mapped[str | None] = mapped_column(String(50), nullable=True, default="TCMB")
    base_currency: Mapped[str] = mapped_column(String(10), nullable=False, default="USD")
    display_currency: Mapped[str] = mapped_column(String(10), nullable=False, default="TRY")
    prices_include_vat: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    show_vat: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True, server_default="1")

    # Lifecycle & Terms
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="draft", index=True)
    issued_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    valid_until: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    delivery_time: Mapped[str | None] = mapped_column(String(100), nullable=True)
    payment_terms: Mapped[str | None] = mapped_column(String(100), nullable=True)
    terms_and_conditions: Mapped[str | None] = mapped_column(Text, nullable=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)

    # Integrity & Audit
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    locked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        default=lambda: datetime.now(timezone.utc),
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        default=lambda: datetime.now(timezone.utc),
        onupdate=lambda: datetime.now(timezone.utc),
    )

    # Relationships
    items: Mapped[list[QuoteItem]] = relationship(
        "QuoteItem", back_populates="quote", cascade="all, delete-orphan", lazy="selectin"
    )


class QuoteItem(Base):
    __tablename__ = "quote_items"

    id: Mapped[int] = mapped_column(primary_key=True)
    quote_id: Mapped[int] = mapped_column(
        ForeignKey("quotes.id", ondelete="CASCADE"), nullable=False, index=True
    )
    product_code: Mapped[str | None] = mapped_column(String(100), nullable=True, index=True)
    description: Mapped[str] = mapped_column(Text, nullable=False)
    quantity: Mapped[Decimal] = mapped_column(
        Numeric(14, 4), nullable=False, default=Decimal("1.0")
    )
    unit: Mapped[str] = mapped_column(String(50), nullable=False, default="Adet")
    unit_price_usd: Mapped[Decimal] = mapped_column(
        Numeric(15, 4), nullable=False, default=Decimal("0")
    )
    unit_price: Mapped[Decimal] = mapped_column(
        Numeric(15, 4), nullable=False, default=Decimal("0")
    )
    list_price_usd: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    price_currency: Mapped[str] = mapped_column(String(3), nullable=False, default="USD", server_default="USD")
    source_list_price: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    source_unit_price: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    source_total_price: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    discount_rate: Mapped[Decimal] = mapped_column(Numeric(5, 2), nullable=False, default=Decimal("0"), server_default="0")
    vat_rate: Mapped[Decimal] = mapped_column(
        Numeric(5, 2), nullable=False, default=Decimal("20.0")
    )
    total_price_usd: Mapped[Decimal] = mapped_column(
        Numeric(15, 4), nullable=False, default=Decimal("0")
    )
    total_price: Mapped[Decimal] = mapped_column(
        Numeric(15, 4), nullable=False, default=Decimal("0")
    )
    show_image: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=True, server_default="1"
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True),
        nullable=False,
        default=lambda: datetime.now(timezone.utc),
    )

    quote: Mapped[Quote] = relationship("Quote", back_populates="items")
