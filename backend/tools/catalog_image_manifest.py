"""
TP-004 — v0.7.9 Gorsel Manifest Analiz Araci

v0.7.9 referans paketindeki urun gorsellerini katalog JSON kayitlarindaki
gorsel referanslariyla karsilastiran deterministik ve salt-okunur analiz araci.

Kategoriler:
- MATCHED          : JSON gorsel referansi var ve diskte dosya bulunuyor.
- MISSING_FILE     : JSON referansi var fakat dosya diskte bulunamadi.
- NO_REFERENCE     : Urunde gorsel referansi bulunmuyor.
- MULTI_MATCH      : Ayni urun/model icin birden fazla olasi gorsel adayi var.
- ORPHAN_FILE      : Diskte gorsel var fakat hicbir katalog kaydiyla eslesmiyor.
- SHARED_FILE      : Ayni gorsel birden fazla urun tarafindan kullaniliyor.
- DUPLICATE_CONTENT: Farkli dosya adlarinda ayni SHA-256 icerik hash'i bulunuyor.

Determinizm:
- Tum yollar platform bagimsiz '/' ile normalize edilir.
- Windows buyuk/kucuk harf farklari icin case-insensitive eslestirme kullanilir.
- Tum ciktilar alfabetik sirali ve deterministiktir.
- Kaynak dosyalara yazilmaz, dosyalar degistirilmez veya silinmez.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import sys
from collections import defaultdict
from pathlib import Path
from typing import Any

IMAGE_EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp"}

PRODUCT_IMAGE_DIRS = [
    "assets/product_images",
    "assets/product_images_v073",
    "assets/product_images_v075",
]

CATALOG_SOURCES = [
    ("seed_products.json", "seed"),
    ("v072_catalog_additions.json", "v072"),
    ("v073_catalog_additions.json", "v073"),
    ("v075_catalog_additions.json", "v075"),
]

_PUNCT = re.compile(r"[_\W]+", flags=re.UNICODE)


def normalize_path(path_str: str | Path) -> str:
    """Yolu platform bagimsiz '/' ile normalize eder ve bas/son bosluklari temizler."""
    if not path_str:
        return ""
    p = str(path_str).replace("\\", "/").strip()
    return p.lstrip("./")


def normalize_token(text: str | None) -> str:
    """Aday esleme icin metni kucuk harfe cevirir ve ozel karakterleri tireye donusturur."""
    if not text:
        return ""
    return _PUNCT.sub("-", text.strip().lower()).strip("-")


def compute_sha256(file_path: Path) -> str:
    """Dosyanin SHA-256 hash'ini hesaplar."""
    hasher = hashlib.sha256()
    with open(file_path, "rb") as f:
        while chunk := f.read(65536):
            hasher.update(chunk)
    return hasher.hexdigest().upper()


def collect_image_files(assets_dir: Path) -> dict[str, dict[str, Any]]:
    """
    Assets dizini altindaki tum gorsel dosyalarini deterministik ve salt-okunur tarar.
    Anahtar: assets/... ile baslayan goreli normalize yol.
    Deger: { 'path': Path, 'size': int, 'sha256': str, 'rel_path': str }
    """
    image_files: dict[str, dict[str, Any]] = {}
    if not assets_dir.is_dir():
        return image_files

    for root, dirs, files in os.walk(assets_dir):
        dirs.sort()
        files.sort()
        for f in files:
            file_path = Path(root) / f
            suffix = file_path.suffix.lower()
            if suffix in IMAGE_EXTENSIONS:
                try:
                    rel_to_parent = file_path.relative_to(assets_dir.parent).as_posix()
                except ValueError:
                    rel_to_parent = file_path.relative_to(assets_dir).as_posix()
                    rel_to_parent = f"assets/{rel_to_parent}"

                norm_key = normalize_path(rel_to_parent)
                sha = compute_sha256(file_path)
                size = file_path.stat().st_size
                image_files[norm_key] = {
                    "path": file_path,
                    "rel_path": norm_key,
                    "size": size,
                    "sha256": sha,
                }
    return image_files


def load_catalog_products(data_dir: Path) -> list[dict[str, Any]]:
    """Dort katalog JSON kaynagini salt-okunur yukler."""
    products: list[dict[str, Any]] = []
    for filename, source_tag in CATALOG_SOURCES:
        file_path = data_dir / filename
        if not file_path.is_file():
            continue
        with open(file_path, "r", encoding="utf-8") as fh:
            data = json.load(fh)
        if isinstance(data, list):
            for idx, item in enumerate(data):
                item_copy = dict(item)
                item_copy["_source"] = source_tag
                item_copy["_source_file"] = filename
                item_copy["_index"] = idx
                products.append(item_copy)
    return products


