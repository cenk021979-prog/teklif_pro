"""Preserve list price and discount in quote/revision snapshots.

Revision ID: 0009_quote_discounts
Revises: 0008_projects
"""
from alembic import op
import sqlalchemy as sa

revision = '0009_quote_discounts'
down_revision = '0008_projects'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('quote_items', sa.Column('list_price_usd', sa.Numeric(15, 4), nullable=True))
    op.add_column('quote_items', sa.Column('discount_rate', sa.Numeric(5, 2), nullable=False, server_default='0'))


def downgrade():
    with op.batch_alter_table('quote_items') as batch:
        batch.drop_column('discount_rate')
        batch.drop_column('list_price_usd')
