"""
TP-003A3 & TP-005C-1 -- Katalog Dry-Run Unit Testleri

Kucuk fixture verileri kullanir; gercek katalog dosyalarina bagli degildir.
Gercek katalog uzerindeki sayim testi ayri bir entegrasyon testi olarak isaretlenmistir.
"""

from __future__ import annotations

import copy
import sys
from pathlib import Path
from unittest.mock import patch

# tools/ dizinine erisim icin sys.path ayarla
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))

from catalog_dry_run import (
    EXIT_BLOCKED_NO_TARGET,
    EXIT_ERROR,
    EXIT_READY,
    DryRunResult,
    analyze_records,
    execute_dry_run,
    format_dry_run_report,
    load_all_records,
    make_legacy_key,
    make_match_key,
    normalize_currency,
    normalize_text,
    run_catalog_dry_run,
)
from catalog_import_plan import ImportPlan, find_default_data_dir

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
    multi = result["multi_image_matches"]
    assert len(multi) == 1
    img_key = list(multi.keys())[0]
    assert "cam_a.png" in img_key


def test_analyze_no_exact_duplicate():
    result = analyze_records(FIXTURE_RECORDS)
    assert len(result["exact_duplicates"]) == 0


def test_analyze_exact_duplicate_detection():
    r1 = {**FIXTURE_RECORDS[0], "_source": "seed"}
    r2 = {**FIXTURE_RECORDS[0], "_source": "v072"}
    result = analyze_records([r1, r2])
    assert len(result["exact_duplicates"]) == 1


def test_analyze_missing_required_field():
    result = analyze_records(FIXTURE_RECORDS)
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


# ===========================================================================
# TP-005C-1 ZORUNLU TESTLER (A - L)
# ===========================================================================

SAMPLE_MANIFEST = {
    "summary": {
        "matched_count": 1,
        "multi_match_count": 1,
        "missing_file_count": 0,
    },
    "matched": [
        {
            "brand": "Hikvision",
            "name": "DS-2CD1023G0-IUF",
            "image": "assets/product_images/cam_a.png",
            "requested_image": "assets/product_images/cam_a.png",
        }
    ],
    "multi_matches": [
        {
            "brand": "Dahua",
            "name": "IPC-HFW1230S",
            "image": "assets/product_images/cam_multi.png",
            "requested_image": "assets/product_images/cam_multi.png",
        }
    ],
    "missing_files": [],
    "shared_files": {},
}


def test_a_no_target_snapshot():
    """A) Target snapshot verilmez -> BLOCKED_NO_TARGET_CATALOG, INSERT = 0."""
    res = run_catalog_dry_run(
        source_records=FIXTURE_RECORDS,
        target_snapshot=None,
        image_manifest_data=SAMPLE_MANIFEST,
    )
    assert res.status == "BLOCKED_NO_TARGET_CATALOG"
    assert res.insert_count == 0
    assert res.total_target == 0
    assert res.database_writes == 0
    assert res.blocker_reason is not None


def test_b_explicit_empty_target_snapshot():
    """B) Boş target snapshot açıkça [] verilirse geçerli kayıtlar INSERT olur (None != [])."""
    res = run_catalog_dry_run(
        source_records=FIXTURE_RECORDS,
        target_snapshot=[],
        image_manifest_data=SAMPLE_MANIFEST,
    )
    assert res.status == "READY"
    assert res.total_target == 0
    assert res.database_writes == 0
    # FIXTURE_RECORDS'da 5 kayit var: 2 tanesi gecersiz fiyat (REVIEW), 3 tanesi INSERT olmali
    assert res.insert_count == 3
    assert res.review_count == 2


def test_c_existing_product_skip():
    """C) Hedefte mevcut ürün -> SKIP."""
    target = [
        {
            "id": 1,
            "sku": "HIK-1023",
            "brand": "Hikvision",
            "name": "DS-2CD1023G0-IUF (2.8mm)",
            "image_url": "https://cdn.example.com/cam.png",
            "source_image_path": "assets/product_images/cam_a.png",
            "list_price": 45.0,
        }
    ]
    res = run_catalog_dry_run(
        source_records=[FIXTURE_RECORDS[0]],
        target_snapshot=target,
        image_manifest_data=SAMPLE_MANIFEST,
    )
    assert res.status == "READY"
    assert res.skip_count == 1
    assert res.insert_count == 0
    assert res.database_writes == 0


def test_d_fill_image_when_target_image_empty_and_matched():
    """D) Hedefte mevcut + görsel boş + TP-004 tek doğrulanmış MATCHED -> FILL_IMAGE."""
    source = [
        {
            "_source": "seed",
            "brand": "Hikvision",
            "name": "DS-2CD1023G0-IUF",
            "list_price": 45.0,
            "image": "assets/product_images/cam_a.png",
        }
    ]
    target = [
        {
            "id": 10,
            "sku": "HIK-001",
            "brand": "Hikvision",
            "name": "DS-2CD1023G0-IUF",
            "image_url": None,  # Bos gorsel
            "source_image_path": None,
            "list_price": 45.0,
        }
    ]
    res = run_catalog_dry_run(
        source_records=source,
        target_snapshot=target,
        image_manifest_data=SAMPLE_MANIFEST,
    )
    assert res.status == "READY"
    assert res.fill_image_count == 1
    assert res.insert_count == 0
    assert res.skip_count == 0
    assert res.database_writes == 0


