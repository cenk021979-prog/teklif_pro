"""Add lossless v0.7.9 catalog metadata fields.

Revision ID: 0003_product_catalog_metadata
Revises: 0002_products
Create Date: 2026-09-17
"""
from collections.abc import Sequence

from alembic import op
import sqlalchemy as sa


revision: str = "0003_product_catalog_metadata"
down_revision: str | Sequence[str] | None = "0002_products"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column("products", sa.Column("display_name", sa.String(300)))
    op.add_column("products", sa.Column("offer_description", sa.Text()))
    op.add_column("products", sa.Column("supplier", sa.String(160)))
    op.add_column("products", sa.Column("tags", sa.JSON()))
    op.add_column("products", sa.Column("match_codes", sa.JSON()))
    op.add_column("products", sa.Column("list_price", sa.Numeric(14, 4)))
    op.add_column("products", sa.Column("source_image_path", sa.String(500)))
    op.add_column("products", sa.Column("source_pdf", sa.String(500)))
    op.add_column("products", sa.Column("source_page", sa.Integer()))
    op.add_column("products", sa.Column("import_source", sa.String(80)))
    op.add_column("products", sa.Column("legacy_key", sa.String(64)))
    op.create_index(op.f("ix_products_supplier"), "products", ["supplier"])
    op.create_index(
        op.f("ix_products_import_source"), "products", ["import_source"]
    )
    op.create_index(
        "ux_products_legacy_key", "products", ["legacy_key"], unique=True
    )


def downgrade() -> None:
    op.drop_index("ux_products_legacy_key", table_name="products")
    op.drop_index(op.f("ix_products_import_source"), table_name="products")
    op.drop_index(op.f("ix_products_supplier"), table_name="products")
    op.drop_column("products", "legacy_key")
    op.drop_column("products", "import_source")
    op.drop_column("products", "source_page")
    op.drop_column("products", "source_pdf")
    op.drop_column("products", "source_image_path")
    op.drop_column("products", "list_price")
    op.drop_column("products", "match_codes")
    op.drop_column("products", "tags")
    op.drop_column("products", "supplier")
    op.drop_column("products", "offer_description")
    op.drop_column("products", "display_name")
