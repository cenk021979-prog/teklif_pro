"""
TP-005C-2 -- Idempotent Transaction Writer / Importer (SQLite Test Asamasi)

TP-005A karar motorunun urettigi dogrulanmis ImportPlan planini alir:
- INSERT
- FILL_IMAGE
- SKIP
- CONFLICT
- REVIEW

kararlarini BELLEK-ICI SQLite test ortaminda guvenli, atomik ve idempotent
sekilde uygular.

Guvenlik ve Mimari Kurallar:
1. Writer kendi eslestirme veya karar mantigini YAZMAZ.
   Karar motoru catalog_import_plan tarafindan uretilen karari aynen uygular.
2. STRICT Transaction Modu (varsayilan):
   Plan icinde en az bir CONFLICT veya REVIEW varsa STATUS = BLOCKED_REVIEW_REQUIRED
   doner, hicbir INSERT veya FILL_IMAGE commit edilmez, tam ROLLBACK yapilir,
   DATABASE_WRITES = 0 raporlanir.
3. Idempotency:
   Ayni plan iki kez calistirildiginda duplicate kayit olusmaz, kayitlar degismez,
   ikinci calismada DATABASE_WRITES = 0 olur.
4. FILL_IMAGE Guvencesi:
   Yalnizca hedef urunun bos gorsel alanini doldurur; ad, fiyat, stok, SKU vb.
   diger alanlara KESINLIKLE DOKUNMAZ.
5. Yalnizca sqlite:///:memory: ve StaticPool kullanilir; diskte kalici dosya olusmaz.
6. Gercek PostgreSQL veya production baglantisi yapilmaz.
"""

from __future__ import annotations

import copy
import logging
from dataclasses import dataclass, field
from decimal import Decimal
from typing import Any

from sqlalchemy import create_engine, select
from sqlalchemy.engine import Engine
from sqlalchemy.orm import Session, sessionmaker
from sqlalchemy.pool import StaticPool

from app.models.product import Product
from catalog_import_plan import (
    ImportDecision,
    ImportPlan,
    PlanItem,
    make_legacy_key,
)

logger = logging.getLogger(__name__)

# ---------------------------------------------------------------------------
# INSERT Icin Izin Verilen Alanlar (Whitelist)
# ---------------------------------------------------------------------------

ALLOWED_INSERT_FIELDS = {
    "name",
    "product_type",
    "sku",
    "barcode",
    "category",
    "sub_category",
    "device_type",
    "technology",
    "brand",
    "display_name",
    "offer_description",
    "supplier",
    "tags",
    "match_codes",
    "unit",
    "list_price",
    "price_currency",
    "stock_quantity",
    "description",
    "image_url",
    "source_image_path",
    "source_pdf",
    "source_page",
    "import_source",
    "legacy_key",
    "is_active",
}


@dataclass
class ImportWriterResult:
    """Writer calisma sonucunu yapilandirilmis olarak raporlar."""

    status: str  # "SUCCESS", "BLOCKED_REVIEW_REQUIRED", "ROLLED_BACK_ERROR", "NO_OP"
    inserted: int = 0
    images_filled: int = 0
    skipped: int = 0
    blocked: int = 0
    database_writes: int = 0
    rolled_back: bool = False
    details: list[str] = field(default_factory=list)

    def to_dict(self) -> dict[str, Any]:
        return {
            "status": self.status,
            "inserted": self.inserted,
            "images_filled": self.images_filled,
            "skipped": self.skipped,
            "blocked": self.blocked,
            "database_writes": self.database_writes,
            "rolled_back": self.rolled_back,
            "details": self.details,
        }


