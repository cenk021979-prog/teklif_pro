"""
TP-013B.3C12 — İdempotent Katalog Yama Servisi (Catalog Patch Service)

C3B katalog onarımları (model split, 16ch/2SATA fiyatsız DVR modelleri) ve
C8 2026 H1-V1 Hikvision fiyat güncellemelerini hem yeni/temiz kurulumda hem de
mevcut veritabanı upgrade süreçlerinde tek merkezden, atomik ve idempotent
şekilde uygular.
"""

from __future__ import annotations

import json
import logging
import sqlite3
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Union

from sqlalchemy.orm import Session

logger = logging.getLogger(__name__)

DEFAULT_PATCHES_DIR = Path(__file__).resolve().parent.parent / "data" / "catalog_patches"


@dataclass
class CatalogPatchResult:
    patch_id: str
    status: str  # "SUCCESS", "NO_OP", "FAILED"
    splits_applied: int = 0
    inserts_applied: int = 0
    updates_applied: int = 0
    details: list[str] = field(default_factory=list)


def _apply_patch_on_sqlite(conn: sqlite3.Connection, patch_data: dict[str, Any]) -> CatalogPatchResult:
    """Tek bir SQLite bağlantısı üzerinde yamayı idempotent olarak uygular."""
    patch_id = patch_data.get("patch_id", "unknown")
    cur = conn.cursor()

    splits_applied = 0
    inserts_applied = 0
    updates_applied = 0
    details = []

    # 1. Model Splits
    for split in patch_data.get("splits", []):
        applied_for_split = False
        src_pattern = split["source_model_pattern"]
        rename_to = split["rename_existing_to"]
        parent_codes = split.get("parent_match_codes")
        new_prod = split["new_product"]

        # Ana kaydı kontrol et (eski birleşik adla varsa yeniden adlandır)
        parent_row = cur.execute("SELECT id, name FROM products WHERE name = ?", (src_pattern,)).fetchone()
        if parent_row:
            cur.execute(
                "UPDATE products SET name = ?, match_codes = ? WHERE id = ?",
                (rename_to, parent_codes, parent_row[0]),
            )
            details.append(f"Split parent yeniden adlandırıldı: {src_pattern} -> {rename_to} (ID {parent_row[0]})")
            applied_for_split = True
        else:
            # Zaten yeniden adlandırılmış olabilir, kontrol et
            already_renamed = cur.execute("SELECT id FROM products WHERE name = ?", (rename_to,)).fetchone()
            if already_renamed:
                details.append(f"Split parent zaten güncel: {rename_to} (ID {already_renamed[0]})")

        # Yeni split kaydı var mı kontrol et
        child_sku = new_prod.get("sku")
        child_name = new_prod.get("name")
        child_row = cur.execute(
            "SELECT id, list_price FROM products WHERE sku = ? OR name = ?",
            (child_sku, child_name),
        ).fetchone()

        if not child_row:
            # Yeni split ürününü ekle
            cols = [k for k in new_prod.keys() if k != "allow_null_price"]
            vals = [new_prod[k] for k in cols]
            placeholders = ", ".join(["?"] * len(cols))
            col_names = ", ".join(cols)
            cur.execute(f"INSERT INTO products ({col_names}) VALUES ({placeholders})", vals)
            new_id = cur.lastrowid
            details.append(f"Split çocuk ürün eklendi: {child_name} (ID {new_id}, SKU {child_sku})")
            applied_for_split = True
        else:
            # Mevcutsa fiyat ve aktiflik doğrula
            target_price = new_prod.get("list_price")
            if target_price is not None and child_row[1] != target_price:
                cur.execute("UPDATE products SET list_price = ? WHERE id = ?", (target_price, child_row[0]))
                details.append(f"Split çocuk ürün fiyatı güncellendi: {child_name} -> {target_price}")
                updates_applied += 1

        if applied_for_split:
            splits_applied += 1

    # 2. Inserts (Örn: doğrulanmış fiyatsız DVR modelleri)
    for ins in patch_data.get("inserts", []):
        name = ins.get("name")
        sku = ins.get("sku")
        allow_null = ins.get("allow_null_price", False)
        price = ins.get("list_price")

        # Kural: allow_null_price true değilse ve fiyat null/sıfırsa engelle
        if (price is None or price <= 0) and not allow_null:
            raise ValueError(f"Geçersiz NULL fiyatlı ürün reddedildi: {name} (allow_null_price=False)")

        existing = cur.execute(
            "SELECT id, list_price, is_active FROM products WHERE sku = ? OR name = ?",
            (sku, name),
        ).fetchone()

        if not existing:
            cols = [k for k in ins.keys() if k != "allow_null_price"]
            vals = [ins[k] for k in cols]
            placeholders = ", ".join(["?"] * len(cols))
            col_names = ", ".join(cols)
            cur.execute(f"INSERT INTO products ({col_names}) VALUES ({placeholders})", vals)
            new_id = cur.lastrowid
            details.append(f"Doğrulanmış ürün eklendi: {name} (ID {new_id}, list_price={price})")
            inserts_applied += 1
        else:
            details.append(f"Ürün zaten mevcut: {name} (ID {existing[0]})")

    # 3. Metadata Updates (Örn: DS-7608NI-Q2/8P DVR->NVR düzeltmesi)
    for meta in patch_data.get("metadata_updates", []):
        m_name = meta["match_name"]
        fields = meta["fields"]
        cols = list(fields.keys())
        row = cur.execute(f"SELECT id, {', '.join(cols)} FROM products WHERE name = ?", (m_name,)).fetchone()
        if row:
            pid = row[0]
            current_vals = tuple(row[1:])
            target_vals = tuple(fields.values())
            if current_vals != target_vals:
                set_clauses = [f"{k} = ?" for k in cols]
                vals = list(fields.values()) + [pid]
                cur.execute(f"UPDATE products SET {', '.join(set_clauses)} WHERE id = ?", vals)
                details.append(f"Metadata güncellendi: {m_name} (ID {pid})")
                updates_applied += 1
            else:
                details.append(f"Metadata zaten güncel: {m_name} (ID {pid})")

    # 4. Price Updates (23 C8 2026 MSRP fiyatları)
    for pu in patch_data.get("price_updates", []):
        m_name = pu["match_name"]
        new_price = pu["list_price"]
        # Tam ad veya slash ile ayrılmış model adını ara
        rows = cur.execute("SELECT id, list_price FROM products WHERE name = ?", (m_name,)).fetchall()
        if not rows:
            # Fallback: like match
            rows = cur.execute("SELECT id, list_price FROM products WHERE name LIKE ?", (f"{m_name}%",)).fetchall()

        for r in rows:
            pid, cur_price = r[0], r[1]
            if cur_price != new_price:
                cur.execute("UPDATE products SET list_price = ? WHERE id = ?", (new_price, pid))
                details.append(f"Fiyat güncellendi: {m_name} (ID {pid}): {cur_price} -> {new_price}")
                updates_applied += 1

    status = "SUCCESS" if (splits_applied + inserts_applied + updates_applied) > 0 else "NO_OP"
    return CatalogPatchResult(
        patch_id=patch_id,
        status=status,
        splits_applied=splits_applied,
        inserts_applied=inserts_applied,
        updates_applied=updates_applied,
        details=details,
    )


