"""Read-only v0.7.9 quick quote planning against the live product catalog.

Unknown catalog specifications are never invented. Disk and switch quantities
use the requested capacity; candidates must satisfy that same capacity plan.
"""
from __future__ import annotations

import re
import unicodedata
from dataclasses import dataclass

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.product import Product
from app.schemas.product import ProductResponse
from app.schemas.quick_quote import (
    QuickQuoteLine, QuickQuotePreview, QuickQuoteRequest, QuickQuoteSummary,
    QuickQuoteTemplateResponse,
)
from app.services.hikvision_normalizer import (
    FAMILY_UNKNOWN, normalize_hikvision,
)
from tools.quick_quote_calculator import (
    QUICK_QUOTE_TEMPLATES, DiskSelectionResult, RecorderCandidate, TemplateId,
    calculate_analog_camera_power_supply_amperage, calculate_consumables,
    calculate_effective_recording_days, calculate_intercom_endpoints,
    calculate_network_traffic_mbps, calculate_poe_switch_count,
    calculate_recommended_disk, calculate_required_storage_tb,
    evaluate_recorder_eligibility, get_all_template_definitions,
    get_recording_profile_bitrate_mbps, recommend_switch_speed,
)


def list_templates() -> list[QuickQuoteTemplateResponse]:
    return [QuickQuoteTemplateResponse(
        template_id=t.template_id, display_name=t.display_name, category=t.category,
        supports_poe=t.supports_poe, supports_storage=t.supports_storage,
    ) for t in get_all_template_definitions()]


def _normalize(value: str | None) -> str:
    text = str(value or "").casefold().translate(str.maketrans("ışğüöç", "isguoc"))
    return unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode("ascii")


def _text(product: Product) -> str:
    fields = ("name", "display_name", "category", "sub_category", "device_type",
              "technology", "description", "offer_description", "sku")
    values = [str(getattr(product, field) or "") for field in fields]
    values.extend(str(item) for item in (product.tags or []))
    return _normalize(" ".join(values))


def _has(text: str, pattern: str) -> bool:
    return re.search(pattern, text) is not None


def _number(text: str, patterns: tuple[str, ...]) -> float | None:
    for pattern in patterns:
        match = re.search(pattern, text)
        if match:
            return float(match.group(1).replace(",", "."))
    return None


def _channels(text: str, product: Product | None = None) -> int:
    norm = normalize_hikvision(
        product.name if product else text,
        description=product.description if product else text,
        brand=product.brand if product else None,
    )
    if norm.channels is not None:
        return norm.channels
    value = _number(text, (r"\b(\d{1,3})\s*(?:kanal|channel|ch)\b", r"\b(?:nvr|dvr|xvr)[-_ ]?(128|64|32|16|8|4)\b"))
    if value is not None:
        return int(value)
    # Hikvision's recorder family embeds the channel capacity in the model.
    match = re.search(r"\b(?:i?ds)-(\d{4,5})", text)
    if match:
        for suffix in ("128", "64", "32", "16", "08", "04"):
            if match.group(1).endswith(suffix):
                return int(suffix)
    return 0


def _disk_bays(text: str, product: Product | None = None) -> int | None:
    norm = normalize_hikvision(
        product.name if product else text,
        description=product.description if product else text,
        brand=product.brand if product else None,
    )
    if norm.sata_bays is not None:
        return norm.sata_bays
    value = _number(text, (
        r"\b(\d{1,2})\s*(?:x\s*)?sata\b",
        r"\b(\d{1,2})\s*(?:hdd|disk)\s*(?:destegi|yuva|port)",
        r"\b(\d{1,2})\s*(?:x|adet)\s*\d+\s*tb\s*(?:hdd|disk)",
    ))
    return int(value) if value is not None else None


