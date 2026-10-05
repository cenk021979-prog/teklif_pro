"""Düzeltme kitaplığı: onaylı örnekler + tedarikçi kuralları (TP-025)."""
from alembic import op
import sqlalchemy as sa

revision = '0019_correction_library'
down_revision = '0018_document_confirmation'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'document_corrections',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('draft_id', sa.Integer(), nullable=False),
        sa.Column('supplier_key', sa.String(160), nullable=False),
        sa.Column('field', sa.String(40), nullable=False),
        sa.Column('extracted_value', sa.JSON(), nullable=True),
        sa.Column('confirmed_value', sa.JSON(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_index('ix_document_corrections_draft_id', 'document_corrections', ['draft_id'])
    op.create_index('ix_document_corrections_supplier_key', 'document_corrections', ['supplier_key'])
    op.create_table(
        'supplier_rules',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('supplier_key', sa.String(160), nullable=False),
        sa.Column('kind', sa.String(24), nullable=False),
        sa.Column('source_text', sa.String(300), nullable=False),
        sa.Column('target_product_id', sa.Integer(), nullable=True),
        sa.Column('target_value', sa.String(255), nullable=True),
        sa.Column('stock_factor', sa.Numeric(14, 4), nullable=True),
        sa.Column('is_enabled', sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column('uses_count', sa.Integer(), nullable=False, server_default='0'),
        sa.Column('created_from_draft_id', sa.Integer(), nullable=True),
        sa.Column('last_used_at', sa.DateTime(timezone=True), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.UniqueConstraint('supplier_key', 'kind', 'source_text', name='uq_supplier_rule'),
    )
    op.create_index('ix_supplier_rules_supplier_key', 'supplier_rules', ['supplier_key'])


def downgrade():
    op.drop_index('ix_supplier_rules_supplier_key', table_name='supplier_rules')
    op.drop_table('supplier_rules')
    op.drop_index('ix_document_corrections_supplier_key', table_name='document_corrections')
    op.drop_index('ix_document_corrections_draft_id', table_name='document_corrections')
    op.drop_table('document_corrections')
