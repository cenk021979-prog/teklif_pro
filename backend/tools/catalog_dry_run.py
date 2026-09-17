"""
TP-003A3 -- v0.7.9 Katalog Dry-Run Eslestirme Raporu

Salt okunur analiz: dort kaynak JSON dosyasindaki yaklasik 700 urunu veritabanina
yazmadan isler; alan eksikligi, para birimi dagilimi, tam tekrar ve benzer cakismalari
raporlar.

Kullanim:
    python tools/catalog_dry_run.py [data_dir]

Varsayilan data_dir:
    ../../GudeTeklif_v0_7_9_paket/data (bu dosyadan goreli)

Cikti deterministiktir: ayni girdi her calistirmada ayni raporu uretir.
Veritabanina yazma, gorsel kopyalama veya herhangi bir yan etki yoktur.
"""

from __future__ import annotations

import hashlib
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

# ---------------------------------------------------------------------------
# Kaynak dosyalar
# ---------------------------------------------------------------------------

CATALOG_SOURCES: list[tuple[str, str]] = [
    ("seed_products.json", "seed"),
    ("v072_catalog_additions.json", "v072"),
    ("v073_catalog_additions.json", "v073"),
    ("v075_catalog_additions.json", "v075"),
]

REQUIRED_FIELDS = ["category", "brand", "name", "list_price", "currency"]
OPTIONAL_FIELDS = [
    "description",
    "display_name",
    "offer_description",
    "image",
    "source_pdf",
    "source_page",
    "supplier",
    "tags",
    "match_codes",
    "product_type",
    "system_type",
]

# ---------------------------------------------------------------------------
# Normalize ve anahtar uretimi
# ---------------------------------------------------------------------------

_PUNCT = re.compile(r"[\s\-_/\\()\[\]{}.,'\"]+")


def normalize_text(text: str | None) -> str:
    """Metni kucuk harfe cevirir ve noktalama/bosluklari tek tire ile degistirir."""
    if not text:
        return ""
    return _PUNCT.sub("-", text.strip().lower()).strip("-")


def make_match_key(record: dict[str, Any]) -> str:
    """
    Deterministik eslestirme anahtari: brand + name normalize edilmis hali.
    Ayni girdi her calistirmada ayni anahtari uretir.
    """
    brand = normalize_text(record.get("brand", ""))
    name = normalize_text(record.get("name", ""))
    raw = f"{brand}|{name}"
    digest = hashlib.sha256(raw.encode()).hexdigest()[:12]
    return f"{raw}|{digest}"


def make_legacy_key(record: dict[str, Any], source: str) -> str:
    """
    Veritabani legacy_key adayi: kaynak dosya + normalize brand|name.
    64 karakterle sinirli, SHA-256 ile cakismaya karsi guvenli.
    """
    brand = normalize_text(record.get("brand", ""))
    name = normalize_text(record.get("name", ""))
    raw = f"{source}|{brand}|{name}"
    digest = hashlib.sha256(raw.encode()).hexdigest()[:12]
    prefix = raw[:48]
    return f"{prefix}|{digest}"


def normalize_currency(record: dict[str, Any]) -> str:
    """Para birimini normalize eder; bilinmiyorsa UNKNOWN doner."""
    cur = str(record.get("currency", "")).strip().upper()
    return cur if cur in ("USD", "EUR", "TRY") else ("UNKNOWN" if not cur else cur)


# ---------------------------------------------------------------------------
# Yukleme
# ---------------------------------------------------------------------------


def load_all_records(data_dir: Path) -> list[dict[str, Any]]:
    """Dort kaynak dosyasini salt okunur olarak yukler; her kayda kaynak etiketi ekler."""
    records: list[dict[str, Any]] = []
    for filename, source_tag in CATALOG_SOURCES:
        path = data_dir / filename
        if not path.exists():
            print(f"  [UYARI] Dosya bulunamadi: {path}", file=sys.stderr)
            continue
        with path.open(encoding="utf-8") as fh:
            data = json.load(fh)
        if not isinstance(data, list):
            print(f"  [UYARI] Beklenen liste, bulundu: {type(data)} -- {filename}", file=sys.stderr)
            continue
        for item in data:
            item["_source"] = source_tag
        records.extend(data)
    return records


# ---------------------------------------------------------------------------
# Analiz
# ---------------------------------------------------------------------------