def _max_disk_tb(text: str) -> float | None:
    return _number(text, (
        r"(?:her\s+(?:port|disk)|disk\s+basina)\s*(?:maks(?:imum)?|max)?\s*(\d+(?:[.,]\d+)?)\s*tb",
        r"\b\d{1,2}\s*x\s*(\d+(?:[.,]\d+)?)\s*tb\s*(?:hdd|disk)",
        r"\bsata\b[^.;]{0,42}?\b(\d+(?:[.,]\d+)?)\s*tb\b",
        r"\b(?:hdd|disk)\s*(?:destegi|kapasitesi)?\s*(?:max|maks)?\s*(\d+(?:[.,]\d+)?)\s*tb\b",
        r"\b(\d+(?:[.,]\d+)?)\s*tb\s*(?:hdd|disk)\b",
    ))


def _poe_ports(text: str) -> int:
    value = _number(text, (
        r"\b(\d{1,2})\s*p2\b", r"\b(\d{1,2})\s*\+\s*2\s*(?:port\s*)?poe\b",
        r"\b(\d{1,2})\s*(?:port\s*)?(?:x\s*)?(?:gigabit\s*)?poe\b",
        r"\bpoe\s*(\d{1,2})\s*port\b", r"\b(\d{1,2})ge\s+web\s+smart\s+poe\s+switch\b",
    ))
    return int(value) if value is not None else 0


def _switch_speed(text: str) -> int:
    if _has(text, r"gigabit|10\s*[/ -]\s*100\s*[/ -]\s*1000|\b1000\s*mbps|\b1\s*gbps|\b\d+ge\b"):
        return 1000
    if _has(text, r"10\s*[/ -]\s*100|\b100\s*mbps"):
        return 100
    return 0


def _recorder_kind(text: str, product: Product | None = None) -> str | None:
    norm = normalize_hikvision(
        product.name if product else text,
        description=product.description if product else text,
        brand=product.brand if product else None,
    )
    if norm.family != FAMILY_UNKNOWN:
        if norm.is_nvr:
            return "nvr"
        if norm.is_dvr:
            return "dvr"
    nvr = _has(text, r"\bnvr\b|network video recorder|ip kayit")
    dvr = _has(text, r"\b(?:dvr|xvr)\b") or ("kayit cihazi" in text and _has(text, r"\b(?:analog|tvi|cvi|ahd)\b"))
    if nvr and not dvr:
        return "nvr"
    if dvr and not nvr:
        return "dvr"
    return "unknown" if nvr or dvr or "kayit cihazi" in text else None


def _extract_explicit_mp_values(text: str | None) -> set[int]:
    norm = _normalize(text)
    if not norm:
        return set()
    values = {
        int(m.group(1))
        for m in re.finditer(
            r"(?<!\d[.,])\b(2|3|4|5|6|8|12)\s*(?:mp|megapiksel|megapixel)\b",
            norm,
        )
    }
    if re.search(r"\b1080\s*p\b", norm):
        values.add(2)
    if re.search(r"\b4\s*k\b", norm):
        values.add(8)
    return values


def _extract_model_code_mp_values(text: str | None) -> set[int]:
    norm = _normalize(text)
    if not norm:
        return set()
    values: set[int] = set()
    for m in re.finditer(r"\b(?:i?ds)-2cd[0-9a-z]{2}([234568])[0-9]", norm):
        values.add(int(m.group(1)))
    for m in re.finditer(r"\b(?:i?ds)-2de[0-9a-z]([234568])[0-9]{2}", norm):
        values.add(int(m.group(1)))
    for m in re.finditer(r"\b(?:i?ds)-2ce[0-9a-z]{2}([dhu])[0-9a-z]", norm):
        mapped = {"d": 2, "h": 5, "u": 8}.get(m.group(1))
        if mapped is not None:
            values.add(mapped)
    return values


def extract_resolution_mp(text: str | None) -> int | None:
    """Extract camera resolution in MP from a request string or product text.

    Avoids false positives from lens focal lengths (2.8mm), IR range (60 Metre),
    protection ratings (IP66/IP67), or motion detection versions (MD 2.0).
    """
    explicit = _extract_explicit_mp_values(text)
    if len(explicit) > 1:
        return None
    if len(explicit) == 1:
        return next(iter(explicit))
    model_vals = _extract_model_code_mp_values(text)
    if len(model_vals) == 1:
        return next(iter(model_vals))
    return None


