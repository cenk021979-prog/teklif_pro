"""
TP-005A — İdempotent Katalog İçe Aktarma Karar Motoru

Kaynak katalog kayıtları ile hedef katalog snapshot'ını karşılaştırarak
her kayıt için deterministik ve salt-okunur olarak şu 5 karardan birini üretir:
- INSERT     : Hedefte bulunmayan, eşleşmesi açık yeni ürün.
- FILL_IMAGE : Ürün hedefte var, görseli boş ve kaynakta bu ürün için TP-004
               manifestinde doğrulanmış tekil MATCHED görsel var.
- SKIP       : Ürün hedefte mevcut; mevcut veriler korunur, değişiklik yapılmaz.
- CONFLICT   : Birden fazla hedef eşleşmesi, çoklu görsel adayı (MULTI_MATCH) veya belirsizlik.
- REVIEW     : Liste fiyatı null/sıfır veya zorunlu alan eksik; insan incelemesi gerekir.

İş Kuralları:
- Hedef ürün verisi (fiyat, iskonto, ad, kategori, stok vb.) kesinlikle değiştirilmez (immutability).
- Hedef katalog yoksa (None) boş kabul edilmez, farazi INSERT üretilmez; açıkça
  STATUS = BLOCKED_NO_TARGET_CATALOG olarak raporlanır.
- FILL_IMAGE ancak hedef ürün kesin olarak tekse, hedef görseli gerçekten boşsa ve
  kaynak görsel TP-004 manifestine göre BU ÜRÜN İÇİN TEK VE DOĞRULANMIŞ MATCHED eşleşmeyse
  önerilebilir. Kaynak kayıtta yalnızca "image" alanının dolu olması FILL_IMAGE için yeterli değildir.
- Deterministiktir: aynı girdi daima aynı sıralı çıktıları üretir.
- Kaynak dosyalara veya veritabanına kesinlikle yazma yapmaz.
"""

from __future__ import annotations

import argparse
import enum
import hashlib
import json
import re
import sys
from collections import Counter, defaultdict
from dataclasses import asdict, dataclass
from decimal import Decimal, InvalidOperation
from pathlib import Path
from typing import Any

# ---------------------------------------------------------------------------
# Karar Tipleri
# ---------------------------------------------------------------------------


class ImportDecision(str, enum.Enum):
    INSERT = "INSERT"
    FILL_IMAGE = "FILL_IMAGE"
    SKIP = "SKIP"
    CONFLICT = "CONFLICT"
    REVIEW = "REVIEW"


# ---------------------------------------------------------------------------
# Türkçe ve Metin Normalizasyonu
# ---------------------------------------------------------------------------

_TR_MAP = {
    "İ": "i",
    "I": "ı",
    "Ş": "ş",
    "Ğ": "ğ",
    "Ü": "ü",
    "Ö": "ö",
    "Ç": "ç",
}

_PUNCT = re.compile(r"[\s\-_/\\()\[\]{}.,'\"]+")


def tr_lower(text: str | None) -> str:
    """Türkçe karakterleri güvenli ve deterministik biçimde küçük harfe dönüştürür."""
    if not text:
        return ""
    res = str(text).strip()
    for upper, lower in _TR_MAP.items():
        res = res.replace(upper, lower)
    return res.lower()


def normalize_text(text: str | None) -> str:
    """Metni Türkçe küçük harfe çevirir, noktalama ve boşlukları tek tire yapar."""
    if not text:
        return ""
    return _PUNCT.sub("-", tr_lower(text)).strip("-")


def make_match_key(brand: str | None, name: str | None) -> str:
    """
    Deterministik eşleştirme anahtarı: normalize brand|name + sha256 özet.
    """
    b = normalize_text(brand)
    n = normalize_text(name)
    raw = f"{b}|{n}"
    digest = hashlib.sha256(raw.encode("utf-8")).hexdigest()[:12]
    return f"{raw}|{digest}"


def make_legacy_key(source: str, brand: str | None, name: str | None) -> str:
    """
    Veritabanı legacy_key adayı: kaynak + normalize brand|name + sha256 özet.
    """
    b = normalize_text(brand)
    n = normalize_text(name)
    raw = f"{source}|{b}|{n}"
    digest = hashlib.sha256(raw.encode("utf-8")).hexdigest()[:12]
    prefix = raw[:48]
    return f"{prefix}|{digest}"


