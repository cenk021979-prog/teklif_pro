from __future__ import annotations

import asyncio
import json
from unittest.mock import AsyncMock, patch

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.database import Base, get_session
from app.main import create_app
from app.models.product import Product
from app.schemas.quick_quote import QuickQuoteRequest


@pytest.fixture
def client():
    engine = create_async_engine("sqlite+aiosqlite:///:memory:", poolclass=StaticPool)
    sessions = async_sessionmaker(engine, expire_on_commit=False)

    async def initialize():
        async with engine.begin() as connection:
            await connection.run_sync(Base.metadata.create_all)

    asyncio.run(initialize())
    app = create_app()

    async def override_session():
        async with sessions() as session:
            yield session

    app.dependency_overrides[get_session] = override_session
    with TestClient(app) as test_client:
        yield test_client
    asyncio.run(engine.dispose())


def product(client, name, **values):
    response = client.post("/api/v1/products", json={"name": name, **values})
    assert response.status_code == 201, response.text
    return response.json()["id"]


def preview(client, template="IP_CAMERA", **values):
    response = client.post("/api/v1/quick-quotes/preview", json={"template_id": template, **values})
    assert response.status_code == 200, response.text
    return response.json()


def by_key(result):
    return {line["key"]: line for line in result["lines"]}


def ids(line):
    return {candidate["id"] for candidate in line["candidates"]}


def test_nine_templates_and_read_only_preview(client):
    response = client.get("/api/v1/quick-quotes/templates")
    assert response.status_code == 200
    templates = response.json()
    assert len(templates) == len({t["template_id"] for t in templates}) == 9
    assert set(templates[0]) == {"template_id", "display_name", "category", "supports_poe", "supports_storage"}
    with patch("sqlalchemy.ext.asyncio.AsyncSession.commit", new_callable=AsyncMock) as commit:
        for template in templates:
            result = preview(client, template["template_id"])
            assert result["title"] == template["display_name"]
            assert result["lines"]
            assert all(not line["candidates"] and line["recommended_product_id"] is None for line in result["lines"])
            assert result["warnings"]
        commit.assert_not_called()
    assert client.get("/api/v1/products").json() == []
    assert client.get("/api/v1/quotes").json() == []


def test_camera_calculation_and_optional_consumables(client):
    result = preview(client, include_spiral=True, include_channel=True)
    summary = result["summary"]
    assert summary["requested_days"] == 30
    assert summary["effective_days"] == 30
    assert summary["bitrate_mbps"] == 2.4
    assert summary["storage_tb"] == pytest.approx(3.1104)
    assert summary["disk_count"] == 1
    assert summary["network_mbps"] == 12
    assert summary["switch_speed_mbps"] == 100
    assert summary["switch_count"] == 1
    lines = by_key(result)
    assert lines["camera"]["quantity"] == 4
    assert lines["camera_cable"]["quantity"] == 120
    assert lines["rj45"]["quantity"] == 8
    assert lines["camera_box"]["quantity"] == 4
    assert lines["camera_sundries"]["quantity"] == 4
    assert lines["spiral"]["quantity"] == 12
    assert lines["channel"]["quantity"] == 20
    assert lines["camera_cable"]["unit"] == "m"


def test_analog_roles_and_disabled_equipment(client):
    result = preview(client, "ANALOG_CAMERA", include_hdd=False, include_recorder=False)
    lines = by_key(result)
    assert not {"disk", "recorder", "rj45", "camera_poe_switch", "spiral", "channel"}.intersection(lines)
    assert lines["bnc"]["quantity"] == 8
    assert lines["power_jack"]["quantity"] == 4
    assert lines["power_supply"]["quantity"] == 1
    assert result["summary"]["disk_count"] == result["summary"]["switch_count"] == 0


def test_camera_recorder_hdd_candidates_are_not_mixed(client):
    camera = product(client, "4 MP IP Kamera", category="Kamera", technology="IP", description="4 mm sabit lens; montaj braketi, RJ45 ve 12 V güç kaynağı bağlantısı.")
    product(client, "4 MP IP Kamera Pasif", category="Kamera", technology="IP", is_active=False)
    analog = product(client, "Analog AHD Kamera", category="Kamera")
    recorder = product(client, "NVR 16 kanal", description="4 SATA; her disk max 8 TB; kayıt bant genişliği 160 Mbps")
    product(client, "NVR 8 kanal", description="4 SATA her disk max 8 TB")
    product(client, "NVR 16 kanal Tek Disk", description="1 SATA; her disk max 8 TB")
    product(client, "NVR 16 kanal Bilinmeyen SATA")
    product(client, "NVR 16 kanal Küçük Disk", description="4 SATA; her disk max 2 TB")
    product(client, "NVR 16 kanal Düşük Bant", description="4 SATA; kayıt bant genişliği 10 Mbps")
    product(client, "NVR Bilinmeyen Kanal", description="4 SATA; her disk max 8 TB")
    product(client, "DVR 16 kanal", description="4 SATA; her disk max 8 TB")
    disk = product(client, "4 TB Güvenlik HDD", list_price=100, price_currency="EUR")
    product(client, "8 TB Güvenlik HDD")
    product(client, "4 TB HDD Kutusu")
    product(client, "Kamera CAT6 kablosu", unit="m")
    result = preview(client, camera_qty=13)
    result = preview(client, camera_qty=13, disk_capacity_tb=4)
    lines = by_key(result)
    assert ids(lines["camera"]) == {camera}
    assert ids(lines["recorder"]) == {recorder}
    assert lines["recorder"]["recommended_product_id"] == recorder
    assert ids(lines["disk"]) == {disk}
    assert lines["disk"]["quantity"] == result["summary"]["disk_count"] == 3
    assert lines["disk"]["candidates"][0]["price_currency"] == "EUR"
    assert any("EUR" in warning and "kur" in warning for warning in result["warnings"])
    assert ids(by_key(preview(client, "ANALOG_CAMERA"))["camera"]) == {analog}


