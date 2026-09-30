"""TCMB effective selling rates with a process-local last successful snapshot.

This cache is intentionally not persistent: restarting the API loses the last
successful rates. A cold start with TCMB unavailable returns 503, never a made-up
rate. All blocking download and lock work is dispatched to FastAPI's threadpool.
"""
from __future__ import annotations

import json
import os
import math
import threading
import time
import urllib.request
import xml.etree.ElementTree as ET
from datetime import date, datetime, timezone
from decimal import Decimal, InvalidOperation
from http.client import HTTPException
from pathlib import Path
from typing import Literal

from fastapi.concurrency import run_in_threadpool
from pydantic import BaseModel, ConfigDict, Field



TCMB_TODAY_URL = "https://www.tcmb.gov.tr/kurlar/today.xml"
REQUEST_TIMEOUT_SECONDS = 5
CACHE_TTL_SECONDS = 3600
RETRY_SECONDS = 30
MAX_XML_BYTES = 1_000_000
Currency = Literal["USD", "EUR"]


class ExchangeRateUnavailable(Exception):
    """No validated current or previously successful TCMB rates are available."""


class ExchangeRateSnapshot(BaseModel):
    model_config = ConfigDict(frozen=True, allow_inf_nan=False)

    base_currency: Currency
    quote_currency: Literal["TRY"] = "TRY"
    rate: float = Field(gt=0)
    rate_date: date
    source: str = "TCMB Efektif Satış"
    stale: bool = False


def parse_tcmb_rates(xml: bytes) -> dict[str, ExchangeRateSnapshot]:
    """Parse published date and BanknoteSelling per one unit of each currency."""
    if len(xml) > MAX_XML_BYTES or b"<!DOCTYPE" in xml.upper() or b"<!ENTITY" in xml.upper():
        raise ValueError("Geçersiz TCMB XML belgesi.")
    root = ET.fromstring(xml)
    published_date: date | None = None
    for attribute, date_format in (("Tarih", "%d.%m.%Y"), ("Date", "%m/%d/%Y")):
        raw_date = root.get(attribute, "").strip()
        if raw_date:
            try:
                published_date = datetime.strptime(raw_date, date_format).date()
                break
            except ValueError:
                continue
    if published_date is None:
        raise ValueError("TCMB yayın tarihi bulunamadı.")
    snapshots: dict[str, ExchangeRateSnapshot] = {}
    for currency in root.findall("Currency"):
        code = currency.get("CurrencyCode") or currency.get("Kod")
        if code not in ("USD", "EUR"):
            continue
        if code in snapshots:
            raise ValueError("TCMB para birimi yinelenmiş.")
        try:
            amount = Decimal((currency.findtext("BanknoteSelling") or "").strip().replace(",", "."))
            unit = Decimal((currency.findtext("Unit") or "").strip())
            if not amount.is_finite() or not unit.is_finite() or amount <= 0 or unit <= 0 or unit != unit.to_integral_value():
                raise ValueError("TCMB kur veya birim değeri geçersiz.")
            rate = float(amount / unit)
            if not math.isfinite(rate) or rate <= 0:
                raise ValueError("TCMB kur değeri sonlu ve pozitif olmalıdır.")
        except (InvalidOperation, OverflowError) as exc:
            raise ValueError("TCMB kur veya birim değeri geçersiz.") from exc
        snapshots[code] = ExchangeRateSnapshot(base_currency=code, rate=rate, rate_date=published_date)
    if set(snapshots) != {"USD", "EUR"}:
        raise ValueError("TCMB USD/EUR efektif satış kurları bulunamadı.")
    return snapshots


def _download_tcmb_xml() -> bytes:
    request = urllib.request.Request(TCMB_TODAY_URL, headers={"User-Agent": "TeklifPro/0.1", "Accept": "application/xml"})
    with urllib.request.urlopen(request, timeout=REQUEST_TIMEOUT_SECONDS) as response:
        content = response.read(MAX_XML_BYTES + 1)
    if len(content) > MAX_XML_BYTES:
        raise ValueError("TCMB XML yanıtı beklenen boyutu aşıyor.")
    return content