# ---------------------------------------------------------------------------
# TP-004 Görsel Manifest Dizini
# ---------------------------------------------------------------------------


class ImageManifestIndex:
    """
    TP-004 manifest verisini indeksler ve ürün bazlı görsel doğrulama sorgularına yanıt verir.
    """

    def __init__(self, manifest_data: dict[str, Any] | None = None) -> None:
        self.verified_images: set[str] = set()
        self.product_verified: dict[str, str] = {}  # match_key -> norm_image
        self.product_multi_matches: set[str] = set()  # match_key
        self.multi_match_images: set[str] = set()
        self.missing_files: set[str] = set()
        self.shared_files: set[str] = set()
        self.is_loaded: bool = manifest_data is not None

        if manifest_data:
            # Matched listesi - ürün bazında indeksle
            for m in manifest_data.get("matched", []):
                img = self._norm_path(m.get("image") or m.get("requested_image"))
                if img:
                    self.verified_images.add(img)
                b = m.get("brand")
                n = m.get("name")
                if b and n:
                    m_key = make_match_key(b, n)
                    # Eğer aynı ürün daha önce farklı bir görselle eklenmişse çakışmadır
                    if m_key in self.product_verified and self.product_verified[m_key] != img:
                        self.product_multi_matches.add(m_key)
                    else:
                        self.product_verified[m_key] = img

            # Multi match listesi
            for mm in manifest_data.get("multi_matches", []):
                img = self._norm_path(mm.get("image") or mm.get("requested_image"))
                if img:
                    self.multi_match_images.add(img)
                b = mm.get("brand")
                n = mm.get("name")
                if b and n:
                    m_key = make_match_key(b, n)
                    self.product_multi_matches.add(m_key)

            # Missing files listesi
            for mf in manifest_data.get("missing_files", []):
                img = self._norm_path(mf.get("image") or mf.get("requested_image"))
                if img:
                    self.missing_files.add(img)

            # Shared files listesi
            shared_dict = manifest_data.get("shared_files", {})
            if isinstance(shared_dict, dict):
                for path in shared_dict.keys():
                    norm_path = self._norm_path(path)
                    if norm_path:
                        self.shared_files.add(norm_path)

    @staticmethod
    def _norm_path(path: str | None) -> str:
        if not path:
            return ""
        return str(path).replace("\\", "/").strip().lower()

    def verify_product_image(
        self, brand: str | None, name: str | None, image_path: str | None
    ) -> tuple[bool, str]:
        """
        Ürün ve görsel için manifest doğrulaması yapar.
        Dönüş: (is_verified: bool, reason: str)
        """
        if not image_path:
            return False, "Görsel referansı boş"
        norm = self._norm_path(image_path)
        if not norm:
            return False, "Görsel yolu geçersiz"

        # Manifest yüklenmemişse doğrulanamaz
        if not self.is_loaded:
            return False, "Manifest verisi bulunamadı / doğrulanmadı"

        m_key = make_match_key(brand, name)

        # Multi-match kontrolü
        if norm in self.multi_match_images or m_key in self.product_multi_matches:
            return False, "MULTI_MATCH"

        if norm in self.missing_files:
            return False, "MISSING_FILE"

        # Bu ürün için manifestte kayıtlı tekil doğrulanmış görsel mi?
        if m_key in self.product_verified:
            expected_img = self.product_verified[m_key]
            if norm == expected_img and norm in self.verified_images:
                return True, "MATCHED"
            else:
                return False, f"Kaynak görsel ({norm}) manifestteki kayıtla ({expected_img}) uyuşmuyor"

        return False, "Manifestte bu ürün için doğrulanmış MATCHED kaydı bulunamadı"

    def is_multi_match(self, brand: str | None, name: str | None, image_path: str | None) -> bool:
        """Görselin veya ürünün çoklu aday eşleşme çakışmasına sahip olup olmadığını bildirir."""
        if not image_path:
            return False
        norm = self._norm_path(image_path)
        if norm in self.multi_match_images:
            return True
        m_key = make_match_key(brand, name)
        return m_key in self.product_multi_matches


