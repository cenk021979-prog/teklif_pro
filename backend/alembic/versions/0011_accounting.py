"""Service charge types and accounting ledger.

Revision ID: 0011_accounting
Revises: 0010_quote_templates
"""
from alembic import op
import sqlalchemy as sa

revision = '0011_accounting'
down_revision = '0010_quote_templates'
branch_labels = None
depends_on = None


def _created():
    return sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now())


def _customer():
    return sa.Column('customer_id', sa.Integer(), sa.ForeignKey('customers.id', ondelete='RESTRICT'), nullable=False)


def upgrade():
    op.add_column('service_visits', sa.Column('charge_type', sa.String(24), nullable=False, server_default='paid'))
    op.create_table('accounting_approvals',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('visit_id', sa.Integer(), sa.ForeignKey('service_visits.id', ondelete='RESTRICT'), nullable=False, unique=True),
        _customer(), sa.Column('customer_name', sa.String(255), nullable=False),
        sa.Column('service_code', sa.String(64), nullable=False),
        sa.Column('charge_type', sa.String(24), nullable=False),
        sa.Column('currency', sa.String(3), nullable=False),
        sa.Column('amount', sa.Numeric(15, 4), nullable=False),
        sa.Column('eur_per_usd', sa.Numeric(15, 6)), sa.Column('conversion_note', sa.Text()),
        sa.Column('visit_snapshot', sa.JSON(), nullable=False), _created())
    op.create_table('account_movements',
        sa.Column('id', sa.Integer(), primary_key=True), _customer(),
        sa.Column('customer_name', sa.String(255), nullable=False),
        sa.Column('approval_id', sa.Integer(), sa.ForeignKey('accounting_approvals.id', ondelete='RESTRICT'), unique=True),
        sa.Column('idempotency_key', sa.String(36), nullable=False, unique=True),
        sa.Column('kind', sa.String(24), nullable=False),
        sa.Column('amount', sa.Numeric(15, 4), nullable=False),
        sa.Column('currency', sa.String(3), nullable=False), sa.Column('note', sa.Text()), _created(),
        sa.CheckConstraint('amount > 0', name='ck_account_movement_positive'),
        sa.CheckConstraint("currency IN ('USD','TRY','EUR')", name='ck_account_movement_currency'),
        sa.CheckConstraint("kind IN ('service_debit','payment')", name='ck_account_movement_kind'))
    op.create_table('incoming_invoices',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('supplier', sa.String(255), nullable=False),
        sa.Column('invoice_number', sa.String(100), nullable=False),
        sa.Column('invoice_date', sa.Date(), nullable=False), sa.Column('due_date', sa.Date()),
        sa.Column('amount', sa.Numeric(15, 4), nullable=False),
        sa.Column('currency', sa.String(3), nullable=False),
        sa.Column('paid', sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column('notes', sa.Text()),
        sa.Column('is_active', sa.Boolean(), nullable=False, server_default=sa.true()), _created(),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.UniqueConstraint('supplier', 'invoice_number', name='uq_incoming_invoice_supplier_number'))
    for table in ('accounting_approvals', 'account_movements'):
        op.create_index(f'ix_{table}_customer_id', table, ['customer_id'])


def downgrade():
    for table in ('incoming_invoices', 'account_movements', 'accounting_approvals'):
        op.drop_table(table)
    with op.batch_alter_table('service_visits') as batch:
        batch.drop_column('charge_type')
