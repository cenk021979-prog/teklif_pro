from __future__ import annotations

import asyncio
import threading
from datetime import date
from http.client import IncompleteRead
from urllib.error import URLError

import pytest
from fastapi.testclient import TestClient

from app.main import create_app
from app.routers import exchange_rates
from app.services import exchange_rate_service as rate_module
from app.services.exchange_rate_service import ExchangeRateService, parse_tcmb_rates


# Deliberately different effective/forex selling values prove the right field
# is used. EUR Unit=100 proves the response is for one EUR, not the whole unit.
XML = b'''<?xml version="1.0" encoding="UTF-8"?>
<Tarih_Date Tarih="18.09.2026" Date="09/18/2026">
 <Currency CurrencyCode="USD"><Unit>1</Unit><ForexSelling>11.0000</ForexSelling><BanknoteSelling>43.2500</BanknoteSelling></Currency>
 <Currency CurrencyCode="EUR"><Unit>100</Unit><ForexSelling>12.0000</ForexSelling><BanknoteSelling>5012.5000</BanknoteSelling></Currency>
</Tarih_Date>'''


@pytest.fixture
def setup(monkeypatch, tmp_path):
    cache_file = tmp_path / "last_exchange_rates.json"
    service = ExchangeRateService(cache_file_path=cache_file)
    monkeypatch.setattr(exchange_rates, "exchange_rate_service", service)
    calls = []

    def download():
        calls.append(True)
        return XML

    monkeypatch.setattr(rate_module, "_download_tcmb_xml", download)
    with TestClient(create_app()) as client:
        yield client, service, calls


def test_parser_effective_selling_unit_and_published_date():
    rates = parse_tcmb_rates(XML)
    assert rates["USD"].rate == 43.25
    assert rates["EUR"].rate == 50.125
    assert rates["USD"].rate_date == date(2026, 9, 18)
    assert not rates["USD"].stale
    english_date = XML.replace(b'Tarih="18.09.2026" ', b"")
    assert parse_tcmb_rates(english_date)["EUR"].rate_date == date(2026, 9, 18)
    comma_value = XML.replace(b"43.2500", b"43,2500")
    assert parse_tcmb_rates(comma_value)["USD"].rate == 43.25


@pytest.mark.parametrize("old,new", [
    (b"<BanknoteSelling>43.2500</BanknoteSelling>", b""),
    (b"43.2500", b"NaN"), (b"43.2500", b"Infinity"),
    (b"43.2500", b"-1"), (b"43.2500", b"0"),
    (b"<Unit>1</Unit>", b""), (b"<Unit>1</Unit>", b"<Unit>0</Unit>"),
    (b"<Unit>1</Unit>", b"<Unit>1.5</Unit>"),
    (b"<Unit>1</Unit>", b"<Unit>NaN</Unit>"),
    (b'Tarih="18.09.2026" Date="09/18/2026"', b'Tarih="invalid"'),
    (b'CurrencyCode="EUR"', b'CurrencyCode="GBP"'),
    (b'CurrencyCode="EUR"', b'CurrencyCode="USD"'),
])
def test_parser_rejects_invalid_or_partial_xml(old, new):
    with pytest.raises(ValueError):
        parse_tcmb_rates(XML.replace(old, new))


def test_both_endpoints_share_cache_and_flutter_contract(setup):
    client, _, calls = setup
    usd = client.get("/api/v1/exchange-rates/usd-try")
    eur = client.get("/api/v1/exchange-rates/eur-try")
    assert usd.status_code == eur.status_code == 200
    assert usd.json() == {
        "base_currency": "USD", "quote_currency": "TRY", "rate": 43.25,
        "rate_date": "2026-09-18", "source": "TCMB Efektif Satış", "stale": False,
    }
    assert eur.json()["base_currency"] == "EUR"
    assert eur.json()["rate"] == 50.125
    assert len(calls) == 1


def test_failed_refresh_returns_last_successful_date_and_marks_stale(setup, monkeypatch):
    client, service, _ = setup
    first = client.get("/api/v1/exchange-rates/usd-try").json()
    service._next_refresh = 0
    failures = []

    def unavailable():
        failures.append(True)
        raise URLError("offline")

    monkeypatch.setattr(rate_module, "_download_tcmb_xml", unavailable)
    stale = client.get("/api/v1/exchange-rates/usd-try")
    assert stale.status_code == 200
    assert stale.json()["stale"] is True
    assert stale.json()["rate"] == first["rate"]
    assert stale.json()["rate_date"] == first["rate_date"]
    assert "son başarılı kur" in stale.json()["source"]
    assert client.get("/api/v1/exchange-rates/eur-try").json()["stale"] is True
    assert len(failures) == 1  # Avoid repeated upstream failures during retry TTL.
    service._next_refresh = 0
    monkeypatch.setattr(rate_module, "_download_tcmb_xml", lambda: XML.replace(b"43.2500", b"44.1000"))
    recovered = client.get("/api/v1/exchange-rates/usd-try").json()
    assert recovered["rate"] == 44.1
    assert recovered["stale"] is False