# ---------------------------------------------------------------------------
# Veri Modelleri
# ---------------------------------------------------------------------------


@dataclass
class PlanItem:
    decision: ImportDecision
    source_record: dict[str, Any]
    reason: str
    target_match_id: Any | None = None
    target_match_sku: str | None = None
    image_to_fill: str | None = None
    conflict_details: list[str] | None = None

    def to_dict(self) -> dict[str, Any]:
        return {
            "decision": self.decision.value,
            "brand": self.source_record.get("brand"),
            "name": self.source_record.get("name"),
            "source": self.source_record.get("_source"),
            "reason": self.reason,
            "target_match_id": self.target_match_id,
            "target_match_sku": self.target_match_sku,
            "image_to_fill": self.image_to_fill,
            "conflict_details": self.conflict_details,
        }


@dataclass
class ImportPlan:
    status: str
    total_source_records: int
    decisions_summary: dict[str, int]
    is_target_snapshot_provided: bool
    target_status: str
    blocker_reason: str | None
    plan_items: list[PlanItem]

    def to_dict(self) -> dict[str, Any]:
        return {
            "status": self.status,
            "summary": {
                "status": self.status,
                "total_source_records": self.total_source_records,
                "decisions_summary": self.decisions_summary,
                "is_target_snapshot_provided": self.is_target_snapshot_provided,
                "target_status": self.target_status,
                "blocker_reason": self.blocker_reason,
            },
            "items": [item.to_dict() for item in self.plan_items],
        }


# ---------------------------------------------------------------------------
# Karar Motoru Fonksiyonu
# ---------------------------------------------------------------------------


