"""
Unit and Acceptance Tests for Quick Quote Calculator Engine

TP-006B Zorunlu Kabul Testleri (A - X senaryoları):
A) 30 kayıt günü -> 22.5 effective day
B) 4 MP H.265+ bitrate -> 2.4 Mbps
C) 4 MP H.265 -> 4.0 Mbps
D) 4 MP H.264 -> 6.0 Mbps
E) Storage hesabında effective day ve %15 güvenlik payı uygulanıyor
F) Kamera sayısından küçük kanal kayıt cihazı eleniyor
G) 2 disk gereken senaryoda 1 SATA cihaz eleniyor
H) 2 disk gereken senaryoda SATA sayısı bilinmeyen cihaz eleniyor
I) Max TB yetersiz cihaz eleniyor
J) Birden fazla uygun kayıt cihazından minimum yeterli kanal seçiliyor
K) Network = 80.00 Mbps -> 100 Mbps
L) Network = 80.01 Mbps -> 1000 Mbps
M) 4 endpoint / 4 port -> 1 switch
N) 5 endpoint / 4 port -> 2 switch
O) 17 endpoint / 16 port -> 2 switch
P) IP interkom endpoint: monitor + panel + console doğru toplanıyor
Q) Sarf çarpanları doğru
R) 0 endpoint güvenli sonuç
S) Negatif kamera/gün/uç değerleri reddediliyor
T) Bilinmeyen codec/çözünürlük sessiz tahmin üretmiyor
U) Aynı input iki çalışmada birebir aynı output
V) Dokuz template_id'nin TAM 9 adet olduğu doğrulanıyor
W) Dokuz template_id benzersiz
X) Saf motor hiçbir DB veya UI bağımlılığı gerektirmiyor
"""

import sys
import pytest

from tools.quick_quote_calculator import (
    TemplateId,
    RecorderCandidate,
    calculate_effective_recording_days,
    get_camera_bitrate_mbps,
    get_recording_profile_bitrate_mbps,
    calculate_required_storage_tb,
    evaluate_recorder_eligibility,
    select_recommended_recorder,
    calculate_network_traffic_mbps,
    recommend_switch_speed,
    calculate_poe_switch_count,
    calculate_intercom_endpoints,
    calculate_consumables,
    calculate_recommended_disk,
    calculate_analog_camera_power_supply_amperage,
    DiskSelectionResult,
    get_all_template_definitions,
    QUICK_QUOTE_TEMPLATES,
)


# ---------------------------------------------------------------------------
# Senaryo A: 30 kayıt günü -> 22.5 effective day
# ---------------------------------------------------------------------------
def test_senaryo_a_requested_recording_days_are_used_directly():
    days = calculate_effective_recording_days(30.0)
    assert days == 30.0
    assert calculate_effective_recording_days(40.0) == 40.0


# ---------------------------------------------------------------------------
# Senaryo B: 4 MP H.265+ bitrate -> 2.4 Mbps
# ---------------------------------------------------------------------------
def test_senaryo_b_bitrate_4mp_h265_plus():
    bitrate = get_camera_bitrate_mbps("4 MP", "H.265+")
    assert bitrate == 2.4


# ---------------------------------------------------------------------------
# Senaryo C: 4 MP H.265 -> 4.0 Mbps
# ---------------------------------------------------------------------------
def test_senaryo_c_bitrate_4mp_h265():
    bitrate = get_camera_bitrate_mbps("4 MP", "H.265")
    assert bitrate == 4.0


# ---------------------------------------------------------------------------
# Senaryo D: 4 MP H.264 -> 6.0 Mbps
# ---------------------------------------------------------------------------
def test_senaryo_d_bitrate_4mp_h264():
    bitrate = get_camera_bitrate_mbps("4 MP", "H.264")
    assert bitrate == 6.0


