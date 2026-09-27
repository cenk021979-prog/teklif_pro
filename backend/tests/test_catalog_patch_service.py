"""
TP-013B.3C12-B — Katalog Yaması (Catalog Patch) Kalıcılık ve İdempotency Testleri

Doğrulananlar:
- Boş temp SQLite üzerinde Alembic migrasyonu
- Temel katalog içe aktarımı (648 ürün)
- Patch 1. çalıştırma:
  - Durum: SUCCESS
  - Toplam ürün sayısı: 653
  - İki fiyatsız 16ch/2SATA DVR mevcut ve list_price IS NULL
  - 3 split model bağımsız kayıt olarak ayrılmış
  - Örnek C8 2026 fiyatları doğru (örn: DS-2CE10DF0T-PF == 58.0 USD)
  - Mükerrer (duplicate) SKU veya model yok
- Patch 2. çalıştırma (İdempotency):
  - Durum: NO_OP
  - 0 split, 0 insert, 0 update
  - Toplam ürün sayısı değişmeden 653 kalır
"""

from __future__ import annotations

import sqlite3
import sys
from pathlib import Path

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

# backend ve tools dizinlerini sys.path'e ekle
_BACKEND_DIR = Path(__file__).resolve().parent.parent
_TOOLS_DIR = _BACKEND_DIR / "tools"
if str(_BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(_BACKEND_DIR))
if str(_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(_TOOLS_DIR))

from app.config import get_settings
from app.services.catalog_patch_service import apply_catalog_patch
from catalog_import_plan import find_default_data_dir, load_catalog_sources
from catalog_import_runner import run_catalog_import