def analyze(records: list[dict[str, Any]]) -> dict[str, Any]:
    """Tum metrikleri hesaplar. Veritabanina hicbir sey yazmaz."""
    total = len(records)

    # Para birimi dagilimi
    currency_dist: Counter[str] = Counter()
    for r in records:
        currency_dist[normalize_currency(r)] += 1

    # Kaynak bazinda sayi
    source_dist: Counter[str] = Counter(r["_source"] for r in records)

    # Eksik alan analizi
    missing: dict[str, list[str]] = defaultdict(list)
    zero_price: list[str] = []
    no_price: list[str] = []

    for r in records:
        label = f"{r.get('brand','?')} | {r.get('name','?')} [{r['_source']}]"
        for field in REQUIRED_FIELDS + OPTIONAL_FIELDS:
            val = r.get(field)
            if val is None or val == "" or val == []:
                missing[field].append(label)
        price = r.get("list_price")
        if price is None:
            no_price.append(label)
        elif float(price) == 0.0:
            zero_price.append(label)

    # Tam tekrar -- ayni match_key
    key_to_records: dict[str, list[dict]] = defaultdict(list)
    for r in records:
        key_to_records[make_match_key(r)].append(r)

    exact_duplicates: dict[str, list[dict]] = {
        k: v for k, v in key_to_records.items() if len(v) > 1
    }

    # Benzer cakisma -- normalize isimde ayni sonuc
    norm_name_to_records: dict[str, list[dict]] = defaultdict(list)
    for r in records:
        norm_name = normalize_text(r.get("name", ""))
        norm_name_to_records[norm_name].append(r)
    similar_name_conflicts: dict[str, list[dict]] = {
        k: v for k, v in norm_name_to_records.items() if len(v) > 1
    }

    # Gorsel analizi
    image_to_records: dict[str, list[dict]] = defaultdict(list)
    for r in records:
        img = r.get("image")
        if img:
            image_to_records[img].append(r)

    multi_image_matches: dict[str, list[dict]] = {
        k: v for k, v in image_to_records.items() if len(v) > 1
    }
    missing_image_records = [
        f"{r.get('brand','?')} | {r.get('name','?')} [{r['_source']}]"
        for r in records
        if not r.get("image")
    ]

    # Kategori dagilimi
    category_dist: Counter[str] = Counter(
        str(r.get("category", "")) for r in records
    )

    # legacy_key cakisma kontrolu
    legacy_key_to_records: dict[str, list[dict]] = defaultdict(list)
    for r in records:
        lk = make_legacy_key(r, r["_source"])
        legacy_key_to_records[lk].append(r)
    legacy_key_conflicts: dict[str, list[dict]] = {
        k: v for k, v in legacy_key_to_records.items() if len(v) > 1
    }

    return {
        "total": total,
        "currency_dist": dict(currency_dist),
        "source_dist": dict(source_dist),
        "missing_required": {k: missing[k] for k in REQUIRED_FIELDS},
        "missing_optional": {k: missing[k] for k in OPTIONAL_FIELDS},
        "no_price": no_price,
        "zero_price": zero_price,
        "exact_duplicates": exact_duplicates,
        "similar_name_conflicts": similar_name_conflicts,
        "multi_image_matches": multi_image_matches,
        "missing_image_records": missing_image_records,
        "category_dist": dict(sorted(category_dist.items())),
        "legacy_key_conflicts": legacy_key_conflicts,
    }


# ---------------------------------------------------------------------------
# Rapor ciktisi
# ---------------------------------------------------------------------------


def _section(title: str) -> None:
    print(f"\n{'='*60}")
    print(f"  {title}")
    print("=" * 60)