def test_e_conflict_on_ambiguous_matches():
    """E) Belirsiz / çoklu eşleşme veya multi-match manifest -> CONFLICT."""
    # 1. Target'ta birden fazla eslesen urun bulunmasi
    source = [
        {
            "_source": "seed",
            "brand": "Hikvision",
            "name": "DS-2CD1023G0-IUF",
            "list_price": 45.0,
        }
    ]
    target_duplicate = [
        {"id": 1, "sku": "HIK-1", "brand": "Hikvision", "name": "DS-2CD1023G0-IUF"},
        {"id": 2, "sku": "HIK-2", "brand": "Hikvision", "name": "DS-2CD1023G0-IUF"},
    ]
    res = run_catalog_dry_run(
        source_records=source,
        target_snapshot=target_duplicate,
        image_manifest_data=SAMPLE_MANIFEST,
    )
    assert res.conflict_count == 1

    # 2. Manifest'te MULTI_MATCH olmasi durumunda bos gorsele FILL_IMAGE yapilmayip CONFLICT olmasi
    source_multi = [
        {
            "_source": "seed",
            "brand": "Dahua",
            "name": "IPC-HFW1230S",
            "list_price": 50.0,
            "image": "assets/product_images/cam_multi.png",
        }
    ]
    target_single = [
        {"id": 3, "sku": "DAH-1", "brand": "Dahua", "name": "IPC-HFW1230S", "image_url": None}
    ]
    res_multi = run_catalog_dry_run(
        source_records=source_multi,
        target_snapshot=target_single,
        image_manifest_data=SAMPLE_MANIFEST,
    )
    assert res_multi.conflict_count == 1


def test_f_review_on_invalid_price_or_missing_fields():
    """F) Eksik/sıfır fiyat veya eksik zorunlu alan -> REVIEW."""
    invalid_records = [
        {"_source": "seed", "brand": "", "name": "Kamera", "list_price": 10.0},
        {"_source": "seed", "brand": "Hik", "name": "NVR", "list_price": None},
        {"_source": "seed", "brand": "Hik", "name": "Switch", "list_price": 0.0},
    ]
    res = run_catalog_dry_run(
        source_records=invalid_records,
        target_snapshot=[],
        image_manifest_data=SAMPLE_MANIFEST,
    )
    assert res.review_count == 3
    assert res.insert_count == 0


def test_g_deterministic_output():
    """G) Aynı input iki kez çalıştırıldığında birebir aynı karar dağılımı ve sıra."""
    target = [
        {"id": 1, "brand": "Hikvision", "name": "DS-2CD1023G0-IUF (2.8mm)", "image_url": "cam.png"}
    ]
    res1 = run_catalog_dry_run(FIXTURE_RECORDS, target, SAMPLE_MANIFEST)
    res2 = run_catalog_dry_run(FIXTURE_RECORDS, target, SAMPLE_MANIFEST)

    assert res1.to_dict() == res2.to_dict()
    assert [item.decision for item in res1.plan.plan_items] == [
        item.decision for item in res2.plan.plan_items
    ]


def test_h_target_fixture_immutable():
    """H) Dry-run öncesi ve sonrası target fixture içeriği değişmemiş olmalı."""
    target = [
        {
            "id": 1,
            "sku": "HIK-01",
            "barcode": "123456",
            "brand": "Hikvision",
            "name": "DS-2CD1023G0-IUF (2.8mm)",
            "image_url": None,
            "source_image_path": None,
            "list_price": 45.0,
            "stock_quantity": 10,
        }
    ]
    target_backup = copy.deepcopy(target)

    run_catalog_dry_run(
        source_records=FIXTURE_RECORDS,
        target_snapshot=target,
        image_manifest_data=SAMPLE_MANIFEST,
    )

    assert target == target_backup


def test_i_database_writes_zero():
    """I) DATABASE_WRITES = 0 doğrulanmalı."""
    res = run_catalog_dry_run(FIXTURE_RECORDS, target_snapshot=[])
    assert res.database_writes == 0
    report = format_dry_run_report(res)
    assert "DATABASE_WRITES  : 0" in report
    assert "DATABASE_WRITES = 0" in report


def test_j_uses_catalog_import_plan_engine():
    """J) Runner mevcut catalog_import_plan fonksiyonlarını kullanmalı."""
    res = run_catalog_dry_run(FIXTURE_RECORDS, target_snapshot=[])
    assert isinstance(res.plan, ImportPlan)


def test_k_no_fake_700_inserts_when_no_target():
    """K) Gerçek target snapshot olmadığı ana kullanımda 700 farazi INSERT oluşmamalı."""
    # 700 adet kayit uretsek bile target_snapshot=None ise insert 0 kalmali
    large_source = [
        {"_source": "seed", "brand": f"Brand{i}", "name": f"Product{i}", "list_price": 10.0}
        for i in range(700)
    ]
    res = run_catalog_dry_run(large_source, target_snapshot=None)
    assert res.status == "BLOCKED_NO_TARGET_CATALOG"
    assert res.insert_count == 0


def test_l_cli_exit_codes(tmp_path: Path):
    """L) CLI execute_dry_run fonksiyonunun dogru exit code dondugunun kontrolu."""
    # 1. Snapshot verilmezse -> EXIT_BLOCKED_NO_TARGET (2)
    res_blocked, rep_blocked, code_blocked = execute_dry_run(
        target_snapshot_path=None
    )
    assert code_blocked == EXIT_BLOCKED_NO_TARGET
    assert res_blocked.status == "BLOCKED_NO_TARGET_CATALOG"

    # 2. Snapshot JSON dosyasi saglanirsa -> EXIT_READY (0)
    snap_file = tmp_path / "snapshot.json"
    snap_file.write_text("[]", encoding="utf-8")

    res_ready, rep_ready, code_ready = execute_dry_run(
        target_snapshot_path=snap_file
    )
    assert code_ready == EXIT_READY
    assert res_ready.status == "READY"
