from datetime import date, datetime, timezone
from decimal import Decimal

from sqlalchemy import Boolean, CheckConstraint, Date, DateTime, ForeignKey, Index, Integer, JSON, Numeric, String, Text, UniqueConstraint, text
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base


class AccountingApproval(Base):
    __tablename__ = "accounting_approvals"
    id: Mapped[int] = mapped_column(primary_key=True)
    visit_id: Mapped[int] = mapped_column(ForeignKey("service_visits.id", ondelete="RESTRICT"), unique=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id", ondelete="RESTRICT"), index=True)
    customer_name: Mapped[str] = mapped_column(String(255))
    service_code: Mapped[str] = mapped_column(String(64))
    charge_type: Mapped[str] = mapped_column(String(24))
    currency: Mapped[str] = mapped_column(String(3))
    amount: Mapped[Decimal] = mapped_column(Numeric(15, 4))
    eur_per_usd: Mapped[Decimal | None] = mapped_column(Numeric(15, 6))
    conversion_note: Mapped[str | None] = mapped_column(Text)
    visit_snapshot: Mapped[dict] = mapped_column(JSON)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))


class AccountMovement(Base):
    __tablename__ = "account_movements"
    __table_args__ = (
        CheckConstraint("amount > 0", name="ck_account_movement_positive"),
        CheckConstraint("currency IN ('USD','TRY','EUR')", name="ck_account_movement_currency"),
        CheckConstraint("kind IN ('service_debit','payment')", name="ck_account_movement_kind"),
    )
    id: Mapped[int] = mapped_column(primary_key=True)
    customer_id: Mapped[int] = mapped_column(ForeignKey("customers.id", ondelete="RESTRICT"), index=True)
    customer_name: Mapped[str] = mapped_column(String(255))
    approval_id: Mapped[int | None] = mapped_column(ForeignKey("accounting_approvals.id", ondelete="RESTRICT"), unique=True)
    idempotency_key: Mapped[str] = mapped_column(String(36), unique=True)
    kind: Mapped[str] = mapped_column(String(24))
    amount: Mapped[Decimal] = mapped_column(Numeric(15, 4))
    currency: Mapped[str] = mapped_column(String(3))
    note: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))


class IncomingInvoice(Base):
    __tablename__ = "incoming_invoices"
    __table_args__ = (
        UniqueConstraint("supplier", "invoice_number", name="uq_incoming_invoice_supplier_number"),
        # Eşzamanlı onayda aynı ETTN / VKN+fatura no ikinci kez yazılamaz (0020);
        # ters kayıtla kapanan fatura kapsam dışıdır.
        Index("uq_incoming_invoice_ettn_open", "ettn", unique=True,
              sqlite_where=text("ettn IS NOT NULL AND reversed_at IS NULL"),
              postgresql_where=text("ettn IS NOT NULL AND reversed_at IS NULL")),
        Index("uq_incoming_invoice_taxid_number_open", "supplier_tax_id", "invoice_number", unique=True,
              sqlite_where=text("supplier_tax_id IS NOT NULL AND reversed_at IS NULL"),
              postgresql_where=text("supplier_tax_id IS NOT NULL AND reversed_at IS NULL")),
    )
    id: Mapped[int] = mapped_column(primary_key=True)
    supplier: Mapped[str] = mapped_column(String(255))
    invoice_number: Mapped[str] = mapped_column(String(100))
    invoice_date: Mapped[date] = mapped_column(Date)
    due_date: Mapped[date | None] = mapped_column(Date)
    amount: Mapped[Decimal] = mapped_column(Numeric(15, 4))
    currency: Mapped[str] = mapped_column(String(3))
    paid: Mapped[bool] = mapped_column(Boolean, default=False)
    notes: Mapped[str | None] = mapped_column(Text)
    # TP-024: belgeden onaylanan fatura (elle girilende boş).
    supplier_tax_id: Mapped[str | None] = mapped_column(String(11))
    ettn: Mapped[str | None] = mapped_column(String(64), index=True)
    subtotal: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    vat_total: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    # 0021: belge iskontosu ve KDV tevkifatı (amount = ödenecek tutar).
    discount_total: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    withholding_total: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    source_draft_id: Mapped[int | None] = mapped_column(Integer, index=True)
    # Ters kayıtla düzeltildiyse: pasif + neden (silinmez, izlenebilir).
    reversed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    reversal_note: Mapped[str | None] = mapped_column(Text)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc))
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.now(timezone.utc), onupdate=lambda: datetime.now(timezone.utc))
