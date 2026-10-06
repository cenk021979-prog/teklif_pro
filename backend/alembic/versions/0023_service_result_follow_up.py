"""Servis sonucu, takip talebi zinciri, kalem birimi ve fotoğraf kaynağı.

Kararlar: docs/checkpoints/TP_ROL_VE_ACILIS_KARARLARI_2026-10-06.md.
Her servis kapanır ve bir sonuç taşır; parça/tekrar ziyaret gerekiyorsa
eski servise bağlı yeni talep açılabilir. Eski kayıtlarda sonuç boştur
(uydurma sonuç yazılmaz).
"""
from alembic import op
import sqlalchemy as sa

revision = '0023_service_result_follow_up'
down_revision = '0022_user_roles'
branch_labels = None
depends_on = None


def upgrade():
    with op.batch_alter_table('service_visits') as batch:
        batch.add_column(sa.Column('service_result', sa.String(32), nullable=True))
        batch.add_column(sa.Column('result_note', sa.Text(), nullable=True))
    with op.batch_alter_table('service_requests') as batch:
        # Talep → servis → talep döngüsü olduğu için yabancı anahtar yerine
        # indeksli kimlik (technician_user_id gibi); bütünlük serviste denetlenir.
        batch.add_column(sa.Column('follow_up_of_visit_id', sa.Integer(), nullable=True))
        batch.add_column(sa.Column('needed_parts', sa.Text(), nullable=True))
        batch.add_column(sa.Column('assigned_user_id', sa.Integer(), nullable=True))
        batch.create_index('ix_service_requests_follow_up_of_visit_id', ['follow_up_of_visit_id'])
        batch.create_index('ix_service_requests_assigned_user_id', ['assigned_user_id'])
    with op.batch_alter_table('service_visit_items') as batch:
        batch.add_column(sa.Column('unit', sa.String(32), nullable=True))
    with op.batch_alter_table('service_visit_photos') as batch:
        batch.add_column(sa.Column('source', sa.String(16), nullable=True))


def downgrade():
    with op.batch_alter_table('service_visit_photos') as batch:
        batch.drop_column('source')
    with op.batch_alter_table('service_visit_items') as batch:
        batch.drop_column('unit')
    with op.batch_alter_table('service_requests') as batch:
        batch.drop_index('ix_service_requests_assigned_user_id')
        batch.drop_index('ix_service_requests_follow_up_of_visit_id')
        batch.drop_column('assigned_user_id')
        batch.drop_column('needed_parts')
        batch.drop_column('follow_up_of_visit_id')
    with op.batch_alter_table('service_visits') as batch:
        batch.drop_column('result_note')
        batch.drop_column('service_result')
