from app.services.hikvision_normalizer import (
    FAMILY_ANALOG_CAMERA,
    FAMILY_DVR,
    FAMILY_IP_CAMERA,
    FAMILY_NVR,
    FAMILY_UNKNOWN,
    normalize_hikvision,
)


def test_hikvision_normalizer_ds_7608ni_q2_8p():
    """Verify DS-7608NI-Q2/8P is parsed as 8ch NVR with 2 SATA bays and 8 PoE ports."""
    res = normalize_hikvision("DS-7608NI-Q2/8P")
    assert res.brand == "Hikvision"
    assert res.model == "DS-7608NI-Q2/8P"
    assert res.family == FAMILY_NVR
    assert res.is_nvr is True
    assert res.channels == 8
    assert res.sata_bays == 2
    assert res.poe_ports == 8
    assert res.display_name == "Hikvision DS-7608NI-Q2/8P"
    assert len(res.warnings) == 0


def test_hikvision_normalizer_ds_7116hghi_k1():
    """Verify DS-7116HGHI-K1 is parsed as 16ch DVR with 1 SATA bay."""
    res = normalize_hikvision("DS-7116HGHI-K1")
    assert res.brand == "Hikvision"
    assert res.model == "DS-7116HGHI-K1"
    assert res.family == FAMILY_DVR
    assert res.is_dvr is True
    assert res.channels == 16
    assert res.sata_bays == 1
    assert res.poe_ports is None


def test_hikvision_normalizer_ids_7216hqhi_m1_s():
    """Verify iDS-7216HQHI-M1/S is parsed as 16ch DVR with 1 SATA bay."""
    res = normalize_hikvision("iDS-7216HQHI-M1/S")
    assert res.brand == "Hikvision"
    assert res.model == "iDS-7216HQHI-M1/S"
    assert res.family == FAMILY_DVR
    assert res.is_dvr is True
    assert res.channels == 16
    assert res.sata_bays == 1
    assert res.poe_ports is None


def test_hikvision_normalizer_camera_models_with_full_code():
    """Verify camera models preserve full code including /UK and ignore notes/asterisks."""
    # 1. IP Camera with country code suffix /UK
    res1 = normalize_hikvision("DS-2CD1643G0-IZS/UK")
    assert res1.family == FAMILY_IP_CAMERA
    assert res1.is_ip_camera is True
    assert res1.model == "DS-2CD1643G0-IZS/UK"

    # 1b. IP Camera surrounded by literal asterisks and extra lens note
    res1_noisy = normalize_hikvision("* DS-2CD1643G0-IZS/UK (2.8mm) *")
    assert res1_noisy.family == FAMILY_IP_CAMERA
    assert res1_noisy.model == "DS-2CD1643G0-IZS/UK"

    # 2. Analog Camera
    res2 = normalize_hikvision("DS-2CE16D0T-EXIPF")
    assert res2.family == FAMILY_ANALOG_CAMERA
    assert res2.is_analog_camera is True
    assert res2.model == "DS-2CE16D0T-EXIPF"

    # 3. PTZ IP Camera (DS-2DE...)
    res3 = normalize_hikvision("DS-2DE4215IW-DE (AYAKLI)")
    assert res3.family == FAMILY_IP_CAMERA
    assert res3.is_ip_camera is True
    assert res3.model == "DS-2DE4215IW-DE"

    res4 = normalize_hikvision("DS-2DE4425IW-DE")
    assert res4.family == FAMILY_IP_CAMERA
    assert res4.is_ip_camera is True
    assert res4.model == "DS-2DE4425IW-DE"


def test_hikvision_normalizer_sata_bounded_to_family_and_tier():
    """Verify SATA bay validation is strictly bounded to (family, tier) combinations."""
    # Verified NVR tier Q -> Q2 gives 2 SATA
    res_nvr_q = normalize_hikvision("DS-7608NI-Q2")
    assert res_nvr_q.family == FAMILY_NVR
    assert res_nvr_q.sata_bays == 2

    # Verified DVR tier K -> K1 gives 1 SATA
    res_dvr_k = normalize_hikvision("DS-7104HGHI-K1")
    assert res_dvr_k.family == FAMILY_DVR
    assert res_dvr_k.sata_bays == 1

    # Unverified tier in NVR -> None (no guessing)
    res_unverified_nvr = normalize_hikvision("DS-7608NI-Z9/8P")
    assert res_unverified_nvr.family == FAMILY_NVR
    assert res_unverified_nvr.sata_bays is None

    # Tier I is verified for NVR (e.g. DS-8632NI-I8 -> 8 SATA)
    res_nvr_i = normalize_hikvision("DS-8632NI-I8")
    assert res_nvr_i.family == FAMILY_NVR
    assert res_nvr_i.sata_bays == 8

    # Tier I is NOT a verified DVR tier -> if encountered on DVR, sata_bays must be None
    res_dvr_i = normalize_hikvision("DS-7216HGHI-I8")
    assert res_dvr_i.family == FAMILY_DVR
    assert res_dvr_i.sata_bays is None


def test_hikvision_normalizer_unknown_code():
    """Verify unknown Hikvision code is not guessed and marked UNKNOWN."""
    res = normalize_hikvision("DS-UNKNOWN-XYZ-99")
    assert res.family == FAMILY_UNKNOWN
    assert res.is_unknown is True
    assert res.channels is None
    assert res.sata_bays is None
    assert res.poe_ports is None


def test_hikvision_normalizer_conflict_description_dvr_on_nvr():
    """Verify description mistakenly calling NVR a DVR does NOT flip family, and triggers warning."""
    res = normalize_hikvision(
        "DS-7608NI-Q2/8P",
        description="8 Kanal 8 Port PoE H.265+ DVR Bant Genişliği 80Mbps",
    )
    assert res.family == FAMILY_NVR
    assert res.is_nvr is True
    assert res.channels == 8
    assert res.sata_bays == 2
    assert res.poe_ports == 8
    assert len(res.warnings) == 1
    assert "NVR ailesine aittir" in res.warnings[0]
    assert "DVR" in res.warnings[0]


def test_hikvision_normalizer_cleans_noise_from_model():
    """Verify prefix noise (like HVN or Turkish words) is stripped from canonical model."""
    res = normalize_hikvision("HVN DS-7616NI-Q1 Q SERİSİ 16 KANAL NVR")
    assert res.brand == "Hikvision"
    assert res.model == "DS-7616NI-Q1"
    assert res.family == FAMILY_NVR
    assert res.channels == 16
    assert res.sata_bays == 1
