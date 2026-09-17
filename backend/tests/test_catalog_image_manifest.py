"""
TP-004 — Gorsel Manifest Unit Testleri

Asagidaki durumlari kucuk izole fixture'larla test eder:
- Tek dogru eslesme (MATCHED)
- Eksik dosya (MISSING_FILE)
- Gorsel referansi olmayan urun (NO_REFERENCE)
- Coklu aday gorsel (MULTI_MATCH) ve rapordaki detaylari
- Yetim gorsel (ORPHAN_FILE)
- Ayni gorselin birden fazla urun tarafindan kullanilmasi (SHARED_FILE)
- Farkli adlarda ayni SHA-256 icerik (DUPLICATE_CONTENT)
- Buyuk/kucuk harf uzantisi duyarsizligi (.PNG, .jpg, .WebP vb.)
- Yol buyuk/kucuk harf duyarsizligi (case-insensitive path lookup)
- Deterministik siralama
- Kaynak dosyalarin degistirilmediginin dogrulanmasi
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

# tools/ dizinini sys.path'e ekle
tools_dir = Path(__file__).resolve().parents[1] / "tools"
sys.path.insert(0, str(tools_dir))

from catalog_image_manifest import (
    analyze_manifest,
    collect_image_files,
    compute_sha256,
    generate_report,
    normalize_path,
    normalize_token,
)


def test_normalize_path():
    assert normalize_path(r"assets\product_images\cam1.png") == "assets/product_images/cam1.png"
    assert normalize_path("./assets/cam.png") == "assets/cam.png"
    assert normalize_path("") == ""


def test_normalize_token():
    assert normalize_token("DS-2CD1023G0-IUF (2.8mm)") == "ds-2cd1023g0-iuf-2-8mm"
    assert normalize_token("  Hikvision / Dahua  ") == "hikvision-dahua"
    assert normalize_token(None) == ""


def test_matched_single(tmp_path):
    img_file = tmp_path / "assets" / "cam1.png"
    img_file.parent.mkdir(parents=True)
    img_file.write_bytes(b"image content 1")

    images = collect_image_files(tmp_path / "assets")
    products = [
        {"brand": "Hikvision", "name": "CAM-1", "image": "assets/cam1.png", "_source": "test"}
    ]

    result = analyze_manifest(images, products)
    assert result["summary"]["matched_count"] == 1
    assert result["summary"]["missing_file_count"] == 0
    assert result["summary"]["no_reference_count"] == 0
    assert result["matched"][0]["image"] == "assets/cam1.png"


def test_missing_file():
    images = {}
    products = [
        {"brand": "Hikvision", "name": "CAM-2", "image": "assets/missing.png", "_source": "test"}
    ]

    result = analyze_manifest(images, products)
    assert result["summary"]["matched_count"] == 0
    assert result["summary"]["missing_file_count"] == 1
    assert result["missing_file"][0]["image"] == "assets/missing.png"


def test_no_reference():
    images = {}
    products = [
        {"brand": "Makim", "name": "Kablo", "image": None, "_source": "test"},
        {"brand": "Makim", "name": "Bariyer", "image": "", "_source": "test"},
    ]

    result = analyze_manifest(images, products)
    assert result["summary"]["no_reference_count"] == 2
    assert result["summary"]["matched_count"] == 0


def test_shared_file(tmp_path):
    img_file = tmp_path / "assets" / "shared.png"
    img_file.parent.mkdir(parents=True)
    img_file.write_bytes(b"shared image bytes")

    images = collect_image_files(tmp_path / "assets")
    products = [
        {"brand": "BrandA", "name": "Model-X1", "image": "assets/shared.png", "_source": "test"},
        {"brand": "BrandA", "name": "Model-X2", "image": "assets/shared.png", "_source": "test"},
    ]

    result = analyze_manifest(images, products)
    assert result["summary"]["shared_file_groups_count"] == 1
    assert "assets/shared.png" in result["shared_files"]
    assert len(result["shared_files"]["assets/shared.png"]) == 2


def test_orphan_file(tmp_path):
    img_file = tmp_path / "assets" / "orphan.png"
    img_file.parent.mkdir(parents=True)
    img_file.write_bytes(b"orphan image bytes")

    images = collect_image_files(tmp_path / "assets")
    products = []

    result = analyze_manifest(images, products)
    assert result["summary"]["orphan_files_count"] == 1
    assert result["orphan_files"][0]["rel_path"] == "assets/orphan.png"


def test_duplicate_content_sha256(tmp_path):
    assets_dir = tmp_path / "assets"
    assets_dir.mkdir(parents=True)
    f1 = assets_dir / "img1.png"
    f2 = assets_dir / "img2.png"
    identical_bytes = b"IDENTICAL_CONTENT_FOR_HASH_TEST_12345"
    f1.write_bytes(identical_bytes)
    f2.write_bytes(identical_bytes)

    images = collect_image_files(assets_dir)
    result = analyze_manifest(images, [])

    assert result["summary"]["duplicate_content_groups_count"] == 1
    hash_key = list(result["duplicate_content"].keys())[0]
    assert len(result["duplicate_content"][hash_key]) == 2
    assert "assets/img1.png" in result["duplicate_content"][hash_key]
    assert "assets/img2.png" in result["duplicate_content"][hash_key]


def test_case_insensitive_extension(tmp_path):
    assets_dir = tmp_path / "assets"
    assets_dir.mkdir(parents=True)
    (assets_dir / "test1.PNG").write_bytes(b"1")
    (assets_dir / "test2.Jpg").write_bytes(b"2")
    (assets_dir / "test3.WebP").write_bytes(b"3")

    images = collect_image_files(assets_dir)
    assert len(images) == 3
    assert "assets/test1.PNG" in images
    assert "assets/test2.Jpg" in images
    assert "assets/test3.WebP" in images


def test_path_case_insensitivity_lookup(tmp_path):
    # Windows'ta buyuk/kucuk harf farkli yazilmis yollar MATCHED olmali
    assets_dir = tmp_path / "assets" / "Product_Images"
    assets_dir.mkdir(parents=True)
    (assets_dir / "cam1.png").write_bytes(b"content")

    images = collect_image_files(tmp_path / "assets")
    # JSON'da kucuk harfle 'assets/product_images/cam1.png' olarak geciyor
    products = [
        {"brand": "Hik", "name": "CAM", "image": "assets/product_images/cam1.png", "_source": "test"}
    ]

    result = analyze_manifest(images, products)
    assert result["summary"]["matched_count"] == 1
    assert result["summary"]["missing_file_count"] == 0


def test_multi_match_and_report_details(tmp_path):
    assets_dir = tmp_path / "assets"
    assets_dir.mkdir(parents=True)
    (assets_dir / "cam_v1_front.png").write_bytes(b"cam1")
    (assets_dir / "cam_v1_side.png").write_bytes(b"cam2")

    images = collect_image_files(assets_dir)
    products = [
        {"brand": "Hik", "name": "cam_v1", "image": None, "_source": "test"}
    ]

    result = analyze_manifest(images, products)
    assert result["summary"]["multi_match_count"] == 1
    candidates = result["multi_match"][0]["candidates"]
    assert len(candidates) == 2

    report = generate_report(result)
    assert "MULTI_MATCH Detaylari" in report
    assert "Hik | cam_v1 [test]" in report
    assert "assets/cam_v1_front.png" in report
    assert "assets/cam_v1_side.png" in report


def test_deterministic_ordering(tmp_path):
    assets_dir = tmp_path / "assets"
    assets_dir.mkdir(parents=True)
    (assets_dir / "b_file.png").write_bytes(b"b")
    (assets_dir / "a_file.png").write_bytes(b"a")

    images = collect_image_files(assets_dir)
    products = [
        {"brand": "B", "name": "prod2", "image": "assets/b_file.png", "_source": "test"},
        {"brand": "A", "name": "prod1", "image": "assets/a_file.png", "_source": "test"},
    ]

    res1 = analyze_manifest(images, products)
    res2 = analyze_manifest(images, products)

    assert json.dumps(res1, sort_keys=True) == json.dumps(res2, sort_keys=True)
    rep1 = generate_report(res1)
    rep2 = generate_report(res2)
    assert rep1 == rep2


def test_source_files_not_modified(tmp_path):
    assets_dir = tmp_path / "assets"
    assets_dir.mkdir(parents=True)
    f = assets_dir / "immutable.png"
    initial_bytes = b"ORIGINAL_IMMUTABLE_CONTENT"
    f.write_bytes(initial_bytes)
    initial_mtime = f.stat().st_mtime_ns

    images = collect_image_files(assets_dir)
    products = [{"brand": "Test", "name": "Item", "image": "assets/immutable.png", "_source": "t"}]
    analyze_manifest(images, products)

    assert f.stat().st_mtime_ns == initial_mtime
    assert f.read_bytes() == initial_bytes
