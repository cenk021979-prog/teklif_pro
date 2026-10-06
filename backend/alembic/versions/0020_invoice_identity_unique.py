"""Gelen fatura kimliği: ETTN ve VKN+fatura no için yarışa dayanıklı tekillik.

Yalnız iki kısmi tekil indeks eklenir; veri değişmez. Ters kayıtla kapanan
(reversed_at dolu) faturalar kapsam dışıdır. Mevcut veride çakışma varsa
indeks kurulmaz ve açıkça hata verilir (veri sessizce silinmez/değiştirilmez).
"""
from alembic import op
import sqlalchemy as sa

revision = '0020_invoice_identity_unique'
down_revision = '0019_correction_library'
branch_labels = None
depends_on = None

ETTN_INDEX = 'uq_incoming_invoice_ettn_open'
TAXID_INDEX = 'uq_incoming_invoice_taxid_number_open'


def _refuse_existing_duplicates():
    bind = op.get_bind()
    checks = {
        'ETTN': "SELECT ettn FROM incoming_invoices WHERE ettn IS NOT NULL AND reversed_at IS NULL "
                "GROUP BY ettn HAVING COUNT(*) > 1",
        'VKN+fatura no': "SELECT supplier_tax_id, invoice_number FROM incoming_invoices "
                         "WHERE supplier_tax_id IS NOT NULL AND reversed_at IS NULL "
                         "GROUP BY supplier_tax_id, invoice_number HAVING COUNT(*) > 1",
    }
    for label, query in checks.items():
        if bind.execute(sa.text(query)).first() is not None:
            raise RuntimeError(
                f"Gelen faturalarda yinelenen {label} var; tekillik indeksi kurulmadı. "
                "Önce kayıtları elle inceleyip çözün (otomatik silme/değiştirme yapılmaz).")


def upgrade():
    _refuse_existing_duplicates()
    # postgresql_where: ileride PostgreSQL'e geçilirse indeks yine kısmi kalsın (SQLite yok sayar).
    ettn_open = sa.text('ettn IS NOT NULL AND reversed_at IS NULL')
    taxid_open = sa.text('supplier_tax_id IS NOT NULL AND reversed_at IS NULL')
    op.create_index(ETTN_INDEX, 'incoming_invoices', ['ettn'], unique=True,
                    sqlite_where=ettn_open, postgresql_where=ettn_open)
    op.create_index(TAXID_INDEX, 'incoming_invoices', ['supplier_tax_id', 'invoice_number'], unique=True,
                    sqlite_where=taxid_open, postgresql_where=taxid_open)


def downgrade():
    op.drop_index(TAXID_INDEX, table_name='incoming_invoices')
    op.drop_index(ETTN_INDEX, table_name='incoming_invoices')