def test_tp015a_recorder_uses_smallest_sufficient_channel_class(client):
    four = product(client, "NVR 4 kanal G2", description="1 SATA; her disk max 8 TB; incoming bandwidth 40 Mbps")
    eight = product(client, "NVR 8 kanal G2", description="1 SATA; her disk max 8 TB; incoming bandwidth 80 Mbps")
    product(client, "4 TB Güvenlik HDD", description="4 TB Surveillance HDD")

    four_result = by_key(preview(client, camera_qty=4))["recorder"]
    five_result = by_key(preview(client, camera_qty=5))["recorder"]

    assert four_result["recommended_product_id"] == four
    assert five_result["recommended_product_id"] == eight


def test_tp015a_four_hghi_cameras_use_one_small_disk_for_thirty_days(client):
    disk = product(client, "1 TB Güvenlik HDD", description="1 TB Surveillance HDD")
    result = preview(client, "ANALOG_CAMERA", camera_qty=4, recording_days=30)
    line = by_key(result)["disk"]

    assert result["summary"]["bitrate_mbps"] == 0.40
    assert result["summary"]["storage_tb"] == pytest.approx(0.5184)
    assert result["summary"]["disk_count"] == 1
    assert result["summary"]["disk_capacity_tb"] == 1.0
    assert ids(line) == {disk}


def test_tp015a_current_camera_generation_precedes_old_reference(client):
    old = product(client, "DS-2CD1023G0-IUF", display_name="2 MP IP Kamera G0", category="Kamera", technology="IP", description="2 MP IP Kamera", list_price=40)
    current = product(client, "DS-2CD1023G2-LIUF", display_name="2 MP IP Kamera G2", category="Kamera", technology="IP", description="2 MP IP Kamera", list_price=45)
    line = by_key(preview(client, resolution="2 MP"))["camera"]
    assert line["recommended_product_id"] == current
    assert [candidate["id"] for candidate in line["candidates"]][:2] == [current, old]


def test_switch_port_and_speed_matching(client):
    eight = product(client, "8 Port PoE Switch 100 Mbps")
    gigabit = product(client, "8+2 Port PoE Switch Gigabit")
    product(client, "4 Port PoE Switch Gigabit")
    product(client, "PoE Switch Gigabit Bilinmeyen Port")
    product(client, "8 Port PoE Switch Bilinmeyen Hız")
    product(client, "NVR 16 kanal 8 Port PoE Switch Gigabit")
    result = preview(client, camera_qty=17, manual_bitrate_mbps=4)
    assert result["summary"]["network_mbps"] == 85
    assert result["summary"]["switch_speed_mbps"] == 1000
    assert result["summary"]["switch_count"] == 3
    assert ids(by_key(result)["camera_poe_switch"]) == {gigabit}
    assert ids(by_key(preview(client))["camera_poe_switch"]) == {eight, gigabit}


def test_intercom_endpoints_family_and_zero_roles(client):
    ip_monitor = product(client, "IP İnterkom Daire Monitörü")
    product(client, "SIP IP İnterkom Daire Monitörü")
    product(client, "2 Kablolu İnterkom Daire Monitörü")
    result = preview(client, "IP_INTERCOM", monitor_qty=13, entrance_qty=3, console_qty=2, poe_ports=8)
    lines = by_key(result)
    assert ids(lines["intercom_monitor"]) == {ip_monitor}
    assert result["summary"]["switch_count"] == 3
    assert result["summary"]["storage_tb"] is None
    assert lines["intercom_cable"]["quantity"] == 540
    assert lines["intercom_rj45"]["quantity"] == 36
    assert lines["intercom_sundries"]["quantity"] == 18
    assert "intercom_console" not in by_key(preview(client, "IP_INTERCOM", console_qty=0))
    assert set(by_key(preview(client, "TWO_WIRE_INTERCOM"))) == {"intercom_monitor", "intercom_panel"}