def analyze_manifest(
    image_files: dict[str, dict[str, Any]],
    products: list[dict[str, Any]],
) -> dict[str, Any]:
    """
    Gorsel dosyalari ve katalog urunlerini karsilastirarak deterministik analiz uretir.
    Windows buyuk/kucuk harf uyumsuzlugunu onlemek icin case-insensitive eslestirme kullanilir;
    raporda ise disktki gercek normalize yol korunur.
    """
    # Case-insensitive arama haritasi (kucuk harf -> gercek disk anahtari)
    lower_to_disk_key: dict[str, str] = {
        k.lower(): k for k in image_files.keys()
    }

    # 1. Dosya SHA-256 tekrarlari (DUPLICATE_CONTENT)
    hash_to_files: dict[str, list[str]] = defaultdict(list)
    for norm_path, info in sorted(image_files.items()):
        hash_to_files[info["sha256"]].append(norm_path)

    duplicate_content = {
        h: sorted(paths) for h, paths in sorted(hash_to_files.items()) if len(paths) > 1
    }

    # 2. Urun gorsel referanslari analizi
    matched: list[dict[str, Any]] = []
    missing_file: list[dict[str, Any]] = []
    no_reference: list[dict[str, Any]] = []
    multi_match: list[dict[str, Any]] = []

    # Gorsel -> Urunler esleme haritasi (SHARED_FILE tespiti icin)
    image_to_products: dict[str, list[dict[str, Any]]] = defaultdict(list)
    referenced_disk_paths: set[str] = set()

    for prod in products:
        brand = prod.get("brand", "").strip()
        name = prod.get("name", "").strip()
        source = prod.get("_source", "")
        prod_id = f"{brand} | {name} [{source}]"
        raw_img = prod.get("image")

        prod_entry = {
            "brand": brand,
            "name": name,
            "source": source,
            "product_id": prod_id,
            "category": prod.get("category", ""),
        }

        # Aday gorsel arama (model kodu veya match_codes)
        match_codes = prod.get("match_codes") or []
        if isinstance(match_codes, str):
            match_codes = [match_codes]
        codes_to_check = [name] + list(match_codes)
        candidate_images: set[str] = set()

        for code in codes_to_check:
            norm_c = normalize_token(code)
            if not norm_c or len(norm_c) < 3:
                continue
            for img_path in image_files.keys():
                stem_norm = normalize_token(Path(img_path).stem)
                if norm_c in stem_norm:
                    candidate_images.add(img_path)

        if len(candidate_images) > 1 and not raw_img:
            multi_match.append({
                **prod_entry,
                "candidates": sorted(candidate_images),
            })

        if not raw_img:
            no_reference.append(prod_entry)
            continue

        norm_img = normalize_path(raw_img)
        actual_disk_key = lower_to_disk_key.get(norm_img.lower())

        if actual_disk_key is not None:
            referenced_disk_paths.add(actual_disk_key)
            image_to_products[actual_disk_key].append(prod_entry)
            matched.append({
                **prod_entry,
                "image": actual_disk_key,
                "requested_image": norm_img,
                "file_size": image_files[actual_disk_key]["size"],
                "sha256": image_files[actual_disk_key]["sha256"],
            })
        else:
            missing_file.append({
                **prod_entry,
                "image": norm_img,
            })

    # 3. SHARED_FILE: Birden fazla urunun referans verdigi gorseller
    shared_files: dict[str, list[dict[str, Any]]] = {
        img: prods for img, prods in sorted(image_to_products.items()) if len(prods) > 1
    }

    # 4. ORPHAN_FILE: Diskte olup hicbir urun kaydi tarafindan referans verilmeyen dosyalar
    orphan_files: list[dict[str, Any]] = []
    for norm_path, info in sorted(image_files.items()):
        if norm_path not in referenced_disk_paths:
            orphan_files.append({
                "rel_path": norm_path,
                "size": info["size"],
                "sha256": info["sha256"],
            })

    return {
        "summary": {
            "total_products": len(products),
            "total_images_on_disk": len(image_files),
            "unique_sha256_hashes": len(hash_to_files),
            "matched_count": len(matched),
            "missing_file_count": len(missing_file),
            "no_reference_count": len(no_reference),
            "shared_file_groups_count": len(shared_files),
            "orphan_files_count": len(orphan_files),
            "duplicate_content_groups_count": len(duplicate_content),
            "multi_match_count": len(multi_match),
        },
        "matched": matched,
        "missing_file": missing_file,
        "no_reference": no_reference,
        "multi_match": multi_match,
        "shared_files": shared_files,
        "orphan_files": orphan_files,
        "duplicate_content": duplicate_content,
    }