def test_partial_refresh_does_not_overwrite_good_rates(setup, monkeypatch):
    client, service, _ = setup
    client.get("/api/v1/exchange-rates/usd-try")
    service._next_refresh = 0
    monkeypatch.setattr(rate_module, "_download_tcmb_xml", lambda: XML.replace(b"43.2500", b"999").replace(b'CurrencyCode="EUR"', b'CurrencyCode="GBP"'))
    result = client.get("/api/v1/exchange-rates/usd-try").json()
    assert result["stale"] is True
    assert result["rate"] == 43.25


@pytest.mark.parametrize("failure", [URLError("offline"), TimeoutError("timeout"), ValueError("bad XML"), IncompleteRead(b"partial")])
def test_cold_start_failure_is_503_without_fake_rate(setup, monkeypatch, failure):
    client, _, _ = setup

    def unavailable():
        raise failure

    monkeypatch.setattr(rate_module, "_download_tcmb_xml", unavailable)
    for path in ("usd-try", "eur-try"):
        response = client.get(f"/api/v1/exchange-rates/{path}")
        assert response.status_code == 503
        assert "rate" not in response.json()
        assert "önceki kur bulunmuyor" in response.json()["detail"]


def test_xml_download_is_off_event_loop_and_concurrent_requests_share_refresh(monkeypatch):
    service = ExchangeRateService()
    main_thread = threading.get_ident()
    download_threads = []

    def download():
        download_threads.append(threading.get_ident())
        return XML

    monkeypatch.setattr(rate_module, "_download_tcmb_xml", download)

    async def concurrent_requests():
        return await asyncio.gather(service.get_rate("USD"), service.get_rate("EUR"))

    usd, eur = asyncio.run(concurrent_requests())
    assert (usd.rate, eur.rate) == (43.25, 50.125)
    assert len(download_threads) == 1
    assert download_threads[0] != main_thread


def test_downloader_sets_https_timeout_and_bounds_response(monkeypatch):
    calls = []

    class FakeResponse:
        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def read(self, size):
            calls.append(size)
            return XML

    def urlopen(request, timeout):
        assert request.full_url == "https://www.tcmb.gov.tr/kurlar/today.xml"
        assert timeout == 5
        return FakeResponse()

    monkeypatch.setattr(rate_module.urllib.request, "urlopen", urlopen)
    assert rate_module._download_tcmb_xml() == XML
    assert calls == [rate_module.MAX_XML_BYTES + 1]


def test_persistent_cache_saved_on_success(setup):
    client, service, _ = setup
    assert not service._cache_file_path.is_file()
    res = client.get("/api/v1/exchange-rates/usd-try")
    assert res.status_code == 200
    assert service._cache_file_path.is_file()

    import json
    data = json.loads(service._cache_file_path.read_text(encoding="utf-8"))
    assert "rates" in data
    assert data["rates"]["USD"]["rate"] == 43.25
    assert data["rates"]["EUR"]["rate"] == 50.125


def test_cold_start_fallback_uses_persistent_cache_when_offline(monkeypatch, tmp_path):
    import json
    cache_file = tmp_path / "last_exchange_rates.json"
    cache_data = {
        "saved_at": "2026-09-17T15:00:00",
        "rates": {
            "USD": {
                "base_currency": "USD",
                "quote_currency": "TRY",
                "rate": 42.50,
                "rate_date": "2026-09-17",
                "source": "TCMB Efektif Satış",
            },
            "EUR": {
                "base_currency": "EUR",
                "quote_currency": "TRY",
                "rate": 48.00,
                "rate_date": "2026-09-17",
                "source": "TCMB Efektif Satış",
            },
        },
    }
    cache_file.write_text(json.dumps(cache_data), encoding="utf-8")

    service = ExchangeRateService(cache_file_path=cache_file)
    monkeypatch.setattr(exchange_rates, "exchange_rate_service", service)

    def unavailable():
        raise URLError("offline")

    monkeypatch.setattr(rate_module, "_download_tcmb_xml", unavailable)

    with TestClient(create_app()) as client:
        usd = client.get("/api/v1/exchange-rates/usd-try")
        assert usd.status_code == 200
        usd_data = usd.json()
        assert usd_data["stale"] is True
        assert usd_data["rate"] == 42.50
        assert usd_data["rate_date"] == "2026-09-17"
        assert "Kalıcı Önbellek" in usd_data["source"]
        assert "17.09.2026" in usd_data["source"]

        eur = client.get("/api/v1/exchange-rates/eur-try")
        assert eur.status_code == 200
        eur_data = eur.json()
        assert eur_data["stale"] is True
        assert eur_data["rate"] == 48.00


def test_corrupted_persistent_cache_falls_back_to_503(monkeypatch, tmp_path):
    cache_file = tmp_path / "last_exchange_rates.json"
    cache_file.write_text("{invalid json garbage", encoding="utf-8")

    service = ExchangeRateService(cache_file_path=cache_file)
    monkeypatch.setattr(exchange_rates, "exchange_rate_service", service)

    def unavailable():
        raise URLError("offline")

    monkeypatch.setattr(rate_module, "_download_tcmb_xml", unavailable)

    with TestClient(create_app()) as client:
        response = client.get("/api/v1/exchange-rates/usd-try")
        assert response.status_code == 503
        assert "önceki kur bulunmuyor" in response.json()["detail"]