def test_fire_detector_base_and_alarm_family_do_not_mix(client):
    detector = product(client, "Adresli Yangın Dedektörü")
    base = product(client, "Adresli Yangın Dedektör Tabanı")
    product(client, "Konvansiyonel Yangın Dedektörü")
    alarm = product(client, "Kablolu Alarm Dedektörü")
    product(client, "Kablosuz Alarm Dedektörü")
    fire_lines = by_key(preview(client, "ADDRESSABLE_FIRE", detector_qty=7))
    assert ids(fire_lines["fire_detector"]) == {detector}
    assert ids(fire_lines["fire_base"]) == {base}
    assert fire_lines["fire_base"]["quantity"] == 7
    assert ids(by_key(preview(client, "WIRED_ALARM"))["alarm_detector"]) == {alarm}


def test_related_devices_in_description_do_not_change_primary_role(client):
    monitor = product(client, "IP İnterkom Daire Monitörü", description="Dış kapı paneli ve güvenlik konsolu bağlantısı.")
    panel = product(client, "Adresli Yangın Paneli", description="Yangın dedektörü, ihbar butonu ve siren bağlantısı.")
    intercom = by_key(preview(client, "IP_INTERCOM", console_qty=1))
    assert ids(intercom["intercom_monitor"]) == {monitor}
    assert not ids(intercom["intercom_panel"])
    assert not ids(intercom["intercom_console"])
    fire = by_key(preview(client, "ADDRESSABLE_FIRE"))
    assert ids(fire["fire_panel"]) == {panel}
    assert not ids(fire["fire_detector"])
    assert not ids(fire["fire_button"])
    assert not ids(fire["fire_siren"])


def test_cable_roll_is_not_priced_as_metre(client):
    cable = product(client, "CAT6 UUTP Kablo", unit="m")
    product(client, "CAT6 UUTP 305 Metre Kablo", unit="Kutu")
    product(client, "RJ45 CAT6 Konnektör", unit="Adet")
    assert ids(by_key(preview(client))["camera_cable"]) == {cable}


@pytest.mark.parametrize("values", [
    {"template_id": "UNKNOWN"}, {"camera_qty": -1}, {"camera_qty": 0},
    {"camera_qty": 1.5}, {"camera_qty": True}, {"camera_qty": "4"},
    {"camera_qty": 10001}, {"detector_qty": -1}, {"recording_days": 0},
    {"recording_days": -1}, {"recording_days": 3651}, {"recording_ratio": 0},
    {"recording_ratio": 1.01}, {"manual_bitrate_mbps": 0},
    {"manual_bitrate_mbps": -1}, {"manual_bitrate_mbps": 1001},
    {"disk_capacity_tb": 0}, {"poe_ports": 5}, {"poe_ports": "8"},
    {"include_hdd": "true"}, {"resolution": "3 MP"}, {"codec": "H.266"},
    {"unexpected": 1}, {"template_id": "IP_INTERCOM", "monitor_qty": 0, "entrance_qty": 0},
])
def test_invalid_inputs_are_422(client, values):
    response = client.post("/api/v1/quick-quotes/preview", json={"template_id": "IP_CAMERA", **values})
    assert response.status_code == 422, response.text


@pytest.mark.parametrize("field", ["recording_days", "recording_ratio", "manual_bitrate_mbps", "disk_capacity_tb", "camera_qty"])
@pytest.mark.parametrize("value", [float("nan"), float("inf"), float("-inf")])
def test_nonfinite_inputs_are_422_not_500(client, field, value):
    response = client.post("/api/v1/quick-quotes/preview", content=json.dumps({"template_id": "IP_CAMERA", field: value}), headers={"Content-Type": "application/json"})
    assert response.status_code == 422, response.text


# ---------------------------------------------------------------------------
# TP-013B Regresyon Testleri (A / B / C)
# ---------------------------------------------------------------------------
def test_tp013b_regression_a_power_supply_rejects_cameras_and_unrelated(client):
    # Kameraların teknik açıklamasındaki 'DC12V & PoE; *power supply no included' ifadesi
    # veya '12V DC besleme' güç kaynağı satırına ASLA aday getirmemelidir!
    cam1 = product(client, "DS-2CD1643G0-IZS/UK", category="Kamera ve Kayıt",
                   description="4MP Motorize Varifokal Bullet Kamera. DC12V & PoE. *power supply no included")
    cam2 = product(client, "DS-2CE16D0T-EXIPF", category="Kamera ve Kayıt",
                   description="Harici 1080p IR Bullet Kamera. 12 V DC besleme.")
    uhf = product(client, "STANDALONE UHF OGS (12 MT)", category="UHF",
                  description="12V güç kaynağı ile çalışan OGS okuyucu.")
    ps_2a = product(client, "12 V 2 Amp Güç Kaynağı", category="Buton & Adaptör")
    ps_5a = product(client, "12 V 5 Amp Güç Kaynağı", category="Buton & Adaptör")
    ps_10a = product(client, "12 V 10 Amp Güç Kaynağı", category="Buton & Adaptör")
    adaptor = product(client, "ADAPTÖR 12V 2A – MICRO", category="Uydu & TV Dağıtım")

    result = preview(client, "ANALOG_CAMERA", camera_qty=4)
    lines = by_key(result)
    ps_line = lines["power_supply"]
    candidate_ids = ids(ps_line)

    # Kamera ve UHF cihazları güç kaynağı adayı OLAMAZ!
    assert cam1 not in candidate_ids, "FAIL: DS-2CD kamera güç kaynağı satırına aday geldi!"
    assert cam2 not in candidate_ids, "FAIL: Analog kamera güç kaynağı satırına aday geldi!"
    assert uhf not in candidate_ids, "FAIL: UHF okuyucu güç kaynağı satırına aday geldi!"

    # Yalnız gerçek güç kaynağı/adaptör ürünleri gelebilmeli
    assert ps_2a not in candidate_ids, "FAIL: 2A guc kaynagi 4A gereksinimi olan sisteme aday geldi!"
    assert adaptor not in candidate_ids, "FAIL: 2A adaptor 4A gereksinimi olan sisteme aday geldi!"

    # 5A ve 10A guc kaynaklari yeterlidir ve aday listesinde kalir
    assert ps_5a in candidate_ids
    assert ps_10a in candidate_ids

    # 4 kamera icin (asgari 4A) en yakin yeterli 5A guc kaynagi onerilmeli
    assert ps_line["recommended_product_id"] == ps_5a