def extract_camera_resolution_mp(product: Product) -> int | None:
    """Resolve camera MP rating using strict priority:
    1) structured metadata (if present and unambiguous)
    2) explicit 'X MP' technical expression across product text fields
    3) supported model-code parser (DS-2CD..., DS-2DE4225IW-DE PTZ, DS-2CE...)

    Conflicting MP declarations (e.g. 2 MP in display_name vs 4 MP in description,
    or model code vs text mismatch) return None so ambiguous products are never
    placed into the wrong MP class.
    """
    meta_mp = getattr(product, "resolution_mp", None)
    if isinstance(meta_mp, int) and meta_mp > 0:
        return meta_mp
    meta_res = getattr(product, "resolution", None)
    if isinstance(meta_res, str):
        meta_vals = _extract_explicit_mp_values(meta_res)
        if len(meta_vals) == 1:
            return next(iter(meta_vals))

    explicit_values: set[int] = set()
    for tag in product.tags or []:
        explicit_values.update(_extract_explicit_mp_values(str(tag)))
    for field in (
        product.display_name,
        product.name,
        product.device_type,
        product.sub_category,
        product.offer_description,
        product.description,
    ):
        explicit_values.update(_extract_explicit_mp_values(field))

    model_values: set[int] = set()
    for field in (product.name, product.sku, product.display_name):
        model_values.update(_extract_model_code_mp_values(field))

    if len(explicit_values) > 1 or len(model_values) > 1:
        return None
    if len(explicit_values) == 1:
        explicit_mp = next(iter(explicit_values))
        if model_values and model_values != {explicit_mp}:
            return None
        return explicit_mp
    if len(model_values) == 1:
        return next(iter(model_values))
    return None


def _catalog_priority(product: Product) -> tuple[int, int, int, float, str, int]:
    """Prefer current catalog generations, then the cheapest priced option."""
    text = _text(product)
    source = _normalize(product.import_source)
    is_reference = int(_has(text, r"\b(?:discontinued|reference|legacy|eski|uretimden kalkmis)\b"))
    generation_match = re.search(r"(?:\bg|(?<=\d)g)([0-9])(?:h)?\b", text)
    generation = int(generation_match.group(1)) if generation_match else -1
    year_match = re.search(r"\b(20[0-9]{2})\b", source)
    year = int(year_match.group(1)) if year_match else 0
    raw_price = float(product.list_price or product.service_price_usd or 0)
    price = raw_price if raw_price > 0 else float("inf")
    return (is_reference, -year, -generation, price, _normalize(product.name), product.id)


@dataclass(frozen=True)
class _Role:
    key: str
    label: str
    quantity: float
    kind: str
    unit: str = "Adet"
    auto_pick: bool = False
    target_capacity_tb: float | None = None


