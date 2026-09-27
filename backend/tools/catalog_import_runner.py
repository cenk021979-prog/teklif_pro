"""
TP-011B1 — Katalog İçe Aktarma Orkestrasyon Çalıştırıcısı (Runner)

Bu modül, daha önce doğrulanmış olan:
  1. catalog_import_plan (Karar Motoru)
  2. target_snapshot_adapter (Hedef Snapshot Adaptörü)
  3. catalog_import_writer (İdempotent Transaction Writer)
bileşenlerini orkestre eder.

Ana İlkeler:
  - Karar motorunu yeniden yazmaz veya kopyalamaz; orijinal motoru çağırır.
  - Orijinal planı aynen korur ve raporlar (INSERT, FILL_IMAGE, SKIP, REVIEW, CONFLICT).
  - Yalnızca onaylanmış eylemleri (APPROVED WRITE SET: INSERT, FILL_IMAGE) içeren
    filtrelenmiş bir planı mevcut writer'ın katı (strict=True) transaction güvenliği
    içinde uygular.
  - REVIEW ve CONFLICT kararlarını asla başka karara dönüştürmez; DB'ye yazmaz.
  - Varsayılan mod DRY-RUN'dır; --apply açıkça belirtilmedikçe hiçbir DB yazımı yapmaz.
  - Atomiktir: tek bir transaction içinde çalışır, hata olursa tam rollback yapar.
  - İdempotenttir: ikinci kez çalıştırıldığında mükerrer kayıt üretmez.
  - Mevcut ürünlerin adı, fiyatı, kategorisi vb. asla üzerine yazılmaz (immutability).
"""

from __future__ import annotations

import argparse
import json
import logging
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from sqlalchemy import Engine, create_engine
from sqlalchemy.orm import Session, sessionmaker

# tools ve backend dizinlerini sys.path'e ekle
_TOOLS_DIR = Path(__file__).resolve().parent
_BACKEND_DIR = _TOOLS_DIR.parent
if str(_BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(_BACKEND_DIR))
if str(_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(_TOOLS_DIR))

from catalog_import_plan import (  # noqa: E402
    ImportDecision,
    ImportPlan,
    PlanItem,
    evaluate_catalog_import_plan,
    find_default_data_dir,
    load_catalog_sources,
)
from catalog_import_writer import (  # noqa: E402
    ImportWriterResult,
    apply_catalog_import_plan,
)
from target_snapshot_adapter import export_target_snapshot  # noqa: E402

logger = logging.getLogger(__name__)

# Onaylanan yazılabilir karar tipleri
APPROVED_WRITE_DECISIONS = {
    ImportDecision.INSERT,
    ImportDecision.FILL_IMAGE,
}

# Güvenle atlanan karar tipleri (DB write yapmaz)
APPROVED_SKIP_DECISIONS = {
    ImportDecision.SKIP,
}

# DB'ye kesinlikle yazılmayan, inceleme gerektiren tipler
BLOCKED_DECISIONS = {
    ImportDecision.REVIEW,
    ImportDecision.CONFLICT,
}