def test_tp013b_regression_a_power_supply_no_sufficient_candidate_leaves_none(client):
    # Katalogda yalniz yetersiz (ornegin 2A) guc kaynaklari varken:
    # 4 kamera (asgari 4A) icin hicbir yetersiz guc kaynagi otomatik secilmemeli,
    # aday listesi bos kalmali ve warning uretilmelidir.
    ps_2a = product(client, "12 V 2 Amp Mini Guc Kaynagi", category="Buton & Adaptor")

    result = preview(client, "ANALOG_CAMERA", camera_qty=4)
    lines = by_key(result)
    ps_line = lines["power_supply"]

    assert ps_2a not in ids(ps_line)
    assert len(ps_line["candidates"]) == 0
    assert ps_line["recommended_product_id"] is None
    assert any("uygun aktif katalog" in w for w in result["warnings"])


def test_tp013b_regression_b_consumables_no_duplicate_bnc_and_power_jack(client):
    # Analog kamerada BNC ve Power Jack kalemleri bağımsız ve mükerrersiz olmalıdır.
    # BNC'li Power Jack (kombine) saf BNC veya saf Power Jack satırlarına bulaşmamalıdır.
    pure_bnc1 = product(client, "BNC KABLOLU BEYAZ", category="Yardımcı Ekipman")
    pure_bnc2 = product(client, "BNC KONNEKTÖR K2", category="Yardımcı Ekipman")
    combined = product(client, "BNC'Lİ POWER JACK", category="Yardımcı Ekipman")
    pure_jack = product(client, "POWER JACK", category="Yardımcı Ekipman")

    result = preview(client, "ANALOG_CAMERA", camera_qty=4)
    lines = by_key(result)

    bnc_line = lines["bnc"]
    jack_line = lines["power_jack"]

    # Adet kuralı: 4 kamera için BNC = 2 * 4 = 8 adet, Power Jack = 1 * 4 = 4 adet
    assert bnc_line["quantity"] == 8
    assert jack_line["quantity"] == 4

    # BNC satırı yalnız saf BNC konnektörleri içermeli; kombine power jack içermemeli
    assert ids(bnc_line) == {pure_bnc1, pure_bnc2}
    assert combined not in ids(bnc_line), "FAIL: BNC satırına BNC'li Power Jack aday geldi!"

    # Power Jack satırı yalnız saf Power Jack içermeli; BNC veya kombine ürün içermemeli
    assert ids(jack_line) == {pure_jack}
    assert combined not in ids(jack_line), "FAIL: Power Jack satırına BNC'li Power Jack aday geldi!"