# Sunucuda uygulama klasörü salt okunurdur; önbellek TEKLIFPRO_CACHE_DIR ile
# veri alanına alınır. Yerelde varsayılan eski yer (app/data).
DEFAULT_CACHE_DIR = Path(
    os.environ.get("TEKLIFPRO_CACHE_DIR")
    or Path(__file__).resolve().parent.parent / "data"
)
DEFAULT_CACHE_FILE = DEFAULT_CACHE_DIR / "last_exchange_rates.json"


class ExchangeRateService:
    def __init__(self, cache_file_path: Path | str | None = None) -> None:
        self._lock = threading.Lock()
        self._snapshots: dict[str, ExchangeRateSnapshot] = {}
        self._next_refresh = 0.0
        self._stale = False
        self._cache_file_path: Path | None = (
            Path(cache_file_path) if cache_file_path is not None else DEFAULT_CACHE_FILE
        )

    def _save_persistent_cache(self, snapshots: dict[str, ExchangeRateSnapshot]) -> None:
        if not self._cache_file_path:
            return
        try:
            self._cache_file_path.parent.mkdir(parents=True, exist_ok=True)
            payload = {
                "saved_at": datetime.now(timezone.utc).isoformat(),
                "rates": {
                    k: {
                        "base_currency": v.base_currency,
                        "quote_currency": v.quote_currency,
                        "rate": v.rate,
                        "rate_date": v.rate_date.isoformat(),
                        "source": v.source,
                    }
                    for k, v in snapshots.items()
                },
            }
            tmp_file = self._cache_file_path.with_suffix(".tmp")
            tmp_file.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
            tmp_file.replace(self._cache_file_path)
        except Exception:
            pass

    def _load_persistent_cache(self) -> dict[str, ExchangeRateSnapshot] | None:
        if not self._cache_file_path or not self._cache_file_path.is_file():
            return None
        try:
            content = self._cache_file_path.read_text(encoding="utf-8")
            data = json.loads(content)
            rates_dict = data.get("rates", {})
            if "USD" not in rates_dict or "EUR" not in rates_dict:
                return None
            result: dict[str, ExchangeRateSnapshot] = {}
            for code in ("USD", "EUR"):
                item = rates_dict[code]
                rate_val = float(item["rate"])
                if not math.isfinite(rate_val) or rate_val <= 0:
                    return None
                rate_date_val = datetime.strptime(item["rate_date"][:10], "%Y-%m-%d").date()
                result[code] = ExchangeRateSnapshot(
                    base_currency=code,  # type: ignore[arg-type]
                    quote_currency="TRY",
                    rate=rate_val,
                    rate_date=rate_date_val,
                    source=f"TCMB Efektif Satış (Kalıcı Önbellek - {rate_date_val.strftime('%d.%m.%Y')}; çevrimdışı)",
                    stale=True,
                )
            return result
        except Exception:
            return None

    async def get_rate(self, currency: Currency) -> ExchangeRateSnapshot:
        return await run_in_threadpool(self._get_rate, currency)

    def _get_rate(self, currency: Currency) -> ExchangeRateSnapshot:
        with self._lock:
            if not self._snapshots or time.monotonic() >= self._next_refresh:
                try:
                    snapshots = parse_tcmb_rates(_download_tcmb_xml())
                except (OSError, ValueError, LookupError, HTTPException, ET.ParseError) as exc:
                    if not self._snapshots:
                        loaded = self._load_persistent_cache()
                        if loaded:
                            self._snapshots = loaded
                            self._stale = True
                            self._next_refresh = time.monotonic() + RETRY_SECONDS
                        else:
                            raise ExchangeRateUnavailable(
                                "TCMB kuru alınamadı; doğrulanmış önceki kur bulunmuyor."
                            ) from exc
                    else:
                        self._stale = True
                        self._next_refresh = time.monotonic() + RETRY_SECONDS
                else:
                    self._snapshots = snapshots
                    self._stale = False
                    self._next_refresh = time.monotonic() + CACHE_TTL_SECONDS
                    self._save_persistent_cache(snapshots)

            snapshot = self._snapshots[currency]
            if self._stale:
                return snapshot.model_copy(update={
                    "stale": True,
                    "source": snapshot.source
                    if "Kalıcı Önbellek" in snapshot.source
                    else "TCMB Efektif Satış (son başarılı kur; yenileme yapılamadı)",
                })
            return snapshot


exchange_rate_service = ExchangeRateService()