@dataclass
class CatalogImportRunnerResult:
    """Runner çalışma sonucunu tam şeffaflıkla yapılandırılmış olarak raporlar."""

    mode: str  # "DRY_RUN" veya "APPLY"
    total_source_records: int
    full_plan_summary: dict[str, int]
    approved_to_write_count: int
    skipped_count: int
    not_written_count: int
    review_count: int
    conflict_count: int
    writer_result: ImportWriterResult | None = None
    target_products_before: int = 0
    target_products_after: int = 0
    details: list[str] = field(default_factory=list)

    def format_report(self) -> str:
        """Kullanıcı dostu ve protokole tam uyumlu metin raporu üretir."""
        lines = [
            "==================================================",
            f"KATALOG AKTARIM RAPORU — MOD: {self.mode}",
            "==================================================",
            f"TOPLAM KAYNAK KAYIT : {self.total_source_records}",
            "",
            "TAM PLAN ÖZETİ (ORİJİNAL KARARLAR):",
            f"  INSERT      : {self.full_plan_summary.get('INSERT', 0)}",
            f"  FILL_IMAGE  : {self.full_plan_summary.get('FILL_IMAGE', 0)}",
            f"  SKIP        : {self.full_plan_summary.get('SKIP', 0)}",
            f"  REVIEW      : {self.full_plan_summary.get('REVIEW', 0)}",
            f"  CONFLICT    : {self.full_plan_summary.get('CONFLICT', 0)}",
            "",
            "ONAYLANAN VE YAZILABİLİR KÜME (APPROVED WRITE SET):",
            f"  APPROVED_TO_WRITE : {self.approved_to_write_count} (INSERT + FILL_IMAGE)",
            f"  SKIPPED           : {self.skipped_count} (Mevcut, korunuyor)",
            f"  NOT_WRITTEN       : {self.not_written_count} (REVIEW: {self.review_count}, CONFLICT: {self.conflict_count})",
            "",
            "HEDEF VERİTABANI DURUMU:",
            f"  İşlem Öncesi Ürün Sayısı : {self.target_products_before}",
        ]

        if self.mode == "APPLY" and self.writer_result:
            lines.extend([
                f"  İşlem Sonrası Ürün Sayısı: {self.target_products_after}",
                "",
                "UYGULAMA SONUCU (TRANSACTION):",
                f"  Durum           : {self.writer_result.status}",
                f"  Eklenen (INSERT): {self.writer_result.inserted}",
                f"  Görsel Doldurulan: {self.writer_result.images_filled}",
                f"  Atlanan (SKIP)  : {self.writer_result.skipped}",
                f"  Yazım Adedi     : {self.writer_result.database_writes}",
                f"  Geri Alındı mı  : {self.writer_result.rolled_back}",
            ])
        else:
            lines.extend([
                "",
                "DRY-RUN GÜVENCESİ:",
                "  Veritabanına hiçbir yazım yapılmadı (DATABASE_WRITES = 0).",
                "  Değişiklikleri uygulamak için --apply bayrağı gereklidir.",
            ])

        if self.details:
            lines.append("")
            lines.append("AYRINTILAR:")
            for d in self.details:
                lines.append(f"  - {d}")

        lines.append("==================================================")
        return "\n".join(lines) + "\n"


def filter_approved_plan(full_plan: ImportPlan) -> ImportPlan:
    """
    Orijinal plandaki kararları bozmadan, yalnızca yazılması güvenli olan
    (INSERT, FILL_IMAGE, SKIP) öğelerden oluşan onaylı bir alt-plan üretir.
    
    REVIEW ve CONFLICT kararları bu plana DAHİL EDİLMEZ.
    Böylece mevcut writer'a strict=True güvencesiyle verilebilir.
    """
    approved_items: list[PlanItem] = []
    for item in full_plan.plan_items:
        if item.decision in (APPROVED_WRITE_DECISIONS | APPROVED_SKIP_DECISIONS):
            approved_items.append(item)

    decisions_summary: dict[str, int] = {d.value: 0 for d in ImportDecision}
    for item in approved_items:
        decisions_summary[item.decision.value] += 1

    return ImportPlan(
        status="APPROVED_ACTIONS_ONLY",
        total_source_records=len(approved_items),
        decisions_summary=decisions_summary,
        is_target_snapshot_provided=full_plan.is_target_snapshot_provided,
        target_status=full_plan.target_status,
        blocker_reason=None,
        plan_items=approved_items,
    )


