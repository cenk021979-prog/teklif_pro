"""Hikvision model normalizer and technical specification extractor.

Safely parses Hikvision model codes to extract validated technical
specifications without guessing or polluting the model code.
"""

from __future__ import annotations

from dataclasses import dataclass, field
import re
from typing import Any

# Verified Hikvision Families
FAMILY_NVR = "NVR"
FAMILY_DVR = "DVR / Turbo HD"
FAMILY_IP_CAMERA = "IP Camera"
FAMILY_ANALOG_CAMERA = "Analog Camera"
FAMILY_UNKNOWN = "UNKNOWN"

# Verified SATA bays per family and tier
# SATA validation is strictly bounded to (family, tier) combinations.
# If a family or tier is unknown or not verified, sata_bays evaluates to None.
VERIFIED_SATA_RULES: dict[str, dict[str, set[int]]] = {
    FAMILY_NVR: {
        "Q": {1, 2},          # DS-71xxNI-Q1 (1), DS-76xxNI-Q2 (2)
        "K": {1, 2, 4},       # DS-76xxNI-K2 (2), DS-77xxNI-K4 (4)
        "M": {1, 2, 4},       # DS-77xxNI-M4 (4)
        "I": {1, 2, 4, 8, 16},# DS-86xxNI-I8 (8), DS-96xxNI-I16 (16)
        "E": {1, 2},          # E series NVRs
    },
    FAMILY_DVR: {
        "K": {1, 2},          # DS-71xxHGHI-K1 (1), DS-72xxHGHI-K2 (2)
        "M": {1, 2},          # iDS-72xxHQHI-M1 (1), DS-72xxHGHI-M2 (2)
        "Q": {1, 2},          # Turbo HD Q tier
        "H": {1, 2},          # Turbo HD H tier
        "U": {1, 2},          # Turbo HD U tier
    },
}

# Verified recorder channel capacities
VERIFIED_CHANNELS = {4, 8, 16, 24, 32, 64, 128, 256}

# Regex to capture Hikvision recorder pattern:
# Examples:
# DS-7608NI-Q2/8P, DS-7116HGHI-K1, iDS-7216HQHI-M1/S, DS-8632NI-I8, DS-96128NI-I16
RECORDER_PATTERN = re.compile(
    r"""(?<![A-Z0-9])(?:HVN\s+)?(?P<raw_code>(?P<prefix>i?DS)-(?P<series>\d{2})(?P<channels>\d{2,3})(?P<type>[A-Z]+)-(?P<tier>[A-Z])(?P<bays>\d+)(?:/(?P<poe>\d+)P)?(?P<suffix>/[A-Z0-9]+|-[A-Z0-9]+)?)(?![A-Z0-9])""",
    re.IGNORECASE,
)

# Regex to capture general Hikvision recorder structure with non-verified or arbitrary tier:
GENERAL_RECORDER_PATTERN = re.compile(
    r"""(?<![A-Z0-9])(?:HVN\s+)?(?P<raw_code>(?P<prefix>i?DS)-(?P<series>\d{2})(?P<channels>\d{2,3})(?P<type>[A-Z]+)-(?P<rest>[A-Z0-9/_-]+))(?![A-Z0-9])""",
    re.IGNORECASE,
)

# Camera patterns:
# IP Cameras: DS-2CD..., iDS-2CD..., DS-2DE... (PTZ), iDS-2DE..., etc.
# Retains full model code (e.g. DS-2CD1643G0-IZS/UK, DS-2DE4425IW-DE) without trailing lens notes.
IP_CAMERA_PATTERN = re.compile(
    r"""(?<![A-Z0-9])(?:HVN\s+)?(?P<raw_code>(?:i?DS)-2(?:CD|DE|DF|DY)[A-Z0-9]+(?:-[A-Z0-9]+)*(?:/[A-Z0-9]+)*(?:-[A-Z0-9]+)*)(?![A-Z0-9])""",
    re.IGNORECASE,
)