def print_report(result: dict[str, Any]) -> None:
    _section("TP-003A3 -- Katalog Dry-Run Raporu")

    print(f"\nToplam kayit          : {result['total']}")

    print("\n--- Para Birimi Dagilimi ---")
    for cur, count in sorted(result["currency_dist"].items()):
        print(f"  {cur:10s}: {count:4d}")

    print("\n--- Kaynak Bazinda Sayi ---")
    for src, count in sorted(result["source_dist"].items()):
        print(f"  {src:30s}: {count:4d}")

    print("\n--- Eksik Zorunlu Alanlar ---")
    for field in REQUIRED_FIELDS:
        items = result["missing_required"][field]
        print(f"  {field:20s}: {len(items):4d} kayit eksik")

    print("\n--- Eksik Opsiyonel Alanlar ---")
    for field in OPTIONAL_FIELDS:
        items = result["missing_optional"][field]
        print(f"  {field:20s}: {len(items):4d} kayit eksik")

    no_p = result["no_price"]
    zero_p = result["zero_price"]
    print(f"\n--- Fiyat Durumu ---")
    print(f"  Fiyat alani yok (null)     : {len(no_p)}")
    print(f"  Fiyat sifir (0.0)          : {len(zero_p)}")
    if no_p:
        print("  Fiyat yok ornekler (ilk 5):")
        for item in no_p[:5]:
            print(f"    - {item}")
    if zero_p:
        print("  Fiyat sifir ornekler (ilk 5):")
        for item in zero_p[:5]:
            print(f"    - {item}")

    exact = result["exact_duplicates"]
    print(f"\n--- Tam Tekrarlar (ayni match_key) ---")
    print(f"  Tekrar sayisi: {len(exact)}")
    for key, recs in list(exact.items())[:10]:
        names = [f"{r.get('name','?')} [{r['_source']}]" for r in recs]
        print(f"  KEY: {key[:50]}...")
        for n in names:
            print(f"    -> {n}")

    similar = result["similar_name_conflicts"]
    # Sadece farkli kaynak veya farkli marka iceren gercek risk gruplari goster
    real_risk = {
        k: v for k, v in similar.items()
        if len({r.get("brand", "") for r in v}) > 1 or len({r["_source"] for r in v}) > 1
    }
    print(f"\n--- Normalize Adda Cakisma (benzer urunler, farkli kaynak/marka) ---")
    print(f"  Toplam norm_name cakisma grubu     : {len(similar)}")
    print(f"  Farkli kaynak/marka iceren gruplar : {len(real_risk)}")
    shown = 0
    for norm_name, recs in list(real_risk.items())[:15]:
        brands = {r.get("brand", "?") for r in recs}
        srcs = list({r["_source"] for r in recs})
        names = [r.get("name", "?") for r in recs]
        print(f"  norm='{norm_name}': markalar={brands}, kaynaklar={srcs}")
        for n in names[:3]:
            print(f"    -> {n}")
        shown += 1
    if len(real_risk) > 15:
        print(f"  ... ve {len(real_risk) - 15} grup daha")

    lk_conf = result["legacy_key_conflicts"]
    print(f"\n--- Legacy Key Cakismalari ---")
    print(f"  Cakisma sayisi: {len(lk_conf)}")

    multi_img = result["multi_image_matches"]
    print(f"\n--- Birden Fazla Urune Eslesen Gorsel ---")
    print(f"  Coklu esleme sayisi: {len(multi_img)}")
    for img, recs in list(multi_img.items())[:5]:
        names = [r.get("name", "?") for r in recs]
        print(f"  {img}")
        for n in names:
            print(f"    -> {n}")
    if len(multi_img) > 5:
        print(f"  ... ve {len(multi_img)-5} gorsel daha")

    missing_img = result["missing_image_records"]
    print(f"\n--- Gorselsiz Urunler ---")
    print(f"  Gorsel alani bos : {len(missing_img)} kayit")

    print(f"\n--- Kategori Dagilimi ({len(result['category_dist'])} benzersiz) ---")
    for cat, count in sorted(result["category_dist"].items(), key=lambda x: -x[1]):
        print(f"  {cat:45s}: {count:4d}")

    _section("Rapor sonu")
    print()


# ---------------------------------------------------------------------------
# Test fixture yardimcisi (unit testlerde import edilir)
# ---------------------------------------------------------------------------


def analyze_records(records: list[dict[str, Any]]) -> dict[str, Any]:
    """Disaridan gelen kayit listesi uzerinde analiz yapar. Testlerde kullanilir."""
    return analyze(records)


# ---------------------------------------------------------------------------
# Ana giris noktasi
# ---------------------------------------------------------------------------


def main() -> int:
    if len(sys.argv) > 1:
        data_dir = Path(sys.argv[1])
    else:
        script_dir = Path(__file__).resolve().parent
        data_dir = (script_dir / ".." / ".." / ".." / "GudeTeklif_v0_7_9_paket" / "data").resolve()

    if not data_dir.is_dir():
        print(f"HATA: Veri dizini bulunamadi: {data_dir}", file=sys.stderr)
        print("Kullanim: python tools/catalog_dry_run.py <data_dir>", file=sys.stderr)
        return 1

    print(f"Veri dizini: {data_dir}")
    records = load_all_records(data_dir)
    if not records:
        print("HATA: Hicbir kayit yuklenemedi.", file=sys.stderr)
        return 1

    result = analyze(records)
    print_report(result)
    return 0


if __name__ == "__main__":
    sys.exit(main())
