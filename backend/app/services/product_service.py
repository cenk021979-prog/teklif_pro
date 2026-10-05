from __future__ import annotations

import logging
import secrets
from typing import Any, NoReturn

from fastapi import HTTPException
from sqlalchemy import Text, and_, cast, func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.product import Product
from app.schemas.product import ProductCreate, ProductUpdate

logger = logging.getLogger(__name__)


def _is_sqlite_unique_violation(exc: IntegrityError, column_name: str) -> bool:
    """
    Checks if exc.orig is an SQLite UNIQUE constraint violation specifically on column_name.
    Does NOT inspect str(exc) because str(exc) contains the entire SQL query string.
    SQLite error format: 'UNIQUE constraint failed: products.<column_name>'
    """
    orig = getattr(exc, "orig", None)
    if orig is None:
        return False

    err_code = getattr(orig, "sqlite_errorcode", None)
    err_name = getattr(orig, "sqlite_errorname", "")
    orig_str = str(orig).strip().lower()

    is_unique = (
        err_name == "SQLITE_CONSTRAINT_UNIQUE"
        or err_code == 2067
        or orig_str.startswith("unique constraint failed:")
    )
    if not is_unique:
        return False

    # Ensure it's not a NOT NULL error
    if "not null" in orig_str or err_name == "SQLITE_CONSTRAINT_NOTNULL":
        return False

    col = column_name.lower()
    if "unique constraint failed:" in orig_str:
        fields_part = orig_str.split("unique constraint failed:", 1)[1].strip()
        fields = [f.strip() for f in fields_part.split(",")]
        for f in fields:
            if f == f"products.{col}" or f == col or f.endswith(f".{col}"):
                return True
    return False


def _is_postgres_unique_violation(exc: IntegrityError, column_name: str) -> bool:
    """
    Checks if exc.orig is a PostgreSQL unique violation (SQLSTATE 23505) for the given column/constraint.
    """
    orig = getattr(exc, "orig", None)
    if orig is None:
        return False

    pgcode = getattr(orig, "pgcode", None) or getattr(orig, "sqlstate", None)
    is_unique = (pgcode == "23505") or (orig.__class__.__name__ == "UniqueViolationError")
    if not is_unique:
        return False

    col = column_name.lower()

    # Check constraint name if available
    constraint = getattr(orig, "constraint_name", None)
    if not constraint:
        diag = getattr(orig, "diag", None)
        if diag:
            constraint = getattr(diag, "constraint_name", None)
    if constraint:
        c_lower = constraint.lower()
        if c_lower in (f"uq_products_{col}", f"products_{col}_key") or f"_{col}_" in c_lower or c_lower.endswith(f"_{col}"):
            return True

    orig_str = str(orig).lower()
    if f"key ({col})=" in orig_str or f"({col})=" in orig_str:
        return True

    return False


def is_column_unique_violation(exc: IntegrityError, column_name: str) -> bool:
    """
    Verifies specifically whether the error is a UNIQUE constraint violation on column_name,
    checking exc.orig for both SQLite and PostgreSQL.
    """
    return _is_sqlite_unique_violation(exc, column_name) or _is_postgres_unique_violation(exc, column_name)


def classify_and_raise_integrity_error(exc: IntegrityError, product_or_payload: Any) -> NoReturn:
    """
    Analyzes exc.orig and raises HTTPException(409) if it is a known unique constraint violation,
    or raises HTTPException(500) if it is an unrecognized or other DB error.
    ALWAYS raises an exception; NEVER returns normally.
    """
    if is_column_unique_violation(exc, "sku"):
        sku_val = getattr(product_or_payload, "sku", "") or ""
        raise HTTPException(status_code=409, detail=f"SKU '{sku_val}' zaten kullanımda.")

    if is_column_unique_violation(exc, "barcode"):
        barcode_val = getattr(product_or_payload, "barcode", "") or ""
        raise HTTPException(status_code=409, detail=f"Barkod '{barcode_val}' zaten kullanımda.")

    if is_column_unique_violation(exc, "legacy_key"):
        legacy_key_val = getattr(product_or_payload, "legacy_key", "") or ""
        raise HTTPException(status_code=409, detail=f"Legacy key '{legacy_key_val}' zaten kullanımda.")

    logger.error("Tanınmayan veritabanı bütünlük hatası: %s (orig: %s)", exc, getattr(exc, "orig", None))
    raise HTTPException(status_code=500, detail="Veritabanı bütünlük hatası oluştu.")


