"""Belge onayı: gelen fatura kalemleri + stok hareketleri (TP-024).

Mevcut gelen faturalar ve ürün stokları aynen korunur; yalnız yeni sütun ve
tablolar eklenir.
"""
from alembic import op
import sqlalchemy as sa

revision = '0018_document_confirmation'
down_revision = '0017_document_drafts'
branch_labels = None
depends_on = None


def upgrade():
    with op.batch_alter_table('incoming_invoices') as batch:
        batch.add_column(sa.Column('supplier_tax_id', sa.String(11), nullable=True))
        batch.add_column(sa.Column('ettn', sa.String(64), nullable=True))
        batch.add_column(sa.Column('subtotal', sa.Numeric(15, 4), nullable=True))
        batch.add_column(sa.Column('vat_total', sa.Numeric(15, 4), nullable=True))
        batch.add_column(sa.Column('source_draft_id', sa.Integer(), nullable=True))
        batch.add_column(sa.Column('reversed_at', sa.DateTime(timezone=True), nullable=True))
        batch.add_column(sa.Column('reversal_note', sa.Text(), nullable=True))
    op.create_index('ix_incoming_invoices_source_draft_id', 'incoming_invoices', ['source_draft_id'])
    op.create_index('ix_incoming_invoices_ettn', 'incoming_invoices', ['ettn'])

    with op.batch_alter_table('document_drafts') as batch:
        batch.add_column(sa.Column('incoming_invoice_id', sa.Integer(), nullable=True))
        batch.add_column(sa.Column('confirm_key', sa.String(64), nullable=True))
        batch.add_column(sa.Column('confirmed_at', sa.DateTime(timezone=True), nullable=True))
        batch.add_column(sa.Column('confirmed_by_user_id', sa.Integer(), nullable=True))
    op.create_index('ix_document_drafts_confirm_key', 'document_drafts', ['confirm_key'], unique=True)

    op.create_table(
        'incoming_invoice_lines',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('invoice_id', sa.Integer(), sa.ForeignKey('incoming_invoices.id', ondelete='RESTRICT'), nullable=False),
        sa.Column('line_no', sa.Integer(), nullable=False),
        sa.Column('description', sa.String(300), nullable=False),
        sa.Column('quantity', sa.Numeric(14, 3), nullable=True),
        sa.Column('unit', sa.String(24), nullable=True),
        sa.Column('unit_cost', sa.Numeric(15, 4), nullable=True),
        sa.Column('vat_rate', sa.Numeric(5, 2), nullable=True),
        sa.Column('line_total', sa.Numeric(15, 4), nullable=True),
        sa.Column('product_id', sa.Integer(), sa.ForeignKey('products.id', ondelete='RESTRICT'), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_index('ix_incoming_invoice_lines_invoice_id', 'incoming_invoice_lines', ['invoice_id'])
    op.create_index('ix_incoming_invoice_lines_product_id', 'incoming_invoice_lines', ['product_id'])

    op.create_table(
        'stock_movements',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('product_id', sa.Integer(), sa.ForeignKey('products.id', ondelete='RESTRICT'), nullable=False),
        sa.Column('quantity', sa.Numeric(14, 3), nullable=False),
        sa.Column('kind', sa.String(24), nullable=False),
        sa.Column('unit_cost', sa.Numeric(15, 4), nullable=True),
        sa.Column('currency', sa.String(3), nullable=True),
        sa.Column('incoming_invoice_id', sa.Integer(), sa.ForeignKey('incoming_invoices.id', ondelete='RESTRICT'), nullable=True),
        sa.Column('invoice_line_id', sa.Integer(), sa.ForeignKey('incoming_invoice_lines.id', ondelete='RESTRICT'), nullable=True),
        sa.Column('reversal_of_id', sa.Integer(), sa.ForeignKey('stock_movements.id', ondelete='RESTRICT'), nullable=True, unique=True),
        sa.Column('note', sa.Text(), nullable=True),
        sa.Column('created_by_user_id', sa.Integer(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_index('ix_stock_movements_product_id', 'stock_movements', ['product_id'])
    op.create_index('ix_stock_movements_incoming_invoice_id', 'stock_movements', ['incoming_invoice_id'])


def downgrade():
    op.drop_index('ix_stock_movements_incoming_invoice_id', table_name='stock_movements')
    op.drop_index('ix_stock_movements_product_id', table_name='stock_movements')
    op.drop_table('stock_movements')
    op.drop_index('ix_incoming_invoice_lines_product_id', table_name='incoming_invoice_lines')
    op.drop_index('ix_incoming_invoice_lines_invoice_id', table_name='incoming_invoice_lines')
    op.drop_table('incoming_invoice_lines')
    op.drop_index('ix_document_drafts_confirm_key', table_name='document_drafts')
    with op.batch_alter_table('document_drafts') as batch:
        for column in ('confirmed_by_user_id', 'confirmed_at', 'confirm_key', 'incoming_invoice_id'):
            batch.drop_column(column)
    op.drop_index('ix_incoming_invoices_ettn', table_name='incoming_invoices')
    op.drop_index('ix_incoming_invoices_source_draft_id', table_name='incoming_invoices')
    with op.batch_alter_table('incoming_invoices') as batch:
        for column in ('reversal_note', 'reversed_at', 'source_draft_id', 'vat_total', 'subtotal', 'ettn', 'supplier_tax_id'):
            batch.drop_column(column)