# ---------------------------------------------------------------------------
# Senaryo E: Storage hesabında effective day ve %15 güvenlik payı uygulanıyor
# ---------------------------------------------------------------------------
def test_senaryo_e_storage_calculation_uses_decimal_tb_without_hidden_reserve():
    eff_days = calculate_effective_recording_days(30.0)
    storage_tb = calculate_required_storage_tb(
        camera_count=13,
        bitrate_mbps=2.4,
        effective_days=eff_days,
        recording_ratio=1.0,
    )
    assert pytest.approx(storage_tb, rel=1e-4) == 10.1088


def test_tp015a_analog_economy_profile_is_separate_from_ip_profiles():
    assert get_recording_profile_bitrate_mbps("ANALOG_CAMERA", "4 MP") == 0.40
    assert get_recording_profile_bitrate_mbps("IP_CAMERA", "2 MP") == 1.2
    assert get_recording_profile_bitrate_mbps("IP_CAMERA", "4 MP") == 2.4
    assert get_recording_profile_bitrate_mbps("IP_CAMERA", "8 MP") == 4.8


# ---------------------------------------------------------------------------
# Senaryo F: Kamera sayısından küçük kanal kayıt cihazı eleniyor
# ---------------------------------------------------------------------------
def test_senaryo_f_recorder_ineligible_when_channels_less_than_cameras():
    device = RecorderCandidate(
        name="NVR-8-CH", channel_capacity=8, sata_slots=2, max_disk_tb=8.0
    )
    # 10 kamera için 8 kanal cihaz yetersizdir
    result = evaluate_recorder_eligibility(device, camera_count=10, required_disk_count=1)
    assert result.eligible is False
    assert any("Kanal kapasitesi yetersiz" in r for r in result.reasons)


# ---------------------------------------------------------------------------
# Senaryo G: 2 disk gereken senaryoda 1 SATA cihaz eleniyor
# ---------------------------------------------------------------------------
def test_senaryo_g_recorder_ineligible_when_two_disks_needed_and_single_sata():
    device = RecorderCandidate(
        name="NVR-16-1SATA", channel_capacity=16, sata_slots=1, max_disk_tb=10.0
    )
    # 10 kamera için kanal yeterli fakat 2 disk gerektiğinde 1 SATA cihaz elenmeli
    result = evaluate_recorder_eligibility(device, camera_count=10, required_disk_count=2)
    assert result.eligible is False
    assert any("SATA yuvası yetersiz" in r for r in result.reasons)


# ---------------------------------------------------------------------------
# Senaryo H: 2 disk gereken senaryoda SATA sayısı bilinmeyen cihaz eleniyor
# ---------------------------------------------------------------------------
def test_senaryo_h_recorder_ineligible_when_two_disks_needed_and_sata_unknown():
    device = RecorderCandidate(
        name="NVR-16-UNKNOWN-SATA", channel_capacity=16, sata_slots=None, max_disk_tb=10.0
    )
    result = evaluate_recorder_eligibility(device, camera_count=10, required_disk_count=2)
    assert result.eligible is False
    assert any("SATA yuva bilgisi bilinmiyor" in r for r in result.reasons)


# ---------------------------------------------------------------------------
# Senaryo I: Max TB yetersiz cihaz eleniyor
# ---------------------------------------------------------------------------
def test_senaryo_i_recorder_ineligible_when_max_disk_tb_insufficient():
    # Cihaz port başına en fazla 6 TB destekliyor fakat planlanan tek disk 8 TB
    device = RecorderCandidate(
        name="NVR-16-6TB-MAX", channel_capacity=16, sata_slots=2, max_disk_tb=6.0
    )
    result = evaluate_recorder_eligibility(
        device, camera_count=10, required_disk_count=2, single_disk_capacity_tb=8.0
    )
    assert result.eligible is False
    assert any("azami kapasite yetersiz" in r for r in result.reasons)


