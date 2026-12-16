"""Persist per-line product image visibility preference (show_image)."""
from alembic import op
import sqlalchemy as sa

revision = '0024_quote_item_show_image'
down_revision = '0023_service_result_follow_up'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column(
        'quote_items',
        sa.Column('show_image', sa.Boolean(), nullable=False, server_default=sa.true()),
    )


def downgrade():
    with op.batch_alter_table('quote_items') as batch:
        batch.drop_column('show_image')
