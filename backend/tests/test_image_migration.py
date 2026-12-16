"""Rehearse migration 0024 on old rows without opening an application DB."""
import importlib.util
from pathlib import Path

from alembic.migration import MigrationContext
from alembic.operations import Operations
from sqlalchemy import create_engine


def test_quote_image_upgrade_roundtrip():
    path = Path(__file__).resolve().parents[1] / "alembic/versions/0024_quote_item_show_image.py"
    spec = importlib.util.spec_from_file_location("image_revision", path)
    revision = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(revision)
    engine = create_engine("sqlite://")
    with engine.begin() as conn:
        revision.op = Operations(MigrationContext.configure(conn))
        sql = conn.exec_driver_sql
        sql("CREATE TABLE quote_items(id INTEGER PRIMARY KEY, total_price NUMERIC NOT NULL)")
        sql("INSERT INTO quote_items VALUES(1,125),(2,255)")
        revision.upgrade()
        sql("INSERT INTO quote_items(id,total_price) VALUES(3,300)")
        assert sql("SELECT show_image FROM quote_items").scalars().all() == [1, 1, 1]
        sql("UPDATE quote_items SET show_image=0 WHERE id=2")
        assert sql("SELECT id FROM quote_items WHERE show_image=0").scalars().all() == [2]
        revision.downgrade()
        assert sql("SELECT * FROM quote_items ORDER BY id").all() == [(1,125),(2,255),(3,300)]
    engine.dispose()
