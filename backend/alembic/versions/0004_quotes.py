"""Add quotes, quote_items, and quote_daily_counters tables.

Revision ID: 0004_quotes
Revises: 0003_product_catalog_metadata
Create Date: 2026-09-18
"""
from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa


revision: str = "0004_quotes"
down_revision: str | Sequence[str] | None = "0003_product_catalog_metadata"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    # 1. quote_daily_counters
    op.create_table(
        "quote_daily_counters",
        sa.Column("day_prefix", sa.String(6), primary_key=True),
        sa.Column("last_seq", sa.Integer(), nullable=False, server_default="1000"),
    )

    # 2. quotes
    op.create_table(
        "quotes",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("quote_code_base", sa.String(50), nullable=False),
        sa.Column("quote_code", sa.String(60), nullable=False),
        sa.Column("revision_number", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("root_quote_id", sa.Integer(), sa.ForeignKey("quotes.id", ondelete="RESTRICT"), nullable=True),
        sa.Column("parent_quote_id", sa.Integer(), sa.ForeignKey("quotes.id", ondelete="SET NULL"), nullable=True),
        sa.Column("customer_id", sa.Integer(), nullable=False),
        sa.Column("service_request_id", sa.Integer(), nullable=True),
        sa.Column("title", sa.String(255), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("customer_company_name", sa.String(255), nullable=True),
        sa.Column("customer_contact_name", sa.String(255), nullable=True),
        sa.Column("customer_phone", sa.String(50), nullable=True),
        sa.Column("customer_address", sa.Text(), nullable=True),
        sa.Column("customer_email", sa.String(255), nullable=True),
        sa.Column("customer_tax_number", sa.String(50), nullable=True),
        sa.Column("customer_tax_office", sa.String(100), nullable=True),
        sa.Column("subtotal_usd", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("subtotal", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("vat_total_usd", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("vat_total", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("total_amount_usd", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("total_amount", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("exchange_rate", sa.Numeric(15, 6), nullable=True),
        sa.Column("exchange_rate_date", sa.DateTime(timezone=True), nullable=True),
        sa.Column("exchange_rate_source", sa.String(50), nullable=True, server_default="TCMB"),
        sa.Column("base_currency", sa.String(10), nullable=False, server_default="USD"),
        sa.Column("display_currency", sa.String(10), nullable=False, server_default="TRY"),
        sa.Column("prices_include_vat", sa.Boolean(), nullable=False, server_default="1"),
        sa.Column("status", sa.String(20), nullable=False, server_default="draft"),
        sa.Column("issued_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("valid_until", sa.DateTime(timezone=True), nullable=True),
        sa.Column("delivery_time", sa.String(100), nullable=True),
        sa.Column("payment_terms", sa.String(100), nullable=True),
        sa.Column("terms_and_conditions", sa.Text(), nullable=True),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default="1"),
        sa.Column("locked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.UniqueConstraint("quote_code", name="uq_quotes_quote_code"),
        sa.UniqueConstraint("root_quote_id", "revision_number", name="uq_quotes_root_revision"),
    )
    op.create_index(op.f("ix_quotes_quote_code_base"), "quotes", ["quote_code_base"])
    op.create_index(op.f("ix_quotes_customer_id"), "quotes", ["customer_id"])
    op.create_index(op.f("ix_quotes_status"), "quotes", ["status"])
    op.create_index(op.f("ix_quotes_root_quote_id"), "quotes", ["root_quote_id"])

    # 3. quote_items
    op.create_table(
        "quote_items",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("quote_id", sa.Integer(), sa.ForeignKey("quotes.id", ondelete="CASCADE"), nullable=False),
        sa.Column("product_code", sa.String(100), nullable=True),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("quantity", sa.Numeric(14, 4), nullable=False, server_default="1.0"),
        sa.Column("unit", sa.String(50), nullable=False, server_default="Adet"),
        sa.Column("unit_price_usd", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("unit_price", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("vat_rate", sa.Numeric(5, 2), nullable=False, server_default="20.0"),
        sa.Column("total_price_usd", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("total_price", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_index(op.f("ix_quote_items_quote_id"), "quote_items", ["quote_id"])
    op.create_index(op.f("ix_quote_items_product_code"), "quote_items", ["product_code"])


def downgrade() -> None:
    op.drop_table("quote_items")
    op.drop_table("quotes")
    op.drop_table("quote_daily_counters")
