"""Persistent service requests, visits and invoice snapshots."""
from __future__ import annotations

from datetime import datetime, timezone
from decimal import Decimal

from sqlalchemy import Boolean, DateTime, ForeignKey, Integer, Numeric, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base


class AuditMixin:
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), nullable=False
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=lambda: datetime.now(timezone.utc),
        onupdate=lambda: datetime.now(timezone.utc), nullable=False,
    )


class CustomerSnapshotMixin:
    customer_company_name: Mapped[str | None] = mapped_column(String(255))
    customer_contact_name: Mapped[str | None] = mapped_column(String(255))
    customer_phone: Mapped[str | None] = mapped_column(String(50))
    customer_address: Mapped[str | None] = mapped_column(Text)


class ServiceRequest(AuditMixin, Base):
    __tablename__ = "service_requests"
    id: Mapped[int] = mapped_column(primary_key=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id", ondelete="RESTRICT"), index=True)
    title: Mapped[str] = mapped_column(String(255))
    description: Mapped[str | None] = mapped_column(Text)
    status: Mapped[str] = mapped_column(String(32), default="new", index=True)
    priority: Mapped[str] = mapped_column(String(16), default="normal")
    location: Mapped[str | None] = mapped_column(Text)
    scheduled_date: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # Takip zinciri: parça/tekrar ziyaret için eski servisten açılan talep.
    # Döngü (talep → servis → talep) nedeniyle yabancı anahtar yok; serviste denetlenir.
    follow_up_of_visit_id: Mapped[int | None] = mapped_column(Integer, index=True)
    needed_parts: Mapped[str | None] = mapped_column(Text)
    assigned_user_id: Mapped[int | None] = mapped_column(Integer, index=True)


class ServiceVisit(CustomerSnapshotMixin, AuditMixin, Base):
    __tablename__ = "service_visits"
    id: Mapped[int] = mapped_column(primary_key=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id", ondelete="RESTRICT"), index=True)
    service_request_id: Mapped[int | None] = mapped_column(ForeignKey("service_requests.id", ondelete="RESTRICT"), index=True)
    service_code: Mapped[str] = mapped_column(String(64), unique=True)
    scheduled_date: Mapped[datetime] = mapped_column(DateTime(timezone=True))
    actual_date: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    duration_minutes: Mapped[int | None]
    status: Mapped[str] = mapped_column(String(32), default="scheduled", index=True)
    charge_type: Mapped[str] = mapped_column(String(24), default="paid", server_default="paid")
    complaint: Mapped[str | None] = mapped_column(Text)
    technician_name: Mapped[str | None] = mapped_column(String(255))
    notes: Mapped[str | None] = mapped_column(Text)
    technician_notes: Mapped[str | None] = mapped_column(Text)
    labor_amount_usd: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0))
    labor_amount: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0))
    vat_rate: Mapped[Decimal] = mapped_column(Numeric(5, 2), default=Decimal(20))
    material_total_usd: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0))
    material_total: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0))
    vat_total_usd: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0))
    vat_total: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0))
    grand_total_usd: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0))
    grand_total: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0))
    exchange_rate: Mapped[Decimal | None] = mapped_column(Numeric(15, 6))
    exchange_rate_date: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    exchange_rate_source: Mapped[str | None] = mapped_column(String(50))
    base_currency: Mapped[str] = mapped_column(String(3), default="USD")
    display_currency: Mapped[str] = mapped_column(String(3), default="TRY")
    # TP-021: v1 = eski USD formu (TP-019D aynen); v2 = sade mobil form
    # (TL işçilik, kalem para birimi + kur snapshot, % indirimler).
    pricing_version: Mapped[int] = mapped_column(Integer, default=1, server_default="1")
    labor_amount_try: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0), server_default="0")
    standard_fee_try: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    service_discount_rate: Mapped[Decimal] = mapped_column(Numeric(5, 2), default=Decimal(0), server_default="0")
    material_discount_rate: Mapped[Decimal] = mapped_column(Numeric(5, 2), default=Decimal(0), server_default="0")
    material_subtotal_try: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0), server_default="0")
    material_discount_try: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0), server_default="0")
    labor_discount_try: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0), server_default="0")
    eur_exchange_rate: Mapped[Decimal | None] = mapped_column(Numeric(15, 6))
    eur_exchange_rate_date: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    technician_user_id: Mapped[int | None] = mapped_column(Integer, index=True)
    # Her servis kapanır ve bir sonuç taşır (eski kayıtlarda boş).
    service_result: Mapped[str | None] = mapped_column(String(32))
    result_note: Mapped[str | None] = mapped_column(Text)
    items: Mapped[list[ServiceVisitItem]] = relationship(
        back_populates="visit", cascade="all, delete-orphan", lazy="selectin", order_by="ServiceVisitItem.id"
    )