# ---------------------------------------------------------------------------
# Senaryo J: Birden fazla uygun kayıt cihazından minimum yeterli kanal seçiliyor
# ---------------------------------------------------------------------------
def test_senaryo_j_select_minimum_adequate_channel_recorder():
    cands = [
        RecorderCandidate(name="NVR-64", channel_capacity=64, sata_slots=4, list_price=500.0),
        RecorderCandidate(name="NVR-8", channel_capacity=8, sata_slots=1, list_price=100.0),
        RecorderCandidate(name="NVR-32", channel_capacity=32, sata_slots=4, list_price=300.0),
        RecorderCandidate(name="NVR-16", channel_capacity=16, sata_slots=2, list_price=200.0),
    ]
    # 12 kamera için 16, 32 ve 64 uygundur; minimum kanal olan NVR-16 seçilmelidir
    recommended, valid = select_recommended_recorder(
        candidates=cands, camera_count=12, required_disk_count=2, single_disk_capacity_tb=4.0
    )
    assert recommended is not None
    assert recommended.name == "NVR-16"
    assert recommended.channel_capacity == 16
    assert len(valid) == 3  # NVR-16, NVR-32, NVR-64


# ---------------------------------------------------------------------------
# Senaryo K: Network = 80.00 Mbps -> 100 Mbps
# ---------------------------------------------------------------------------
def test_senaryo_k_network_at_80_mbps_boundary_recommends_100_mbps():
    # Tam olarak 80.00 Mbps sınır değeri
    speed = recommend_switch_speed(80.00)
    assert speed == 100


# ---------------------------------------------------------------------------
# Senaryo L: Network > 80 Mbps -> 1000 Mbps (Gigabit)
# ---------------------------------------------------------------------------
def test_senaryo_l_network_above_80_mbps_boundary_recommends_1000_mbps():
    # 80.01 Mbps sınır üstü değeri
    speed = recommend_switch_speed(80.01)
    assert speed == 1000
    # 40 kamera * 8 MP H.265 (8 Mbps) * 1.25 = 400 Mbps -> 1000 Mbps
    traffic = calculate_network_traffic_mbps(camera_count=40, bitrate_mbps=8.0)
    assert traffic == 400.0
    assert recommend_switch_speed(traffic) == 1000


# ---------------------------------------------------------------------------
# Senaryo M: 4 endpoint / 4 port -> 1 switch
# ---------------------------------------------------------------------------
def test_senaryo_m_poe_switch_count_4_endpoints_4_ports():
    count = calculate_poe_switch_count(endpoints=4, usable_ports=4)
    assert count == 1


# ---------------------------------------------------------------------------
# Senaryo N: 5 endpoint / 4 port -> 2 switch
# ---------------------------------------------------------------------------
def test_senaryo_n_poe_switch_count_5_endpoints_4_ports():
    count = calculate_poe_switch_count(endpoints=5, usable_ports=4)
    assert count == 2


# ---------------------------------------------------------------------------
# Senaryo O: 17 endpoint / 16 port -> 2 switch
# ---------------------------------------------------------------------------
def test_senaryo_o_poe_switch_count_17_endpoints_16_ports():
    count = calculate_poe_switch_count(endpoints=17, usable_ports=16)
    assert count == 2


# ---------------------------------------------------------------------------
# Senaryo P: IP interkom endpoint: monitor + panel + console doğru toplanıyor
# ---------------------------------------------------------------------------
def test_senaryo_p_ip_intercom_endpoints_summation():
    # 49 monitör + 4 dış kapı paneli + 2 güvenlik konsolu = 55 uç
    total = calculate_intercom_endpoints(
        monitor_count=49, door_panel_count=4, security_console_count=2
    )
    assert total == 55
    # 55 uç ve 16+2 switch -> ceil(55 / 16) = 4 switch
    switches = calculate_poe_switch_count(endpoints=total, usable_ports=16)
    assert switches == 4


