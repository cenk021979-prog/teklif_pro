"""TP-015A backend unit and integration tests for recorder, HDD, bandwidth, and PoE rules.

Covers:
- Recorder channel mapping (1-4 -> 4, 5-8 -> 8, 9-16 -> 16, 17-32 -> 32)
- Single HDD selection when a single disk satisfies storage (no minimum 2-HDD rule)
- No hidden 25% storage reserve (STORAGE_RESERVE_FACTOR == 1.0)
- Recorder promotion to next higher model when channel count is sufficient but
  incoming bandwidth or SATA capacity is insufficient
- PoE switch count calculation and elimination of switches with insufficient PoE ports
"""

from __future__ import annotations

import asyncio
import pytest
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.database import Base, get_session
from app.main import create_app
from tools.quick_quote_calculator import (
    STORAGE_RESERVE_FACTOR,
    RecorderCandidate,
    calculate_effective_recording_days,
    calculate_network_traffic_mbps,
    calculate_poe_switch_count,
    calculate_recommended_disk,
    calculate_required_storage_tb,
    evaluate_recorder_eligibility,
    recommend_switch_speed,
    select_recommended_recorder,
)


@pytest.fixture
def api_client():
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


def _add_product(client: TestClient, name: str, **values) -> int:
    response = client.post("/api/v1/products", json={"name": name, **values})
    assert response.status_code == 201, response.text
    return response.json()["id"]


# ---------------------------------------------------------------------------
# 1. Recorder channel mapping (1-4 -> 4, 5-8 -> 8, 9-16 -> 16, 17-32 -> 32)
# ---------------------------------------------------------------------------
@pytest.mark.parametrize(
    ("camera_count", "expected_capacity"),
    [
        (1, 4),
        (4, 4),
        (5, 8),
        (8, 8),
        (9, 16),
        (16, 16),
        (17, 32),
        (32, 32),
    ],
)
def test_recorder_channel_mapping(camera_count: int, expected_capacity: int):
    """Ensure the minimal recorder with sufficient channel capacity is selected."""
    candidates = [
        RecorderCandidate(name="NVR-4", channel_capacity=4, sata_slots=1, max_disk_tb=8.0),
        RecorderCandidate(name="NVR-8", channel_capacity=8, sata_slots=2, max_disk_tb=8.0),
        RecorderCandidate(name="NVR-16", channel_capacity=16, sata_slots=2, max_disk_tb=16.0),
        RecorderCandidate(name="NVR-32", channel_capacity=32, sata_slots=4, max_disk_tb=32.0),
    ]
    recommended, valid = select_recommended_recorder(
        candidates=candidates,
        camera_count=camera_count,
        required_disk_count=1,
        single_disk_capacity_tb=4.0,
    )
    assert recommended is not None
    assert recommended.channel_capacity == expected_capacity
    for cand in candidates:
        if cand.channel_capacity >= camera_count:
            assert cand in valid
        else:
            assert cand not in valid


# ---------------------------------------------------------------------------
# 2. Storage selection - single HDD allowed (no hidden reserve)
# ---------------------------------------------------------------------------
def test_storage_single_hdd_allowed():
    """When required storage fits within a single HDD, exactly one disk is selected."""
    eff_days = calculate_effective_recording_days(30.0)
    assert eff_days == 30.0
    storage_tb = calculate_required_storage_tb(
        camera_count=4,
        bitrate_mbps=2.4,
        effective_days=eff_days,
        recording_ratio=1.0,
    )
    assert pytest.approx(storage_tb, rel=1e-4) == 3.1104
    result = calculate_recommended_disk(
        required_storage_tb=storage_tb,
        available_capacities=[1.0, 2.0, 4.0, 8.0],
    )
    assert result.disk_count == 1
    assert result.disk_capacity_tb == 4.0
    assert result.total_capacity_tb == 4.0
    assert result.total_capacity_tb >= storage_tb


