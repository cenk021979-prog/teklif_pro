"""
Quick Quote Calculator Engine (Pure Python / UI & DB Independent)

Fiyat/performans kayıt kurallarını (merkezi bitrate profilleri, doğrudan seçilen kayıt günü,
SATA yuva ve TB sınırı ile kayıt cihazı uygunluğu, 80 Mbps Gigabit eşiği,
PoE switch port/adet hesabı, sarf çarpanları ve 9 şablon tanımı) saf fonksiyonlarla
uygulayan deterministik hesap motoru.
"""

from __future__ import annotations

import math
from dataclasses import dataclass, field
from enum import Enum
from typing import Any, Dict, List, Optional, Sequence, Tuple

# ---------------------------------------------------------------------------
# Sabitler (Constants)
# ---------------------------------------------------------------------------
RECORDING_DAYS_REDUCTION_PERCENT: float = 0.0
STORAGE_RESERVE_FACTOR: float = 1.0
NETWORK_GIGABIT_THRESHOLD_MBPS: float = 80.0
DEFAULT_CAMERA_CABLE_METERS_PER_ENDPOINT: float = 30.0
DEFAULT_SPIRAL_METERS_PER_ENDPOINT: float = 3.0
DEFAULT_CHANNEL_METERS_PER_ENDPOINT: float = 5.0
DEFAULT_CONNECTORS_PER_ENDPOINT: int = 2
DEFAULT_JUNCTION_BOXES_PER_CAMERA: int = 1
DEFAULT_CONSUMABLE_SETS_PER_ENDPOINT: int = 1

# Desteklenen PoE port seçenekleri (yalnız uç portları; uplink hariç)
VALID_POE_PORT_OPTIONS: Tuple[int, ...] = (4, 6, 8, 16)

# ---------------------------------------------------------------------------
# Merkezi Bitrate Sözleşmesi (Centralized Bitrate Table)
# ---------------------------------------------------------------------------
KNOWN_BITRATES: Dict[Tuple[str, str], float] = {
    ("2 MP", "H.265+"): 1.2,
    ("2 MP", "H.265"): 2.0,
    ("2 MP", "H.264"): 3.0,
    ("4 MP", "H.265+"): 2.4,
    ("4 MP", "H.265"): 4.0,
    ("4 MP", "H.264"): 6.0,
    ("5 MP", "H.265+"): 3.0,
    ("5 MP", "H.265"): 5.0,
    ("5 MP", "H.264"): 7.5,
    ("6 MP", "H.265+"): 3.6,
    ("6 MP", "H.265"): 6.0,
    ("6 MP", "H.264"): 9.0,
    ("8 MP", "H.265+"): 4.8,
    ("8 MP", "H.265"): 8.0,
    ("8 MP", "H.264"): 12.0,
}

# Price/performance recording profiles. These are planning averages, not
# recorder maximum bitrate values. Keep them centralized so field feedback or
# manufacturer guidance can tune a profile without changing selection code.
RECORDING_BITRATE_PROFILES: Dict[str, Dict[str, Any]] = {
    "ANALOG_ECONOMY_1080P_LITE": {
        "resolution": "1080p Lite",
        "fps": 15,
        "codec": "H.265 Pro+",
        "quality": "Orta",
        "bitrate_mbps": 0.40,
    },
    "IP_STANDARD_2MP": {"resolution": "2 MP", "fps": 14, "codec": "H.265+", "quality": "Standart", "bitrate_mbps": 1.2},
    "IP_STANDARD_4MP": {"resolution": "4 MP", "fps": 14, "codec": "H.265+", "quality": "Standart", "bitrate_mbps": 2.4},
    "IP_STANDARD_8MP": {"resolution": "8 MP", "fps": 14, "codec": "H.265+", "quality": "Standart", "bitrate_mbps": 4.8},
}


def get_recording_profile_bitrate_mbps(
    template_id: str,
    resolution: str,
    codec: str = "H.265+",
    manual_override: Optional[float] = None,
) -> float:
    """Return the planning bitrate for the selected camera family/profile."""
    if manual_override is not None:
        return get_camera_bitrate_mbps(resolution, codec, manual_override)
    if str(template_id) in ("ANALOG_CAMERA", "TemplateId.ANALOG_CAMERA"):
        return float(RECORDING_BITRATE_PROFILES["ANALOG_ECONOMY_1080P_LITE"]["bitrate_mbps"])
    return get_camera_bitrate_mbps(resolution, codec)