def evaluate_catalog_import_plan(
    source_records: list[dict[str, Any]],
    target_snapshot: list[dict[str, Any]] | None = None,
    image_manifest_data: dict[str, Any] | None = None,
) -> ImportPlan:
    """
    Kaynak kayıtları ve hedef snapshot'ı karşılaştırarak deterministik plan üretir.
    Hedef snapshot None ise hedef boş sayılmaz; STATUS = BLOCKED_NO_TARGET_CATALOG döner.
    """
    manifest_index = ImageManifestIndex(image_manifest_data)
    total_records = len(source_records)
    plan_items: list[PlanItem] = []
    summary_counts: dict[str, int] = {d.value: 0 for d in ImportDecision}

    # Hedef snapshot verilmemişse (None), STATUS = BLOCKED_NO_TARGET_CATALOG
    if target_snapshot is None:
        blocker = (
            "HEDEF KATALOG BULUNAMADI — Hedef katalog snapshot'ı temin edilmeden "
            "700 ürün farazi olarak INSERT kabul edilemez. Canlı veritabanı veya API "
            "bağlantısı yapılmayacaktır. Karar motoru sözleşme ve fikstür seviyesinde "
            "doğrulanmış olarak hazır beklemektedir."
        )

        seen_keys: set[str] = set()
        for rec in source_records:
            brand = rec.get("brand")
            name = rec.get("name")
            list_price = rec.get("list_price")

            # Zorunlu alan kontrolü
            if not brand or not str(brand).strip() or not name or not str(name).strip():
                item = PlanItem(
                    decision=ImportDecision.REVIEW,
                    source_record=rec,
                    reason="Eksik zorunlu alan: marka veya ürün adı boş",
                )
                plan_items.append(item)
                summary_counts[ImportDecision.REVIEW.value] += 1
                continue

            # Fiyat kontrolü
            price_invalid = False
            if list_price is None:
                price_invalid = True
            else:
                try:
                    p_dec = Decimal(str(list_price))
                    if p_dec <= Decimal("0"):
                        price_invalid = True
                except (InvalidOperation, ValueError, TypeError):
                    price_invalid = True

            if price_invalid:
                item = PlanItem(
                    decision=ImportDecision.REVIEW,
                    source_record=rec,
                    reason=f"Geçersiz veya sıfır/null liste fiyatı: {list_price}",
                )
                plan_items.append(item)
                summary_counts[ImportDecision.REVIEW.value] += 1
                continue

            # Kaynak içi mükerrer kontrolü
            m_key = make_match_key(brand, name)
            if m_key in seen_keys:
                item = PlanItem(
                    decision=ImportDecision.SKIP,
                    source_record=rec,
                    reason=f"Kaynak katalog içinde mükerrer kayıt ({m_key})",
                )
                plan_items.append(item)
                summary_counts[ImportDecision.SKIP.value] += 1
                continue
            seen_keys.add(m_key)

            # Hedef katalog olmadığı için karar verilemeyen geçerli kaynak kayıtları
            item = PlanItem(
                decision=ImportDecision.REVIEW,
                source_record=rec,
                reason="BLOCKED_NO_TARGET_CATALOG: Hedef katalog bulunamadığı için karar verilemiyor (hedef boş varsayılamaz)",
            )
            plan_items.append(item)
            summary_counts[ImportDecision.REVIEW.value] += 1

        return ImportPlan(
            status="BLOCKED_NO_TARGET_CATALOG",
            total_source_records=total_records,
            decisions_summary=summary_counts,
            is_target_snapshot_provided=False,
            target_status="BLOCKED_NO_TARGET_CATALOG",
            blocker_reason=blocker,
            plan_items=plan_items,
        )

    # Hedef snapshot sağlandıysa (boş liste dahil) indeksleme yap
    target_by_sku: dict[str, list[dict[str, Any]]] = defaultdict(list)
    target_by_legacy_key: dict[str, list[dict[str, Any]]] = defaultdict(list)
    target_by_match_key: dict[str, list[dict[str, Any]]] = defaultdict(list)
    target_by_barcode: dict[str, list[dict[str, Any]]] = defaultdict(list)

    for prod in target_snapshot:
        sku = prod.get("sku")
        if sku:
            target_by_sku[str(sku).strip().lower()].append(prod)

        leg_key = prod.get("legacy_key")
        if leg_key:
            target_by_legacy_key[str(leg_key).strip()].append(prod)

        barcode = prod.get("barcode")
        if barcode:
            target_by_barcode[str(barcode).strip().lower()].append(prod)

        t_brand = prod.get("brand")
        t_name = prod.get("name")
        if t_brand and t_name:
            t_m_key = make_match_key(t_brand, t_name)
            target_by_match_key[t_m_key].append(prod)

    seen_source_keys: set[str] = set()

    for rec in source_records:
        brand = rec.get("brand")
        name = rec.get("name")
        list_price = rec.get("list_price")
        source_tag = rec.get("_source", "unknown")
        img_field = rec.get("image") or rec.get("source_image_path")

        # 1. Zorunlu alan kontrolü
        if not brand or not str(brand).strip() or not name or not str(name).strip():
            item = PlanItem(
                decision=ImportDecision.REVIEW,
                source_record=rec,
                reason="Eksik zorunlu alan: marka veya ürün adı boş",
            )
            plan_items.append(item)
            summary_counts[ImportDecision.REVIEW.value] += 1
            continue

        # 2. Liste fiyatı kontrolü (null, <= 0 veya dönüştürülemez)
        price_invalid = False
        if list_price is None:
            price_invalid = True
        else:
            try:
                p_dec = Decimal(str(list_price))
                if p_dec <= Decimal("0"):
                    price_invalid = True
            except (InvalidOperation, ValueError, TypeError):
                price_invalid = True

        if price_invalid:
            item = PlanItem(
                decision=ImportDecision.REVIEW,
                source_record=rec,
                reason=f"Geçersiz veya sıfır/null liste fiyatı: {list_price}",
            )
            plan_items.append(item)
            summary_counts[ImportDecision.REVIEW.value] += 1
            continue

        # 3. Kaynak içi mükerrer kontrolü
        s_match_key = make_match_key(brand, name)
        if s_match_key in seen_source_keys:
            item = PlanItem(
                decision=ImportDecision.SKIP,
                source_record=rec,
                reason=f"Kaynak katalog içinde mükerrer kayıt ({s_match_key})",
            )
            plan_items.append(item)
            summary_counts[ImportDecision.SKIP.value] += 1
            continue
        seen_source_keys.add(s_match_key)

        # 4. Görsel çelişkisi (multi-match) kontrolü
        if manifest_index.is_multi_match(brand, name, img_field):
            item = PlanItem(
                decision=ImportDecision.CONFLICT,
                source_record=rec,
                reason=f"Kaynak görselinde çoklu aday eşleşme çakışması (MULTI_MATCH): {img_field}",
            )
            plan_items.append(item)
            summary_counts[ImportDecision.CONFLICT.value] += 1
            continue

        # 5. Hedef katalog eşleşmesi arama
        matched_targets: list[dict[str, Any]] = []
        seen_target_ids: set[Any] = set()

        def _add_match(candidate: dict[str, Any]) -> None:
            c_id = candidate.get("id") or id(candidate)
            if c_id not in seen_target_ids:
                seen_target_ids.add(c_id)
                matched_targets.append(candidate)

        # Eşleştirme stratejileri:
        # a) SKU eşleşmesi
        s_sku = rec.get("sku")
        if s_sku and str(s_sku).strip().lower() in target_by_sku:
            for t in target_by_sku[str(s_sku).strip().lower()]:
                _add_match(t)

        # b) Legacy key eşleşmesi
        s_leg_key = make_legacy_key(source_tag, brand, name)
        if s_leg_key in target_by_legacy_key:
            for t in target_by_legacy_key[s_leg_key]:
                _add_match(t)

        # c) Normalize brand + name eşleşmesi
        if s_match_key in target_by_match_key:
            for t in target_by_match_key[s_match_key]:
                _add_match(t)

        # d) Barkod eşleşmesi
        s_barcode = rec.get("barcode")
        if s_barcode and str(s_barcode).strip().lower() in target_by_barcode:
            for t in target_by_barcode[str(s_barcode).strip().lower()]:
                _add_match(t)

        # Eşleşme kararları:
        # ÇOKLU EŞLEŞME -> CONFLICT
        if len(matched_targets) > 1:
            details = [
                f"ID: {t.get('id')}, SKU: {t.get('sku')}, Name: {t.get('name')}"
                for t in matched_targets
            ]
            item = PlanItem(
                decision=ImportDecision.CONFLICT,
                source_record=rec,
                reason=f"Hedef katalogda birden fazla eşleşme bulundu ({len(matched_targets)} adet)",
                conflict_details=details,
            )
            plan_items.append(item)
            summary_counts[ImportDecision.CONFLICT.value] += 1
            continue

        # TEK EŞLEŞME
        if len(matched_targets) == 1:
            target_prod = matched_targets[0]
            t_id = target_prod.get("id")
            t_sku = target_prod.get("sku")

            # Hedef görsel kontrolü
            t_image = (
                target_prod.get("image_url")
                or target_prod.get("image")
                or target_prod.get("source_image_path")
            )
            has_target_image = bool(t_image and str(t_image).strip())

            if has_target_image:
                # Hedefte zaten görsel var; mevcut veriler korunur
                item = PlanItem(
                    decision=ImportDecision.SKIP,
                    source_record=rec,
                    reason="Ürün hedefte mevcut ve görseli dolu; hedef verisi ve görseli kesinlikle korunur",
                    target_match_id=t_id,
                    target_match_sku=t_sku,
                )
                plan_items.append(item)
                summary_counts[ImportDecision.SKIP.value] += 1
                continue
            else:
                # Hedefte görsel boş. Kaynak görsel TP-004 manifestinde bu ürün için doğrulanmış mı?
                is_verified, v_reason = manifest_index.verify_product_image(brand, name, img_field)
                if v_reason == "MULTI_MATCH":
                    item = PlanItem(
                        decision=ImportDecision.CONFLICT,
                        source_record=rec,
                        reason=f"Ürün hedefte var ve görseli boş, ancak kaynak görseli çoklu aday çakışması içeriyor (MULTI_MATCH): {img_field}",
                        target_match_id=t_id,
                        target_match_sku=t_sku,
                    )
                    plan_items.append(item)
                    summary_counts[ImportDecision.CONFLICT.value] += 1
                    continue
                elif is_verified:
                    item = PlanItem(
                        decision=ImportDecision.FILL_IMAGE,
                        source_record=rec,
                        reason="Ürün hedefte tek olarak mevcut, görseli boş; kaynakta TP-004 manifestine göre bu ürün için tek ve doğrulanmış MATCHED görsel aktarılacak",
                        target_match_id=t_id,
                        target_match_sku=t_sku,
                        image_to_fill=img_field,
                    )
                    plan_items.append(item)
                    summary_counts[ImportDecision.FILL_IMAGE.value] += 1
                    continue
                else:
                    # Kaynakta yalnızca image alanının dolu olması yeterli değildir! Manifest doğrulaması yoksa SKIP
                    item = PlanItem(
                        decision=ImportDecision.SKIP,
                        source_record=rec,
                        reason=f"Ürün hedefte mevcut ve görseli boş; ancak kaynak görseli TP-004 manifestinde bu ürün için doğrulanmış tekil MATCHED olmadığından görsel doldurulmadı ({v_reason})",
                        target_match_id=t_id,
                        target_match_sku=t_sku,
                    )
                    plan_items.append(item)
                    summary_counts[ImportDecision.SKIP.value] += 1
                    continue

        # EŞLEŞME YOK -> INSERT
        item = PlanItem(
            decision=ImportDecision.INSERT,
            source_record=rec,
            reason="Hedef katalogda bulunmayan yeni ürün",
        )
        plan_items.append(item)
        summary_counts[ImportDecision.INSERT.value] += 1

    return ImportPlan(
        status="READY",
        total_source_records=total_records,
        decisions_summary=summary_counts,
        is_target_snapshot_provided=True,
        target_status="READY",
        blocker_reason=None,
        plan_items=plan_items,
    )


