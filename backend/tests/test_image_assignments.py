import json
import sqlite3
from pathlib import Path

import pytest

from tools.apply_product_images import apply_backfill, DEFAULT_BACKFILL_JSON


@pytest.fixture
def db():
    with sqlite3.connect(":memory:") as c:
        c.execute("CREATE TABLE products(id INTEGER PRIMARY KEY, name TEXT, brand TEXT, "
                  "category TEXT, source_image_path TEXT, image_url TEXT)")
        yield c


def add(db, brand="Makim", category="Yardımcı Ekipman", path=None, url=None):
    db.execute("INSERT INTO products VALUES(NULL, 'HDMI 3 METRE KABLO', ?, ?, ?, ?)",
               (brand, category, path, url))


def test_names_alone_do_not_match(db):
    add(db, "Other")
    add(db, "Second")
    assert apply_backfill(db)["updated"] == 0
    add(db)
    assert apply_backfill(db, dry_run=True)["updated"] == 1
    assert db.execute("SELECT count(source_image_path) FROM products").fetchone()[0] == 0
    assert apply_backfill(db)["updated"] == 1
    assert apply_backfill(db)["updated"] == 0
    assert db.execute("SELECT brand FROM products WHERE source_image_path IS NOT NULL").fetchall() == [("Makim",)]


@pytest.mark.parametrize("kw", [dict(path="saved.png"), dict(url="/custom.png"),
                                 dict(brand=None), dict(category="Kamera")])
def test_preserve_unrelated_or_custom(db, kw):
    add(db, **kw)
    assert apply_backfill(db)["updated"] == 0


def test_ambiguous(db):
    add(db)
    add(db)
    result = apply_backfill(db)
    assert result["ambiguous"] == 1 and result["updated"] == 0


def test_files():
    root = Path(__file__).resolve().parents[2]
    for entry in json.loads(DEFAULT_BACKFILL_JSON.read_text("utf8"))["items"]:
        assert (root / entry["source_image_path"]).is_file()
    assets = root / "assets/product_images"
    assert len({next(assets.glob("Kayar_Kap_Motoru_SL_550W_" + name + "*.png")).read_bytes()
                for name in ["UZAKTAN", "KAYAR_KAPI_ICIN", "KAYAR_KAPI_MOTORU"]}) == 3
    assert not list(assets.glob("Kart_Okuyucu_CMR100_P_*.png"))