def get_camera_bitrate_mbps(
    resolution: str,
    codec: str = "H.265+",
    manual_override: Optional[float] = None,
) -> float:
    """
    Kamera çözünürlük ve codec değerine göre ortalama Mbps değerini döner.
    manual_override > 0 ise doğrudan bu değeri kullanır.
    Bilinmeyen çözünürlük veya codec için sessiz tahmin yapmaz, ValueError fırlatır.
    """
    if manual_override is not None:
        if manual_override < 0:
            raise ValueError("Bitrate override negatif olamaz.")
        if manual_override > 0:
            return float(manual_override)

    res_clean = resolution.strip() if resolution else ""
    codec_clean = codec.strip() if codec else ""

    key = (res_clean, codec_clean)
    if key in KNOWN_BITRATES:
        return KNOWN_BITRATES[key]

    raise ValueError(
        f"Desteklenmeyen veya bilinmeyen çözünürlük/codec kombinasyonu: "
        f"resolution='{resolution}', codec='{codec}'. Bilinenler: {list(KNOWN_BITRATES.keys())}"
    )


# ---------------------------------------------------------------------------
# 2. Kayıt Günü Hesabı
# ---------------------------------------------------------------------------
def calculate_effective_recording_days(
    requested_days: float,
    reduction_percent: float = RECORDING_DAYS_REDUCTION_PERCENT,
) -> float:
    """
    Girilen kayıt gününü hesap günü olarak döner. Varsayılan gizli
    azaltma yoktur; parametre yalnız geriye uyumlu açık senaryolar içindir.
    Sıfır veya negatif gün kabul edilmez.
    """
    if requested_days <= 0:
        raise ValueError(f"Kayıt günü 0'dan büyük olmalıdır. Girilen: {requested_days}")
    if not (0.0 <= reduction_percent < 100.0):
        raise ValueError(f"Düşürme yüzdesi 0 ile 100 arasında olmalıdır. Girilen: {reduction_percent}")

    return requested_days * (1.0 - (reduction_percent / 100.0))


# ---------------------------------------------------------------------------
# 3. HDD / Depolama (Storage) Hesabı
# ---------------------------------------------------------------------------
def calculate_required_storage_tb(
    camera_count: int,
    bitrate_mbps: float,
    effective_days: float,
    recording_ratio: float = 1.0,
    reserve_factor: float = STORAGE_RESERVE_FACTOR,
) -> float:
    """
    Doğrulanmış v0.7.9 depolama formülü (TB):
    (cameras * (bitrate * 1_000_000 / 8) * 86400 * effective_days * ratio) / 1_000_000_000_000 * reserve_factor
    Varsayılan gizli kapasite payı yoktur.
    """
    if camera_count <= 0:
        raise ValueError(f"Kamera adedi 0'dan büyük olmalıdır. Girilen: {camera_count}")
    if bitrate_mbps <= 0:
        raise ValueError(f"Bitrate 0'dan büyük olmalıdır. Girilen: {bitrate_mbps}")
    if effective_days <= 0:
        raise ValueError(f"Hesap günü 0'dan büyük olmalıdır. Girilen: {effective_days}")
    if not (0.0 < recording_ratio <= 1.0):
        raise ValueError(f"Kayıt oranı 0 ile 1.0 arasında olmalıdır. Girilen: {recording_ratio}")
    if reserve_factor < 1.0:
        raise ValueError(f"Güvenlik payı katsayısı 1.0'den küçük olamaz. Girilen: {reserve_factor}")

    bytes_per_sec = (bitrate_mbps * 1_000_000.0) / 8.0
    bytes_per_day = bytes_per_sec * 86400.0
    total_bytes = camera_count * bytes_per_day * effective_days * recording_ratio
    storage_tb = (total_bytes / 1_000_000_000_000.0) * reserve_factor
    return storage_tb


@dataclass(frozen=True)
class DiskSelectionResult:
    disk_capacity_tb: float
    disk_count: int
    total_capacity_tb: float
    is_catalog_matched: bool


