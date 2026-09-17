import sqlite3

from alembic import command
from alembic.config import Config

from app.config import get_settings


def test_product_migration_creates_expected_catalog_shape(
    tmp_path, monkeypatch
) -> None:
    database_path = tmp_path / "products.sqlite3"
    monkeypatch.setenv(
        "DATABASE_URL",
        f"sqlite+aiosqlite:///{database_path.as_posix()}",
    )
    get_settings.cache_clear()
    config = Config("alembic.ini")

    command.upgrade(config, "0002_products")

    with sqlite3.connect(database_path) as connection:
        columns = {
            row[1] for row in connection.execute("PRAGMA table_info(products)")
        }
        indexes = {
            row[1] for row in connection.execute("PRAGMA index_list(products)")
        }

    assert {
        "id",
        "name",
        "product_type",
        "sku",
        "barcode",
        "category",
        "sub_category",
        "device_type",
        "technology",
        "brand",
        "unit",
        "service_price_usd",
        "site_price_usd",
        "price_currency",
        "vat_rate",
        "track_inventory",
        "stock_quantity",
        "reorder_level",
        "description",
        "image_url",
        "is_active",
        "created_at",
        "updated_at",
    } == columns
    assert "sqlite_autoindex_products_1" in indexes
    assert "sqlite_autoindex_products_2" in indexes

    command.downgrade(config, "0001_baseline")

    with sqlite3.connect(database_path) as connection:
        product_table = connection.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='products'"
        ).fetchone()
    assert product_table is None
    get_settings.cache_clear()