def run_catalog_import(
    session: Session,
    source_records: list[dict[str, Any]],
    manifest_data: dict[str, Any] | None = None,
    apply: bool = False,
    apply_patches: bool = False,
) -> CatalogImportRunnerResult:
    """
    Katalog içe aktarım sürecini orkestre eder.
    
    Adımlar:
      1. Hedef snapshot'ı mevcut session'dan çıkart.
      2. evaluate_catalog_import_plan ile tam planı üret.
      3. Tam plan istatistiklerini hesapla (INSERT, FILL_IMAGE, SKIP, REVIEW, CONFLICT).
      4. Approved write set'i filtrele (yalnızca INSERT, FILL_IMAGE, SKIP).
      5. apply=False (varsayılan): Hiçbir DB yazımı yapma, dry-run raporu döndür.
      6. apply=True: Onaylı planı apply_catalog_import_plan(session, approved_plan, strict=True)
         ile tek atomik transaction içinde uygula.
      7. apply_patches=True: Onaylı katalog yamalarını (C3B split/unpriced + C8 fiyatları)
         idempotent olarak uygula.
      8. Sonuç ve doğrulamayı raporla.
    """
    mode = "APPLY" if apply else "DRY_RUN"

    # 1. Mevcut hedef snapshot'ı oku
    target_snapshot = export_target_snapshot(session)
    count_before = len(target_snapshot)

    # 2. Tam planı orijinal karar motoru ile üret
    full_plan = evaluate_catalog_import_plan(
        source_records=source_records,
        target_snapshot=target_snapshot,
        image_manifest_data=manifest_data,
    )

    # 3. İstatistikleri ayıkla
    insert_count = full_plan.decisions_summary.get("INSERT", 0)
    fill_image_count = full_plan.decisions_summary.get("FILL_IMAGE", 0)
    skip_count = full_plan.decisions_summary.get("SKIP", 0)
    review_count = full_plan.decisions_summary.get("REVIEW", 0)
    conflict_count = full_plan.decisions_summary.get("CONFLICT", 0)

    approved_to_write_count = insert_count + fill_image_count
    not_written_count = review_count + conflict_count

    writer_result: ImportWriterResult | None = None
    count_after = count_before
    details: list[str] = []

    # 4. Uygulama veya Dry-Run
    if apply:
        # Onaylı alt-planı filtrele
        approved_plan = filter_approved_plan(full_plan)

        # Mevcut writer'ı strict=True güvencesiyle çalıştır
        writer_result = apply_catalog_import_plan(
            session=session,
            plan=approved_plan,
            strict=True,
        )

        if apply_patches:
            # TP-013B.3C12: Onaylı katalog yamalarını (C3B split/unpriced + C8 fiyatları) idempotent olarak uygula
            from app.services.catalog_patch_service import apply_catalog_patch
            patch_result = apply_catalog_patch(session)

            if patch_result.status == "SUCCESS":
                details.append(
                    f"Katalog yaması uygulandı ({patch_result.patch_id}): {patch_result.splits_applied} split, "
                    f"{patch_result.inserts_applied} ekleme, {patch_result.updates_applied} güncelleme."
                )
            elif patch_result.status == "NO_OP":
                details.append(f"Katalog yaması zaten güncel ({patch_result.patch_id}, idempotent no-op).")

        # Post-write doğrulama
        target_snapshot_after = export_target_snapshot(session)
        count_after = len(target_snapshot_after)

        if writer_result.status == "SUCCESS":
            details.append(
                f"Başarıyla uygulandı: {writer_result.inserted} ürün eklendi, "
                f"{writer_result.images_filled} görsel dolduruldu."
            )
        elif writer_result.status == "NO_OP":
            details.append("Veritabanına yazılacak yeni onaylı eylem bulunamadı (idempotent no-op).")
        else:
            details.append(f"Writer durumu: {writer_result.status}")

        if not_written_count > 0:
            details.append(
                f"{not_written_count} kayıt yazılmadı (REVIEW: {review_count}, CONFLICT: {conflict_count}) "
                "ve raporda korundu."
            )
    else:
        details.append("Dry-run modunda çalıştırıldı; veritabanına hiçbir kayıt yazılmadı.")
        if not_written_count > 0:
            details.append(
                f"Apply modunda da {not_written_count} kayıt (REVIEW: {review_count}, "
                f"CONFLICT: {conflict_count}) yazılmayacak ve raporda kalacaktır."
            )

    return CatalogImportRunnerResult(
        mode=mode,
        total_source_records=len(source_records),
        full_plan_summary=full_plan.decisions_summary,
        approved_to_write_count=approved_to_write_count,
        skipped_count=skip_count,
        not_written_count=not_written_count,
        review_count=review_count,
        conflict_count=conflict_count,
        writer_result=writer_result,
        target_products_before=count_before,
        target_products_after=count_after,
        details=details,
    )