def calculate_recommended_disk(
    required_storage_tb: float,
    available_capacities: Sequence[float],
    target_capacity: Optional[float] = None,
    min_disk_count: int = 1,
) -> DiskSelectionResult:
    """
    Gerekli depolama (TB) ve katalogdaki mevcut disk kapasitelerine göre
    en uygun disk kapasitesi ve adet planını belirler.

    İş Kuralı (TP-015A):
    - Tek disk yeterliyse bir disk seçilir (min_disk_count = 1).
    - Kapasite veya cihaz limiti gerektirirse ek diske geçilir.
    - RAID varsayılmaz, kapasite toplamsaldır (Adet × Kapasite >= İhtiyaç).
    - Standart NVR/DVR mimarisinde yuvalara eşit kapasitede disk takılır.

    1. Kullanıcı hedef kapasite belirtmişse (target_capacity > 0):
       Bu kapasiteyi ve gereken adedi döner.
       count = max(min_disk_count, ceil(required_storage_tb / target_capacity)) döner.
    2. Hedef kapasite belirtilmemişse (None veya <= 0):
       Katalogdaki mevcut disk kapasitelerinden:
       - Asgari disk sayısıyla ihtiyacı karşılayan EN KÜÇÜK disk seçilir.
       - İhtiyaç max(C)'den fazlaysa: minimum disk yuvası sayısını ve
         kapasite fazlasını asgariye indirecek adet ve kapasite belirlenir.
       - Katalogda hiç disk yoksa veya uygun disk bulunamazsa:
         Sessizce 4 TB'a DÜŞMEZ; is_catalog_matched=False ile hesaplanan
         ihtiyacı döner.
    """
    if required_storage_tb <= 0:
        raise ValueError(f"Gerekli depolama 0'dan büyük olmalıdır. Girilen: {required_storage_tb}")
    if min_disk_count < 1:
        raise ValueError(f"Asgari disk sayısı en az 1 olmalıdır. Girilen: {min_disk_count}")

    valid_caps = sorted({float(c) for c in available_capacities if c > 0})

    if target_capacity is not None and target_capacity > 0:
        target = float(target_capacity)
        count = max(min_disk_count, math.ceil(required_storage_tb / target))
        matched = target in valid_caps
        return DiskSelectionResult(
            disk_capacity_tb=target,
            disk_count=count,
            total_capacity_tb=count * target,
            is_catalog_matched=matched,
        )

    if not valid_caps:
        # Katalogda disk bulunamadığında sessizce 4 TB seçilmez!
        calc_per_disk = math.ceil(
            (required_storage_tb / float(min_disk_count)) * 100.0
        ) / 100.0
        return DiskSelectionResult(
            disk_capacity_tb=calc_per_disk,
            disk_count=min_disk_count,
            total_capacity_tb=calc_per_disk * min_disk_count,
            is_catalog_matched=False,
        )

    # 1. Minimum disk sayısıyla karşılanabilen senaryolar
    minimum_disk_fits = [c for c in valid_caps if (min_disk_count * c) >= required_storage_tb]
    if minimum_disk_fits:
        chosen = min(minimum_disk_fits)
        return DiskSelectionResult(
            disk_capacity_tb=chosen,
            disk_count=min_disk_count,
            total_capacity_tb=min_disk_count * chosen,
            is_catalog_matched=True,
        )

    # 2. Daha fazla disk gereken senaryolar (required_storage_tb > min_disk_count * max(valid_caps))
    max_cap = max(valid_caps)
    min_disks = max(min_disk_count, math.ceil(required_storage_tb / max_cap))

    # En az yuva sayısıyla karşılayabilen alternatifler içinde en az kapasite fazlası veren seçilir
    candidates: List[Tuple[float, float, int]] = []
    for c in valid_caps:
        cnt = max(min_disk_count, math.ceil(required_storage_tb / c))
        if cnt == min_disks:
            candidates.append((cnt * c, c, cnt))

    if candidates:
        candidates.sort(key=lambda x: (x[0], x[1]))
        total_cap, chosen_cap, count = candidates[0]
    else:
        chosen_cap = max_cap
        count = min_disks
        total_cap = count * chosen_cap

    return DiskSelectionResult(
        disk_capacity_tb=chosen_cap,
        disk_count=count,
        total_capacity_tb=total_cap,
        is_catalog_matched=True,
    )


