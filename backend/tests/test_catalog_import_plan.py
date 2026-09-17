"""
TP-005A — Katalog İçe Aktarma Karar Motoru Unit Testleri

Zorunlu test senaryoları ve iş kuralı doğrulamaları:
A) target image boş + source image dolu + manifest doğrulaması YOK => FILL_IMAGE OLMAMALI (SKIP).
B) target image boş + manifestte tek doğrulanmış MATCHED => FILL_IMAGE.
C) target image boş + birden fazla/belirsiz görsel adayı (MULTI_MATCH) => CONFLICT.
D) target image zaten dolu => her durumda SKIP ve mevcut görsel/veri korunur.
E) target_snapshot None ise STATUS = "BLOCKED_NO_TARGET_CATALOG" üretilir, farazi INSERT üretilmez.

Diğer kabul testleri:
- INSERT: Hedefte olmayan yeni ürün
- SKIP: Kaynak içi mükerrer ürün (ikinci kez eklenmez)
- CONFLICT: Hedefte birden fazla eşleşen ürün (ambiguity)
- REVIEW: Marka eksik/boş
- REVIEW: Ürün adı eksik/boş
- REVIEW: Liste fiyatı null
- REVIEW: Liste fiyatı 0 veya negatif
- IMMUTABILITY: FILL_IMAGE veya SKIP durumunda hedef ürün fiyatı, adı vb. asla değiştirilmez
- TURKISH: Türkçe İ/ı, Ş/ş, Ğ/ğ, Ü/ü, Ö/ö, Ç/ç karakter normalizasyonu ve eşleşmesi
- DETERMINISM: Aynı girdiyle arka arkaya çalıştırıldığında çıktılar ve sıralama birebir aynıdır
"""

from __future__ import annotations

import copy
import json
import sys
from decimal import Decimal
from pathlib import Path

# tools/ dizinine erişim için sys.path ayarla
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))

from catalog_import_plan import (
    ImportDecision,
    ImportPlan,
    ImageManifestIndex,
    evaluate_catalog_import_plan,
    make_legacy_key,
    make_match_key,
    normalize_text,
    tr_lower,
)

# ---------------------------------------------------------------------------
# Test Fixture'ları
# ---------------------------------------------------------------------------

SAMPLE_MANIFEST = {
    "summary": {
        "matched_count": 2,
        "multi_match_count": 1,
        "missing_file_count": 0,
    },
    "matched": [
        {
            "brand": "Hikvision",
            "name": "AE-DC2018-D1",
            "image": "assets/product_images/cam1.png",
            "requested_image": "assets/product_images/cam1.png",
        },
        {
            "brand": "Makim",
            "name": "BGM-500",
            "image": "assets/product_images/barrier.png",
            "requested_image": "assets/product_images/barrier.png",
        },
    ],
    "multi_matches": [
        {
            "brand": "AmbiguousBrand",
            "name": "AmbiguousModel",
            "image": "assets/product_images/multi_candidate.png",
        }
    ],
    "missing_files": [],
    "shared_files": {},
}


# ---------------------------------------------------------------------------
# A) target image boş + source image dolu + manifest doğrulaması YOK => FILL_IMAGE OLMAMALI (SKIP)
# ---------------------------------------------------------------------------


def test_rule_a_target_empty_source_has_image_but_no_manifest_verification():
    """
    Kaynak ürün kaydında yalnızca 'image' alanının dolu olması FILL_IMAGE için YETERLİ DEĞİLDİR.
    Manifestte doğrulanmış MATCHED kaydı yoksa görsel doldurulmaz, SKIP üretilir.
    """
    source_records = [
        {
            "brand": "Hikvision",
            "name": "Unverified-Cam",
            "list_price": 50.0,
            "currency": "USD",
            "image": "assets/product_images/unverified_cam.png",  # Manifestte yok!
            "_source": "seed",
        }
    ]
    target_snapshot = [
        {
            "id": 10,
            "sku": "HIK-UNV-001",
            "brand": "Hikvision",
            "name": "Unverified-Cam",
            "image_url": None,
            "image": None,
            "source_image_path": None,
        }
    ]

    # ManifestSample içinde "Unverified-Cam" kayıtlı değil
    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=SAMPLE_MANIFEST,
    )

    assert len(plan.plan_items) == 1
    item = plan.plan_items[0]
    assert item.decision == ImportDecision.SKIP
    assert item.decision != ImportDecision.FILL_IMAGE
    assert "doğrulanmış tekil MATCHED olmadığından" in item.reason
    assert plan.decisions_summary["FILL_IMAGE"] == 0
    assert plan.decisions_summary["SKIP"] == 1


# ---------------------------------------------------------------------------
# B) target image boş + manifestte tek doğrulanmış MATCHED => FILL_IMAGE
# ---------------------------------------------------------------------------


