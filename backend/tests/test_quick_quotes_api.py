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
    assert summary["effective_days"] == 22.5
    assert summary["bitrate_mbps"] == 2.4
    assert summary["storage_tb"] == pytest.approx(2.68272)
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
    assert ps_5a in candidate_ids
    assert ps_10a in candidate_ids
    assert ps_2a in candidate_ids
    assert adaptor in candidate_ids

    # 4 kamera için (asgari 4A) en yakın yeterli 5A güç kaynağı önerilmeli
    assert ps_line["recommended_product_id"] == ps_5a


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
    d1 = product(client, "HDD-GUVENLIK-1TB", display_name="1 TB 7/24 Güvenlik Diski", category="Kamera ve Kayıt")
    d2 = product(client, "HDD-GUVENLIK-2TB", display_name="2 TB 7/24 Güvenlik Diski", category="Kamera ve Kayıt")
    d4 = product(client, "HDD-GUVENLIK-4TB", display_name="4 TB 7/24 Güvenlik Diski", category="Kamera ve Kayıt")
    d6 = product(client, "HDD-GUVENLIK-6TB", display_name="6 TB 7/24 Güvenlik Diski", category="Kamera ve Kayıt")
    d8 = product(client, "HDD-GUVENLIK-8TB", display_name="8 TB 7/24 Güvenlik Diski", category="Kamera ve Kayıt")

    # Senaryo 1: Az kamera / kısa kayıt (2 kamera, 2 MP, 10 gün) -> ~0.22 TB -> 1 TB disk
    res1 = preview(client, "IP_CAMERA", camera_qty=2, resolution="2 MP", recording_days=10)
    line1 = by_key(res1)["disk"]
    assert res1["summary"]["storage_tb"] < 0.5
    assert res1["summary"]["disk_capacity_tb"] == 1.0
    assert res1["summary"]["disk_count"] == 1
    assert ids(line1) == {d1}

    # Senaryo 2: Orta sistem (4 kamera, 4 MP, 30 gün) -> ~2.68 TB -> 4 TB disk
    res2 = preview(client, "IP_CAMERA", camera_qty=4, resolution="4 MP", recording_days=30)
    line2 = by_key(res2)["disk"]
    assert 2.5 < res2["summary"]["storage_tb"] < 3.0
    assert res2["summary"]["disk_capacity_tb"] == 4.0
    assert res2["summary"]["disk_count"] == 1
    assert ids(line2) == {d4}

    # Senaryo 3: 4 TB sınırını aşan sistem (6 kamera, 4 MP, 30 gün) -> ~4.02 TB -> 6 TB disk (4 TB değil!)
    res3 = preview(client, "IP_CAMERA", camera_qty=6, resolution="4 MP", recording_days=30)
    line3 = by_key(res3)["disk"]
    assert res3["summary"]["storage_tb"] > 4.0
    assert res3["summary"]["disk_capacity_tb"] == 6.0, "FAIL: 4.02 TB ihtiyaçta 6 TB yerine sabit 4 TB kaldı!"
    assert res3["summary"]["disk_count"] == 1
    assert ids(line3) == {d6}

    # Senaryo 4: Çok kamera / uzun kayıt (16 kamera, 4 MP, 60 gün) -> ~21.46 TB -> 8 TB disk x 3 adet
    res4 = preview(client, "IP_CAMERA", camera_qty=16, resolution="4 MP", recording_days=60)
    line4 = by_key(res4)["disk"]
    assert 21.0 < res4["summary"]["storage_tb"] < 22.0
    assert res4["summary"]["disk_capacity_tb"] == 8.0
    assert res4["summary"]["disk_count"] == 3
    assert ids(line4) == {d8}


def test_tp013b_regression_c_hdd_empty_catalog_never_silently_defaults_to_4tb(client):
    # Katalogda hiç disk olmadığında sistem sessizce '4 TB Güvenlik Diski' üretmemeli;
    # hesaplanan gerçek ihtiyacı açıkça göstermeli ve uyarı vermelidir.
    res = preview(client, "IP_CAMERA", camera_qty=16, recording_days=60)
    line = by_key(res)["disk"]
    assert res["summary"]["storage_tb"] == pytest.approx(21.46176)
    assert not line["candidates"]
    assert "21.5 TB" in line["label"] or "21.46" in line["label"]
    assert "4 TB" not in line["label"], "FAIL: Boş katalogda sessizce 4 TB'a düştü!"
    assert any("uygun aktif katalog diski bulunamadı" in w for w in res["warnings"])