def test_tp013b_regression_c_hdd_dynamic_selection_scales_across_scenarios(client):
    # Katalogdaki diskler
    d1 = product(client, "HDD-GUVENLIK-1TB", display_name="1 TB 7/24 G?venlik Diski", category="Kamera ve Kay?t")
    d2 = product(client, "HDD-GUVENLIK-2TB", display_name="2 TB 7/24 G?venlik Diski", category="Kamera ve Kay?t")
    d4 = product(client, "HDD-GUVENLIK-4TB", display_name="4 TB 7/24 G?venlik Diski", category="Kamera ve Kay?t")
    d6 = product(client, "HDD-GUVENLIK-6TB", display_name="6 TB 7/24 G?venlik Diski", category="Kamera ve Kay?t")
    d8 = product(client, "HDD-GUVENLIK-8TB", display_name="8 TB 7/24 G?venlik Diski", category="Kamera ve Kay?t")

    # Senaryo 1: Az kamera / k?sa kay?t (2 kamera, 2 MP, 10 g?n) -> ~0.22 TB -> 1 TB disk ? 2
    res1 = preview(client, "IP_CAMERA", camera_qty=2, resolution="2 MP", recording_days=10)
    line1 = by_key(res1)["disk"]
    assert res1["summary"]["storage_tb"] < 0.5
    assert res1["summary"]["disk_capacity_tb"] == 1.0
    assert res1["summary"]["disk_count"] == 1
    assert ids(line1) == {d1}

    # Senaryo 2: Orta sistem (4 kamera, 4 MP, 30 g?n) -> ~2.68 TB -> 2 TB disk ? 2 (4 TB >= 2.68 TB)
    res2 = preview(client, "IP_CAMERA", camera_qty=4, resolution="4 MP", recording_days=30)
    line2 = by_key(res2)["disk"]
    assert 3.1 < res2["summary"]["storage_tb"] < 3.12
    assert res2["summary"]["disk_capacity_tb"] == 4.0
    assert res2["summary"]["disk_count"] == 1
    assert ids(line2) == {d4}

    # Senaryo 3: 4 TB s?n?r?n? a?an sistem (8 kamera, 4 MP, 30 g?n) -> ~5.37 TB -> 4 TB disk ? 2 (8 TB >= 5.37 TB)
    res3 = preview(client, "IP_CAMERA", camera_qty=8, resolution="4 MP", recording_days=30)
    line3 = by_key(res3)["disk"]
    assert 6.2 < res3["summary"]["storage_tb"] < 6.24
    assert res3["summary"]["disk_capacity_tb"] == 8.0
    assert res3["summary"]["disk_count"] == 1
    assert ids(line3) == {d8}

    # Senaryo 4: ?ok kamera / uzun kay?t (16 kamera, 4 MP, 60 g?n) -> ~21.46 TB -> 8 TB disk ? 3 adet (24 TB >= 21.46 TB)
    res4 = preview(client, "IP_CAMERA", camera_qty=16, resolution="4 MP", recording_days=60)
    line4 = by_key(res4)["disk"]
    assert 24.8 < res4["summary"]["storage_tb"] < 25.0
    assert res4["summary"]["disk_capacity_tb"] == 8.0
    assert res4["summary"]["disk_count"] == 4
    assert ids(line4) == {d8}
def test_tp013b_regression_c_hdd_empty_catalog_never_silently_defaults_to_4tb(client):
    # Katalogda hiç disk olmadığında sistem sessizce '4 TB Güvenlik Diski' üretmemeli;
    # hesaplanan gerçek ihtiyacı açıkça göstermeli ve uyarı vermelidir.
    res = preview(client, "IP_CAMERA", camera_qty=16, recording_days=60)
    line = by_key(res)["disk"]
    assert res["summary"]["storage_tb"] == pytest.approx(24.8832)
    assert res["summary"]["disk_capacity_tb"] == 24.89
    assert res["summary"]["disk_count"] == 1
    assert res["summary"]["disk_capacity_tb"] * res["summary"]["disk_count"] >= res["summary"]["storage_tb"]
    assert not line["candidates"]
    assert line["quantity"] == 1
    assert "24.89 TB" in line["label"]
    assert not line["label"].startswith("4 TB "), "FAIL: Boş katalogda sessizce 4 TB'a düştü!"
    assert any("uygun aktif katalog diski bulunamadı" in w for w in res["warnings"])


def test_tp013b_request_schema_has_no_silent_4tb_default():
    request = QuickQuoteRequest(template_id="IP_CAMERA")
    assert request.disk_capacity_tb is None


def test_tp013b_3c2_ds7608ni_eliminated_from_analog_recorder_even_if_description_says_dvr(client):
    """Verify DS-7608NI-Q2/8P is identified as NVR via normalizer and eliminated from Analog Camera,
    while being an eligible candidate for IP Camera with data quality warning."""
    # Analog camera & 2 TB HDD & 5A PS
    product(client, "DS-2CE16D0T-EXIPF", category="Kamera ve Kayıt", brand="Hikvision", description="2 MP Analog Bullet Kamera")
    product(client, "2 TB Güvenlik Diski", category="Kamera ve Kayıt", brand="Seagate", description="2 TB Surveillance HDD")
    product(client, "12V 5A Güç Kaynağı", category="Güç Kaynağı", brand="Genel", description="12V 5A adaptör")

    # The NVR with "DVR" typo in description:
    nvr_with_dvr_desc = product(
        client, "DS-7608NI-Q2/8P", category="Kamera ve Kayıt", brand="Hikvision",
        description="8 Kanal 8 Port PoE H.265+ DVR"
    )
    # A genuine 32ch 2-SATA DVR:
    dvr32 = product(
        client, "DS-7232HGHI-K2", category="Kamera ve Kayıt", brand="Hikvision",
        description="32 Kanal HD-TVI Kayıt Cihazı (2 SATA, H.265 Pro+)"
    )

    # 1. Analog Camera Preview (4 cameras)
    res_analog = preview(client, "ANALOG_CAMERA", camera_qty=4)
    rec_line_analog = by_key(res_analog)["recorder"]
    rec_ids_analog = ids(rec_line_analog)

    # DS-7608NI must NOT be in analog recorder candidates
    assert nvr_with_dvr_desc not in rec_ids_analog
    assert dvr32 in rec_ids_analog

    # 2. IP Camera Preview (4 cameras)
    product(client, "DS-2CD1023G0-IUF", category="Kamera ve Kayıt", brand="Hikvision", description="2 MP IP Kamera")
    res_ip = preview(client, "IP_CAMERA", camera_qty=4)
    rec_line_ip = by_key(res_ip)["recorder"]
    rec_ids_ip = ids(rec_line_ip)

    # DS-7608NI CAN be an NVR candidate for IP Camera
    assert nvr_with_dvr_desc in rec_ids_ip
    # And data quality warning should be present in warnings list
    assert any("DS-7608NI-Q2/8P" in w and "NVR ailesine aittir" in w for w in res_ip["warnings"])