def test_rule_b_target_empty_manifest_single_matched():
    """
    Hedef görseli boş ve kaynak görsel TP-004 manifestinde bu ürün için
    tek ve doğrulanmış MATCHED ise FILL_IMAGE üretilir.
    """
    source_records = [
        {
            "brand": "Hikvision",
            "name": "AE-DC2018-D1",
            "list_price": 32.45,
            "currency": "USD",
            "image": "assets/product_images/cam1.png",  # Manifestte doğrulanmış
            "_source": "seed",
        }
    ]
    target_snapshot = [
        {
            "id": 101,
            "sku": "HIK-CAM-001",
            "brand": "Hikvision",
            "name": "AE-DC2018-D1",
            "image_url": None,
            "image": None,
            "source_image_path": None,
            "site_price_usd": 40.0,
        }
    ]

    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=SAMPLE_MANIFEST,
    )

    assert len(plan.plan_items) == 1
    item = plan.plan_items[0]
    assert item.decision == ImportDecision.FILL_IMAGE
    assert item.target_match_id == 101
    assert item.image_to_fill == "assets/product_images/cam1.png"
    assert plan.decisions_summary["FILL_IMAGE"] == 1


# ---------------------------------------------------------------------------
# C) target image boş + birden fazla/belirsiz görsel adayı (MULTI_MATCH) => CONFLICT
# ---------------------------------------------------------------------------


def test_rule_c_target_empty_multi_match_image():
    """
    Hedef görsel boş olsa bile, kaynak görsel TP-004 manifestinde çoklu aday
    çakışması (MULTI_MATCH) içeriyorsa asla FILL_IMAGE üretilmez; CONFLICT üretilir.
    """
    source_records = [
        {
            "brand": "AmbiguousBrand",
            "name": "AmbiguousModel",
            "list_price": 99.0,
            "currency": "USD",
            "image": "assets/product_images/multi_candidate.png",  # Manifestte MULTI_MATCH
            "_source": "v075",
        }
    ]
    target_snapshot = [
        {
            "id": 202,
            "sku": "AMB-001",
            "brand": "AmbiguousBrand",
            "name": "AmbiguousModel",
            "image_url": None,
            "image": None,
            "source_image_path": None,
        }
    ]

    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=SAMPLE_MANIFEST,
    )

    assert len(plan.plan_items) == 1
    item = plan.plan_items[0]
    assert item.decision == ImportDecision.CONFLICT
    assert item.decision != ImportDecision.FILL_IMAGE
    assert "MULTI_MATCH" in item.reason
    assert plan.decisions_summary["CONFLICT"] == 1
    assert plan.decisions_summary["FILL_IMAGE"] == 0


# ---------------------------------------------------------------------------
# D) target image zaten dolu => her durumda SKIP ve mevcut görsel korunur
# ---------------------------------------------------------------------------


def test_rule_d_target_already_has_image():
    """
    Hedef üründe görsel doluysa (image_url, image veya source_image_path),
    kaynakta manifest doğrulamalı görsel olsa bile asla değiştirilmez; SKIP üretilir.
    """
    source_records = [
        {
            "brand": "Hikvision",
            "name": "AE-DC2018-D1",
            "list_price": 32.45,
            "currency": "USD",
            "image": "assets/product_images/cam1.png",
            "_source": "seed",
        }
    ]
    target_snapshot = [
        {
            "id": 101,
            "sku": "HIK-CAM-001",
            "brand": "Hikvision",
            "name": "AE-DC2018-D1",
            "image_url": "https://cdn.example.com/existing_image.png",
            "site_price_usd": 40.0,
        }
    ]

    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=SAMPLE_MANIFEST,
    )

    assert len(plan.plan_items) == 1
    item = plan.plan_items[0]
    assert item.decision == ImportDecision.SKIP
    assert item.decision != ImportDecision.FILL_IMAGE
    assert item.target_match_id == 101
    assert "görseli dolu" in item.reason
    assert plan.decisions_summary["SKIP"] == 1
    assert plan.decisions_summary["FILL_IMAGE"] == 0


# ---------------------------------------------------------------------------
# E) HEDEF KATALOG ENGELİ: STATUS = BLOCKED_NO_TARGET_CATALOG
# ---------------------------------------------------------------------------


