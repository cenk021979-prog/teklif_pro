"""
TP-005C-1 -- v0.7.9 Katalog Dry-Run Runner

Daha once dogrulanan parcalari tek bir SALT-OKUNUR dry-run akisinda birlestirir:
v0.7.9 kaynak katalog
        ↓
TP-004 catalog_image_manifest.json
        ↓
hedef target_snapshot
        ↓
TP-005A karar motoru (catalog_import_plan)
        ↓
INSERT / FILL_IMAGE / SKIP / CONFLICT / REVIEW
        ↓
ozet dry-run raporu

BU GOREV GERCEK IMPORT YAPMAZ:
- Veritabanina INSERT / UPDATE / DELETE yapilmaz (DATABASE_WRITES = 0).
- Transaction ile veri yazilmaz.
- Canli PostgreSQL veya production sistemine baglanilmaz.
- Deterministiktir: ayni girdi daima ayni sirali ciktilari uretir.

Cikis Durumlari:
- STATUS = READY (exit code 0): Hedef snapshot saglandi ve plan basariyla olusturuldu.
- STATUS = BLOCKED_NO_TARGET_CATALOG (exit code 2): Hedef snapshot saglanmadi (None).
- STATUS = ERROR (exit code 1): Dosya veya parametre hatasi.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from collections import Counter, defaultdict
from dataclasses import dataclass
from pathlib import Path
from typing import Any

# tools/ dizinine erisim icin path ayarla
_TOOLS_DIR = Path(__file__).resolve().parent
if str(_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(_TOOLS_DIR))

from catalog_import_plan import (  # noqa: E402
    ImportDecision,
    ImportPlan,
    evaluate_catalog_import_plan,
    find_default_data_dir,
    load_catalog_sources,
)

# ---------------------------------------------------------------------------
# CLI Cikis Kodlari
# ---------------------------------------------------------------------------

EXIT_READY = 0
EXIT_ERROR = 1
EXIT_BLOCKED_NO_TARGET = 2

# ---------------------------------------------------------------------------
# TP-003A3 Geriye Uyumluluk Sabitleri ve Fonksiyonlari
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
        else:
            try:
                if float(price) == 0.0:
                    zero_price.append(label)
            except (ValueError, TypeError):
                no_price.append(label)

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
    print("\n--- Fiyat Durumu ---")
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
    print("\n--- Tam Tekrarlar (ayni match_key) ---")
    print(f"  Tekrar sayisi: {len(exact)}")
    for key, recs in list(exact.items())[:10]:
        names = [f"{r.get('name','?')} [{r['_source']}]" for r in recs]
        print(f"  KEY: {key[:50]}...")
        for n in names:
            print(f"    -> {n}")

    similar = result["similar_name_conflicts"]
    real_risk = {
        k: v for k, v in similar.items()
        if len({r.get("brand", "") for r in v}) > 1 or len({r["_source"] for r in v}) > 1
    }
    print("\n--- Normalize Adda Cakisma (benzer urunler, farkli kaynak/marka) ---")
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
    print("\n--- Legacy Key Cakismalari ---")
    print(f"  Cakisma sayisi: {len(lk_conf)}")

    multi_img = result["multi_image_matches"]
    print("\n--- Birden Fazla Urune Eslesen Gorsel ---")
    print(f"  Coklu esleme sayisi: {len(multi_img)}")
    for img, recs in list(multi_img.items())[:5]:
        names = [r.get("name", "?") for r in recs]
        print(f"  {img}")
        for n in names:
            print(f"    -> {n}")
    if len(multi_img) > 5:
        print(f"  ... ve {len(multi_img)-5} gorsel daha")

    missing_img = result["missing_image_records"]
    print("\n--- Gorselsiz Urunler ---")
    print(f"  Gorsel alani bos : {len(missing_img)} kayit")

    print(f"\n--- Kategori Dagilimi ({len(result['category_dist'])} benzersiz) ---")
    for cat, count in sorted(result["category_dist"].items(), key=lambda x: -x[1]):
        print(f"  {cat:45s}: {count:4d}")

    _section("Rapor sonu")
    print()


def analyze_records(records: list[dict[str, Any]]) -> dict[str, Any]:
    """Disaridan gelen kayit listesi uzerinde analiz yapar. Testlerde kullanilir."""
    return analyze(records)


# ---------------------------------------------------------------------------
# TP-005C-1: Dry-Run Runner Modeli ve Mantığı
# ---------------------------------------------------------------------------


@dataclass
class DryRunResult:
    """TP-005C-1 dry-run sonuc veri sinifi."""

    status: str
    total_source: int
    total_target: int
    insert_count: int
    fill_image_count: int
    skip_count: int
    conflict_count: int
    review_count: int
    database_writes: int = 0
    blocker_reason: str | None = None
    plan: ImportPlan | None = None

    def to_dict(self) -> dict[str, Any]:
        return {
            "status": self.status,
            "total_source": self.total_source,
            "total_target": self.total_target,
            "insert": self.insert_count,
            "fill_image": self.fill_image_count,
            "skip": self.skip_count,
            "conflict": self.conflict_count,
            "review": self.review_count,
            "database_writes": self.database_writes,
            "blocker_reason": self.blocker_reason,
        }


def run_catalog_dry_run(
    source_records: list[dict[str, Any]],
    target_snapshot: list[dict[str, Any]] | None = None,
    image_manifest_data: dict[str, Any] | None = None,
) -> DryRunResult:
    """
    Kaynak katalog ve hedef snapshot'i salt-okunur dry-run akisinda degerlendirir.
    Mevcut TP-005A karar motorunu (evaluate_catalog_import_plan) dogrudan kullanir.
    Karar mantigini ikinci kez kopyalamaz.
    DATABASE_WRITES daima 0'dir; hicbir veritabanina yazma yapmaz.
    """
    plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=image_manifest_data,
    )

    total_target = len(target_snapshot) if target_snapshot is not None else 0

    return DryRunResult(
        status=plan.status,
        total_source=plan.total_source_records,
        total_target=total_target,
        insert_count=plan.decisions_summary.get(ImportDecision.INSERT.value, 0),
        fill_image_count=plan.decisions_summary.get(ImportDecision.FILL_IMAGE.value, 0),
        skip_count=plan.decisions_summary.get(ImportDecision.SKIP.value, 0),
        conflict_count=plan.decisions_summary.get(ImportDecision.CONFLICT.value, 0),
        review_count=plan.decisions_summary.get(ImportDecision.REVIEW.value, 0),
        database_writes=0,
        blocker_reason=plan.blocker_reason,
        plan=plan,
    )


def format_dry_run_report(result: DryRunResult) -> str:
    """
    Dry-run calistirma sonucunu terminal ve rapor formatinda sekillendirir.
    TOTAL_SOURCE, TOTAL_TARGET, kararlar ve DATABASE_WRITES = 0 acikca yer alir.
    """
    lines = [
        "=" * 60,
        "  TP-005C-1 -- Katalog Dry-Run Raporu",
        "=" * 60,
        f"STATUS           : {result.status}",
        f"TOTAL_SOURCE     : {result.total_source}",
        f"TOTAL_TARGET     : {result.total_target}",
        f"DATABASE_WRITES  : {result.database_writes}",
        "",
        "--- Karar Dagilimi ---",
        f"  INSERT     : {result.insert_count}",
        f"  FILL_IMAGE : {result.fill_image_count}",
        f"  SKIP       : {result.skip_count}",
        f"  CONFLICT   : {result.conflict_count}",
        f"  REVIEW     : {result.review_count}",
        "",
        "--- Guvenlik ve Izolasyon ---",
        "  - DATABASE_WRITES = 0 (Hicbir kayit eklenmedi, degistirilmedi veya silinmedi)",
        "  - Hedef urun verisi, gorsel, fiyat ve stok alanlari kesinlikle degistirilmedi",
        "  - Canli PostgreSQL / production baglantisi kurulmadi",
    ]
    if result.blocker_reason:
        lines.extend([
            "",
            "--- Acik Engel ---",
            f"  {result.blocker_reason}",
        ])
    lines.extend([
        "=" * 60,
        "  Rapor Sonu",
        "=" * 60,
    ])
    return "\n".join(lines) + "\n"


def execute_dry_run(
    source_dir: Path | None = None,
    target_snapshot_path: Path | None = None,
    manifest_path: Path | None = None,
) -> tuple[DryRunResult, str, int]:
    """
    Dosya tabanli dry-run yukleme ve yurutme yardimcisi.
    Dondurur: (DryRunResult, report_str, exit_code)
    """
    if source_dir is None:
        source_dir = find_default_data_dir()

    if not source_dir.exists():
        err_res = DryRunResult(
            status="ERROR",
            total_source=0,
            total_target=0,
            insert_count=0,
            fill_image_count=0,
            skip_count=0,
            conflict_count=0,
            review_count=0,
            database_writes=0,
            blocker_reason=f"Kaynak veri dizini bulunamadi: {source_dir}",
        )
        return err_res, format_dry_run_report(err_res), EXIT_ERROR

    # Kaynak kayitlari oku
    source_records = load_catalog_sources(source_dir)

    # Gorsel manifestini yukle
    if manifest_path is None:
        manifest_path = _TOOLS_DIR / "catalog_image_manifest.json"

    manifest_data = None
    if manifest_path.exists():
        with manifest_path.open(encoding="utf-8") as fh:
            manifest_data = json.load(fh)

    # Hedef snapshot'i yukle
    target_snapshot = None
    if target_snapshot_path is not None:
        if not target_snapshot_path.exists():
            err_res = DryRunResult(
                status="ERROR",
                total_source=len(source_records),
                total_target=0,
                insert_count=0,
                fill_image_count=0,
                skip_count=0,
                conflict_count=0,
                review_count=0,
                database_writes=0,
                blocker_reason=f"Hedef snapshot dosyasi bulunamadi: {target_snapshot_path}",
            )
            return err_res, format_dry_run_report(err_res), EXIT_ERROR
        with target_snapshot_path.open(encoding="utf-8") as fh:
            target_snapshot = json.load(fh)

    # Dry-run calistir
    result = run_catalog_dry_run(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=manifest_data,
    )

    report_str = format_dry_run_report(result)

    # Exit code belirle
    if result.status == "READY":
        exit_code = EXIT_READY
    elif result.status == "BLOCKED_NO_TARGET_CATALOG":
        exit_code = EXIT_BLOCKED_NO_TARGET
    else:
        exit_code = EXIT_ERROR

    return result, report_str, exit_code


# ---------------------------------------------------------------------------
# Ana Giris Noktasi (CLI)
# ---------------------------------------------------------------------------


def main() -> int:
    parser = argparse.ArgumentParser(
        description="TP-005C-1 v0.7.9 Katalog Dry-Run Runner",
    )
    parser.add_argument(
        "data_dir",
        nargs="?",
        default=None,
        help="v0.7.9 veri dizini (opsiyonel)",
    )
    parser.add_argument(
        "--source-dir",
        type=Path,
        default=None,
        help="v0.7.9 kaynak JSON klasoru",
    )
    parser.add_argument(
        "--target-snapshot",
        type=Path,
        default=None,
        help="Hedef veritabani snapshot JSON dosyasi",
    )
    parser.add_argument(
        "--manifest-path",
        type=Path,
        default=None,
        help="TP-004 gorsel manifest JSON yolu",
    )
    parser.add_argument(
        "--analysis",
        action="store_true",
        help="TP-003A3 metrik ve para birimi analiz modunu calistir",
    )

    args = parser.parse_args()

    # Kaynak dizini belirle
    resolved_source_dir = args.source_dir
    if resolved_source_dir is None and args.data_dir:
        resolved_source_dir = Path(args.data_dir)
    if resolved_source_dir is None:
        resolved_source_dir = find_default_data_dir()

    # TP-003A3 Analiz modu istenirse
    if args.analysis:
        if not resolved_source_dir.is_dir():
            print(f"HATA: Veri dizini bulunamadi: {resolved_source_dir}", file=sys.stderr)
            return EXIT_ERROR
        records = load_all_records(resolved_source_dir)
        if not records:
            print("HATA: Hicbir kayit yuklenemedi.", file=sys.stderr)
            return EXIT_ERROR
        result = analyze(records)
        print_report(result)
        return EXIT_READY

    # TP-005C-1 Dry-Run Runner yurutme
    res, report_text, exit_code = execute_dry_run(
        source_dir=resolved_source_dir,
        target_snapshot_path=args.target_snapshot,
        manifest_path=args.manifest_path,
    )

    print(report_text, end="")
    return exit_code


if __name__ == "__main__":
    sys.exit(main())