def test_tp015a_one_sata_dvrs_are_valid_for_one_disk_plan(client):
    product(client, "DS-2CE16D0T-EXIPF", category="Kamera ve Kayıt", brand="Hikvision", description="2 MP Analog Bullet Kamera")
    product(client, "6 TB Güvenlik Diski", category="Kamera ve Kayıt", brand="Seagate", description="6 TB Surveillance HDD")
    product(client, "12V 20A Güç Kaynağı", category="Güç Kaynağı", brand="Genel", description="12V 20A SMPS")

    dvr1_1sata = product(client, "DS-7116HGHI-K1", category="Kamera ve Kayıt", brand="Hikvision", description="16 Kanal HD-TVI Kayıt Cihazı (1080p Lite)")
    dvr2_1sata = product(client, "iDS-7216HQHI-M1/S", category="Kamera ve Kayıt", brand="Hikvision", description="16 Kanal Acusense HD-TVI Kayıt Cihazı (4MP Lite, 1xSATA)")
    dvr32_2sata = product(client, "DS-7232HGHI-K2", category="Kamera ve Kayıt", brand="Hikvision", description="32 Kanal Turbo HD DVR (2 SATA)")

    res = preview(client, "ANALOG_CAMERA", camera_qty=16)
    rec_line = by_key(res)["recorder"]
    rec_ids = ids(rec_line)

    assert {dvr1_1sata, dvr2_1sata, dvr32_2sata} <= rec_ids
    assert rec_line["recommended_product_id"] in {dvr1_1sata, dvr2_1sata}


def test_tp013b_3c2_16ch_2sata_dvr_selected_over_32ch_when_available(client):
    """Verify that when a 16-channel 2-SATA analog DVR is present, it is selected over 32ch."""
    product(client, "DS-2CE16D0T-EXIPF", category="Kamera ve Kayıt", brand="Hikvision", description="2 MP Analog Bullet Kamera")
    product(client, "6 TB Güvenlik Diski", category="Kamera ve Kayıt", brand="Seagate", description="6 TB Surveillance HDD")
    product(client, "12V 20A Güç Kaynağı", category="Güç Kaynağı", brand="Genel", description="12V 20A SMPS")

    dvr32 = product(client, "DS-7232HGHI-K2", category="Kamera ve Kayıt", brand="Hikvision", description="32 Kanal Turbo HD DVR (2 SATA)")
    dvr16 = product(client, "DS-7216HGHI-K2", category="Kamera ve Kayıt", brand="Hikvision", description="16 Kanal Turbo HD DVR (2 SATA)")

    res = preview(client, "ANALOG_CAMERA", camera_qty=16)
    rec_line = by_key(res)["recorder"]

    assert ids(rec_line) == {dvr16, dvr32}
    # Recommended product must be the 16ch device, not 32ch
    assert rec_line["recommended_product_id"] == dvr16
    assert rec_line["candidates"][0]["id"] == dvr16


