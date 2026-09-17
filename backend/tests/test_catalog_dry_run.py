"""
TP-003A3 -- Katalog Dry-Run Unit Testleri

Kucuk fixture verileri kullanir; gercek katalog dosyalarina bagli degildir.
Gercek katalog uzerindeki sayim testi ayri bir entegrasyon testi olarak isaretlenmistir.
"""

from __future__ import annotations

import sys
from pathlib import Path

# tools/ dizinine erisim icin sys.path ayarla
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))

from catalog_dry_run import (
    analyze_records,
    make_legacy_key,
    make_match_key,
    normalize_currency,
    normalize_text,
)

# ---------------------------------------------------------------------------
# normalize_text
# ---------------------------------------------------------------------------


def test_normalize_text_basic():
    assert normalize_text("DS-2CD1023G0-IUF") == "ds-2cd1023g0-iuf"


def test_normalize_text_spaces():
    assert normalize_text("  IP Kamera  ") == "ip-kamera"


def test_normalize_text_none():
    assert normalize_text(None) == ""


def test_normalize_text_empty():
    assert normalize_text("") == ""


def test_normalize_text_special_chars():
    result = normalize_text("Hikvision (DS/IP)")
    assert "|" not in result
    assert result == "hikvision-ds-ip"


# ---------------------------------------------------------------------------
# normalize_currency
# ---------------------------------------------------------------------------


def test_normalize_currency_usd():
    assert normalize_currency({"currency": "USD"}) == "USD"


def test_normalize_currency_eur():
    assert normalize_currency({"currency": "EUR"}) == "EUR"


def test_normalize_currency_lowercase():
    assert normalize_currency({"currency": "usd"}) == "USD"


def test_normalize_currency_missing():
    assert normalize_currency({}) == "UNKNOWN"


def test_normalize_currency_empty():
    assert normalize_currency({"currency": ""}) == "UNKNOWN"


# ---------------------------------------------------------------------------
# make_match_key -- determinizm
# ---------------------------------------------------------------------------


def test_make_match_key_deterministic():
    record = {"brand": "Hikvision", "name": "DS-2CD1023G0-IUF"}
    key1 = make_match_key(record)
    key2 = make_match_key(record)
    assert key1 == key2


def test_make_match_key_case_insensitive():
    r1 = {"brand": "Hikvision", "name": "DS-2CD1023G0-IUF"}
    r2 = {"brand": "hikvision", "name": "ds-2cd1023g0-iuf"}
    assert make_match_key(r1) == make_match_key(r2)


def test_make_match_key_different_records():
    r1 = {"brand": "Hikvision", "name": "DS-2CD1023G0-IUF"}
    r2 = {"brand": "Hikvision", "name": "DS-2CD2043G2-IU"}
    assert make_match_key(r1) != make_match_key(r2)


def test_make_match_key_missing_brand():
    r = {"name": "BARiYER BASTONU"}
    key = make_match_key(r)
    assert isinstance(key, str)
    assert len(key) > 0


# ---------------------------------------------------------------------------
# make_legacy_key
# ---------------------------------------------------------------------------


def test_make_legacy_key_max_64_chars():
    r = {"brand": "Hikvision", "name": "DS-2CD1023G0-IUF (2.8mm)"}
    key = make_legacy_key(r, "seed")
    assert len(key) <= 64


def test_make_legacy_key_deterministic():
    r = {"brand": "Dahua", "name": "IPC-HDW2849H-S-IL"}
    k1 = make_legacy_key(r, "v072")
    k2 = make_legacy_key(r, "v072")
    assert k1 == k2


def test_make_legacy_key_different_sources():
    r = {"brand": "Dahua", "name": "IPC-HDW2849H-S-IL"}
    k_seed = make_legacy_key(r, "seed")
    k_v072 = make_legacy_key(r, "v072")
    assert k_seed != k_v072


# ---------------------------------------------------------------------------
# analyze_records -- fixture bazli analizler
# ---------------------------------------------------------------------------