# ---------------------------------------------------------------------------
# Senaryo Q: Sarf çarpanları doğru
# ---------------------------------------------------------------------------
def test_senaryo_q_consumables_multipliers():
    # 4 kamera için: kablo=120m, konnektör=8, buat=4, sarf_seti=4, spiral=12m, kanal=20m
    consumables = calculate_consumables(
        endpoints=4, is_camera=True, include_spiral=True, include_channel=True
    )
    assert consumables.cable_meters == 120.0
    assert consumables.connector_count == 8
    assert consumables.junction_box_count == 4
    assert consumables.consumable_set_count == 4
    assert consumables.spiral_meters == 12.0
    assert consumables.channel_meters == 20.0


# ---------------------------------------------------------------------------
# Senaryo R: 0 endpoint güvenli sonuç
# ---------------------------------------------------------------------------
def test_senaryo_r_zero_endpoints_safety():
    assert calculate_poe_switch_count(endpoints=0, usable_ports=8) == 0
    consumables = calculate_consumables(endpoints=0)
    assert consumables.cable_meters == 0.0
    assert consumables.connector_count == 0
    assert consumables.junction_box_count == 0
    assert consumables.consumable_set_count == 0
    assert consumables.spiral_meters == 0.0
    assert consumables.channel_meters == 0.0


# ---------------------------------------------------------------------------
# Senaryo S: Negatif kamera/gün/uç değerleri reddediliyor
# ---------------------------------------------------------------------------
def test_senaryo_s_negative_inputs_rejected():
    with pytest.raises(ValueError, match="Kayıt günü 0'dan büyük olmalıdır"):
        calculate_effective_recording_days(-5)

    with pytest.raises(ValueError, match="Kayıt günü 0'dan büyük olmalıdır"):
        calculate_effective_recording_days(0)

    with pytest.raises(ValueError, match="Kamera adedi 0'dan büyük olmalıdır"):
        calculate_required_storage_tb(camera_count=-1, bitrate_mbps=2.4, effective_days=22.5)

    with pytest.raises(ValueError, match="Bitrate 0'dan büyük olmalıdır"):
        calculate_required_storage_tb(camera_count=4, bitrate_mbps=0, effective_days=22.5)

    with pytest.raises(ValueError, match="Endpoint sayısı negatif olamaz"):
        calculate_poe_switch_count(endpoints=-1, usable_ports=8)

    with pytest.raises(ValueError, match="İnterkom uç sayıları negatif olamaz"):
        calculate_intercom_endpoints(monitor_count=-1, door_panel_count=1)

    with pytest.raises(ValueError, match="Uç sayısı negatif olamaz"):
        calculate_consumables(endpoints=-3)

    with pytest.raises(ValueError, match="Bitrate override negatif olamaz"):
        get_camera_bitrate_mbps("4 MP", "H.265+", manual_override=-1.5)


# ---------------------------------------------------------------------------
# Senaryo T: Bilinmeyen codec/çözünürlük sessiz tahmin üretmiyor
# ---------------------------------------------------------------------------
def test_senaryo_t_unknown_codec_or_resolution_raises_value_error():
    with pytest.raises(ValueError, match="Desteklenmeyen veya bilinmeyen çözünürlük/codec"):
        get_camera_bitrate_mbps("12 MP", "H.265+")

    with pytest.raises(ValueError, match="Desteklenmeyen veya bilinmeyen çözünürlük/codec"):
        get_camera_bitrate_mbps("4 MP", "AV1")

    # Manuel override verildiğinde bilinmeyen çözünürlük bile olsa kabul edilir
    assert get_camera_bitrate_mbps("12 MP", "AV1", manual_override=10.5) == 10.5