def calculate_analog_camera_power_supply_amperage(
    camera_count: int,
    per_camera_amperage: Optional[float] = None,
    min_base_amperage: float = 2.0,
) -> float:
    """
    Analog CCTV kameralar için gerekli 12V güç kaynağı asgari akımını (Amper) hesaplar.
    Her kamera gece IR LED ve hat kayıpları dahil 1.0A baz alınır; sistem için asgari 2.0A taban uygulanır.
    Katalogda kamera başına gerçek tüketim belirtilmişse o değer kullanılır.
    Belirtilmemişse kamera başına 1.0A konservatif proje varsayımı uygulanır (gece IR ve kablo kaybı).
    Sistem için asgari min_base_amperage (varsayılan 2.0A) taban akım zorunludur.
    """
    if camera_count <= 0:
        raise ValueError("Kamera adedi 0'dan büyük olmalıdır.")
    unit_amp = per_camera_amperage if (per_camera_amperage is not None and per_camera_amperage > 0) else 1.0
    return max(min_base_amperage, float(camera_count) * float(unit_amp))


# ---------------------------------------------------------------------------
# 4. Kayıt Cihazı Uygunluk ve Seçim Kuralları
# ---------------------------------------------------------------------------
STANDARD_RECORDER_CHANNEL_CLASSES: Tuple[int, ...] = (4, 8, 16, 32)


def get_minimum_recorder_channel_class(camera_count: int) -> int:
    """
    Kamera adedine göre asgari standart kayıt cihazı kanal sınıfını döner:
    - 1–4 kamera -> 4 kanal
    - 5–8 kamera -> 8 kanal
    - 9–16 kamera -> 16 kanal
    - 17–32 kamera -> 32 kanal
    Ara kanal sayıları (6, 12, 24 vb.) otomatik minimum sınıfı düşürmez.
    """
    if camera_count <= 0:
        raise ValueError(f"Kamera adedi 0'dan büyük olmalıdır. Girilen: {camera_count}")
    for channel_class in STANDARD_RECORDER_CHANNEL_CLASSES:
        if camera_count <= channel_class:
            return channel_class
    return camera_count


@dataclass(frozen=True)
class RecorderCandidate:
    name: str
    channel_capacity: int
    sata_slots: Optional[int]
    max_disk_tb: Optional[float] = None
    list_price: Optional[float] = None
    brand: str = ""


@dataclass(frozen=True)
class RecorderEligibilityResult:
    eligible: bool
    reasons: List[str] = field(default_factory=list)


def evaluate_recorder_eligibility(
    device: RecorderCandidate,
    camera_count: int,
    required_disk_count: int = 1,
    single_disk_capacity_tb: float = 0.0,
) -> RecorderEligibilityResult:
    """
    Saf uygunluk kontrolü:
    1. Kanal sayısı < get_minimum_recorder_channel_class(camera_count) ise UYGUN DEĞİL
       (1-4 -> 4, 5-8 -> 8, 9-16 -> 16, 17-32 -> 32).
    2. required_disk_count > 1 iken cihazın SATA yuva sayısı bilinmiyorsa
       veya SATA yuvası < required_disk_count ise UYGUN DEĞİL.
    3. single_disk_capacity_tb > 0 iken cihazın max_disk_tb biliniyor ve
       max_disk_tb < single_disk_capacity_tb ise UYGUN DEĞİL.
    """
    if camera_count <= 0:
        raise ValueError(f"Kamera adedi 0'dan büyük olmalıdır. Girilen: {camera_count}")
    if required_disk_count < 1:
        raise ValueError(f"Gerekli disk adedi en az 1 olmalıdır. Girilen: {required_disk_count}")

    reasons: List[str] = []
    min_required_channels = get_minimum_recorder_channel_class(camera_count)

    # 1. Kanal ve standart kanal sınıfı kontrolü (1-4->4, 5-8->8, 9-16->16, 17-32->32)
    if device.channel_capacity < min_required_channels:
        reasons.append(
            f"Kanal kapasitesi yetersiz: {device.channel_capacity} < {min_required_channels}"
        )
    elif (
        device.channel_capacity <= max(STANDARD_RECORDER_CHANNEL_CLASSES)
        and device.channel_capacity not in STANDARD_RECORDER_CHANNEL_CLASSES
    ):
        reasons.append(
            f"Standart dışı ara kanal kapasitesi: {device.channel_capacity} "
            f"(standart sınıflar: {STANDARD_RECORDER_CHANNEL_CLASSES})"
        )

    # SATA bilgisi ancak plan birden fazla disk gerektiriyorsa zorunludur.
    # Tek diskli fiyat/performans planında bilinmeyen SATA metadata'sı adayı
    # gereksiz yere elemez; doğrulanmış tek SATA cihazlar da uygundur.
    if required_disk_count > 1 and device.sata_slots is None:
        reasons.append(
            f"Cihazın SATA yuva bilgisi bilinmiyor; plan {required_disk_count} disk gerektiriyor."
        )
    elif device.sata_slots is not None and device.sata_slots < required_disk_count:
        reasons.append(
            f"Kayıt cihazı SATA yuvası yetersiz: {device.sata_slots} < {required_disk_count} (gerekli disk adedi için yetersiz)."
        )

    # 3. Disk başına azami TB kontrolü
    if single_disk_capacity_tb > 0 and device.max_disk_tb is not None:
        if device.max_disk_tb < single_disk_capacity_tb:
            reasons.append(
                f"Disk başına azami kapasite yetersiz: {device.max_disk_tb} TB < {single_disk_capacity_tb} TB"
            )

    return RecorderEligibilityResult(eligible=len(reasons) == 0, reasons=reasons)


