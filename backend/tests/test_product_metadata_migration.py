import sqlite3

from alembic import command
from alembic.config import Config

from app.config import get_settings


CATALOG_METADATA_COLUMNS = {
    "display_name",
    "offer_description",
    "supplier",
    "tags",
    "match_codes",
    "list_price",
    "source_image_path",
    "source_pdf",
    "source_page",
    "import_source",
    "legacy_key",
}


def _product_columns(database_path) -> set[str]:
    with sqlite3.connect(database_path) as connection:
        return {
            row[1] for row in connection.execute("PRAGMA table_info(products)")
        }


def test_catalog_metadata_migration_is_reversible(tmp_path, monkeypatch) -> None:
    database_path = tmp_path / "catalog-metadata.sqlite3"
    monkeypatch.setenv(
        "DATABASE_URL",
        f"sqlite+aiosqlite:///{database_path.as_posix()}",
    )
    get_settings.cache_clear()
    config = Config("alembic.ini")

    command.upgrade(config, "head")

    upgraded_columns = _product_columns(database_path)
    assert CATALOG_METADATA_COLUMNS <= upgraded_columns
    assert {"name", "sku", "price_currency", "image_url"} <= upgraded_columns

    command.downgrade(config, "0002_products")

    downgraded_columns = _product_columns(database_path)
    assert CATALOG_METADATA_COLUMNS.isdisjoint(downgraded_columns)
    assert {"name", "sku", "price_currency", "image_url"} <= downgraded_columns
    get_settings.cache_clear()
