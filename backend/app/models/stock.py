"""TP-024: onaylı gelen fatura kalemleri ve stok hareketleri.

Stok miktarı ``products.stock_quantity``'de durur; her değişiklik burada
izlenebilir bir harekettir. Düzeltme silme/üzerine yazma ile değil ters
hareketle yapılır. Alış maliyeti (``unit_cost``) ürün satış fiyatını
değiştirmez.
"""
from datetime import datetime, timezone
from decimal import Decimal

from sqlalchemy import DateTime, ForeignKey, Integer, Numeric, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.database import Base


class IncomingInvoiceLine(Base):
    __tablename__ = "incoming_invoice_lines"
    id: Mapped[int] = mapped_column(primary_key=True)
    invoice_id: Mapped[int] = mapped_column(ForeignKey("incoming_invoices.id", ondelete="RESTRICT"), index=True)
    line_no: Mapped[int] = mapped_column(Integer)
    description: Mapped[str] = mapped_column(String(300))
    quantity: Mapped[Decimal | None] = mapped_column(Numeric(14, 3))
    unit: Mapped[str | None] = mapped_column(String(24))
    unit_cost: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    vat_rate: Mapped[Decimal | None] = mapped_column(Numeric(5, 2))
    line_total: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    discount_amount: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    # Boşsa stoksuz gider kalemi (ör. nakliye, işçilik).
    product_id: Mapped[int | None] = mapped_column(ForeignKey("products.id", ondelete="RESTRICT"), index=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=lambda: datetime.now(timezone.utc)
    )


class StockMovement(Base):
    __tablename__ = "stock_movements"
    id: Mapped[int] = mapped_column(primary_key=True)
    product_id: Mapped[int] = mapped_column(ForeignKey("products.id", ondelete="RESTRICT"), index=True)
    # Pozitif giriş, negatif çıkış.
    quantity: Mapped[Decimal] = mapped_column(Numeric(14, 3))
    # purchase | purchase_reversal
    kind: Mapped[str] = mapped_column(String(24))
    unit_cost: Mapped[Decimal | None] = mapped_column(Numeric(15, 4))
    currency: Mapped[str | None] = mapped_column(String(3))
    incoming_invoice_id: Mapped[int | None] = mapped_column(
        ForeignKey("incoming_invoices.id", ondelete="RESTRICT"), index=True
    )
    invoice_line_id: Mapped[int | None] = mapped_column(ForeignKey("incoming_invoice_lines.id", ondelete="RESTRICT"))
    # Bir hareket en fazla bir kez ters kayıtla düzeltilir.
    reversal_of_id: Mapped[int | None] = mapped_column(ForeignKey("stock_movements.id", ondelete="RESTRICT"), unique=True)
    note: Mapped[str | None] = mapped_column(Text)
    created_by_user_id: Mapped[int | None] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=lambda: datetime.now(timezone.utc)
    )