async def exists_by_sku(session: AsyncSession, sku: str, exclude_id: int | None = None) -> bool:
    stmt = select(func.count()).select_from(Product).where(Product.sku == sku)
    if exclude_id is not None:
        stmt = stmt.where(Product.id != exclude_id)
    result = await session.execute(stmt)
    return (result.scalar() or 0) > 0


async def exists_by_barcode(session: AsyncSession, barcode: str, exclude_id: int | None = None) -> bool:
    stmt = select(func.count()).select_from(Product).where(Product.barcode == barcode)
    if exclude_id is not None:
        stmt = stmt.where(Product.id != exclude_id)
    result = await session.execute(stmt)
    return (result.scalar() or 0) > 0


async def exists_by_legacy_key(session: AsyncSession, legacy_key: str, exclude_id: int | None = None) -> bool:
    stmt = select(func.count()).select_from(Product).where(Product.legacy_key == legacy_key)
    if exclude_id is not None:
        stmt = stmt.where(Product.id != exclude_id)
    result = await session.execute(stmt)
    return (result.scalar() or 0) > 0


async def create_product(session: AsyncSession, payload: ProductCreate) -> Product:
    # 1. Ön kontroller (aktif/pasif tüm tabloda barkod ve legacy_key kontrolü)
    if payload.barcode:
        barcode_clean = payload.barcode.strip()
        if barcode_clean and await exists_by_barcode(session, barcode_clean):
            raise HTTPException(status_code=409, detail=f"Barkod '{barcode_clean}' zaten kullanımda.")

    if payload.legacy_key:
        legacy_key_clean = payload.legacy_key.strip()
        if legacy_key_clean and await exists_by_legacy_key(session, legacy_key_clean):
            raise HTTPException(status_code=409, detail=f"Legacy key '{legacy_key_clean}' zaten kullanımda.")

    # 2. Manuel SKU verilmişse (Retry yok)
    if payload.sku and payload.sku.strip():
        manual_sku = payload.sku.strip()
        if await exists_by_sku(session, manual_sku):
            raise HTTPException(status_code=409, detail=f"SKU '{manual_sku}' zaten kullanımda.")

        product_data = payload.model_dump()
        product_data["sku"] = manual_sku
        product = Product(**product_data)
        session.add(product)
        try:
            await session.commit()
            await session.refresh(product)
            return product
        except IntegrityError as exc:
            await session.rollback()
            classify_and_raise_integrity_error(exc, product)

    # 3. Otomatik SKU üretimi (Yalnızca SKU için Transactional Retry)
    for attempt in range(5):
        candidate_sku = f"PRD-{secrets.token_hex(4).upper()}"
        if await exists_by_sku(session, candidate_sku):
            continue

        product_data = payload.model_dump()
        product_data["sku"] = candidate_sku
        product = Product(**product_data)
        session.add(product)
        try:
            await session.commit()
            await session.refresh(product)
            return product
        except IntegrityError as exc:
            await session.rollback()
            if is_column_unique_violation(exc, "sku"):
                # Yalnızca products.sku benzersizlik ihlali kesin olarak tanındığında yeni adayla tekrar dene
                continue
            # Barkod/legacy_key ihlali veya tanınmayan DB hataları retry sürecine GİRMEZ:
            classify_and_raise_integrity_error(exc, product)

    raise HTTPException(status_code=409, detail="Otomatik benzersiz SKU üretilemedi, lütfen manuel SKU girin.")


async def get_product_by_id(session: AsyncSession, product_id: int) -> Product:
    stmt = select(Product).where(Product.id == product_id)
    res = await session.execute(stmt)
    product = res.scalar_one_or_none()
    if not product:
        raise HTTPException(status_code=404, detail="Ürün bulunamadı.")
    return product


async def update_product(session: AsyncSession, product_id: int, payload: ProductUpdate) -> Product:
    product = await get_product_by_id(session, product_id)
    update_data = payload.model_dump(exclude_unset=True)

    if "sku" in update_data and update_data["sku"] is not None:
        new_sku = update_data["sku"].strip()
        if new_sku != product.sku:
            if await exists_by_sku(session, new_sku, exclude_id=product_id):
                raise HTTPException(status_code=409, detail=f"SKU '{new_sku}' zaten kullanımda.")
        update_data["sku"] = new_sku

    if "barcode" in update_data and update_data["barcode"] is not None:
        new_barcode = update_data["barcode"].strip()
        if new_barcode != product.barcode:
            if await exists_by_barcode(session, new_barcode, exclude_id=product_id):
                raise HTTPException(status_code=409, detail=f"Barkod '{new_barcode}' zaten kullanımda.")
        update_data["barcode"] = new_barcode

    if "legacy_key" in update_data and update_data["legacy_key"] is not None:
        new_legacy_key = update_data["legacy_key"].strip()
        if new_legacy_key != product.legacy_key:
            if await exists_by_legacy_key(session, new_legacy_key, exclude_id=product_id):
                raise HTTPException(status_code=409, detail=f"Legacy key '{new_legacy_key}' zaten kullanımda.")
        update_data["legacy_key"] = new_legacy_key

    for key, value in update_data.items():
        setattr(product, key, value)

    try:
        await session.commit()
        await session.refresh(product)
        return product
    except IntegrityError as exc:
        await session.rollback()
        classify_and_raise_integrity_error(exc, product)