def _roles(request: QuickQuoteRequest, summary: QuickQuoteSummary, disk_plan: DiskSelectionResult | None = None) -> list[_Role]:
    t = QUICK_QUOTE_TEMPLATES[request.template_id]
    roles: list[_Role] = []

    def add(key: str, label: str, quantity: float, kind: str, unit: str = "Adet", auto: bool = False, target_cap: float | None = None) -> None:
        if quantity > 0:
            roles.append(_Role(key, label, quantity, kind, unit, auto, target_cap))

    def consumables(prefix: str, endpoints: int, camera: bool, analog: bool = False) -> None:
        c = calculate_consumables(endpoints, camera, request.include_spiral, request.include_channel)
        add(f"{prefix}_cable", "2+1 CCTV Kamera Kablosu" if analog else "CAT6 Kablosu", c.cable_meters, "cctv_cable" if analog else "cat6", "m", True)
        add("bnc" if analog else ("rj45" if camera else "intercom_rj45"), "Kablolu BNC" if analog else "RJ45 Konnektör", c.connector_count, "bnc" if analog else "rj45", auto=True)
        if camera:
            add("camera_box", "Kamera Buatı", c.junction_box_count, "junction_box", auto=True)
        add(f"{prefix}_sundries", "Vida, Dübel ve Klips Sarf Seti", c.consumable_set_count, "sundries", auto=True)
        add("spiral" if camera else "intercom_spiral", "16 mm Spiral Boru", c.spiral_meters, "spiral", "m", True)
        add("channel" if camera else "intercom_channel", "16×16 mm Kablo Kanalı", c.channel_meters, "channel", "m", True)

    if t.supports_storage:
        analog = request.template_id == TemplateId.ANALOG_CAMERA
        add("camera", "Analog Kamera" if analog else "IP Kamera", request.camera_qty, "analog_camera" if analog else "ip_camera", auto=True)
        if request.include_recorder:
            add("recorder", "DVR Kayıt Cihazı" if analog else "NVR Kayıt Cihazı", 1, "dvr" if analog else "nvr", auto=True)
        if request.include_hdd:
            if disk_plan and disk_plan.is_catalog_matched:
                disk_label = f"{disk_plan.disk_capacity_tb:g} TB Güvenlik Diski"
                add("disk", disk_label, summary.disk_count, "hdd", auto=True, target_cap=disk_plan.disk_capacity_tb)
            elif disk_plan is not None:
                disk_label = f"{disk_plan.disk_capacity_tb:g} TB Güvenlik Diski"
                add("disk", disk_label, disk_plan.disk_count, "hdd", auto=False, target_cap=-1.0)
        consumables("camera", request.camera_qty, True, analog)
        if analog:
            add("power_jack", "Power Jack", request.camera_qty, "power_jack", auto=True)
            add("power_supply", "12 V Kamera Güç Kaynağı", 1, "power_supply", auto=True)
        elif request.include_poe_switch:
            add("camera_poe_switch", f"{request.poe_ports} Port PoE Switch — {summary.switch_speed_mbps} Mbps", summary.switch_count, "poe_switch", auto=True)
    elif request.template_id in (TemplateId.TWO_WIRE_INTERCOM, TemplateId.IP_INTERCOM, TemplateId.SIP_INTERCOM):
        add("intercom_monitor", "Daire Monitörü", request.monitor_qty, "intercom_monitor")
        add("intercom_panel", "Giriş / Dış Kapı Paneli", request.entrance_qty, "intercom_panel")
        if t.supports_poe:
            add("intercom_console", "Güvenlik Konsolu", request.console_qty, "intercom_console")
            endpoints = calculate_intercom_endpoints(request.monitor_qty, request.entrance_qty, request.console_qty)
            consumables("intercom", endpoints, False)
            if request.include_poe_switch:
                add("intercom_poe_switch", f"{request.poe_ports}+2 PoE Switch", summary.switch_count, "poe_switch", auto=True)
    elif request.template_id in (TemplateId.WIRED_ALARM, TemplateId.WIRELESS_ALARM):
        add("alarm_panel", "Alarm Paneli", 1, "alarm_panel")
        add("alarm_detector", "Alarm Dedektörü", request.detector_qty, "alarm_detector")
        add("alarm_keypad", "Tuş Takımı", request.keypad_qty, "alarm_keypad")
        add("alarm_siren", "Alarm Sireni", request.siren_qty, "alarm_siren")
    else:
        add("fire_panel", "Yangın Paneli", 1, "fire_panel")
        add("fire_detector", "Yangın Dedektörü", request.detector_qty, "fire_detector")
        add("fire_base", "Dedektör Tabanı", request.detector_qty, "fire_base")
        add("fire_button", "Yangın İhbar Butonu", request.button_qty, "fire_button")
        add("fire_siren", "Yangın Sireni", request.siren_qty, "fire_siren")
    return roles