# Analog Cameras: DS-2CE..., iDS-2CE...
# Retains full model code (e.g. DS-2CE16D0T-EXIPF) without trailing notes.
ANALOG_CAMERA_PATTERN = re.compile(
    r"""(?<![A-Z0-9])(?:HVN\s+)?(?P<raw_code>(?:i?DS)-2CE[A-Z0-9]+(?:-[A-Z0-9]+)*(?:/[A-Z0-9]+)*(?:-[A-Z0-9]+)*)(?![A-Z0-9])""",
    re.IGNORECASE,
)

# Generic Hikvision model code pattern to isolate code from description/display text:
GENERIC_HIK_PATTERN = re.compile(
    r"""(?<![A-Z0-9])(?:HVN\s+)?(?P<raw_code>(?:i?DS)-[A-Z0-9/_-]+)(?![A-Z0-9])""",
    re.IGNORECASE,
)


@dataclass
class HikvisionModelInfo:
    """Normalized Hikvision product model and extracted specifications."""

    brand: str = "Hikvision"
    model: str = ""
    family: str = FAMILY_UNKNOWN
    channels: int | None = None
    sata_bays: int | None = None
    poe_ports: int | None = None
    confidence: str = "high"
    source: str = "model_code"
    warnings: list[str] = field(default_factory=list)

    @property
    def is_nvr(self) -> bool:
        return self.family == FAMILY_NVR

    @property
    def is_dvr(self) -> bool:
        return self.family == FAMILY_DVR

    @property
    def is_ip_camera(self) -> bool:
        return self.family == FAMILY_IP_CAMERA

    @property
    def is_analog_camera(self) -> bool:
        return self.family == FAMILY_ANALOG_CAMERA

    @property
    def is_unknown(self) -> bool:
        return self.family == FAMILY_UNKNOWN

    @property
    def display_name(self) -> str:
        """Standard full model representation e.g. 'Hikvision DS-7608NI-Q2/8P'."""
        if self.model:
            return f"{self.brand} {self.model}"
        return self.brand