def create_memory_test_session() -> tuple[Engine, Session]:
    """
    Yalniz bellek-ici (sqlite:///:memory:) SQLite engine ve Session olusturur.
    Product ORM semasini Product.__table__.create() ile dinamik kurar.
    Diskte kalici .db/.sqlite dosyasi olusturmaz.
    """
    engine = create_engine(
        "sqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    Product.__table__.create(bind=engine, checkfirst=True)
    session_factory = sessionmaker(bind=engine, expire_on_commit=False)
    return engine, session_factory()


def _build_product_from_source(rec: dict[str, Any]) -> Product:
    """Kaynak kayittan whitelist alanlarini alarak yeni Product modeli uretir."""
    brand = rec.get("brand")
    name = rec.get("name", "")
    source_tag = rec.get("_source", "import")

    legacy_key = rec.get("legacy_key") or make_legacy_key(source_tag, brand, name)
    sku = rec.get("sku") or legacy_key

    price_val = rec.get("list_price")
    list_price = Decimal(str(price_val)) if price_val is not None else None

    stock_val = rec.get("stock_quantity", 0)
    stock_quantity = Decimal(str(stock_val)) if stock_val is not None else Decimal("0")

    currency = str(rec.get("currency") or rec.get("price_currency") or "USD").upper()

    source_img = rec.get("source_image_path") or rec.get("image")
    image_url = rec.get("image_url")
    if not image_url and source_img and str(source_img).startswith(("http://", "https://")):
        image_url = source_img

    prod_kwargs: dict[str, Any] = {
        "name": str(name)[:240],
        "brand": str(brand)[:120] if brand else None,
        "sku": str(sku)[:80],
        "legacy_key": str(legacy_key)[:64] if legacy_key else None,
        "barcode": str(rec["barcode"])[:120] if rec.get("barcode") else None,
        "category": str(rec["category"])[:120] if rec.get("category") else None,
        "sub_category": str(rec["sub_category"])[:120] if rec.get("sub_category") else None,
        "display_name": str(rec["display_name"])[:300] if rec.get("display_name") else None,
        "offer_description": rec.get("offer_description"),
        "description": rec.get("description"),
        "supplier": str(rec["supplier"])[:160] if rec.get("supplier") else None,
        "tags": rec.get("tags"),
        "match_codes": rec.get("match_codes"),
        "unit": str(rec.get("unit", "Adet"))[:32],
        "list_price": list_price,
        "price_currency": currency[:3],
        "stock_quantity": stock_quantity,
        "source_image_path": str(source_img)[:500] if source_img else None,
        "image_url": str(image_url)[:500] if image_url else None,
        "source_pdf": str(rec["source_pdf"])[:500] if rec.get("source_pdf") else None,
        "source_page": int(rec["source_page"]) if rec.get("source_page") is not None else None,
        "import_source": str(source_tag)[:80],
        "is_active": bool(rec.get("is_active", True)),
    }

    # Yalnizca whitelist icindeki alanlari filtrele
    filtered_kwargs = {k: v for k, v in prod_kwargs.items() if k in ALLOWED_INSERT_FIELDS}
    return Product(**filtered_kwargs)


def apply_catalog_import_plan(
    session: Session,
    plan: ImportPlan,
    strict: bool = True,
) -> ImportWriterResult:
    """
    Dogrulanmis bir ImportPlan'i transaction sinirlari icinde uygular.

    strict=True (varsayilan):
      Eger planda en az bir CONFLICT veya REVIEW varsa hicbir sey yazilmaz;
      tum transaction ROLLBACK yapilir ve STATUS = BLOCKED_REVIEW_REQUIRED doner.

    Idempotent:
      Onceden eklenmis kayitlar (ayni sku, barcode veya legacy_key) tekrar eklenmez;
      gorseli zaten dolu olan urunlerin gorseli ezilmez.
    """
    # 1. Strict Kontrol: CONFLICT veya REVIEW varsa hic baslama / rollback
    has_conflicts = any(item.decision == ImportDecision.CONFLICT for item in plan.plan_items)
    has_reviews = any(item.decision == ImportDecision.REVIEW for item in plan.plan_items)

    if strict and (has_conflicts or has_reviews):
        session.rollback()
        conflict_count = sum(1 for item in plan.plan_items if item.decision == ImportDecision.CONFLICT)
        review_count = sum(1 for item in plan.plan_items if item.decision == ImportDecision.REVIEW)
        return ImportWriterResult(
            status="BLOCKED_REVIEW_REQUIRED",
            inserted=0,
            images_filled=0,
            skipped=0,
            blocked=conflict_count + review_count,
            database_writes=0,
            rolled_back=True,
            details=[
                f"Strict transaction: Planda {conflict_count} CONFLICT ve {review_count} REVIEW bulundu. "
                "Hicbir degisiklik uygulanmadi, tum transaction geri alindi."
            ],
        )

    # 2. Transaction icinde plani uygula
    inserted = 0
    images_filled = 0
    skipped = 0
    blocked = 0
    details: list[str] = []

    try:
        for item in plan.plan_items:
            # ---------------------------------------------------------------
            # A) SKIP
            # ---------------------------------------------------------------
            if item.decision == ImportDecision.SKIP:
                skipped += 1
                continue

            # ---------------------------------------------------------------
            # B) CONFLICT / REVIEW (non-strict modda da DB'ye yazilmaz)
            # ---------------------------------------------------------------
            if item.decision in (ImportDecision.CONFLICT, ImportDecision.REVIEW):
                blocked += 1
                continue

            # ---------------------------------------------------------------
            # C) INSERT
            # ---------------------------------------------------------------
            if item.decision == ImportDecision.INSERT:
                rec = item.source_record
                brand = rec.get("brand")
                name = rec.get("name")
                source_tag = rec.get("_source", "import")
                leg_key = rec.get("legacy_key") or make_legacy_key(source_tag, brand, name)
                sku = rec.get("sku") or leg_key
                barcode = rec.get("barcode")

                # Idempotency kontrolu: Ayni sku, legacy_key veya barcode ile mevcut mu?
                existing = None
                if sku:
                    existing = session.execute(
                        select(Product).where(Product.sku == sku)
                    ).scalar_one_or_none()
                if not existing and leg_key:
                    existing = session.execute(
                        select(Product).where(Product.legacy_key == leg_key)
                    ).scalar_one_or_none()
                if not existing and barcode:
                    existing = session.execute(
                        select(Product).where(Product.barcode == barcode)
                    ).scalar_one_or_none()

                if existing:
                    # Daha once eklenmis -> Tekrar ekleme (idempotent skip)
                    skipped += 1
                    details.append(f"Zaten mevcut (idempotent skip): {sku}")
                    continue

                new_prod = _build_product_from_source(rec)
                session.add(new_prod)
                inserted += 1

            # ---------------------------------------------------------------
            # D) FILL_IMAGE
            # ---------------------------------------------------------------
            elif item.decision == ImportDecision.FILL_IMAGE:
                target_prod = None

                # 1. target_match_id ile ara
                if item.target_match_id is not None:
                    target_prod = session.get(Product, item.target_match_id)

                # 2. target_match_sku ile ara
                if not target_prod and item.target_match_sku:
                    target_prod = session.execute(
                        select(Product).where(Product.sku == item.target_match_sku)
                    ).scalar_one_or_none()

                # 3. Bulunamadiysa marka + ad ile ara
                if not target_prod:
                    brand = item.source_record.get("brand")
                    name = item.source_record.get("name")
                    if brand and name:
                        target_prod = session.execute(
                            select(Product).where(
                                Product.brand == brand,
                                Product.name == name,
                            )
                        ).scalar_one_or_none()

                if not target_prod:
                    blocked += 1
                    details.append(f"Hedef urun bulunamadi: id={item.target_match_id}, sku={item.target_match_sku}")
                    continue

                # Guvenlik denetimi: Hedef gorseli gercekten bos mu?
                img_existing = target_prod.source_image_path or target_prod.image_url
                if img_existing and str(img_existing).strip():
                    # Idempotency kontrolu: Zaten ayni gorselle doldurulmussa idempotent skip say
                    if img_existing == item.image_to_fill:
                        skipped += 1
                        continue
                    # Baska bir gorsel zaten mevcutsa uzerine ASLA yazma!
                    blocked += 1
                    details.append(f"Hedef urun gorseli zaten dolu, ezilmedi: {target_prod.sku}")
                    continue

                # YALNIZCA gorsel alanini doldur, diger hicbir alana dokunma
                image_path = item.image_to_fill
                if image_path:
                    if str(image_path).startswith(("http://", "https://")):
                        target_prod.image_url = image_path
                    else:
                        target_prod.source_image_path = image_path
                    images_filled += 1
                else:
                    skipped += 1

        # Tum islemler tamamlandi, tek transaction ile commit et
        session.commit()
        db_writes = inserted + images_filled

        return ImportWriterResult(
            status="SUCCESS" if (db_writes > 0 or skipped > 0) else "NO_OP",
            inserted=inserted,
            images_filled=images_filled,
            skipped=skipped,
            blocked=blocked,
            database_writes=db_writes,
            rolled_back=False,
            details=details,
        )

    except Exception as exc:
        session.rollback()
        logger.exception("Import transaction hatasi, rollback yapildi: %s", exc)
        return ImportWriterResult(
            status="ROLLED_BACK_ERROR",
            inserted=0,
            images_filled=0,
            skipped=0,
            blocked=len(plan.plan_items),
            database_writes=0,
            rolled_back=True,
            details=[f"Transaction istisnasi, rollback yapildi: {exc}"],
        )