def _compatible(product: Product, role: _Role, request: QuickQuoteRequest, summary: QuickQuoteSummary) -> bool:
    text = _text(product)
    identity = _normalize(" ".join(str(value or "") for value in (product.name, product.display_name, product.device_type)))
    kind = role.kind
    recorder = _recorder_kind(text, product)
    if _normalize(product.brand) == "model secilecek" or "model secilecek" in _normalize(product.name):
        return False
    if kind in ("nvr", "dvr"):
        if recorder != kind:
            return False
        candidate = RecorderCandidate(product.name, _channels(text, product), _disk_bays(text, product), _max_disk_tb(text))
        single_disk_tb = summary.disk_capacity_tb or (role.target_capacity_tb if role.target_capacity_tb and role.target_capacity_tb > 0 else (request.disk_capacity_tb or 0.0))
        if not evaluate_recorder_eligibility(candidate, request.camera_qty, max(1, summary.disk_count), single_disk_tb).eligible:
            return False
        bandwidth = _number(text, (r"(?:kayit(?: izleme)? bant genisligi|incoming bandwidth|giris bant genisligi)\s*[:=-]?\s*(\d+)\s*mbps", r"\b(\d+)\s*mbps\s*(?:kayit|incoming)"))
        return kind != "nvr" or bandwidth is None or bandwidth >= (summary.network_mbps or 0)
    if recorder is not None:
        return False
    if kind in ("analog_camera", "ip_camera"):
        if not _has(identity, r"\b(?:kamera|camera|kamerasi)\b") or _has(identity, r"\bkablo(?:su)?\b|cable|buat|konnektor|switch|splitter|jack|guc kaynagi|montaj|braket|adapter"):
            return False
        analog = _has(text, r"\b(?:analog|tvi|cvi|ahd)\b")
        ip = _has(text, r"\b(?:ip|poe)\b")
        if kind == "analog_camera":
            return analog and not ip
        if not (ip and not analog):
            return False
        target_mp = extract_resolution_mp(request.resolution)
        if target_mp is not None:
            return extract_camera_resolution_mp(product) == target_mp
        return True
    if kind == "hdd":
        capacity = _number(text, (r"\b(\d+(?:[.,]\d+)?)\s*tb\b",))
        is_hdd = _has(text, r"\bhdd\b|hard\s*disk|harddisk|guvenlik diski|surveillance disk") and not _has(text, r"kutu|box|yuva|enclosure")
        if not is_hdd:
            return False
        if role.target_capacity_tb is not None:
            if role.target_capacity_tb <= 0:
                return False
            return capacity == role.target_capacity_tb
        return capacity is not None
    if kind == "power_supply":
        cat = _normalize(product.category)
        if _has(cat, r"kamera|kayit|alarm|yangin|ses sistemi|uhf|kart okuyucu|kilit|bariyer|motor|switch"):
            return False
        if not _has(identity, r"\b(?:guc kaynagi|power supply|adapt[oö]r|adapter|smps|trafo)\b"):
            return False
        if _has(identity, r"\b(?:kamera|camera|bullet|dome|turret|ptz|nvr|dvr|xvr|okuyucu|reader|uhf|kilit|bariyer|motor|switch)\b"):
            return False
        if not _has(text, r"\b12\s*v\b"):
            return False
        if _has(identity, r"\b(?:24\s*v|48\s*v)\b") and not _has(identity, r"\b12\s*v\b"):
            return False
        return True
    if kind == "bnc":
        cat = _normalize(product.category)
        if _has(cat, r"kamera|kayit|alarm|yangin|ses sistemi|uhf|kilit|switch"):
            return False
        if not _has(text, r"\bbnc\b"):
            return False
        if _has(text, r"\b(?:power\s*jack|power|jack|dc\s*jack|switch|kamera|camera|adapt[oö]r|donusturucu|patch panel)\b"):
            return False
        return True
    if kind == "power_jack":
        cat = _normalize(product.category)
        if _has(cat, r"kamera|kayit|alarm|yangin|ses sistemi|uhf|kilit|switch"):
            return False
        if not _has(text, r"\b(?:power\s*jack|dc\s*jack)\b"):
            return False
        if _has(text, r"\b(?:bnc|switch|kamera|camera|adapt[oö]r|patch panel)\b"):
            return False
        return True
    if kind == "poe_switch":
        return "poe" in text and "switch" in text and _poe_ports(text) >= request.poe_ports and (not summary.switch_speed_mbps or _switch_speed(text) >= summary.switch_speed_mbps)
    # Consumables sold as a roll/box cannot safely price a per-metre line.
    if role.unit == "m" and _normalize(product.unit) not in ("m", "mt", "metre", "meter"):
        return False
    accessory_patterns = {
        "cat6": r"\bcat\s*6\b|cat6[- ]",
        "cctv_cable": r"(?:cctv.*kablo|2\s*\+\s*1.*kablo|cctv-2plus1)",
        "rj45": r"\brj\s*45\b",
        "junction_box": r"\bbuat\b",
        "sundries": r"(?:montaj.*sarf|sarf.*set)",
        "spiral": r"spiral.*16|16.*spiral", "channel": r"(?:kablo.*kanal|kablo-kanali).*16\s*[x×*]\s*16",
    }
    if kind in accessory_patterns:
        if kind == "cat6" and _has(text, r"rj\s*45|konnektor|connector|patch panel|switch"):
            return False
        if kind == "rj45" and _has(text, r"switch|kamera|camera|adapt[oö]r|donusturucu|patch panel"):
            return False
        return _has(text, accessory_patterns[kind])
    if kind.startswith("intercom_"):
        if not _has(text, r"interkom|intercom|daire monitor|kapi panel"):
            return False
        if request.template_id == TemplateId.TWO_WIRE_INTERCOM:
            family = _has(text, r"2\s*kablo|iki\s*kablo|two\s*wire|2\s*wire") and not _has(text, r"\b(?:sip|ip)\b")
        elif request.template_id == TemplateId.SIP_INTERCOM:
            family = _has(text, r"\bsip\b")
        else:
            family = _has(text, r"\bip\b") and not _has(text, r"\bsip\b|2\s*kablo|iki\s*kablo")
        patterns = {"intercom_monitor": r"monitor", "intercom_panel": r"panel", "intercom_console": r"konsol|console"}
        return family and _has(identity, patterns[kind])
    if kind.startswith("alarm_"):
        wireless = _has(text, r"kablosuz|wireless")
        wired = _has(text, r"\bkablolu\b|\bwired\b")
        family = wireless and not wired if request.template_id == TemplateId.WIRELESS_ALARM else wired and not wireless
        patterns = {"alarm_panel": r"panel", "alarm_detector": r"dedektor|detector", "alarm_keypad": r"tus takimi|keypad", "alarm_siren": r"siren"}
        return family and "alarm" in text and "yangin" not in text and _has(identity, patterns[kind])
    if kind.startswith("fire_"):
        addressed = _has(text, r"adresli|addressable")
        conventional = _has(text, r"konvansiyonel|conventional")
        family = addressed and not conventional if request.template_id == TemplateId.ADDRESSABLE_FIRE else conventional and not addressed
        patterns = {"fire_panel": r"panel", "fire_detector": r"dedektor|detector", "fire_base": r"taban|base", "fire_button": r"buton|button|call point", "fire_siren": r"siren|sounder"}
        if kind == "fire_detector" and _has(identity, r"taban|base"):
            return False
        return family and _has(text, r"yangin|fire") and _has(identity, patterns[kind])
    return False


