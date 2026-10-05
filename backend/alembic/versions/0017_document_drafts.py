"""Fiş/fatura belge taslağı (TP-023). Dosyalar DB dışında."""
from alembic import op
import sqlalchemy as sa

revision = '0017_document_drafts'
down_revision = '0016_service_visit_photos'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'document_drafts',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('client_uid', sa.String(64), nullable=False, unique=True),
        sa.Column('stored_path', sa.String(500), nullable=False),
        sa.Column('original_name', sa.String(255), nullable=True),
        sa.Column('content_type', sa.String(64), nullable=False),
        sa.Column('size_bytes', sa.Integer(), nullable=False),
        sa.Column('sha256', sa.String(64), nullable=False),
        sa.Column('source_kind', sa.String(24), nullable=False),
        sa.Column('page_count', sa.Integer(), nullable=True),
        sa.Column('extracted_text', sa.Text(), nullable=True),
        sa.Column('extracted_fields', sa.JSON(), nullable=False),
        sa.Column('fields', sa.JSON(), nullable=False),
        sa.Column('flags', sa.JSON(), nullable=False),
        sa.Column('status', sa.String(16), nullable=False, server_default='draft'),
        sa.Column('uploaded_by_user_id', sa.Integer(), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_index('ix_document_drafts_sha256', 'document_drafts', ['sha256'])
    op.create_index('ix_document_drafts_status', 'document_drafts', ['status'])


def downgrade():
    op.drop_index('ix_document_drafts_status', table_name='document_drafts')
    op.drop_index('ix_document_drafts_sha256', table_name='document_drafts')
    op.drop_table('document_drafts')