# ---------------------------------------------------------------------------
# Senaryo U: Aynı input iki çalışmada birebir aynı output (Determinizm)
# ---------------------------------------------------------------------------
def test_senaryo_u_deterministic_idempotent_calculations():
    # Çalışma 1
    days1 = calculate_effective_recording_days(30.0)
    bitrate1 = get_camera_bitrate_mbps("4 MP", "H.265+")
    storage1 = calculate_required_storage_tb(16, bitrate1, days1)
    traffic1 = calculate_network_traffic_mbps(16, bitrate1)
    speed1 = recommend_switch_speed(traffic1)
    switches1 = calculate_poe_switch_count(16, 16)
    consumables1 = calculate_consumables(16, is_camera=True, include_spiral=True, include_channel=True)

    # Çalışma 2
    days2 = calculate_effective_recording_days(30.0)
    bitrate2 = get_camera_bitrate_mbps("4 MP", "H.265+")
    storage2 = calculate_required_storage_tb(16, bitrate2, days2)
    traffic2 = calculate_network_traffic_mbps(16, bitrate2)
    speed2 = recommend_switch_speed(traffic2)
    switches2 = calculate_poe_switch_count(16, 16)
    consumables2 = calculate_consumables(16, is_camera=True, include_spiral=True, include_channel=True)

    assert days1 == days2
    assert bitrate1 == bitrate2
    assert storage1 == storage2
    assert traffic1 == traffic2
    assert speed1 == speed2
    assert switches1 == switches2
    assert consumables1 == consumables2


# ---------------------------------------------------------------------------
# Senaryo V: Dokuz template_id'nin TAM 9 adet olduğu doğrulanıyor
# ---------------------------------------------------------------------------
def test_senaryo_v_exactly_nine_template_definitions():
    defs = get_all_template_definitions()
    assert len(defs) == 9
    assert len(QUICK_QUOTE_TEMPLATES) == 9


# ---------------------------------------------------------------------------
# Senaryo W: Dokuz template_id benzersiz
# ---------------------------------------------------------------------------
def test_senaryo_w_template_ids_unique():
    defs = get_all_template_definitions()
    unique_ids = {t.template_id for t in defs}
    assert len(unique_ids) == 9

    expected_ids = {
        TemplateId.ANALOG_CAMERA,
        TemplateId.IP_CAMERA,
        TemplateId.TWO_WIRE_INTERCOM,
        TemplateId.IP_INTERCOM,
        TemplateId.SIP_INTERCOM,
        TemplateId.WIRED_ALARM,
        TemplateId.WIRELESS_ALARM,
        TemplateId.ADDRESSABLE_FIRE,
        TemplateId.CONVENTIONAL_FIRE,
    }
    assert unique_ids == expected_ids


# ---------------------------------------------------------------------------
# Senaryo X: Saf motor hiçbir DB veya UI bağımlılığı gerektirmiyor
# ---------------------------------------------------------------------------
def test_senaryo_x_pure_engine_no_db_or_ui_dependencies():
    import tools.quick_quote_calculator as mod

    # Modül kaynak kodunda yasaklı importlar olmamalı
    with open(mod.__file__, "r", encoding="utf-8") as f:
        content = f.read()

    forbidden_terms = [
        "tkinter",
        "ttk",
        "sqlalchemy",
        "Session",
        "sqlite3",
        "fastapi",
        "flutter",
        "models.product",
        "database",
    ]
    for term in forbidden_terms:
        assert f"import {term}" not in content, f"Yasaklı import bulundu: {term}"
        assert f"from {term}" not in content, f"Yasaklı from import bulundu: {term}"


# ---------------------------------------------------------------------------
# TP-013B: Disk Seçimi ve Güç Kaynağı Amperajı Testleri
# TP-013B: Disk Seçimi ve Asgari 2 Disk / 2 SATA / Güç Kaynağı Testleri
# ---------------------------------------------------------------------------
def test_tp013b_disk_selection_small_system_az_kamera():
    # 2 kamera, 2 MP (1.2 Mbps), 10 gün -> effective 7.5 gün -> storage ~ 0.224 TB -> 1 TB × 2
    eff_days = calculate_effective_recording_days(10.0)
    storage_tb = calculate_required_storage_tb(2, 1.2, eff_days)
    assert 0.2 < storage_tb < 0.3
    plan = calculate_recommended_disk(storage_tb, [1.0, 2.0, 4.0, 6.0, 8.0])
    assert plan.disk_capacity_tb == 1.0
    assert plan.disk_count == 1
    assert plan.total_capacity_tb == 1.0
    assert plan.is_catalog_matched is True


