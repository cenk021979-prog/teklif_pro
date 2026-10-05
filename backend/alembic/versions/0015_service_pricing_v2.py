"""Servis fiyatlandırma v2, uygulama ayarları ve servis malzemesi sınıfı (TP-021).

Yalnız sütun/tablo ekler; mevcut kayıtlar değişmez:
- Eski servisler ``pricing_version=1`` olarak kalır ve TP-019D hesabıyla
  gösterilmeye devam eder. Yeni mobil form ``pricing_version=2`` yazar.
- Eski servis kalemleri ``price_currency='USD'`` sayılır (eski form yalnız
  USD birim fiyat yazıyordu).
- ``app_settings`` standart servis bedelini (KDV hariç, TL) tutar; başlangıç
  değeri 2500.
"""
from alembic import op
import sqlalchemy as sa

revision = '0015_service_pricing_v2'
down_revision = '0014_service_final_total'
branch_labels = None
depends_on = None

_VISIT_COLUMNS = (
    sa.Column('pricing_version', sa.Integer(), nullable=False, server_default='1'),
    sa.Column('labor_amount_try', sa.Numeric(15, 4), nullable=False, server_default='0'),
    sa.Column('standard_fee_try', sa.Numeric(15, 4), nullable=True),
    sa.Column('service_discount_rate', sa.Numeric(5, 2), nullable=False, server_default='0'),
    sa.Column('material_discount_rate', sa.Numeric(5, 2), nullable=False, server_default='0'),
    sa.Column('material_subtotal_try', sa.Numeric(15, 4), nullable=False, server_default='0'),
    sa.Column('material_discount_try', sa.Numeric(15, 4), nullable=False, server_default='0'),
    sa.Column('labor_discount_try', sa.Numeric(15, 4), nullable=False, server_default='0'),
    sa.Column('eur_exchange_rate', sa.Numeric(15, 6), nullable=True),
    sa.Column('eur_exchange_rate_date', sa.DateTime(timezone=True), nullable=True),
    sa.Column('technician_user_id', sa.Integer(), nullable=True),
)

_ITEM_COLUMNS = (
    sa.Column('product_id', sa.Integer(), nullable=True),
    sa.Column('price_currency', sa.String(3), nullable=False, server_default='USD'),
    sa.Column('unit_list_price', sa.Numeric(15, 4), nullable=True),
    sa.Column('discount_rate', sa.Numeric(5, 2), nullable=False, server_default='0'),
    sa.Column('unit_net_price', sa.Numeric(15, 4), nullable=True),
    sa.Column('exchange_rate_used', sa.Numeric(15, 6), nullable=True),
)


def upgrade():
    op.create_table(
        'app_settings',
        sa.Column('key', sa.String(120), primary_key=True),
        sa.Column('value', sa.JSON(), nullable=False),
        sa.Column('updated_by_user_id', sa.Integer(), nullable=True),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False,
                  server_default=sa.func.now()),
    )
    op.execute(
        "INSERT INTO app_settings (key, value) VALUES "
        "('service.standard_fee_try', '2500')"
    )
    for column in _VISIT_COLUMNS:
        op.add_column('service_visits', column)
    op.create_index('ix_service_visits_technician_user_id', 'service_visits', ['technician_user_id'])
    for column in _ITEM_COLUMNS:
        op.add_column('service_visit_items', column)
    op.add_column(
        'products',
        sa.Column('is_service_material', sa.Boolean(), nullable=False, server_default=sa.false()),
    )
    op.create_index('ix_products_is_service_material', 'products', ['is_service_material'])


def downgrade():
    op.drop_index('ix_products_is_service_material', table_name='products')
    with op.batch_alter_table('products') as batch:
        batch.drop_column('is_service_material')
    with op.batch_alter_table('service_visit_items') as batch:
        for column in reversed(_ITEM_COLUMNS):
            batch.drop_column(column.name)
    op.drop_index('ix_service_visits_technician_user_id', table_name='service_visits')
    with op.batch_alter_table('service_visits') as batch:
        for column in reversed(_VISIT_COLUMNS):
            batch.drop_column(column.name)
    op.drop_table('app_settings')