# ---------------------------------------------------------------------------
# Kaynak Yükleme ve Raporlama
# ---------------------------------------------------------------------------

CATALOG_SOURCES: list[tuple[str, str]] = [
    ("seed_products.json", "seed"),
    ("v072_catalog_additions.json", "v072"),
    ("v073_catalog_additions.json", "v073"),
    ("v075_catalog_additions.json", "v075"),
]


def load_catalog_sources(data_dir: Path) -> list[dict[str, Any]]:
    """Dört kaynak dosyayı salt-okunur olarak yükler."""
    records: list[dict[str, Any]] = []
    for fname, tag in CATALOG_SOURCES:
        fpath = data_dir / fname
        if not fpath.exists():
            continue
        with fpath.open(encoding="utf-8") as fh:
            data = json.load(fh)
        if isinstance(data, list):
            for item in data:
                item_copy = dict(item)
                item_copy["_source"] = tag
                records.append(item_copy)
    return records


def format_text_report(plan: ImportPlan) -> str:
    """Import planı için deterministik ve insan tarafından okunabilir metin raporu üretir."""
    lines: list[str] = [
        "=" * 60,
        "  TP-005A — Idempotent Katalog Ice Aktarma Karar Raporu",
        "=" * 60,
        f"STATUS                         : {plan.status}",
        f"Toplam Kaynak Urun Sayisi       : {plan.total_source_records}",
        f"Hedef Snapshot Saglandi mi     : {'EVET' if plan.is_target_snapshot_provided else 'HAYIR'}",
        f"Hedef Durumu                   : {plan.target_status}",
    ]
    if plan.blocker_reason:
        lines.append(f"ACIK ENGEL (BLOCKER)           : {plan.blocker_reason}")

    lines.extend(
        [
            "",
            "--- Karar Dagilimlari ---",
            f"  INSERT     (Hedefte yok, yeni urun)      : {plan.decisions_summary.get('INSERT', 0)}",
            f"  FILL_IMAGE (Hedefte var, gorseli doldur) : {plan.decisions_summary.get('FILL_IMAGE', 0)}",
            f"  SKIP       (Hedefte mevcut / mukerrer)   : {plan.decisions_summary.get('SKIP', 0)}",
            f"  CONFLICT   (Coklu eslesme / gorsel cakis) : {plan.decisions_summary.get('CONFLICT', 0)}",
            f"  REVIEW     (Fiyat yok / sifir / eksik alan): {plan.decisions_summary.get('REVIEW', 0)}",
            "",
            "--- Onemli Is Kurallari ---",
            "  1. Hedef urun verisi (fiyat, iskonto, ad, kategori vb.) KESINLIKLE degistirilmez.",
            "  2. Hedef katalog yoksa (None) hedef bos kabul edilmez, farazi INSERT uretilmez.",
            "  3. FILL_IMAGE ancak hedef tek, hedef gorseli bos ve kaynak gorsel TP-004",
            "     manifestine gore BU URUN ICIN TEK VE DOGRULANMIS MATCHED ise onerilir.",
            "  4. Kaynak kayitta salt image alaninin dolu olmasi FILL_IMAGE icin YETERSIZDIR.",
            "  5. Ayni girdi daima ayni sirali ciktiyi uretir (deterministik).",
            "=" * 60,
            "  Rapor Sonu",
            "=" * 60,
        ]
    )
    return "\n".join(lines) + "\n"