def test_rule_e_blocked_no_target_catalog():
    """
    target_snapshot verilmemişse (None), hedef boş sayılmaz, 700 INSERT üretilmez.
    Üst seviyede STATUS = BLOCKED_NO_TARGET_CATALOG raporlanır.
    """
    source_records = [
        {
            "brand": "Hikvision",
            "name": "Model-1",
            "list_price": 50.0,
            "currency": "USD",
            "_source": "seed",
        },
        {
            "brand": "Hikvision",
            "name": "Model-NoPrice",
            "list_price": None,
            "currency": "USD",
            "_source": "seed",
        },
    ]

    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=None,  # HEDEF YOK
    )

    assert plan.status == "BLOCKED_NO_TARGET_CATALOG"
    assert plan.target_status == "BLOCKED_NO_TARGET_CATALOG"
    assert plan.is_target_snapshot_provided is False
    assert plan.blocker_reason is not None
    assert "HEDEF KATALOG BULUNAMADI" in plan.blocker_reason

    # Asla farazi INSERT üretilmez!
    assert plan.decisions_summary["INSERT"] == 0
    # Model-1 BLOCKED nedeniyle REVIEW olarak işaretlenir
    assert plan.plan_items[0].decision == ImportDecision.REVIEW
    assert "BLOCKED_NO_TARGET_CATALOG" in plan.plan_items[0].reason
    # Model-NoPrice fiyat eksikliği nedeniyle REVIEW olarak işaretlenir
    assert plan.plan_items[1].decision == ImportDecision.REVIEW


# ---------------------------------------------------------------------------
# INSERT: Hedefte olmayan yeni ürün
# ---------------------------------------------------------------------------


def test_decision_insert_for_new_product():
    source_records = [
        {
            "brand": "Hikvision",
            "name": "DS-2CD1023G0E-I",
            "list_price": 55.0,
            "currency": "USD",
            "category": "IP Kamera",
            "_source": "seed",
        }
    ]
    target_snapshot = []  # Hedef katalog biliniyor ve boş

    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=SAMPLE_MANIFEST,
    )

    assert plan.status == "READY"
    assert plan.target_status == "READY"
    assert len(plan.plan_items) == 1
    item = plan.plan_items[0]
    assert item.decision == ImportDecision.INSERT
    assert "yeni ürün" in item.reason
    assert plan.decisions_summary["INSERT"] == 1


# ---------------------------------------------------------------------------
# SKIP: Kaynak içi mükerrer ürün
# ---------------------------------------------------------------------------


def test_decision_skip_for_duplicate_in_source():
    source_records = [
        {
            "brand": "Makim",
            "name": "BGM-500",
            "list_price": 250.0,
            "currency": "USD",
            "_source": "seed",
        },
        {
            "brand": "Makim",
            "name": "BGM-500",  # Birebir aynı marka ve ad
            "list_price": 250.0,
            "currency": "USD",
            "_source": "v072",
        },
    ]
    target_snapshot = []

    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=SAMPLE_MANIFEST,
    )

    assert len(plan.plan_items) == 2
    assert plan.plan_items[0].decision == ImportDecision.INSERT
    assert plan.plan_items[1].decision == ImportDecision.SKIP
    assert "mükerrer kayıt" in plan.plan_items[1].reason
    assert plan.decisions_summary["INSERT"] == 1
    assert plan.decisions_summary["SKIP"] == 1


# ---------------------------------------------------------------------------
# CONFLICT: Hedefte birden fazla eşleşen ürün
# ---------------------------------------------------------------------------


def test_decision_conflict_on_multiple_target_matches():
    source_records = [
        {
            "brand": "ZKTeco",
            "name": "SpeedFace V5L",
            "sku": "ZK-V5L",
            "list_price": 300.0,
            "currency": "USD",
            "_source": "seed",
        }
    ]
    target_snapshot = [
        {
            "id": 1,
            "sku": "ZK-V5L",
            "brand": "ZKTeco",
            "name": "SpeedFace V5L - Model A",
        },
        {
            "id": 2,
            "sku": "OTHER-SKU",
            "brand": "ZKTeco",
            "name": "SpeedFace V5L",  # İkinci eşleşme (brand + name)
        },
    ]

    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=SAMPLE_MANIFEST,
    )

    assert len(plan.plan_items) == 1
    item = plan.plan_items[0]
    assert item.decision == ImportDecision.CONFLICT
    assert "birden fazla eşleşme" in item.reason
    assert item.conflict_details is not None
    assert len(item.conflict_details) == 2
    assert plan.decisions_summary["CONFLICT"] == 1


# ---------------------------------------------------------------------------
# REVIEW: Eksik veya hatalı alanlar
# ---------------------------------------------------------------------------


def test_decision_review_missing_brand():
    source_records = [
        {"brand": "", "name": "ValidModel", "list_price": 50.0, "currency": "USD", "_source": "seed"}
    ]
    plan = evaluate_catalog_import_plan(source_records, target_snapshot=[])
    assert plan.plan_items[0].decision == ImportDecision.REVIEW
    assert "marka veya ürün adı boş" in plan.plan_items[0].reason