def apply_catalog_patch(
    target: Union[sqlite3.Connection, Session, Path, str],
    patch_path: Path | None = None,
) -> CatalogPatchResult:
    """
    Hedef veritabanına katalog yamasını uygular.
    target sqlite3.Connection, SQLAlchemy Session veya DB dosya yolu olabilir.
    """
    if patch_path is None:
        patch_path = DEFAULT_PATCHES_DIR / "hikvision_2026_h1_v1.json"

    if not patch_path.exists():
        raise FileNotFoundError(f"Katalog yama dosyası bulunamadı: {patch_path}")

    patch_data = json.loads(patch_path.read_text(encoding="utf-8"))

    # SQLAlchemy Session ise underlying sqlite connection'ı kullan
    if isinstance(target, Session):
        bind = target.get_bind()
        raw_conn = bind.raw_connection()
        dbapi_conn = getattr(raw_conn, "driver_connection", getattr(raw_conn, "connection", raw_conn))
        result = _apply_patch_on_sqlite(dbapi_conn, patch_data)
        if hasattr(dbapi_conn, "commit"):
            dbapi_conn.commit()
        target.commit()
        return result

    # Doğrudan sqlite3.Connection ise
    if isinstance(target, sqlite3.Connection):
        try:
            target.execute("BEGIN TRANSACTION")
            result = _apply_patch_on_sqlite(target, patch_data)
            target.commit()
            return result
        except Exception:
            target.rollback()
            raise

    # Dosya yolu ise bağlantı aç, uygula ve kapat
    db_file = Path(target)
    conn = sqlite3.connect(db_file)
    try:
        conn.execute("BEGIN TRANSACTION")
        result = _apply_patch_on_sqlite(conn, patch_data)
        conn.commit()
        return result
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()