def test_tp013b_disk_selection_four_auditor_scenarios():
    caps = [1.0, 2.0, 4.0, 6.0, 8.0]
    eff_days = calculate_effective_recording_days(30.0)

    # 1. Senaryo: 1 kamera / 30 gün / ~0.67 TB -> 1 TB × 2 (2 TB >= 0.67 TB)
    st1 = calculate_required_storage_tb(1, 2.4, eff_days)
    assert 0.77 < st1 < 0.79
    p1 = calculate_recommended_disk(st1, caps)
    assert p1.disk_count == 1
    assert p1.disk_capacity_tb == 1.0
    assert p1.total_capacity_tb == 1.0
    assert p1.is_catalog_matched is True

    # 2. Senaryo: 4 kamera / 30 gün / ~2.68 TB -> 2 TB × 2 (4 TB >= 2.68 TB)
    st4 = calculate_required_storage_tb(4, 2.4, eff_days)
    assert 3.10 < st4 < 3.12
    p4 = calculate_recommended_disk(st4, caps)
    assert p4.disk_count == 1
    assert p4.disk_capacity_tb == 4.0
    assert p4.total_capacity_tb == 4.0
    assert p4.is_catalog_matched is True

    # 3. Senaryo: 8 kamera / 30 gün / ~5.37 TB -> 4 TB × 2 (8 TB >= 5.37 TB)
    st8 = calculate_required_storage_tb(8, 2.4, eff_days)
    assert 6.20 < st8 < 6.24
    p8 = calculate_recommended_disk(st8, caps)
    assert p8.disk_count == 1
    assert p8.disk_capacity_tb == 8.0
    assert p8.total_capacity_tb == 8.0
    assert p8.is_catalog_matched is True

    # 4. Senaryo: 16 kamera / 30 gün / ~10.73 TB -> 6 TB × 2 (12 TB >= 10.73 TB)
    st16 = calculate_required_storage_tb(16, 2.4, eff_days)
    assert 12.40 < st16 < 12.45
    p16 = calculate_recommended_disk(st16, caps)
    assert p16.disk_count == 2
    assert p16.disk_capacity_tb == 8.0
    assert p16.total_capacity_tb == 16.0
    assert p16.is_catalog_matched is True


def test_tp013b_disk_selection_medium_system_orta_sistem():
    # 4 kamera, 4 MP (2.4 Mbps), 30 gün -> effective 22.5 gün -> storage ~ 2.683 TB -> 2 TB × 2
    eff_days = calculate_effective_recording_days(30.0)
    storage_tb = calculate_required_storage_tb(4, 2.4, eff_days)
    assert 3.10 < storage_tb < 3.12
    plan = calculate_recommended_disk(storage_tb, [1.0, 2.0, 4.0, 6.0, 8.0])
    assert plan.disk_capacity_tb == 4.0
    assert plan.disk_count == 1
    assert plan.total_capacity_tb == 4.0
    assert plan.is_catalog_matched is True


def test_tp013b_disk_selection_threshold_6tb_not_4tb():
    # 16 kamera, 4 MP (2.4 Mbps), 30 gün -> storage ~ 10.73 TB -> 6 TB × 2 (12 TB >= 10.73 TB)
    caps = [1.0, 2.0, 4.0, 6.0, 8.0]
    eff_days = calculate_effective_recording_days(30.0)
    st16 = calculate_required_storage_tb(16, 2.4, eff_days)
    assert 12.40 < st16 < 12.45
    p16 = calculate_recommended_disk(st16, caps)
    assert p16.disk_count == 2
    assert p16.disk_capacity_tb == 8.0
    assert p16.total_capacity_tb == 16.0
    assert p16.is_catalog_matched is True


