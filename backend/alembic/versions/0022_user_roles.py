"""Kullanıcı yetkileri (Satış/Servis/Muhasebe/Yönetici) ve açılış ekranı.

Mevcut kullanıcılar Yönetici olur: bugünkü davranış (herkes her şeyi görür)
yetkiler yönetici tarafından daraltılana kadar değişmez; kimse dışarıda kalmaz.
"""
from alembic import op
import sqlalchemy as sa

revision = '0022_user_roles'
down_revision = '0021_invoice_discount_withholding'
branch_labels = None
depends_on = None


def upgrade():
    with op.batch_alter_table('users') as batch:
        batch.add_column(sa.Column('roles', sa.JSON(), nullable=False, server_default=sa.text("'[\"admin\"]'")))
        batch.add_column(sa.Column('start_screen', sa.String(16), nullable=True))


def downgrade():
    with op.batch_alter_table('users') as batch:
        batch.drop_column('start_screen')
        batch.drop_column('roles')