def select_recommended_recorder(
    candidates: Sequence[RecorderCandidate],
    camera_count: int,
    required_disk_count: int = 1,
    single_disk_capacity_tb: float = 0.0,
) -> Tuple[Optional[RecorderCandidate], List[RecorderCandidate]]:
    """
    Aday cihazlar içinden uygun olanları filtreler ve minimum yeterli kanal
    kapasitesine göre deterministik olarak en uygun cihazı seçer.
    Tie-break sıralaması:
      1. Kanal kapasitesi (en küçük yeterli kanal)
      2. SATA yuva sayısı (en yakın yuva sayısı)
      3. Liste fiyatı (varsa en ucuz)
      4. Marka ve Model adı (alfabetik)
    Döner: (recommended_device, valid_alternatives)
    """
    valid: List[RecorderCandidate] = []
    for cand in candidates:
        eval_res = evaluate_recorder_eligibility(
            cand, camera_count, required_disk_count, single_disk_capacity_tb
        )
        if eval_res.eligible:
            valid.append(cand)

    if not valid:
        return None, []

    def sort_key(d: RecorderCandidate):
        price = d.list_price if d.list_price is not None and d.list_price > 0 else float("inf")
        sata = d.sata_slots if d.sata_slots is not None else 999
        return (d.channel_capacity, sata, price, d.brand.lower(), d.name.lower())

    sorted_valid = sorted(valid, key=sort_key)
    return sorted_valid[0], sorted_valid


# ---------------------------------------------------------------------------
# 5. Switch Trafik ve Hız Eşik Hesabı
# ---------------------------------------------------------------------------
def calculate_network_traffic_mbps(
    camera_count: int,
    bitrate_mbps: float,
    headroom_factor: float = 1.25,
) -> float:
    """
    Kamera adedi ve bitrate üzerinden %25 ağ güvenlik payı ile toplam bant genişliğini hesaplar.
    """
    if camera_count < 0:
        raise ValueError("Kamera adedi negatif olamaz.")
    if bitrate_mbps < 0:
        raise ValueError("Bitrate negatif olamaz.")
    return camera_count * bitrate_mbps * headroom_factor


def recommend_switch_speed(network_traffic_mbps: float) -> int:
    """
    Trafik <= 80.0 Mbps -> 100 Mbps yeterli.
    Trafik > 80.0 Mbps -> 1000 Mbps (Gigabit) gerekli.
    """
    if network_traffic_mbps < 0:
        raise ValueError("Ağ trafiği negatif olamaz.")
    if network_traffic_mbps <= NETWORK_GIGABIT_THRESHOLD_MBPS:
        return 100
    return 1000


