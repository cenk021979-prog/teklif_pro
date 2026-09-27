"""Preserve original line currency and EUR/TRY quote snapshots."""
from alembic import op
import sqlalchemy as sa

revision = '0012_quote_currencies'
down_revision = '0011_accounting'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('quotes', sa.Column('eur_exchange_rate', sa.Numeric(15, 6)))
    op.add_column('quotes', sa.Column('eur_exchange_rate_date', sa.DateTime(timezone=True)))
    op.add_column('quotes', sa.Column('eur_exchange_rate_source', sa.String(100)))
    op.add_column('quote_items', sa.Column('price_currency', sa.String(3), nullable=False, server_default='USD'))
    for name in ('source_list_price', 'source_unit_price', 'source_total_price'):
        op.add_column('quote_items', sa.Column(name, sa.Numeric(15, 4)))
    # Nullable native amounts deliberately fall back to the original USD values.
    # No historical price or total is rewritten.


def downgrade():
    with op.batch_alter_table('quote_items') as batch:
        for name in ('price_currency', 'source_list_price', 'source_unit_price', 'source_total_price'):
            batch.drop_column(name)
    with op.batch_alter_table('quotes') as batch:
        for name in ('eur_exchange_rate', 'eur_exchange_rate_date', 'eur_exchange_rate_source'):
            batch.drop_column(name)