def normalize_hikvision(
    raw_model_or_name: str,
    *,
    description: str | None = None,
    brand: str | None = None,
) -> HikvisionModelInfo:
    """Normalize a Hikvision product and extract verified technical details.

    Parameters
    ----------
    raw_model_or_name : str
        Model code or product name (may contain prefixes like 'HVN ' or extra description).
    description : str, optional
        Katalog description/offer text to cross-check for data quality conflicts.
    brand : str, optional
        Explicit brand if known.

    Returns
    -------
    HikvisionModelInfo
    """
    raw = (raw_model_or_name or "").strip()
    desc = (description or "").strip()
    warnings: list[str] = []

    # 1. First, check verified recorder pattern
    rec_match = RECORDER_PATTERN.search(raw)
    if rec_match:
        model_str = rec_match.group("raw_code").strip()
        # Clean any trailing noise or secondary model
        if " / " in model_str:
            model_str = model_str.split(" / ")[0].strip()

        ch_raw = rec_match.group("channels")
        ch_val = int(ch_raw) if ch_raw else None
        if ch_val not in VERIFIED_CHANNELS:
            ch_val = None

        m_type = rec_match.group("type").upper()
        tier = rec_match.group("tier").upper()
        bays_raw = int(rec_match.group("bays"))
        poe_raw = rec_match.group("poe")
        poe_val = int(poe_raw) if poe_raw else None

        # Determine family
        if m_type in ("NI", "NXI"):
            family = FAMILY_NVR
        elif any(m_type.startswith(x) for x in ("HGHI", "HQHI", "HUHI", "HWI")):
            family = FAMILY_DVR
        else:
            family = FAMILY_UNKNOWN

        # Validate SATA bays against strict (family, tier) rules
        sata_bays: int | None = None
        family_tiers = VERIFIED_SATA_RULES.get(family)
        if family_tiers and tier in family_tiers and bays_raw in family_tiers[tier]:
            sata_bays = bays_raw
        else:
            sata_bays = None

        # Cross-check with description for conflicts (do not silently trust description!)
        if desc:
            desc_lower = desc.lower()
            if family == FAMILY_NVR:
                if re.search(r"\b(?:dvr|xvr)\b", desc_lower):
                    warnings.append(
                        f"Veri kalitesi uyarısı: {model_str} model kodu NVR ailesine aittir, "
                        f"ancak açıklama metninde 'DVR' geçmektedir. Model kodu ve teknik özellikleri esas alındı."
                    )
            elif family == FAMILY_DVR:
                if re.search(r"\b(?:nvr)\b|ip kayit", desc_lower):
                    warnings.append(
                        f"Veri kalitesi uyarısı: {model_str} model kodu DVR / Turbo HD ailesine aittir, "
                        f"ancak açıklama metninde 'NVR' geçmektedir. Model kodu ve teknik özellikleri esas alındı."
                    )
                if re.search(r"\b(?:poe)\b", desc_lower):
                    warnings.append(
                        f"Veri kalitesi uyarısı: {model_str} model kodu analog DVR ailesine aittir, "
                        f"ancak açıklama metninde 'PoE' geçmektedir."
                    )

        return HikvisionModelInfo(
            brand="Hikvision",
            model=model_str,
            family=family,
            channels=ch_val,
            sata_bays=sata_bays,
            poe_ports=poe_val,
            confidence="high",
            source="model_code",
            warnings=warnings,
        )

    # 2. General recorder pattern with unverified tier/suffix
    gen_rec_match = GENERAL_RECORDER_PATTERN.search(raw)
    if gen_rec_match:
        model_str = gen_rec_match.group("raw_code").strip()
        if " / " in model_str:
            model_str = model_str.split(" / ")[0].strip()

        ch_raw = gen_rec_match.group("channels")
        ch_val = int(ch_raw) if ch_raw else None
        if ch_val not in VERIFIED_CHANNELS:
            ch_val = None

        m_type = gen_rec_match.group("type").upper()
        if m_type in ("NI", "NXI"):
            family = FAMILY_NVR
        elif any(m_type.startswith(x) for x in ("HGHI", "HQHI", "HUHI", "HWI")):
            family = FAMILY_DVR
        else:
            family = FAMILY_UNKNOWN

        poe_match = re.search(r"/(?P<poe>\d+)P\b", model_str, re.IGNORECASE)
        poe_val = int(poe_match.group("poe")) if poe_match else None

        # Do NOT guess SATA bays for unverified tier/suffix
        return HikvisionModelInfo(
            brand="Hikvision",
            model=model_str,
            family=family,
            channels=ch_val,
            sata_bays=None,
            poe_ports=poe_val,
            confidence="medium" if family != FAMILY_UNKNOWN else "low",
            source="model_code",
            warnings=warnings,
        )

    # 3. IP Camera pattern: DS-2CD..., DS-2DE...
    ip_cam_match = IP_CAMERA_PATTERN.search(raw)
    if ip_cam_match:
        model_str = ip_cam_match.group("raw_code").strip()
        if " / " in model_str:
            model_str = model_str.split(" / ")[0].strip()
        return HikvisionModelInfo(
            brand="Hikvision",
            model=model_str,
            family=FAMILY_IP_CAMERA,
            confidence="high",
            source="model_code",
            warnings=warnings,
        )

    # 4. Analog Camera pattern: DS-2CE...
    analog_cam_match = ANALOG_CAMERA_PATTERN.search(raw)
    if analog_cam_match:
        model_str = analog_cam_match.group("raw_code").strip()
        if " / " in model_str:
            model_str = model_str.split(" / ")[0].strip()
        return HikvisionModelInfo(
            brand="Hikvision",
            model=model_str,
            family=FAMILY_ANALOG_CAMERA,
            confidence="high",
            source="model_code",
            warnings=warnings,
        )

    # 5. Generic Hikvision pattern or unknown
    generic_match = GENERIC_HIK_PATTERN.search(raw)
    if generic_match:
        model_str = generic_match.group("raw_code").strip()
        if " / " in model_str:
            model_str = model_str.split(" / ")[0].strip()
        return HikvisionModelInfo(
            brand="Hikvision",
            model=model_str,
            family=FAMILY_UNKNOWN,
            confidence="low",
            source="model_code",
            warnings=warnings,
        )

    # 6. Fallback if no recognizable Hikvision code found
    return HikvisionModelInfo(
        brand=brand or "Hikvision",
        model=raw,
        family=FAMILY_UNKNOWN,
        confidence="none",
        source="raw_input",
        warnings=warnings,
    )