# ---------------------------------------------------------------------------
# 6. PoE Switch Sayısı Hesabı
# ---------------------------------------------------------------------------
def calculate_poe_switch_count(endpoints: int, usable_ports: int) -> int:
    """
    Gerekli PoE switch adedini hesaplar: ceil(endpoints / usable_ports).
    Uplink portları uç kapasitesine dahil edilmez.
    Desteklenen usable_ports: (4, 6, 8, 16).
    0 endpoint -> 0 switch.
    Negatif endpoint kabul edilmez.
    """
    if endpoints < 0:
        raise ValueError(f"Endpoint sayısı negatif olamaz. Girilen: {endpoints}")
    if usable_ports not in VALID_POE_PORT_OPTIONS:
        raise ValueError(
            f"Geçersiz PoE port seçeneği: {usable_ports}. "
            f"Desteklenenler: {VALID_POE_PORT_OPTIONS}"
        )
    if endpoints == 0:
        return 0
    return math.ceil(endpoints / usable_ports)


# ---------------------------------------------------------------------------
# 7. IP İnterkom Uç Sayısı Hesabı
# ---------------------------------------------------------------------------
def calculate_intercom_endpoints(
    monitor_count: int,
    door_panel_count: int,
    security_console_count: int = 0,
) -> int:
    """
    IP / SIP interkom toplam uç noktası (endpoint):
    monitor_count + door_panel_count + security_console_count
    """
    if monitor_count < 0 or door_panel_count < 0 or security_console_count < 0:
        raise ValueError("İnterkom uç sayıları negatif olamaz.")
    return monitor_count + door_panel_count + security_console_count


# ---------------------------------------------------------------------------
# 8. Sarf Malzemeleri Hesabı
# ---------------------------------------------------------------------------
@dataclass(frozen=True)
class ConsumableQuantities:
    cable_meters: float
    connector_count: int
    junction_box_count: int
    consumable_set_count: int
    spiral_meters: float
    channel_meters: float


def calculate_consumables(
    endpoints: int,
    is_camera: bool = True,
    include_spiral: bool = False,
    include_channel: bool = False,
) -> ConsumableQuantities:
    """
    Doğrulanmış v0.7.9 sarf çarpanları:
    - Kablo: 30 m / uç
    - Konnektör: 2 adet / uç (Analogda BNC, IP'de RJ45)
    - Kamera Buatı: 1 adet / kamera (yalnız kamera için)
    - Sarf Seti: 1 adet / uç (vida, dübel, klips seti)
    - Spiral: 3 m / uç (isteğe bağlı)
    - Kanal: 5 m / uç (isteğe bağlı)
    0 endpoint -> güvenli 0 sonuç döner.
    """
    if endpoints < 0:
        raise ValueError(f"Uç sayısı negatif olamaz. Girilen: {endpoints}")
    if endpoints == 0:
        return ConsumableQuantities(
            cable_meters=0.0,
            connector_count=0,
            junction_box_count=0,
            consumable_set_count=0,
            spiral_meters=0.0,
            channel_meters=0.0,
        )

    return ConsumableQuantities(
        cable_meters=float(endpoints * DEFAULT_CAMERA_CABLE_METERS_PER_ENDPOINT),
        connector_count=int(endpoints * DEFAULT_CONNECTORS_PER_ENDPOINT),
        junction_box_count=int(endpoints * DEFAULT_JUNCTION_BOXES_PER_CAMERA) if is_camera else 0,
        consumable_set_count=int(endpoints * DEFAULT_CONSUMABLE_SETS_PER_ENDPOINT),
        spiral_meters=float(endpoints * DEFAULT_SPIRAL_METERS_PER_ENDPOINT) if include_spiral else 0.0,
        channel_meters=float(endpoints * DEFAULT_CHANNEL_METERS_PER_ENDPOINT) if include_channel else 0.0,
    )


# ---------------------------------------------------------------------------
# 9. Dokuz Hızlı Teklif Şablon Tanımı (Merkezi Şablon Kayıt Defteri)
# ---------------------------------------------------------------------------
class TemplateId(str, Enum):
    ANALOG_CAMERA = "ANALOG_CAMERA"
    IP_CAMERA = "IP_CAMERA"
    TWO_WIRE_INTERCOM = "TWO_WIRE_INTERCOM"
    IP_INTERCOM = "IP_INTERCOM"
    SIP_INTERCOM = "SIP_INTERCOM"
    WIRED_ALARM = "WIRED_ALARM"
    WIRELESS_ALARM = "WIRELESS_ALARM"
    ADDRESSABLE_FIRE = "ADDRESSABLE_FIRE"
    CONVENTIONAL_FIRE = "CONVENTIONAL_FIRE"