async def delete_product(session: AsyncSession, product_id: int) -> Product:
    product = await get_product_by_id(session, product_id)
    product.is_active = False
    await session.commit()
    await session.refresh(product)
    return product


def _get_tr_search_variants(text: str) -> list[str]:
    """
    Kelimelerin Türkçe ve standart büyük/küçük harf varyasyonlarını üretir.
    SQLite varsayılan LIKE ASCII-only sınırlamasını aşar; PostgreSQL ILIKE ile de tam uyumludur.
    """
    t = text.strip()
    if not t:
        return []
    variants = {t, t.lower(), t.upper()}
    tr_map_upper = str.maketrans({"i": "İ", "ı": "I", "ç": "Ç", "ş": "Ş", "ğ": "Ğ", "ü": "Ü", "ö": "Ö"})
    tr_map_lower = str.maketrans({"İ": "i", "I": "ı", "Ç": "ç", "Ş": "ş", "Ğ": "ğ", "Ü": "ü", "Ö": "ö"})
    v_upper = t.translate(tr_map_upper).upper()
    v_lower = t.translate(tr_map_lower).lower()
    variants.add(v_upper)
    variants.add(v_lower)
    first_tr = t[0].translate(tr_map_upper).upper()
    rest_tr = t[1:].translate(tr_map_lower).lower() if len(t) > 1 else ""
    variants.add(first_tr + rest_tr)
    return [v for v in variants if v]


async def list_products(
    session: AsyncSession,
    q: str | None = None,
    category: str | None = None,
    sub_category: str | None = None,
    brand: str | None = None,
    product_type: str | None = None,
    is_active: bool = True,
    include_inactive: bool = False,
    skip: int = 0,
    limit: int | None = None,
    service_material: bool | None = None,
) -> list[Product]:
    query = select(Product)

    # Filter precedence: include_inactive=True overrides is_active
    if not include_inactive:
        query = query.where(Product.is_active == is_active)

    if service_material is not None:
        query = query.where(Product.is_service_material.is_(service_material))

    if q and q.strip():
        tokens = [t.strip() for t in q.strip().split() if t.strip()]
        if tokens:
            searchable_columns = [
                Product.sku,
                Product.name,
                Product.brand,
                Product.display_name,
                Product.barcode,
                Product.category,
                Product.sub_category,
                Product.device_type,
                Product.technology,
                Product.offer_description,
                Product.description,
                Product.supplier,
                cast(Product.match_codes, Text),
                cast(Product.tags, Text),
            ]
            replacements = {'İ': 'i', 'I': 'i', 'ı': 'i', 'Ş': 's', 'ş': 's',
                            'Ğ': 'g', 'ğ': 'g', 'Ü': 'u', 'ü': 'u',
                            'Ö': 'o', 'ö': 'o', 'Ç': 'c', 'ç': 'c'}
            folded_columns = []
            for col in searchable_columns:
                folded = col
                for original, replacement in replacements.items():
                    folded = func.replace(folded, original, replacement)
                folded_columns.append(func.lower(folded))
            token_and_conditions = []
            for token in tokens:
                normalized = token.translate(str.maketrans(replacements)).lower()
                escaped = normalized.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_')
                field_or_conditions = [col.like(f"%{escaped}%", escape='\\') for col in folded_columns]
                token_and_conditions.append(or_(*field_or_conditions))

            query = query.where(and_(*token_and_conditions))

    if category:
        query = query.where(Product.category == category)
    if sub_category:
        query = query.where(Product.sub_category == sub_category)
    if brand:
        query = query.where(Product.brand == brand)
    if product_type:
        query = query.where(Product.product_type == product_type)

    query = query.order_by(Product.id.desc())

    if skip > 0:
        query = query.offset(skip)
    if limit is not None and limit > 0:
        query = query.limit(limit)

    result = await session.execute(query)
    return list(result.scalars().all())
