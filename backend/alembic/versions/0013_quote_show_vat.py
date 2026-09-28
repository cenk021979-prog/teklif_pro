"""Persist quote-level VAT display preference (show_vat)."""
from alembic import op
import sqlalchemy as sa

revision = '0013_quote_show_vat'
down_revision = '0012_quote_currencies'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column(
        'quotes',
        sa.Column('show_vat', sa.Boolean(), nullable=False, server_default=sa.true()),
    )


def downgrade():
    with op.batch_alter_table('quotes') as batch:
        batch.drop_column('show_vat')