@dataclass(frozen=True)
class QuickQuoteTemplateDefinition:
    template_id: TemplateId
    display_name: str
    category: str
    subsystem: str
    required_inputs: List[str]
    supports_poe: bool
    supports_storage: bool


QUICK_QUOTE_TEMPLATES: Dict[TemplateId, QuickQuoteTemplateDefinition] = {
    TemplateId.ANALOG_CAMERA: QuickQuoteTemplateDefinition(
        template_id=TemplateId.ANALOG_CAMERA,
        display_name="Analog Kamera Sistemi",
        category="Kamera",
        subsystem="Analog Kamera",
        required_inputs=["camera_qty", "recording_days", "cable_type"],
        supports_poe=False,
        supports_storage=True,
    ),
    TemplateId.IP_CAMERA: QuickQuoteTemplateDefinition(
        template_id=TemplateId.IP_CAMERA,
        display_name="IP Kamera Sistemi",
        category="Kamera",
        subsystem="IP Kamera",
        required_inputs=["camera_qty", "recording_days", "cable_type", "include_poe_switch"],
        supports_poe=True,
        supports_storage=True,
    ),
    TemplateId.TWO_WIRE_INTERCOM: QuickQuoteTemplateDefinition(
        template_id=TemplateId.TWO_WIRE_INTERCOM,
        display_name="2 Kablolu İnterkom Sistemi",
        category="İnterkom",
        subsystem="2 Kablolu İnterkom",
        required_inputs=["monitor_qty", "entrance_qty"],
        supports_poe=False,
        supports_storage=False,
    ),
    TemplateId.IP_INTERCOM: QuickQuoteTemplateDefinition(
        template_id=TemplateId.IP_INTERCOM,
        display_name="IP İnterkom Sistemi",
        category="İnterkom",
        subsystem="IP İnterkom",
        required_inputs=["monitor_qty", "entrance_qty", "poe_switch_type", "cable_type"],
        supports_poe=True,
        supports_storage=False,
    ),
    TemplateId.SIP_INTERCOM: QuickQuoteTemplateDefinition(
        template_id=TemplateId.SIP_INTERCOM,
        display_name="SIP İnterkom Sistemi",
        category="İnterkom",
        subsystem="SIP İnterkom",
        required_inputs=["monitor_qty", "entrance_qty", "poe_switch_type", "cable_type"],
        supports_poe=True,
        supports_storage=False,
    ),
    TemplateId.WIRED_ALARM: QuickQuoteTemplateDefinition(
        template_id=TemplateId.WIRED_ALARM,
        display_name="Kablolu Alarm Sistemi",
        category="Alarm",
        subsystem="Kablolu Alarm",
        required_inputs=["detector_qty", "keypad_qty", "siren_qty"],
        supports_poe=False,
        supports_storage=False,
    ),
    TemplateId.WIRELESS_ALARM: QuickQuoteTemplateDefinition(
        template_id=TemplateId.WIRELESS_ALARM,
        display_name="Kablosuz Alarm Sistemi",
        category="Alarm",
        subsystem="Kablosuz Alarm",
        required_inputs=["detector_qty", "keypad_qty", "siren_qty"],
        supports_poe=False,
        supports_storage=False,
    ),
    TemplateId.ADDRESSABLE_FIRE: QuickQuoteTemplateDefinition(
        template_id=TemplateId.ADDRESSABLE_FIRE,
        display_name="Adresli Yangın Sistemi",
        category="Yangın",
        subsystem="Adresli Yangın",
        required_inputs=["detector_qty", "button_qty", "siren_qty"],
        supports_poe=False,
        supports_storage=False,
    ),
    TemplateId.CONVENTIONAL_FIRE: QuickQuoteTemplateDefinition(
        template_id=TemplateId.CONVENTIONAL_FIRE,
        display_name="Konvansiyonel Yangın Sistemi",
        category="Yangın",
        subsystem="Konvansiyonel Yangın",
        required_inputs=["detector_qty", "button_qty", "siren_qty"],
        supports_poe=False,
        supports_storage=False,
    ),
}


def get_all_template_definitions() -> List[QuickQuoteTemplateDefinition]:
    """Tüm kayıtlı 9 şablon tanımını liste olarak döner."""
    return list(QUICK_QUOTE_TEMPLATES.values())
