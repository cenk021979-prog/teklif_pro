"""Servis fotoğrafı ilişkisi ve metadata (TP-022). Dosyalar DB dışında."""
from alembic import op
import sqlalchemy as sa

revision = '0016_service_visit_photos'
down_revision = '0015_service_pricing_v2'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'service_visit_photos',
        sa.Column('id', sa.Integer(), primary_key=True),
        sa.Column('visit_id', sa.Integer(), sa.ForeignKey('service_visits.id', ondelete='RESTRICT'), nullable=False),
        sa.Column('client_uid', sa.String(64), nullable=False, unique=True),
        sa.Column('stored_path', sa.String(500), nullable=False),
        sa.Column('original_name', sa.String(255), nullable=True),
        sa.Column('content_type', sa.String(64), nullable=False),
        sa.Column('size_bytes', sa.Integer(), nullable=False),
        sa.Column('sha256', sa.String(64), nullable=False),
        sa.Column('caption', sa.Text(), nullable=True),
        sa.Column('uploaded_by_user_id', sa.Integer(), nullable=True),
        sa.Column('is_active', sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False, server_default=sa.func.now()),
    )
    op.create_index('ix_service_visit_photos_visit_id', 'service_visit_photos', ['visit_id'])
    op.create_index('ix_service_visit_photos_sha256', 'service_visit_photos', ['sha256'])


def downgrade():
    op.drop_index('ix_service_visit_photos_sha256', table_name='service_visit_photos')
    op.drop_index('ix_service_visit_photos_visit_id', table_name='service_visit_photos')
    op.drop_table('service_visit_photos')
