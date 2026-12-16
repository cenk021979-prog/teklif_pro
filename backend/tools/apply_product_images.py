"""Idempotent SQLite backfill for product_images_backfill.json.

Updates `products.source_image_path` ONLY where `source_image_path` is NULL or empty,
and NEVER overwrites `products.image_url`.
"""

from __future__ import annotations

import argparse
import json
import re
import sqlite3
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent
BACKEND_DIR = TOOLS_DIR.parent
DEFAULT_BACKFILL_JSON = BACKEND_DIR / "app" / "data" / "catalog_patches" / "product_images_backfill.json"

ASSET_PATH_RE = re.compile(
    r"^assets/product_images(?:_v073|_v075)?/[^/]+\.(?:png|jpg|jpeg|webp)$",
    re.IGNORECASE,
)


def apply_backfill(
    conn: sqlite3.Connection,
    backfill_path: Path = DEFAULT_BACKFILL_JSON,
    *,
    dry_run: bool = False,
) -> dict[str, int]:
    """Apply image backfill entries idempotently onto an open SQLite connection."""
    payload = json.loads(backfill_path.read_text(encoding="utf-8"))
    items = payload.get("items", [])

    cur = conn.cursor()
    updated = 0
    already_set = 0
    not_found = 0
    skipped_invalid = 0
    ambiguous = 0
    columns = {r[1] for r in cur.execute("PRAGMA table_info(products)")}
    url = "image_url" if "image_url" in columns else "NULL"
    scope = "category" in columns
    # Never let a second candidate win just because it appears first in JSON.
    paths = {}
    for e in items:
        key = tuple((e.get(k) or "").strip() for k in ("name", "brand"))
        paths.setdefault(key, set()).add(e.get("source_image_path"))

    for entry in items:
        name = (entry.get("name") or "").strip()
        brand = (entry.get("brand") or "").strip()
        rel_path = (entry.get("source_image_path") or "").strip()
        if (not name or not brand or not ASSET_PATH_RE.fullmatch(rel_path)
                or chr(92) in rel_path or ":" in rel_path
                or not (BACKEND_DIR.parent / rel_path).is_file()):
            skipped_invalid += 1
            continue
        category = (entry.get("category") or "").strip()
        cat = "category" if scope else "NULL"
        rows = cur.execute(
            f"SELECT id, source_image_path, {url}, {cat} FROM products "
            "WHERE name COLLATE BINARY = ? AND brand COLLATE BINARY = ? LIMIT 2",
            (name, brand),
        ).fetchall()
        if not rows:
            not_found += 1
            continue
        if len(rows) != 1 or len(paths[name, brand]) != 1:
            ambiguous += 1
            continue
        row_id, current, existing_url, actual_category = rows[0]
        if category and actual_category and actual_category.strip() != category:
            skipped_invalid += 1
            continue
        if (current or "").strip() or (existing_url or "").strip():
            already_set += 1
            continue
        if not dry_run:
            cur.execute(
                "UPDATE products SET source_image_path = ? WHERE id = ? "
                "AND name COLLATE BINARY = ? AND brand COLLATE BINARY = ? "
                "AND TRIM(COALESCE(source_image_path, '')) = '' "
                f"AND TRIM(COALESCE({url}, '')) = ''",
                (rel_path, row_id, name, brand),
            )
            updated += cur.rowcount
        else:
            updated += 1

    if not dry_run:
        conn.commit()

    return {
        "total_entries": len(items),
        "updated": updated,
        "already_set": already_set,
        "not_found": not_found,
        "skipped_invalid": skipped_invalid,
        "ambiguous": ambiguous,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Apply product image backfill to Teklif Pro SQLite DB.")
    parser.add_argument("db_path", type=Path, help="Path to teklif_pro SQLite database")
    parser.add_argument("--backfill-json", type=Path, default=DEFAULT_BACKFILL_JSON)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)

    if not args.db_path.is_file():
        raise SystemExit(f"DB dosyasi bulunamadi: {args.db_path}")
    if not args.backfill_json.is_file():
        raise SystemExit(f"Backfill JSON bulunamadi: {args.backfill_json}")

    conn = sqlite3.connect(args.db_path)
    try:
        summary = apply_backfill(conn, args.backfill_json, dry_run=args.dry_run)
    finally:
        conn.close()

    print(json.dumps({"dry_run": args.dry_run, **summary}, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
