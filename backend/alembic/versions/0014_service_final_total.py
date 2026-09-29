"""Servis grand_total = 50 TL'ye yuvarlanmış final servis bedeli (TP-019D).

Önceden grand_total ham TL karşılığıydı (grand_total_usd × kur); müşteri
PDF'i ise 50 TL'ye yuvarlanmış tutarı gösteriyordu. Bu migration mevcut
servislerin grand_total değerini müşteriye gösterilen final tutara çeker.

Muhasebe onayı almış servislere dokunulmaz: onların cari hareketi ve
visit_snapshot'ı onay anındaki tutarla yazılmıştır ve kilitlidir.

Hesap app/services/service_pricing.py ile aynıdır; migration uygulama
koduna bağımlı kalmasın diye burada kopyalanmıştır.
"""
from decimal import Decimal, ROUND_HALF_UP

from alembic import op
import sqlalchemy as sa

revision = '0014_service_final_total'
down_revision = '0013_quote_show_vat'
branch_labels = None
depends_on = None


def _dec(value) -> Decimal:
    return Decimal(str(value)) if value is not None else Decimal(0)


def _whole(value: Decimal) -> int:
    return int(value.quantize(Decimal(1), rounding=ROUND_HALF_UP))


def _round50(amount: int) -> int:
    if amount == 0:
        return 0
    if amount < 0:
        return -_round50(-amount)
    return ((amount + 25) // 50) * 50


def _final_total(visit, items) -> int:
    rate = _dec(visit.exchange_rate)
    lines = []
    for item in items:
        unit = _dec(item.unit_price)
        raw_unit = unit if unit > 0 else (_dec(item.unit_price_usd) * rate if rate > 0 else Decimal(0))
        lines.append(_whole(_dec(item.quantity) * _whole(raw_unit)))
    material = sum(lines) if lines else _whole(_dec(visit.material_total))
    labor = _whole(_dec(visit.labor_amount))
    base = material + labor
    vat_rate = _dec(visit.vat_rate)
    vat = _whole(Decimal(base) * vat_rate / Decimal(100)) if vat_rate > 0 and base > 0 else _whole(_dec(visit.vat_total))
    subtotal = material + labor + vat
    if subtotal <= 0:
        subtotal = _whole(_dec(visit.grand_total_usd) * rate)
    return _round50(subtotal)


def upgrade():
    bind = op.get_bind()
    visits = bind.execute(sa.text(
        "SELECT v.id, v.exchange_rate, v.vat_rate, v.material_total, v.labor_amount, "
        "v.vat_total, v.grand_total_usd FROM service_visits v "
        "WHERE NOT EXISTS (SELECT 1 FROM accounting_approvals a WHERE a.visit_id = v.id)"
    )).fetchall()
    for visit in visits:
        items = bind.execute(sa.text(
            "SELECT quantity, unit_price_usd, unit_price FROM service_visit_items WHERE visit_id = :id"
        ), {"id": visit.id}).fetchall()
        bind.execute(
            sa.text("UPDATE service_visits SET grand_total = :total WHERE id = :id"),
            {"total": _final_total(visit, items), "id": visit.id},
        )


def downgrade():
    # Ham TL karşılığı (grand_total_usd × kur) geri hesaplanır.
    op.execute(
        "UPDATE service_visits SET grand_total = ROUND(grand_total_usd * COALESCE(exchange_rate, 0), 4) "
        "WHERE NOT EXISTS (SELECT 1 FROM accounting_approvals a WHERE a.visit_id = service_visits.id)"
    )