def test_tp015a_intermediate_channel_recorders_never_override_standard_class_and_upgrade_cleanly(client):
    """Verify live production service selection with 4, 6, 8, 12, 16, 24, 32 channel candidates:
    - camera_qty=5 with 6ch candidate -> selects 8ch (never 6ch)
    - camera_qty=9 with 12ch candidate -> selects 16ch (never 12ch)
    - camera_qty=17 with 24ch candidate -> selects 32ch (never 24ch)
    - technical insufficiency on 8ch upgrades to 16ch (never 12ch)
    """
    product(client, "4 MP IP Kamera", category="Kamera", technology="IP", description="4 MP H.265+ IP Kamera")
    product(client, "8 TB Güvenlik HDD", category="Kamera ve Kayıt", description="8 TB Surveillance HDD")

    nvr4 = product(client, "NVR 4 kanal", category="Kamera ve Kayıt", description="4 Kanal NVR; 1 SATA; her disk max 10 TB; incoming bandwidth 40 Mbps")
    nvr6 = product(client, "NVR 6 kanal", category="Kamera ve Kayıt", description="6 Kanal NVR; 2 SATA; her disk max 10 TB; incoming bandwidth 80 Mbps")
    nvr8 = product(client, "NVR 8 kanal", category="Kamera ve Kayıt", description="8 Kanal NVR; 2 SATA; her disk max 10 TB; incoming bandwidth 80 Mbps")
    nvr12 = product(client, "NVR 12 kanal", category="Kamera ve Kayıt", description="12 Kanal NVR; 2 SATA; her disk max 10 TB; incoming bandwidth 160 Mbps")
    nvr16 = product(client, "NVR 16 kanal", category="Kamera ve Kayıt", description="16 Kanal NVR; 2 SATA; her disk max 10 TB; incoming bandwidth 160 Mbps")
    nvr24 = product(client, "NVR 24 kanal", category="Kamera ve Kayıt", description="24 Kanal NVR; 4 SATA; her disk max 10 TB; incoming bandwidth 320 Mbps")
    nvr32 = product(client, "NVR 32 kanal", category="Kamera ve Kayıt", description="32 Kanal NVR; 4 SATA; her disk max 10 TB; incoming bandwidth 320 Mbps")

    res4 = by_key(preview(client, camera_qty=4))["recorder"]
    assert res4["recommended_product_id"] == nvr4
    assert {nvr6, nvr12, nvr24}.isdisjoint(ids(res4))

    res5 = by_key(preview(client, camera_qty=5))["recorder"]
    assert res5["recommended_product_id"] == nvr8
    assert nvr6 not in ids(res5)
    assert [c["id"] for c in res5["candidates"]] == [nvr8, nvr16, nvr32]

    res9 = by_key(preview(client, camera_qty=9))["recorder"]
    assert res9["recommended_product_id"] == nvr16
    assert nvr12 not in ids(res9)
    assert [c["id"] for c in res9["candidates"]] == [nvr16, nvr32]

    res17 = by_key(preview(client, camera_qty=17))["recorder"]
    assert res17["recommended_product_id"] == nvr32
    assert nvr24 not in ids(res17)
    assert [c["id"] for c in res17["candidates"]] == [nvr32]

    # When 5 cameras exceed 8ch NVR's 80 Mbps bandwidth (5 * 14 Mbps * 1.25 = 87.5 Mbps),
    # it upgrades to 16ch (not 12ch)
    res5_high_bw = by_key(preview(client, camera_qty=5, manual_bitrate_mbps=14, recording_days=5))["recorder"]
    assert res5_high_bw["recommended_product_id"] == nvr16
    assert nvr12 not in ids(res5_high_bw)


def test_tp015b_ip_camera_resolution_filter_excludes_6mp_when_2mp_selected(client):
    """Verify that Quick Quote IP camera selection strictly filters by requested MP resolution
    (2/4/5/6/8 MP, PTZ model format DS-2DE4225IW-DE, unknown resolution, and conflicting declarations)
    and never recommends DS-2CD2T63G2-2I (6 MP) when 2 MP is selected.
    """
    cam_2mp_a = product(
        client,
        "DS-2CD1023G2-LIUF",
        display_name="2MP Fixed Bullet Network Kamera",
        category="Kamera",
        technology="IP",
        description="2MP Fixed Bullet Network Kamera 2.8mm Lens 30m IR IP67 PoE",
        list_price=36,
    )
    cam_2mp_b = product(
        client,
        "DS-2CD1323G2-LIUF",
        display_name="2MP Fixed Turret Network Kamera",
        category="Kamera",
        technology="IP",
        description="2MP Fixed Turret Network Kamera 2.8mm Lens MD 2.0 PoE",
        list_price=38,
    )
    cam_2mp_ptz = product(
        client,
        "DS-2DE4225IW-DE",
        display_name="Network Speed Dome PTZ Kamera",
        category="Kamera",
        technology="IP",
        description="25x Optik Zoom IR Network Speed Dome PTZ Kamera PoE",
        list_price=240,
    )
    cam_4mp = product(
        client,
        "DS-2CD1043G2-LIUF",
        display_name="4MP Fixed Bullet Network Kamera",
        category="Kamera",
        technology="IP",
        description="4MP Fixed Bullet Network Kamera 2.8mm Lens 30m IR IP67 PoE",
        list_price=48,
    )
    cam_5mp = product(
        client,
        "DS-2CD1053G0-I",
        display_name="5MP Fixed Bullet Network Kamera",
        category="Kamera",
        technology="IP",
        description="5MP Fixed Bullet Network Kamera 2.8mm Lens 30m IR IP67 PoE",
        list_price=55,
    )
    cam_6mp = product(
        client,
        "DS-2CD2T63G2-2I",
        display_name="6MP Acusense Bullet Kamera 60 Metre IR H.265+",
        category="Kamera",
        technology="IP",
        description="6MP Acusense Bullet Kamera 2.8mm Sabit Lens 60 Metre IR H.265+ IP67 PoE",
        list_price=19,
    )
    cam_8mp = product(
        client,
        "DS-2CD2T83G2-4I",
        display_name="8MP Acusense Bullet Kamera 80 Metre IR H.265+",
        category="Kamera",
        technology="IP",
        description="8MP 4K Acusense Bullet Kamera 2.8mm Lens 80 Metre IR IP67 PoE",
        list_price=95,
    )
    cam_unknown = product(
        client,
        "IPC-BULLET-GENEL",
        display_name="Harici IP Bullet Kamera",
        category="Kamera",
        technology="IP",
        description="2.8mm Sabit Lens 30 Metre IR H.265+ IP67 PoE",
        list_price=12,
    )
    cam_conflict_text = product(
        client,
        "IPC-CONFLICT-01",
        display_name="2 MP IP Bullet Kamera",
        category="Kamera",
        technology="IP",
        description="4 MP Acusense IP Bullet Kamera 2.8mm Lens PoE",
        list_price=10,
    )
    cam_conflict_model = product(
        client,
        "DS-2CD1043G2-CONFLICT",
        display_name="2 MP Fixed Bullet Network Kamera",
        category="Kamera",
        technology="IP",
        description="2 MP Fixed Bullet Network Kamera PoE",
        list_price=11,
    )
    product(
        client,
        "DS-2CE16D0T-EXIPF",
        display_name="2MP Analog Bullet Kamera",
        category="Kamera",
        technology="HD-TVI",
        description="2MP 1080p Analog TVI Bullet Kamera 2.8mm Lens",
        list_price=15,
    )

    res_2mp = by_key(preview(client, "IP_CAMERA", camera_qty=4, resolution="2 MP"))["camera"]
    assert ids(res_2mp) == {cam_2mp_a, cam_2mp_b, cam_2mp_ptz}
    assert cam_6mp not in ids(res_2mp)
    assert cam_unknown not in ids(res_2mp)
    assert cam_conflict_text not in ids(res_2mp)
    assert cam_conflict_model not in ids(res_2mp)
    assert res_2mp["recommended_product_id"] == cam_2mp_a

    res_4mp = by_key(preview(client, "IP_CAMERA", camera_qty=4, resolution="4 MP"))["camera"]
    assert ids(res_4mp) == {cam_4mp}
    assert cam_unknown not in ids(res_4mp)
    assert cam_conflict_text not in ids(res_4mp)
    assert cam_conflict_model not in ids(res_4mp)
    assert res_4mp["recommended_product_id"] == cam_4mp

    res_5mp = by_key(preview(client, "IP_CAMERA", camera_qty=4, resolution="5 MP"))["camera"]
    assert ids(res_5mp) == {cam_5mp}
    assert res_5mp["recommended_product_id"] == cam_5mp

    res_6mp = by_key(preview(client, "IP_CAMERA", camera_qty=4, resolution="6 MP"))["camera"]
    assert ids(res_6mp) == {cam_6mp}
    assert res_6mp["recommended_product_id"] == cam_6mp

    res_8mp = by_key(preview(client, "IP_CAMERA", camera_qty=4, resolution="8 MP"))["camera"]
    assert ids(res_8mp) == {cam_8mp}
    assert res_8mp["recommended_product_id"] == cam_8mp


