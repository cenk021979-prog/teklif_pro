"""Add service requests, visits and invoices without changing existing snapshots.

Revision ID: 0007_operations
Revises: 0006_customers
"""
from alembic import op
import sqlalchemy as sa

revision = "0007_operations"
down_revision = "0006_customers"
branch_labels = None
depends_on = None


def _audit():
    return [
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    ]


def _customer():
    return sa.Column("customer_id", sa.Integer(), sa.ForeignKey("customers.id", ondelete="RESTRICT"), nullable=False)


def _snapshot():
    return [
        sa.Column("customer_company_name", sa.String(255)),
        sa.Column("customer_contact_name", sa.String(255)),
        sa.Column("customer_phone", sa.String(50)),
        sa.Column("customer_address", sa.Text()),
    ]


def _exchange():
    return [
        sa.Column("exchange_rate", sa.Numeric(15, 6)),
        sa.Column("exchange_rate_date", sa.DateTime(timezone=True)),
        sa.Column("exchange_rate_source", sa.String(50)),
    ]


def upgrade():
    op.create_table(
        "service_requests",
        sa.Column("id", sa.Integer(), primary_key=True), _customer(),
        sa.Column("title", sa.String(255), nullable=False),
        sa.Column("description", sa.Text()),
        sa.Column("status", sa.String(32), nullable=False, server_default="new"),
        sa.Column("priority", sa.String(16), nullable=False, server_default="normal"),
        sa.Column("location", sa.Text()),
        sa.Column("scheduled_date", sa.DateTime(timezone=True)), *_audit(),
    )
    op.create_table(
        "service_visits",
        sa.Column("id", sa.Integer(), primary_key=True), _customer(),
        sa.Column("service_request_id", sa.Integer(), sa.ForeignKey("service_requests.id", ondelete="RESTRICT")),
        sa.Column("service_code", sa.String(64), nullable=False, unique=True),
        sa.Column("scheduled_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("actual_date", sa.DateTime(timezone=True)),
        sa.Column("duration_minutes", sa.Integer()),
        sa.Column("status", sa.String(32), nullable=False, server_default="scheduled"),
        sa.Column("complaint", sa.Text()),
        sa.Column("technician_name", sa.String(255)),
        sa.Column("notes", sa.Text()), sa.Column("technician_notes", sa.Text()),
        sa.Column("vat_rate", sa.Numeric(5, 2), nullable=False, server_default="20"),
        *[sa.Column(name, sa.Numeric(15, 4), nullable=False, server_default="0") for name in (
            "labor_amount_usd", "labor_amount", "material_total_usd", "material_total",
            "vat_total_usd", "vat_total", "grand_total_usd", "grand_total",
        )],
        sa.Column("base_currency", sa.String(3), nullable=False, server_default="USD"),
        sa.Column("display_currency", sa.String(3), nullable=False, server_default="TRY"),
        *_exchange(), *_snapshot(), *_audit(),
    )
    op.create_table(
        "service_visit_items",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("visit_id", sa.Integer(), sa.ForeignKey("service_visits.id", ondelete="CASCADE"), nullable=False),
        sa.Column("product_code", sa.String(100)), sa.Column("material_name", sa.Text(), nullable=False),
        sa.Column("quantity", sa.Numeric(14, 4), nullable=False),
        *[sa.Column(name, sa.Numeric(15, 4), nullable=False) for name in (
            "unit_price_usd", "unit_price", "total_price_usd", "total_price",
        )],
    )
    op.create_table(
        "invoices",
        sa.Column("id", sa.Integer(), primary_key=True), _customer(),
        sa.Column("quote_id", sa.Integer(), sa.ForeignKey("quotes.id", ondelete="RESTRICT"), unique=True),
        sa.Column("invoice_number", sa.String(64), nullable=False, unique=True),
        sa.Column("title", sa.String(255), nullable=False),
        sa.Column("status", sa.String(32), nullable=False, server_default="draft"),
        sa.Column("due_date", sa.DateTime(timezone=True)),
        sa.Column("total_amount", sa.Numeric(15, 4), nullable=False, server_default="0"),
        sa.Column("notes", sa.Text()),
        sa.Column("currency", sa.String(3), nullable=False, server_default="TRY"),
        *_exchange(), *_snapshot(), *_audit(),
    )
    op.create_table(
        "invoice_items",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("invoice_id", sa.Integer(), sa.ForeignKey("invoices.id", ondelete="CASCADE"), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("quantity", sa.Numeric(14, 4), nullable=False),
        sa.Column("unit_price", sa.Numeric(15, 4), nullable=False),
        sa.Column("total_price", sa.Numeric(15, 4), nullable=False),
    )
    for table in ("service_requests", "service_visits", "invoices"):
        for column in ("customer_id", "status"):
            op.create_index(f"ix_{table}_{column}", table, [column])
    op.create_index("ix_service_visits_service_request_id", "service_visits", ["service_request_id"])
    op.create_index("ix_service_visit_items_visit_id", "service_visit_items", ["visit_id"])
    op.create_index("ix_invoice_items_invoice_id", "invoice_items", ["invoice_id"])


def downgrade():
    for table in ("invoice_items", "invoices", "service_visit_items", "service_visits", "service_requests"):
        op.drop_table(table)