def find_default_data_dir() -> Path:
    """Varsayılan GudeTeklif_v0_7_9_paket/data yolunu ebeveyn dizinlerde arar."""
    for p in Path(__file__).resolve().parents:
        cand = p / "GudeTeklif_v0_7_9_paket" / "data"
        if cand.exists():
            return cand
    cand_local = Path(r"E:\teklif_pro\GudeTeklif_v0_7_9_paket\data")
    if cand_local.exists():
        return cand_local
    # Fallback
    return Path(r"G:\Drive'ım\antigv\teklif pro\GudeTeklif_v0_7_9_paket\data")


def main() -> int:
    parser = argparse.ArgumentParser(description="TP-005A Katalog İçe Aktarma Karar Motoru")
    parser.add_argument(
        "--source-dir",
        type=Path,
        default=find_default_data_dir(),
        help="v0.7.9 kaynak JSON klasörü",
    )
    parser.add_argument(
        "--manifest-path",
        type=Path,
        default=Path(__file__).resolve().parent / "catalog_image_manifest.json",
        help="TP-004 görsel manifest JSON yolu",
    )
    parser.add_argument(
        "--target-snapshot",
        type=Path,
        default=None,
        help="Hedef veritabanı snapshot JSON dosyası (opsiyonel)",
    )
    parser.add_argument(
        "--output-json",
        type=Path,
        default=Path(__file__).resolve().parent / "catalog_import_plan.json",
        help="Çıktı JSON plan dosyası",
    )
    parser.add_argument(
        "--output-report",
        type=Path,
        default=Path(__file__).resolve().parent / "catalog_import_plan_report.txt",
        help="Çıktı metin rapor dosyası",
    )

    args = parser.parse_args()

    # 1. Kaynak kayıtları yükle
    if not args.source_dir.exists():
        print(f"HATA: Kaynak klasör bulunamadı: {args.source_dir}", file=sys.stderr)
        return 1

    records = load_catalog_sources(args.source_dir)
    print(f"Kaynak kayıtlar yüklendi: {len(records)} adet")

    # 2. Manifest yükle
    manifest_data = None
    if args.manifest_path.exists():
        with args.manifest_path.open(encoding="utf-8") as fh:
            manifest_data = json.load(fh)
        print(f"Görsel manifesti yüklendi: {args.manifest_path.name}")
    else:
        print(f"UYARI: Görsel manifesti bulunamadı: {args.manifest_path}", file=sys.stderr)

    # 3. Hedef snapshot yükle
    target_snapshot = None
    if args.target_snapshot and args.target_snapshot.exists():
        with args.target_snapshot.open(encoding="utf-8") as fh:
            target_snapshot = json.load(fh)
        print(f"Hedef snapshot yüklendi: {len(target_snapshot)} ürün")
    else:
        print("BİLGİ: Hedef snapshot verilmedi; STATUS = BLOCKED_NO_TARGET_CATALOG modunda çalışacak.")

    # 4. Plan oluştur
    plan = evaluate_catalog_import_plan(
        source_records=records,
        target_snapshot=target_snapshot,
        image_manifest_data=manifest_data,
    )

    # 5. Çıktıları yaz
    report_text = format_text_report(plan)
    with args.output_report.open("w", encoding="utf-8") as fh:
        fh.write(report_text)
    print(f"Metin raporu yazıldı: {args.output_report}")

    with args.output_json.open("w", encoding="utf-8") as fh:
        json.dump(plan.to_dict(), fh, ensure_ascii=False, indent=2)
    print(f"JSON planı yazıldı: {args.output_json}")

    print("\n--- ÖZET ---")
    print(f"STATUS: {plan.status}")
    print(f"Hedef Durumu: {plan.target_status}")
    for k, v in plan.decisions_summary.items():
        print(f"  {k}: {v}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