def test_tp015b_quote_show_vat_persists_across_create_fetch_update_and_revision(client):
    """Verify show_vat is persisted in the database across create, get, update, and revision."""
    cust_res = client.post("/api/v1/customers", json={"company_name": "KDV Test Müşteri A.Ş."})
    assert cust_res.status_code == 201, cust_res.text
    customer_id = cust_res.json()["id"]

    # 1. Default quote (legacy / omitted show_vat) defaults to show_vat=True
    default_res = client.post(
        "/api/v1/quotes",
        json={
            "customer_id": customer_id,
            "title": "Varsayılan KDV Teklifi",
            "items": [{"description": "Kalem 1", "quantity": 1, "unit_price": 100, "vat_rate": 20}],
        },
    )
    assert default_res.status_code == 201, default_res.text
    assert default_res.json()["show_vat"] is True

    # 2. Quote created with show_vat=False persists False
    create_res = client.post(
        "/api/v1/quotes",
        json={
            "customer_id": customer_id,
            "title": "KDV Gizli Teklif",
            "show_vat": False,
            "items": [{"description": "Kalem 1", "quantity": 2, "unit_price": 50, "vat_rate": 20}],
        },
    )
    assert create_res.status_code == 201, create_res.text
    quote_id = create_res.json()["id"]
    assert create_res.json()["show_vat"] is False

    # 3. Fetching the quote from DB returns show_vat=False
    get_res = client.get(f"/api/v1/quotes/{quote_id}")
    assert get_res.status_code == 200, get_res.text
    assert get_res.json()["show_vat"] is False

    # 4. Updating draft quote show_vat to True and back to False persists, then mark as 'sent'
    upd_true = client.put(f"/api/v1/quotes/{quote_id}", json={"show_vat": True})
    assert upd_true.status_code == 200, upd_true.text
    assert upd_true.json()["show_vat"] is True

    upd_false = client.put(f"/api/v1/quotes/{quote_id}", json={"show_vat": False})
    assert upd_false.status_code == 200, upd_false.text
    assert upd_false.json()["show_vat"] is False

    status_res = client.patch(f"/api/v1/quotes/{quote_id}/status", json={"status": "sent"})
    assert status_res.status_code == 200, status_res.text

    # 5. Creating a revision from sent quote preserves show_vat=False
    rev_res = client.post(f"/api/v1/quotes/{quote_id}/revisions")
    assert rev_res.status_code == 201, rev_res.text
    rev_id = rev_res.json()["id"]
    assert rev_res.json()["show_vat"] is False
    assert client.get(f"/api/v1/quotes/{rev_id}").json()["show_vat"] is False