def generate_report(analysis: dict[str, Any]) -> str:
    """Deterministik ve anlasilir metin raporu uretir."""
    sum_data = analysis["summary"]
    lines: list[str] = [
        "=" * 60,
        "  TP-004 — v0.7.9 Gorsel Manifest Raporu",
        "=" * 60,
        "",
        f"Toplam Katalog Urun Sayisi          : {sum_data['total_products']}",
        f"Diskteki Toplam Gorsel Dosyasi     : {sum_data['total_images_on_disk']}",
        f"Tekil SHA-256 Icerik Hash Sayisi   : {sum_data['unique_sha256_hashes']}",
        "",
        "--- Kategori Dagilimlari ---",
        f"  MATCHED          (Referans var, dosya diskte)       : {sum_data['matched_count']}",
        f"  MISSING_FILE     (Referans var, dosya diskte YOK)   : {sum_data['missing_file_count']}",
        f"  NO_REFERENCE     (Urunde gorsel referansi YOK)      : {sum_data['no_reference_count']}",
        f"  SHARED_FILE      (Birden cok urunun kullandigi gorsel): {sum_data['shared_file_groups_count']} grup",
        f"  ORPHAN_FILE      (Referans verilmeyen yetim dosya)  : {sum_data['orphan_files_count']}",
        f"  DUPLICATE_CONTENT(Farkli ad, ayni SHA-256 icerik)  : {sum_data['duplicate_content_groups_count']} grup",
        f"  MULTI_MATCH      (Coklu aday gorsel eslesmesi)      : {sum_data['multi_match_count']}",
        "",
    ]

    # MULTI_MATCH detay
    if analysis.get("multi_match"):
        lines.append(f"--- MULTI_MATCH Detaylari ({len(analysis['multi_match'])} urun) ---")
        for item in sorted(analysis["multi_match"], key=lambda x: x.get("product_id", "")):
            lines.append(f"  {item['product_id']}:")
            for cand in sorted(item.get("candidates", [])):
                lines.append(f"    -> {cand}")
        lines.append("")

    # MISSING_FILE detay
    if analysis.get("missing_file"):
        lines.append("--- MISSING_FILE Detaylari ---")
        for item in analysis["missing_file"]:
            lines.append(f"  {item['product_id']} -> {item['image']}")
        lines.append("")

    # SHARED_FILE detay
    if analysis.get("shared_files"):
        lines.append(f"--- SHARED_FILE Detaylari ({len(analysis['shared_files'])} gorsel) ---")
        for img, prods in sorted(analysis["shared_files"].items()):
            lines.append(f"  Gorsel: {img} ({len(prods)} urun tarafindan kullaniliyor)")
            for p in prods:
                lines.append(f"    - {p['brand']} | {p['name']} [{p['source']}]")
        lines.append("")

    # ORPHAN_FILE detay
    if analysis.get("orphan_files"):
        lines.append(f"--- ORPHAN_FILE Detaylari ({len(analysis['orphan_files'])} dosya) ---")
        for orph in analysis["orphan_files"]:
            lines.append(f"  - {orph['rel_path']} ({orph['size']} byte, SHA: {orph['sha256'][:12]}...)")
        lines.append("")

    # DUPLICATE_CONTENT detay
    if analysis.get("duplicate_content"):
        lines.append(f"--- DUPLICATE_CONTENT Detaylari ({len(analysis['duplicate_content'])} grup) ---")
        for h, paths in sorted(analysis["duplicate_content"].items()):
            lines.append(f"  Hash: {h} ({len(paths)} dosya):")
            for p in paths:
                lines.append(f"    - {p}")
        lines.append("")

    # NO_REFERENCE ornekler
    if analysis.get("no_reference"):
        lines.append(f"--- NO_REFERENCE Urunler ({len(analysis['no_reference'])} urun, ilk 15 ornek) ---")
        for item in analysis["no_reference"][:15]:
            lines.append(f"  - {item['brand']} | {item['name']} [{item['source']}] (Kategori: {item['category']})")
        if len(analysis["no_reference"]) > 15:
            lines.append(f"  ... ve {len(analysis['no_reference']) - 15} urun daha.")
        lines.append("")

    lines.extend([
        "=" * 60,
        "  Rapor Sonu",
        "=" * 60,
        "",
    ])
    return "\n".join(lines)


def main() -> int:
    if len(sys.argv) > 1:
        ref_dir = Path(sys.argv[1]).resolve()
    else:
        script_dir = Path(__file__).resolve().parent
        ref_dir = (script_dir / ".." / ".." / ".." / "GudeTeklif_v0_7_9_paket").resolve()

    if not ref_dir.is_dir():
        print(f"HATA: Referans paket dizini bulunamadi: {ref_dir}", file=sys.stderr)
        return 1

    assets_dir = ref_dir / "assets"
    data_dir = ref_dir / "data"

    print(f"Referans dizini : {ref_dir}")
    print("Gorsel dosyalari taraniyor...")
    image_files = collect_image_files(assets_dir)
    print(f"Diskte {len(image_files)} gorsel dosyasi bulundu.")

    print("Katalog JSON kayitlari yukleniyor...")
    products = load_catalog_products(data_dir)
    print(f"{len(products)} katalog urunu yuklendi.")

    print("Manifest analizi yurutuluyor...")
    analysis = analyze_manifest(image_files, products)

    report_text = generate_report(analysis)

    tools_dir = Path(__file__).resolve().parent
    report_file = tools_dir / "catalog_image_manifest_report.txt"
    json_file = tools_dir / "catalog_image_manifest.json"

    with open(report_file, "w", encoding="utf-8") as f:
        f.write(report_text)
    print(f"Metin raporu yazildi: {report_file}")

    serializable = dict(analysis)
    with open(json_file, "w", encoding="utf-8") as f:
        json.dump(serializable, f, indent=2, ensure_ascii=False)
    print(f"JSON manifest yazildi: {json_file}")

    print("\n" + report_text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