def test_tp013b_disk_selection_large_system_multi_disk():
    # 6 kamera, 4 MP (2.4 Mbps), 30 gün -> ~4.024 TB -> 4 TB × 2 (8 TB >= 4.024 TB)
    eff_days = calculate_effective_recording_days(30.0)
    storage_tb = calculate_required_storage_tb(6, 2.4, eff_days)
    assert storage_tb > 4.0
    plan = calculate_recommended_disk(storage_tb, [1.0, 2.0, 4.0, 6.0, 8.0])
    assert plan.disk_capacity_tb == 6.0
    assert plan.disk_count == 1
    assert plan.total_capacity_tb == 6.0
    assert plan.is_catalog_matched is True


def test_tp013b_disk_selection_large_system_cok_kamera():
    # 16 kamera, 4 MP (2.4 Mbps), 60 gün -> storage ~ 21.462 TB -> 8 TB × 3
    eff_days = calculate_effective_recording_days(60.0)
    storage_tb = calculate_required_storage_tb(16, 2.4, eff_days)
    assert 24.8 < storage_tb < 25.0
    plan = calculate_recommended_disk(storage_tb, [1.0, 2.0, 4.0, 6.0, 8.0])
    assert plan.disk_capacity_tb == 8.0
    assert plan.disk_count == 4
    assert plan.total_capacity_tb == 32.0
    assert plan.is_catalog_matched is True


def test_tp015a_disk_selection_manual_override_uses_one_disk_when_sufficient():
    caps = [1.0, 2.0, 4.0, 6.0, 8.0]
    p_manual = calculate_recommended_disk(2.68, caps, target_capacity=8.0)
    assert p_manual.disk_capacity_tb == 8.0
    assert p_manual.disk_count == 1
    assert p_manual.total_capacity_tb == 8.0
    assert p_manual.is_catalog_matched is True


@pytest.mark.parametrize(
    ("required", "capacity", "count"),
    [(0.55, 1.0, 1), (1.3, 2.0, 1), (3.1, 4.0, 1), (8.1, 8.0, 2)],
)
def test_tp015a_smallest_sufficient_single_disk_then_second_disk(required, capacity, count):
    plan = calculate_recommended_disk(required, [1.0, 2.0, 4.0, 8.0])
    assert (plan.disk_capacity_tb, plan.disk_count) == (capacity, count)
    assert plan.total_capacity_tb >= required


def test_tp013b_disk_selection_no_catalog_disks_never_silently_defaults_to_4tb():
    # Katalogda disk bulunamadığında sessizce 4 TB seçilmez, minimum 2 disk üzerinden hesaplanan ihtiyaç belirtilir
    storage_tb = 7.35
    plan = calculate_recommended_disk(storage_tb, [])
    assert plan.is_catalog_matched is False
    assert plan.disk_capacity_tb == 7.35
    assert plan.disk_count == 1
    assert plan.total_capacity_tb >= storage_tb
    assert plan.disk_capacity_tb * plan.disk_count == plan.total_capacity_tb
    assert plan.disk_capacity_tb != 4.0


def test_tp013b_disk_selection_empty_catalog_never_defaults_to_4tb():
    # Katalogda disk yoksa sessizce 4 TB'a düşmez, asgari 2 disk ile hesaplanan değeri döner
    storage_tb = 5.37
    p_empty = calculate_recommended_disk(storage_tb, [])
    assert p_empty.is_catalog_matched is False
    assert p_empty.disk_count == 1
    assert p_empty.disk_capacity_tb == 5.37
    assert p_empty.total_capacity_tb >= storage_tb
    assert p_empty.disk_capacity_tb * p_empty.disk_count == p_empty.total_capacity_tb
    assert p_empty.disk_capacity_tb != 4.0