def create_sqlite_session(db_path: Path | str) -> tuple[Engine, Session]:
    """
    Yerel SQLite veritabanı için bağlantı ve session üretir.
    Güvenlik: Production URL veya harici bağlantılara izin vermez.
    """
    path_str = str(db_path).replace("\\", "/")
    engine = create_engine(
        f"sqlite:///{path_str}",
        connect_args={"check_same_thread": False},
    )
    session_factory = sessionmaker(bind=engine, expire_on_commit=False)
    return engine, session_factory()


def main() -> int:
    parser = argparse.ArgumentParser(
        description="TP-011B1 Katalog İçe Aktarma Orkestrasyon Runner"
    )
    parser.add_argument(
        "--source-dir",
        type=Path,
        default=None,
        help="Kaynak katalog JSON klasörü (varsayılan: GudeTeklif_v0_7_9_paket/data)",
    )
    parser.add_argument(
        "--manifest-path",
        type=Path,
        default=None,
        help="catalog_image_manifest.json dosya yolu",
    )
    parser.add_argument(
        "--db-path",
        type=Path,
        default=None,
        help="Hedef SQLite dosya yolu (örn: backend/dev_teklif_pro.db)",
    )
    parser.add_argument(
        "--apply",
        action="store_true",
        default=False,
        help="Onaylanan kayıtları veritabanına yaz (varsayılan: False, dry-run)",
    )
    parser.add_argument(
        "--apply-patches",
        action="store_true",
        default=True,
        help="İçe aktarım sonrası onaylı katalog yamalarını uygula (varsayılan: True)",
    )
    parser.add_argument(
        "--no-patches",
        action="store_false",
        dest="apply_patches",
        help="Katalog yamalarını uygulama",
    )

    args = parser.parse_args()

    # 1. Kaynak dizini çözümle
    source_dir = args.source_dir or find_default_data_dir()
    if not source_dir.exists():
        print(f"HATA: Kaynak katalog dizini bulunamadı: {source_dir}", file=sys.stderr)
        return 1

    source_records = load_catalog_sources(source_dir)
    if not source_records:
        print(f"HATA: Hiçbir kaynak kayıt yüklenemedi: {source_dir}", file=sys.stderr)
        return 1

    # 2. Manifest çözümle
    manifest_path = args.manifest_path or (_TOOLS_DIR / "catalog_image_manifest.json")
    manifest_data = None
    if manifest_path.exists():
        try:
            manifest_data = json.loads(manifest_path.read_text(encoding="utf-8"))
        except Exception as exc:
            print(f"UYARI: Manifest okunamadı: {exc}", file=sys.stderr)

    # 3. Veritabanı oturumu
    if args.db_path:
        db_path = Path(args.db_path)
        engine, session = create_sqlite_session(db_path)
    else:
        # DB belirtilmemişse bellek-içi boş session ile dry-run
        from target_snapshot_adapter import create_in_memory_engine, init_product_table
        engine = create_in_memory_engine()
        init_product_table(engine)
        session_factory = sessionmaker(bind=engine, expire_on_commit=False)
        session = session_factory()

    try:
        result = run_catalog_import(
            session=session,
            source_records=source_records,
            manifest_data=manifest_data,
            apply=args.apply,
            apply_patches=(args.apply and args.apply_patches),
        )
        print(result.format_report())
        return 0
    finally:
        session.close()
        engine.dispose()


if __name__ == "__main__":
    sys.exit(main())
