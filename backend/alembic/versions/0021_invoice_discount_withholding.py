"""Gelen fatura: belge iskontosu, KDV tevkifatı ve satır iskontosu (TP-DOC-DISCOUNT-001).

Yalnız boş bırakılabilir sütunlar eklenir; mevcut kayıtlar değişmez.
"""
from alembic import op
import sqlalchemy as sa

revision = '0021_invoice_discount_withholding'
down_revision = '0020_invoice_identity_unique'
branch_labels = None
depends_on = None


def upgrade():
    with op.batch_alter_table('incoming_invoices') as batch:
        batch.add_column(sa.Column('discount_total', sa.Numeric(15, 4), nullable=True))
        batch.add_column(sa.Column('withholding_total', sa.Numeric(15, 4), nullable=True))
    with op.batch_alter_table('incoming_invoice_lines') as batch:
        batch.add_column(sa.Column('discount_amount', sa.Numeric(15, 4), nullable=True))


def downgrade():
    with op.batch_alter_table('incoming_invoice_lines') as batch:
        batch.drop_column('discount_amount')
    with op.batch_alter_table('incoming_invoices') as batch:
        batch.drop_column('withholding_total')
        batch.drop_column('discount_total')