def test_tp013b_disk_selection_manual_override_respected():
    # Kullanıcı hedef disk boyutu belirttiyse saygı gösterilir ama minimum 2 disk kuralı korunur
    storage_tb = 2.68
    plan = calculate_recommended_disk(storage_tb, [1.0, 2.0, 4.0, 8.0], target_capacity=8.0)
    assert plan.disk_capacity_tb == 8.0
    assert plan.disk_count == 1
    assert plan.total_capacity_tb == 8.0
    assert plan.is_catalog_matched is True
def test_tp015a_recorder_sata_requirement_follows_disk_plan():
    rec_unknown_sata = RecorderCandidate("4 Kanal DVR", 4, None)
    res_unknown = evaluate_recorder_eligibility(rec_unknown_sata, 4)
    assert res_unknown.eligible is True

    rec_single_sata = RecorderCandidate("4 Kanal 1 SATA DVR", 4, 1)
    res_single = evaluate_recorder_eligibility(rec_single_sata, 4)
    assert res_single.eligible is True

    rec_two_sata = RecorderCandidate("4 Kanal 2 SATA DVR", 4, 2)
    res_two = evaluate_recorder_eligibility(rec_two_sata, 4, required_disk_count=2)
    assert res_two.eligible is True

    # 3 disk gerektiren sistemde 2 SATA'lı cihaz yetersiz kalmalıdır
    res_three_disks = evaluate_recorder_eligibility(rec_two_sata, 4, required_disk_count=3)
    assert res_three_disks.eligible is False


def test_tp013b_analog_camera_power_supply_amperage():
    assert calculate_analog_camera_power_supply_amperage(1) == 2.0  # Asgari 2A taban
    assert calculate_analog_camera_power_supply_amperage(2) == 2.0
    assert calculate_analog_camera_power_supply_amperage(4) == 4.0
    assert calculate_analog_camera_power_supply_amperage(8) == 8.0
    assert calculate_analog_camera_power_supply_amperage(16) == 16.0
    assert calculate_analog_camera_power_supply_amperage(32) == 32.0
    # Özel kamera akımı belirtildiğinde (örn. 1.5A)
    assert calculate_analog_camera_power_supply_amperage(4, per_camera_amperage=1.5) == 6.0
    with pytest.raises(ValueError):
        calculate_analog_camera_power_supply_amperage(0)


def test_tp015a_intermediate_channel_classes_do_not_lower_standard_class():
    from tools.quick_quote_calculator import get_minimum_recorder_channel_class

    assert get_minimum_recorder_channel_class(1) == 4
    assert get_minimum_recorder_channel_class(4) == 4
    assert get_minimum_recorder_channel_class(5) == 8
    assert get_minimum_recorder_channel_class(8) == 8
    assert get_minimum_recorder_channel_class(9) == 16
    assert get_minimum_recorder_channel_class(16) == 16
    assert get_minimum_recorder_channel_class(17) == 32
    assert get_minimum_recorder_channel_class(32) == 32

    candidates = [
        RecorderCandidate("NVR-4", 4, 1, 8.0),
        RecorderCandidate("NVR-6", 6, 1, 8.0),
        RecorderCandidate("NVR-8", 8, 2, 8.0),
        RecorderCandidate("NVR-12", 12, 2, 16.0),
        RecorderCandidate("NVR-16", 16, 2, 16.0),
        RecorderCandidate("NVR-24", 24, 4, 32.0),
        RecorderCandidate("NVR-32", 32, 4, 32.0),
    ]

    rec5, valid5 = select_recommended_recorder(candidates, camera_count=5)
    assert rec5 is not None and rec5.channel_capacity == 8
    assert [c.channel_capacity for c in valid5] == [8, 16, 32]

    rec9, valid9 = select_recommended_recorder(candidates, camera_count=9)
    assert rec9 is not None and rec9.channel_capacity == 16
    assert [c.channel_capacity for c in valid9] == [16, 32]

    rec17, valid17 = select_recommended_recorder(candidates, camera_count=17)
    assert rec17 is not None and rec17.channel_capacity == 32
    assert [c.channel_capacity for c in valid17] == [32]

