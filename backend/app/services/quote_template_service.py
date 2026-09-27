from decimal import Decimal, ROUND_HALF_UP

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.product import Product
from app.models.quote_template import QuoteTemplate
from app.schemas.product import ProductResponse
from app.schemas.quote_template import (
    QuoteTemplateCreate, QuoteTemplatePreview, QuoteTemplatePreviewRow, QuoteTemplateRow,
)


async def get_template(session: AsyncSession, template_id: int) -> QuoteTemplate:
    template = await session.get(QuoteTemplate, template_id)
    if template is None or not template.is_active:
        raise HTTPException(status_code=404, detail="Teklif şablonu bulunamadı.")
    return template


async def list_templates(session: AsyncSession) -> list[QuoteTemplate]:
    result = await session.scalars(select(QuoteTemplate).where(QuoteTemplate.is_active.is_(True)).order_by(QuoteTemplate.updated_at.desc(), QuoteTemplate.id.desc()))
    return list(result)


async def save_template(session: AsyncSession, payload: QuoteTemplateCreate, template_id: int | None = None) -> QuoteTemplate:
    template = await get_template(session, template_id) if template_id is not None else QuoteTemplate()
    template.title = payload.title
    template.rows = [row.model_dump(mode="json") for row in payload.rows]
    session.add(template)
    await session.commit()
    await session.refresh(template)
    return template


async def delete_template(session: AsyncSession, template_id: int) -> None:
    template = await get_template(session, template_id)
    template.is_active = False
    await session.commit()


async def preview_template(session: AsyncSession, template_id: int) -> QuoteTemplatePreview:
    template = await get_template(session, template_id)
    saved_rows = [QuoteTemplateRow.model_validate(row) for row in template.rows]
    codes = {row.product_code for row in saved_rows if row.product_code}
    products = await session.scalars(select(Product).where(Product.is_active.is_(True), Product.sku.in_(codes)))
    by_sku = {product.sku: product for product in products}
    rows = []
    warnings = []
    for index, row in enumerate(saved_rows, 1):
        product = by_sku.get(row.product_code)
        price = row.source_list_price if row.source_list_price is not None else row.list_price_usd
        currency = row.price_currency
        source = "snapshot"
        if product is None:
            warnings.append(f"{index}. satır ({row.description}): Aktif katalog eşleşmesi yok; şablonda kayıtlı {currency} fiyatı kullanıldı. Fiyatı doğrulayın.")
        elif product.price_currency.upper() not in ("USD", "EUR", "TRY"):
            price = Decimal("0")
            source = "manual_conversion"
            warnings.append(f"{index}. satır ({row.description}): Katalog fiyatı {product.price_currency}; otomatik USD dönüşümü yapılmadı. USD fiyatını girin.")
        else:
            currency = product.price_currency.upper()
            price = product.list_price if product.list_price is not None else product.service_price_usd
            source = "catalog"
        net_price = (price * (Decimal("1") - row.discount_rate / 100)).quantize(Decimal("0.0001"), rounding=ROUND_HALF_UP)
        rows.append(QuoteTemplatePreviewRow(
            **row.model_dump(exclude={"list_price_usd", "price_currency", "source_list_price"}),
            list_price_usd=price if currency == "USD" else Decimal(0),
            price_currency=currency, source_list_price=price, source_unit_price=float(net_price),
            product=ProductResponse.model_validate(product) if product else None,
            unit_price_usd=float(net_price) if currency == "USD" else 0,
            price_source=source,
        ))
    return QuoteTemplatePreview(title=template.title, rows=rows, warnings=warnings)