FIXTURE_RECORDS = [
    {
        "_source": "seed",
        "category": "IP Kamera",
        "brand": "Hikvision",
        "name": "DS-2CD1023G0-IUF (2.8mm)",
        "description": "2 MP Sabit Lens IP Kamera",
        "list_price": 45.0,
        "currency": "USD",
        "image": "assets/product_images/cam_a.png",
        "source_pdf": "liste.pdf",
        "source_page": 1,
    },
    {
        "_source": "seed",
        "category": "IP Kamera",
        "brand": "Hikvision",
        "name": "DS-2CD1023G0-IUF (4mm)",
        "description": "2 MP Sabit Lens IP Kamera",
        "list_price": 45.0,
        "currency": "USD",
        "image": "assets/product_images/cam_a.png",  # Ayni gorsel -- multi_image_match
        "source_pdf": "liste.pdf",
        "source_page": 1,
    },
    {
        "_source": "v072",
        "category": "NVR",
        "brand": "Hikvision",
        "name": "DS-7608NXI-K2",
        "list_price": None,  # Fiyat yok
        "currency": "USD",
    },
    {
        "_source": "v073",
        "category": "HDD",
        "brand": "Seagate",
        "name": "ST2000VX008",
        "list_price": 0.0,  # Fiyat sifir
        "currency": "USD",
    },
    {
        "_source": "v075",
        "category": "PoE Switch",
        "brand": "TP-Link",
        "name": "TL-SF1009P",
        "list_price": 29.9,
        "currency": "EUR",
        "display_name": "9 Port PoE Switch",
        "supplier": "Makim",
    },
]


def test_analyze_total():
    result = analyze_records(FIXTURE_RECORDS)
    assert result["total"] == 5


def test_analyze_currency_dist():
    result = analyze_records(FIXTURE_RECORDS)
    assert result["currency_dist"]["USD"] == 4
    assert result["currency_dist"]["EUR"] == 1


def test_analyze_no_price():
    result = analyze_records(FIXTURE_RECORDS)
    assert len(result["no_price"]) == 1
    assert "DS-7608NXI-K2" in result["no_price"][0]


def test_analyze_zero_price():
    result = analyze_records(FIXTURE_RECORDS)
    assert len(result["zero_price"]) == 1
    assert "ST2000VX008" in result["zero_price"][0]


def test_analyze_multi_image_match():
    result = analyze_records(FIXTURE_RECORDS)
    # cam_a.png iki farkli urune eslenmi olmali
    multi = result["multi_image_matches"]
    assert len(multi) == 1
    img_key = list(multi.keys())[0]
    assert "cam_a.png" in img_key


def test_analyze_no_exact_duplicate():
    # Fixture'daki kayitlarin brand|name kombinasyonu birbirinden farkli
    result = analyze_records(FIXTURE_RECORDS)
    assert len(result["exact_duplicates"]) == 0


def test_analyze_exact_duplicate_detection():
    # Gercekten ayni brand+name = tam tekrar olmali
    r1 = {**FIXTURE_RECORDS[0], "_source": "seed"}
    r2 = {**FIXTURE_RECORDS[0], "_source": "v072"}
    result = analyze_records([r1, r2])
    assert len(result["exact_duplicates"]) == 1


def test_analyze_missing_required_field():
    # DS-7608NXI-K2 ve ST2000VX008 icin 'image' alani yok
    result = analyze_records(FIXTURE_RECORDS)
    # image optional alan
    missing_image = result["missing_optional"]["image"]
    assert any("DS-7608NXI-K2" in m for m in missing_image)


def test_analyze_deterministic():
    """Ayni kayit seti her calistirmada ayni sonucu vermeli."""
    r1 = analyze_records(FIXTURE_RECORDS)
    r2 = analyze_records(FIXTURE_RECORDS)
    assert r1["total"] == r2["total"]
    assert r1["currency_dist"] == r2["currency_dist"]
    assert r1["no_price"] == r2["no_price"]
    assert r1["zero_price"] == r2["zero_price"]


def test_analyze_source_dist():
    result = analyze_records(FIXTURE_RECORDS)
    assert result["source_dist"]["seed"] == 2
    assert result["source_dist"]["v072"] == 1
    assert result["source_dist"]["v073"] == 1
    assert result["source_dist"]["v075"] == 1
