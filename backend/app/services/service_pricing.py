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

from dataclasses import dataclass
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


# --------------------------------------------------------------------- v2 (TP-021)
@dataclass(frozen=True)
class ServicePricingV2:
    """Sade mobil servis formunun TL hesabı; ekran, PDF ve cari aynı sayıyı kullanır."""

    line_units_tl: tuple[int, ...]
    line_totals_tl: tuple[int, ...]
    material_subtotal_tl: int
    material_discount_tl: int
    material_tl: int
    labor_base_tl: int
    labor_discount_tl: int
    labor_tl: int
    vat_tl: int
    subtotal_tl: int
    grand_total_tl: int


def _percent(value: Decimal | None) -> Decimal:
    rate = Decimal(value or 0)
    if rate < 0 or rate > 100:
        raise ValueError("İndirim/KDV oranı 0 ile 100 arasında olmalıdır.")
    return rate


def price_service_v2(
    *,
    lines: Iterable[tuple[Decimal, Decimal]],
    labor_base_try: Decimal,
    service_discount_rate: Decimal,
    material_discount_rate: Decimal,
    vat_rate: Decimal,
) -> ServicePricingV2:
    """``lines``: (miktar, birim net TL) çiftleri; birim TL tam liraya yuvarlanır.

    1. Satır TL = tam(miktar × tam(birim TL)); malzeme ara toplamı = satırlar.
    2. Malzeme indirimi % ara toplama bir kez uygulanır (tam lira).
    3. Servis indirimi % yalnız işçiliğe uygulanır (tam lira).
    4. KDV = tam((malzeme + işçilik) × oran); 5. final = en yakın 50 TL.
    Oranlar 0–100 olduğu için hiçbir ara tutar negatif olamaz.
    """
    material_rate = _percent(material_discount_rate)
    service_rate = _percent(service_discount_rate)
    vat = _percent(vat_rate)
    units: list[int] = []
    totals: list[int] = []
    for quantity, unit_try in lines:
        unit_tl = whole_tl(unit_try)
        units.append(unit_tl)
        totals.append(whole_tl(Decimal(quantity) * unit_tl))
    material_subtotal = sum(totals)
    material_discount = whole_tl(Decimal(material_subtotal) * material_rate / Decimal(100))
    material = material_subtotal - material_discount
    labor_base = whole_tl(Decimal(labor_base_try or 0))
    labor_discount = whole_tl(Decimal(labor_base) * service_rate / Decimal(100))
    labor = labor_base - labor_discount
    base = material + labor
    vat_tl = whole_tl(Decimal(base) * vat / Decimal(100)) if base > 0 else 0
    subtotal = base + vat_tl
    return ServicePricingV2(
        line_units_tl=tuple(units),
        line_totals_tl=tuple(totals),
        material_subtotal_tl=material_subtotal,
        material_discount_tl=material_discount,
        material_tl=material,
        labor_base_tl=labor_base,
        labor_discount_tl=labor_discount,
        labor_tl=labor,
        vat_tl=vat_tl,
        subtotal_tl=subtotal,
        grand_total_tl=round_to_nearest_50_tl(subtotal),
    )