class ServiceVisitItem(Base):
    __tablename__ = "service_visit_items"
    id: Mapped[int] = mapped_column(primary_key=True)
    visit_id: Mapped[int] = mapped_column(ForeignKey("service_visits.id", ondelete="CASCADE"), index=True)
    product_code: Mapped[str | None] = mapped_column(String(100))
    material_name: Mapped[str] = mapped_column(Text)
    quantity: Mapped[Decimal] = mapped_column(Numeric(14, 4))
    unit_price_usd: Mapped[Decimal] = mapped_column(Numeric(15, 4))
    unit_price: Mapped[Decimal] = mapped_column(Numeric(15, 4))
    total_price_usd: Mapped[Decimal] = mapped_column(Numeric(15, 4))
    total_price: Mapped[Decimal] = mapped_column(Numeric(15, 4))
    # TP-021 snapshot: kayıt anındaki katalog fiyatı, para birimi, iskonto ve kur.
    product_id: Mapped[int | None] = mapped_column(Integer)
    price_currency: Mapped[str] = mapped_column(String(3), default="USD", server_default="USD")
    unit_list_price: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    discount_rate: Mapped[Decimal] = mapped_column(Numeric(5, 2), default=Decimal(0), server_default="0")
    unit_net_price: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    exchange_rate_used: Mapped[Decimal | None] = mapped_column(Numeric(15, 6))
    unit: Mapped[str | None] = mapped_column(String(32))
    visit: Mapped[ServiceVisit] = relationship(back_populates="items")


class Invoice(CustomerSnapshotMixin, AuditMixin, Base):
    __tablename__ = "invoices"
    id: Mapped[int] = mapped_column(primary_key=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id", ondelete="RESTRICT"), index=True)
    # A quote can be invoiced once, including archived invoices and concurrent requests.
    quote_id: Mapped[int | None] = mapped_column(ForeignKey("quotes.id", ondelete="RESTRICT"), unique=True)
    invoice_number: Mapped[str] = mapped_column(String(64), unique=True)
    title: Mapped[str] = mapped_column(String(255))
    status: Mapped[str] = mapped_column(String(32), default="draft", index=True)
    due_date: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    total_amount: Mapped[Decimal] = mapped_column(Numeric(15, 4), default=Decimal(0))
    notes: Mapped[str | None] = mapped_column(Text)
    currency: Mapped[str] = mapped_column(String(3), default="TRY")
    exchange_rate: Mapped[Decimal | None] = mapped_column(Numeric(15, 6))
    exchange_rate_date: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    exchange_rate_source: Mapped[str | None] = mapped_column(String(50))
    items: Mapped[list[InvoiceItem]] = relationship(
        back_populates="invoice", cascade="all, delete-orphan", lazy="selectin", order_by="InvoiceItem.id"
    )


class InvoiceItem(Base):
    __tablename__ = "invoice_items"
    id: Mapped[int] = mapped_column(primary_key=True)
    invoice_id: Mapped[int] = mapped_column(ForeignKey("invoices.id", ondelete="CASCADE"), index=True)
    description: Mapped[str] = mapped_column(Text)
    quantity: Mapped[Decimal] = mapped_column(Numeric(14, 4))
    unit_price: Mapped[Decimal] = mapped_column(Numeric(15, 4))
    total_price: Mapped[Decimal] = mapped_column(Numeric(15, 4))
    invoice: Mapped[Invoice] = relationship(back_populates="items")