def test_decision_review_missing_name():
    source_records = [
        {"brand": "Hikvision", "name": None, "list_price": 50.0, "currency": "USD", "_source": "seed"}
    ]
    plan = evaluate_catalog_import_plan(source_records, target_snapshot=[])
    assert plan.plan_items[0].decision == ImportDecision.REVIEW
    assert "marka veya ürün adı boş" in plan.plan_items[0].reason


def test_decision_review_null_price():
    source_records = [
        {"brand": "Hikvision", "name": "NoPriceModel", "list_price": None, "currency": "USD", "_source": "seed"}
    ]
    plan = evaluate_catalog_import_plan(source_records, target_snapshot=[])
    assert plan.plan_items[0].decision == ImportDecision.REVIEW
    assert "Geçersiz veya sıfır/null liste fiyatı" in plan.plan_items[0].reason


def test_decision_review_zero_or_negative_price():
    source_records = [
        {"brand": "Hikvision", "name": "ZeroPriceModel", "list_price": 0, "currency": "USD", "_source": "seed"},
        {"brand": "Hikvision", "name": "NegativePriceModel", "list_price": -15.5, "currency": "USD", "_source": "seed"},
    ]
    plan = evaluate_catalog_import_plan(source_records, target_snapshot=[])
    assert plan.plan_items[0].decision == ImportDecision.REVIEW
    assert plan.plan_items[1].decision == ImportDecision.REVIEW


# ---------------------------------------------------------------------------
# IMMUTABILITY: Hedef ürün verisi asla değiştirilmez
# ---------------------------------------------------------------------------


def test_target_product_data_immutability():
    source_records = [
        {
            "brand": "Hikvision",
            "name": "AE-DC2018-D1",
            "list_price": 999.0,  # Kaynak fiyatı farklı
            "currency": "EUR",  # Kaynak kuru farklı
            "image": "assets/product_images/cam1.png",
            "_source": "seed",
        }
    ]
    target_product = {
        "id": 101,
        "sku": "HIK-CAM-001",
        "brand": "Hikvision",
        "name": "AE-DC2018-D1",
        "image_url": None,
        "site_price_usd": 40.0,
        "vat_rate": 20.0,
        "stock_quantity": 100,
    }
    target_snapshot = [target_product]
    original_target_copy = copy.deepcopy(target_snapshot)

    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=SAMPLE_MANIFEST,
    )

    assert plan.plan_items[0].decision == ImportDecision.FILL_IMAGE
    # Hedef snapshot içindeki nesne hiçbir şekilde değiştirilmemeli
    assert target_snapshot == original_target_copy
    assert target_product["site_price_usd"] == 40.0
    assert target_product["vat_rate"] == 20.0
    assert target_product["stock_quantity"] == 100


# ---------------------------------------------------------------------------
# TURKISH: Türkçe karakter normalizasyonu ve eşleşmesi
# ---------------------------------------------------------------------------


def test_turkish_character_normalization():
    # tr_lower kontrolü
    assert tr_lower("İSTANBUL IŞIK ŞALTER") == "istanbul ışık şalter"
    assert tr_lower("GÖZ ÇAĞ") == "göz çağ"

    # normalize_text kontrolü
    assert normalize_text("  İSTANBUL / IŞIK  ") == "istanbul-ışık"

    # Karşılaştırmalı eşleştirme
    s_key1 = make_match_key("İSTANBUL GÜVENLİK", "ŞALTER ÇIKIŞLI IŞIK")
    s_key2 = make_match_key("istanbul güvenlik", "şalter çıkışlı ışık")
    assert s_key1 == s_key2


# ---------------------------------------------------------------------------
# DETERMINISM: Aynı girdi her zaman aynı sıralı çıktıyı üretir
# ---------------------------------------------------------------------------


def test_deterministic_output():
    source_records = [
        {"brand": "BrandB", "name": "ModelB", "list_price": 20.0, "currency": "USD", "_source": "seed"},
        {"brand": "BrandA", "name": "ModelA", "list_price": 10.0, "currency": "USD", "_source": "seed"},
        {"brand": "BrandC", "name": "ModelC", "list_price": None, "currency": "USD", "_source": "seed"},
    ]
    target_snapshot = [
        {"id": 1, "brand": "BrandA", "name": "ModelA", "image_url": "existing.jpg"}
    ]

    plan1 = evaluate_catalog_import_plan(source_records, target_snapshot, SAMPLE_MANIFEST)
    plan2 = evaluate_catalog_import_plan(source_records, target_snapshot, SAMPLE_MANIFEST)

    dict1 = plan1.to_dict()
    dict2 = plan2.to_dict()

    assert json.dumps(dict1, sort_keys=True) == json.dumps(dict2, sort_keys=True)
