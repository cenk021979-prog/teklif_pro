"""Reusable quote templates with independent price snapshots.

Revision ID: 0010_quote_templates
Revises: 0009_quote_discounts
"""
from alembic import op
import sqlalchemy as sa

revision = "0010_quote_templates"
down_revision = "0009_quote_discounts"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "quote_templates",
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("title", sa.String(255), nullable=False),
        sa.Column("rows", sa.JSON(), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default="1"),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )


def downgrade():
    op.drop_table("quote_templates")