async def preview_quick_quote(session: AsyncSession, request: QuickQuoteRequest) -> QuickQuotePreview:
    template = QUICK_QUOTE_TEMPLATES[request.template_id]
    summary = QuickQuoteSummary()
    warnings: list[str] = []
    products = list((await session.scalars(select(Product).where(Product.is_active.is_(True)).order_by(Product.brand, Product.name, Product.id))).all())
    disk_plan: DiskSelectionResult | None = None

    if template.supports_storage:
        summary.requested_days = request.recording_days
        summary.effective_days = calculate_effective_recording_days(request.recording_days)
        summary.bitrate_mbps = get_recording_profile_bitrate_mbps(
            request.template_id.value,
            request.resolution,
            request.codec,
            request.manual_bitrate_mbps,
        )
        summary.storage_tb = calculate_required_storage_tb(request.camera_qty, summary.bitrate_mbps, summary.effective_days, request.recording_ratio)
        if request.include_hdd:
            available_hdd_caps: list[float] = []
            for p in products:
                p_text = _text(p)
                if _has(p_text, r"\bhdd\b|hard\s*disk|harddisk|guvenlik diski|surveillance disk") and not _has(p_text, r"kutu|box|yuva|enclosure"):
                    cap = _number(p_text, (r"\b(\d+(?:[.,]\d+)?)\s*tb\b",))
                    if cap is not None and cap > 0:
                        available_hdd_caps.append(cap)
            available_hdd_caps = sorted(set(available_hdd_caps))
            disk_plan = calculate_recommended_disk(summary.storage_tb, available_hdd_caps, request.disk_capacity_tb)
            summary.disk_capacity_tb = disk_plan.disk_capacity_tb
            summary.disk_count = disk_plan.disk_count
            if not disk_plan.is_catalog_matched:
                warnings.append(
                    f"Güvenlik diski: hesaplanan {summary.storage_tb:.1f} TB depolama için "
                    f"uygun aktif katalog diski bulunamadı; model ve fiyat elle girilmelidir."
                )
        else:
            summary.disk_count = 0

        summary.network_mbps = calculate_network_traffic_mbps(request.camera_qty, summary.bitrate_mbps)
        if template.supports_poe:
            summary.switch_speed_mbps = recommend_switch_speed(summary.network_mbps)
        profile = (
            "1080p Lite, 15 fps, H.265 Pro+, orta kalite ekonomik saha profili"
            if request.template_id == TemplateId.ANALOG_CAMERA
            else f"{request.resolution}, 14 fps, {request.codec}, standart fiyat/performans profili"
        )
        warnings.append(
            f"Depolama {request.recording_days:g} gün ve {profile} ile tahmini hesaplanmıştır; "
            "gerçek kayıt süresi sahne hareketi ve görüntü koşullarına göre değişir."
        )

    if template.supports_poe and request.include_poe_switch:
        endpoints = request.camera_qty if template.supports_storage else calculate_intercom_endpoints(request.monitor_qty, request.entrance_qty, request.console_qty)
        summary.switch_count = calculate_poe_switch_count(endpoints, request.poe_ports)
    lines: list[QuickQuoteLine] = []
    currencies: set[str] = set()
    for role in _roles(request, summary, disk_plan):
        candidates = [p for p in products if _compatible(p, role, request, summary)]
        candidates.sort(key=_catalog_priority)
        if role.kind in ("nvr", "dvr"):
            candidates.sort(key=lambda p: (_channels(_text(p), p), *_catalog_priority(p)))
            for p in candidates:
                norm = normalize_hikvision(p.name, description=p.description, brand=p.brand)
                for w in norm.warnings:
                    if w not in warnings:
                        warnings.append(w)
        elif role.kind == "poe_switch":
            candidates.sort(key=lambda p: (_poe_ports(_text(p)), _switch_speed(_text(p)) or 9999, p.id))
        elif role.kind == "power_supply":
            min_amp = calculate_analog_camera_power_supply_amperage(request.camera_qty)
            def _ps_amp(p: Product) -> float:
                return _number(_text(p), (r"(\d+(?:[.,]\d+)?)\s*(?:amp|amper|\ba\b)",)) or 0.0
            candidates = [p for p in candidates if _ps_amp(p) >= min_amp]
            def ps_key(p: Product):
                amp = _ps_amp(p)
                return (amp - min_amp, amp, _normalize(p.brand), _normalize(p.name), p.id)
            candidates.sort(key=ps_key)
        # Do not compare unconverted amounts across currencies to rank products.
        currencies.update(p.price_currency.upper() for p in candidates if p.price_currency.upper() != "USD")
        if not candidates:
            warnings.append(f"{role.label}: uygun aktif katalog ürünü bulunamadı; model ve fiyat elle girilmelidir.")
        else:
            rec_p = candidates[0] if role.auto_pick else None
            if rec_p and (rec_p.list_price is None or rec_p.list_price <= 0):
                warnings.append(
                    f"{role.label} ({rec_p.name}): katalog liste fiyatı tanımlı değil; fiyat elle girilmelidir."
                )
        lines.append(QuickQuoteLine(key=role.key, label=role.label, quantity=role.quantity, unit=role.unit,
            candidates=[ProductResponse.model_validate(p) for p in candidates],
            recommended_product_id=candidates[0].id if candidates and role.auto_pick else None))
    if currencies:
        warnings.append(f"{', '.join(sorted(currencies))} fiyatlı adaylar vardır; özgün para birimiyle eklenir; teklif kaydında doğrulanmış döviz kuru gerekir.")
    return QuickQuotePreview(template_id=request.template_id, title=template.display_name, summary=summary, warnings=warnings, lines=lines)
