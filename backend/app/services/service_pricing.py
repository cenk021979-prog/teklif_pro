"""Servis bedeli: müşteriye ve cariye giden tek gerçek tutar (TP-019D).

Kural, Flutter tarafındaki ``ServiceVisitCustomerPricing.fromComponents`` ve
``roundToNearest50TL`` ile birebir aynıdır:

1. Her kalemin birim TL'si tam liraya yuvarlanır, satır TL'si
   ``miktar × birim TL`` tam liraya yuvarlanır.
2. Malzeme TL = satır TL toplamı; işçilik TL = tam liraya yuvarlanmış işçilik.
3. KDV TL = (malzeme + işçilik) × oran, tam liraya yuvarlanır.
4. Ara toplam en yakın 50 TL'ye yuvarlanır (25 TL'de yukarı).

Ham küsuratlı tutar yalnız bu hesabın ara adımıdır; saklanmaz, müşteriye
gösterilmez, cariye yazılmaz.
"""
from __future__ import annotations

from decimal import Decimal, ROUND_HALF_UP
from typing import Iterable, Protocol


class _Item(Protocol):
    quantity: Decimal
    unit_price_usd: Decimal
    unit_price: Decimal


def whole_tl(value: Decimal) -> int:
    """Tam liraya yuvarlar (yarım değerlerde sıfırdan uzağa, Dart ``round``)."""
    return int(Decimal(value).quantize(Decimal(1), rounding=ROUND_HALF_UP))


def round_to_nearest_50_tl(amount: int) -> int:
    """En yakın 50 TL; 25 TL ve üstü yukarı (873 → 850, 875 → 900)."""
    if amount == 0:
        return 0
    if amount < 0:
        return -round_to_nearest_50_tl(-amount)
    return ((amount + 25) // 50) * 50


def final_service_total_tl(
    *,
    items: Iterable[_Item],
    exchange_rate: Decimal | None,
    vat_rate: Decimal,
    raw_material_try: Decimal,
    raw_labor_try: Decimal,
    raw_vat_try: Decimal,
    raw_grand_try: Decimal,
) -> int:
    rate = Decimal(exchange_rate or 0)
    line_totals: list[int] = []
    for item in items:
        raw_unit = item.unit_price if item.unit_price and item.unit_price > 0 else (
            item.unit_price_usd * rate if rate > 0 else Decimal(0)
        )
        unit_tl = whole_tl(raw_unit)
        line_totals.append(whole_tl(Decimal(item.quantity) * unit_tl))

    material_tl = sum(line_totals) if line_totals else whole_tl(raw_material_try)
    labor_tl = whole_tl(raw_labor_try)
    base_tl = material_tl + labor_tl
    vat = Decimal(vat_rate or 0)
    vat_tl = (
        whole_tl(Decimal(base_tl) * vat / Decimal(100))
        if vat > 0 and base_tl > 0
        else whole_tl(raw_vat_try)
    )
    subtotal_tl = material_tl + labor_tl + vat_tl
    if subtotal_tl <= 0:
        subtotal_tl = whole_tl(raw_grand_try)
    return round_to_nearest_50_tl(subtotal_tl)