# ---------------------------------------------------------------------------
# 3. Bandwidth / technical insufficiency promotes higher recorder
# ---------------------------------------------------------------------------
def test_bandwidth_insufficiency_promotes_higher_recorder(api_client: TestClient):
    """When channel capacity is sufficient (8 ch for 8 cameras) but incoming bandwidth
    is below required network traffic, the 8-ch NVR is rejected and the 16-ch NVR is chosen.
    """
    # 8 cameras at 8 MP H.265 (8.0 Mbps) -> 8 * 8.0 * 1.25 = 80.0 Mbps network traffic
    traffic = calculate_network_traffic_mbps(camera_count=8, bitrate_mbps=8.0)
    assert traffic == 80.0

    # Also verify pure calculator promotion when 8-ch recorder has insufficient SATA/disk limit
    sata_limited_candidates = [
        RecorderCandidate(name="NVR-8-1SATA", channel_capacity=8, sata_slots=1, max_disk_tb=8.0),
        RecorderCandidate(name="NVR-16-2SATA", channel_capacity=16, sata_slots=2, max_disk_tb=16.0),
    ]
    assert evaluate_recorder_eligibility(sata_limited_candidates[0], camera_count=8, required_disk_count=2).eligible is False
    rec_calc, _ = select_recommended_recorder(
        candidates=sata_limited_candidates,
        camera_count=8,
        required_disk_count=2,
        single_disk_capacity_tb=8.0,
    )
    assert rec_calc is not None
    assert rec_calc.name == "NVR-16-2SATA"

    # Verify live quick quote service bandwidth filter:
    # 8ch NVR has only 40 Mbps incoming bandwidth (< 80 Mbps required), while 16ch NVR has 160 Mbps
    _add_product(api_client, "8 MP IP Kamera", category="Kamera", technology="IP", description="8 MP H.265 IP Kamera")
    nvr_8_low_bw = _add_product(
        api_client,
        "NVR 8 kanal Düşük Bant",
        category="Kamera ve Kayıt",
        description="8 Kanal NVR; 2 SATA; her disk max 10 TB; incoming bandwidth 40 Mbps",
    )
    nvr_16_ok_bw = _add_product(
        api_client,
        "NVR 16 kanal Yüksek Bant",
        category="Kamera ve Kayıt",
        description="16 Kanal NVR; 2 SATA; her disk max 10 TB; incoming bandwidth 160 Mbps",
    )
    _add_product(api_client, "8 TB Güvenlik HDD", category="Kamera ve Kayıt", description="8 TB Surveillance HDD")

    response = api_client.post(
        "/api/v1/quick-quotes/preview",
        json={
            "template_id": "IP_CAMERA",
            "camera_qty": 8,
            "resolution": "8 MP",
            "codec": "H.265",
            "recording_days": 15,
        },
    )
    assert response.status_code == 200, response.text
    payload = response.json()
    assert payload["summary"]["network_mbps"] == 80.0

    recorder_line = next(line for line in payload["lines"] if line["key"] == "recorder")
    candidate_ids = {c["id"] for c in recorder_line["candidates"]}
    assert nvr_8_low_bw not in candidate_ids
    assert nvr_16_ok_bw in candidate_ids
    assert recorder_line["recommended_product_id"] == nvr_16_ok_bw


# ---------------------------------------------------------------------------
# 4. PoE port shortage prevents under-ported switch selection
# ---------------------------------------------------------------------------
def test_poe_port_shortage_rejects_under_ported_and_selects_sufficient_switch(api_client: TestClient):
    """Verify calculate_poe_switch_count with real signature and confirm that switches
    with fewer PoE ports than requested (or insufficient speed) are never selected.
    """
    switches_needed = calculate_poe_switch_count(endpoints=10, usable_ports=8)
    assert switches_needed == 2
    assert recommend_switch_speed(85.0) == 1000

    sw_4port = _add_product(api_client, "4 Port PoE Switch Gigabit", category="Switch", description="4 Port Gigabit PoE Switch")
    sw_8port_100m = _add_product(api_client, "8 Port PoE Switch 100 Mbps", category="Switch", description="8 Port 10/100 Mbps PoE Switch")
    sw_8port_giga = _add_product(api_client, "8+2 Port PoE Switch Gigabit", category="Switch", description="8 Port Gigabit PoE Switch")
    sw_16port_giga = _add_product(api_client, "16+2 Port PoE Switch Gigabit", category="Switch", description="16 Port Gigabit PoE Switch")

    response = api_client.post(
        "/api/v1/quick-quotes/preview",
        json={
            "template_id": "IP_CAMERA",
            "camera_qty": 10,
            "poe_ports": 8,
            "include_poe_switch": True,
            "manual_bitrate_mbps": 7.0,  # 10 * 7.0 * 1.25 = 87.5 Mbps -> requires 1000 Mbps switch
        },
    )
    assert response.status_code == 200, response.text
    payload = response.json()
    assert payload["summary"]["switch_count"] == 2
    assert payload["summary"]["switch_speed_mbps"] == 1000

    sw_line = next(line for line in payload["lines"] if line["key"] == "camera_poe_switch")
    candidate_ids = [c["id"] for c in sw_line["candidates"]]
    assert sw_4port not in candidate_ids
    assert sw_8port_100m not in candidate_ids
    assert candidate_ids == [sw_8port_giga, sw_16port_giga]
    assert sw_line["recommended_product_id"] == sw_8port_giga


# ---------------------------------------------------------------------------
# 5. Verify that STORAGE_RESERVE_FACTOR is 1.0 (no hidden 25% reserve)
# ---------------------------------------------------------------------------
def test_storage_reserve_factor_is_one():
    assert STORAGE_RESERVE_FACTOR == 1.0
    raw_tb = (4 * (2.4 * 1_000_000.0 / 8.0) * 86400.0 * 30.0) / 1_000_000_000_000.0
    assert calculate_required_storage_tb(4, 2.4, 30.0) == pytest.approx(raw_tb)