def test_clean_bootstrap_and_patch_idempotency(tmp_path: Path, monkeypatch: pytest.MonkeyPatch):
    temp_db = tmp_path / "test_clean_bootstrap.db"
    monkeypatch.setenv("DATABASE_URL", f"sqlite+aiosqlite:///{temp_db.as_posix()}")
    get_settings.cache_clear()

    try:
        # 1. Alembic şemasını HEAD seviyesine yükselt
        config = Config(str(_BACKEND_DIR / "alembic.ini"))
        config.set_main_option("script_location", str(_BACKEND_DIR / "alembic"))
        command.upgrade(config, "head")

        # 2. Temel kataloğu (648 ürün) içe aktar
        data_dir = find_default_data_dir()
        assert data_dir.exists(), f"Kaynak katalog dizini bulunamadı: {data_dir}"
        source_records = load_catalog_sources(data_dir)
        assert len(source_records) > 0

        engine = create_engine(f"sqlite:///{temp_db.as_posix()}", connect_args={"check_same_thread": False})
        session_factory = sessionmaker(bind=engine, expire_on_commit=False)
        session = session_factory()
        try:
            runner_res = run_catalog_import(
                session=session,
                source_records=source_records,
                apply=True,
                apply_patches=False,
            )
            assert runner_res.writer_result is not None
            assert runner_res.writer_result.status == "SUCCESS"
        finally:
            session.close()
            engine.dispose()

        # Temel ürün sayısının 648 olduğunu doğrula
        with sqlite3.connect(temp_db) as conn:
            conn.row_factory = sqlite3.Row
            base_count = conn.execute("SELECT COUNT(*) FROM products").fetchone()[0]
            assert base_count == 648

        # 3. Patch 1. Çalıştırma (hikvision_2026_h1_v1)
        patch_res_1 = apply_catalog_patch(temp_db)
        assert patch_res_1.status == "SUCCESS"
        assert patch_res_1.splits_applied == 3
        assert patch_res_1.inserts_applied == 2
        assert patch_res_1.updates_applied == 22  # 21 fiyat güncellemesi + 1 meta (2 split ürünün fiyatı split adımında ayarlandı)

        with sqlite3.connect(temp_db) as conn:
            conn.row_factory = sqlite3.Row

            # Toplam ürün sayısı 653 olmalı
            total_count = conn.execute("SELECT COUNT(*) FROM products").fetchone()[0]
            assert total_count == 653

            # Mükerrer SKU yok
            dup_skus = conn.execute(
                "SELECT sku, COUNT(*) FROM products GROUP BY sku HAVING COUNT(*) > 1"
            ).fetchall()
            assert len(dup_skus) == 0

            # Mükerrer Barkod yok
            dup_barcodes = conn.execute(
                "SELECT barcode, COUNT(*) FROM products WHERE barcode IS NOT NULL AND barcode != '' GROUP BY barcode HAVING COUNT(*) > 1"
            ).fetchall()
            assert len(dup_barcodes) == 0

            # Mükerrer Hikvision Ürün Adı yok
            dup_hik_names = conn.execute(
                "SELECT name, COUNT(*) FROM products WHERE brand = 'Hikvision' GROUP BY name HAVING COUNT(*) > 1"
            ).fetchall()
            assert len(dup_hik_names) == 0

            # İki fiyatsız 16ch/2SATA DVR mevcut ve list_price IS NULL
            dvr1 = conn.execute(
                "SELECT sku, name, list_price, is_active FROM products WHERE name = 'iDS-7216HQHI-M2/S'"
            ).fetchone()
            assert dvr1 is not None
            assert dvr1["list_price"] is None
            assert dvr1["is_active"] == 1

            dvr2 = conn.execute(
                "SELECT sku, name, list_price, is_active FROM products WHERE name = 'iDS-7216HUHI-M2/S'"
            ).fetchone()
            assert dvr2 is not None
            assert dvr2["list_price"] is None
            assert dvr2["is_active"] == 1

            # 3 split model bağımsız kayıt olarak mevcut
            split1 = conn.execute(
                "SELECT sku, name, list_price, is_active FROM products WHERE name = 'DS-7632NXI-K2'"
            ).fetchone()
            assert split1 is not None
            assert float(split1["list_price"]) == 650.0

            split2 = conn.execute(
                "SELECT sku, name, list_price, is_active FROM products WHERE name = 'DS-7732NXI-K4'"
            ).fetchone()
            assert split2 is not None
            assert float(split2["list_price"]) == 954.0

            split3 = conn.execute(
                "SELECT sku, name, list_price, is_active FROM products WHERE name = 'iDS-7232HQHI-M2/S'"
            ).fetchone()
            assert split3 is not None
            assert float(split3["list_price"]) == 1350.0

            # NVR metin ve fiyat düzeltmesi
            nvr_fixed = conn.execute(
                "SELECT sku, name, description, list_price FROM products WHERE name = 'DS-7608NI-Q2/8P'"
            ).fetchone()
            assert nvr_fixed is not None
            assert "NVR" in (nvr_fixed["description"] or "")
            assert float(nvr_fixed["list_price"]) == 445.0

            # Örnek C8 2026 fiyatı
            c8_sample = conn.execute(
                "SELECT sku, name, list_price, price_currency FROM products WHERE name = 'DS-2CE10DF0T-PF'"
            ).fetchone()
            assert c8_sample is not None
            assert float(c8_sample["list_price"]) == 58.0
            assert c8_sample["price_currency"] == "USD"

        # 4. Patch 2. Çalıştırma (İdempotency Doğrulaması)
        patch_res_2 = apply_catalog_patch(temp_db)
        assert patch_res_2.status == "NO_OP"
        assert patch_res_2.splits_applied == 0
        assert patch_res_2.inserts_applied == 0
        assert patch_res_2.updates_applied == 0

        with sqlite3.connect(temp_db) as conn:
            conn.row_factory = sqlite3.Row
            count_after_second = conn.execute("SELECT COUNT(*) FROM products").fetchone()[0]
            assert count_after_second == 653
    finally:
        get_settings.cache_clear()
