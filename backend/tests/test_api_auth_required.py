"""Sunucu handoff: veri uçları token ister, sunucu ortamı güvenli ayarlarla açılır.

Bu modül conftest'teki sahte oturumu kullanmaz (REAL_AUTH_MODULES).
"""
import asyncio
import time

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.config import DEV_SECRET_KEY, get_settings
from app.core import security
from app.database import Base, get_session
from app.main import create_app
from app.services.auth_service import AuthService

PUBLIC = {("GET", "/api/v1/health"), ("POST", "/api/v1/auth/login"), ("POST", "/api/v1/auth/logout")}
STRONG = "x" * 40


@pytest.fixture
def settings_env(monkeypatch):
    """Ortam değişkenlerini değiştirip ayar önbelleğini temizler."""

    def apply(**values):
        for key, value in values.items():
            if value is None:
                monkeypatch.delenv(key, raising=False)
            else:
                monkeypatch.setenv(key, value)
        get_settings.cache_clear()

    yield apply
    get_settings.cache_clear()


@pytest.fixture
def api():
    engine = create_async_engine("sqlite+aiosqlite:///:memory:", poolclass=StaticPool)
    sessions = async_sessionmaker(engine, expire_on_commit=False)

    async def setup():
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        async with sessions() as session:
            await AuthService(session).ensure_local_test_user(
                username="cenk", password="test1234", email="cenk@local.dev"
            )

    asyncio.run(setup())

    async def session():
        async with sessions() as db:
            yield db

    app = create_app()
    app.dependency_overrides[get_session] = session
    with TestClient(app) as client:
        yield app, client
    asyncio.run(engine.dispose())


def all_routes(app):
    for route in app.routes:
        path = getattr(route, "path", "")
        if not path.startswith("/api/v1"):
            continue
        for method in sorted(getattr(route, "methods", None) or ()):
            if method != "HEAD":
                yield method, path


def test_every_data_endpoint_requires_a_token(api):
    app, client = api
    checked = 0
    for method, path in all_routes(app):
        if (method, path) in PUBLIC:
            continue
        url = path.replace("{", "").replace("}", "")  # yol parametrelerine sahte değer
        url = "/".join("1" if part.endswith("id") or part in {"visit_id", "approval_id"} else part
                       for part in url.split("/"))
        res = client.request(method, url, json={})
        assert res.status_code == 401, (method, path, res.status_code)
        checked += 1
    assert checked >= 85  # 92 uçtan yalnız health/login/logout açık


def test_public_endpoints_stay_open(api):
    _, client = api
    assert client.get("/api/v1/health").status_code == 200
    assert client.post("/api/v1/auth/logout").status_code == 200


def test_login_token_unlocks_data_and_tampered_or_expired_token_does_not(api):
    _, client = api
    res = client.post("/api/v1/auth/login", json={"email": "cenk", "password": "test1234"})
    assert res.status_code == 200
    token = res.json()["access_token"]
    ok = client.get("/api/v1/customers/", headers={"Authorization": f"Bearer {token}"})
    assert ok.status_code == 200

    tampered = token[:-1] + ("0" if token[-1] != "0" else "1")
    assert client.get("/api/v1/customers/", headers={"Authorization": f"Bearer {tampered}"}).status_code == 401

    expired = security.create_access_token(1, expires_in_seconds=-1)
    res = client.get("/api/v1/customers/", headers={"Authorization": f"Bearer {expired}"})
    assert res.status_code == 401
    assert "süresi dolmuş" in res.json()["detail"]


def test_token_lifetime_comes_from_settings(settings_env):
    settings_env(ACCESS_TOKEN_EXPIRE_MINUTES="60")
    token = security.create_access_token(1)
    expires_at = int(token.split(":")[1])
    assert 3500 < expires_at - int(time.time()) <= 3600


def test_server_refuses_to_start_without_a_strong_secret(settings_env):
    for weak in (None, "kisa", DEV_SECRET_KEY, "change-me-" + "x" * 40):
        settings_env(ENVIRONMENT="test", SECRET_KEY=weak)
        with pytest.raises(RuntimeError, match="SECRET_KEY"):
            create_app()


def test_server_mode_hides_docs_limits_cors_and_external_backup(settings_env):
    settings_env(ENVIRONMENT="test", SECRET_KEY=STRONG, CORS_ORIGINS=None)
    app = create_app()
    with TestClient(app) as client:
        assert client.get("/docs").status_code == 404
        assert client.get("/openapi.json").status_code == 404
        health = client.get("/api/v1/health", headers={"Origin": "https://evil.example"})
        assert health.json()["environment"] == "test"
        assert "access-control-allow-origin" not in health.headers

    from app.routers import system
    with pytest.raises(Exception) as err:
        system._local_only()
    assert getattr(err.value, "status_code", None) == 403


def test_server_secret_signs_differently_from_dev_key(settings_env):
    settings_env(ENVIRONMENT="development", SECRET_KEY=None)
    dev_token = security.create_access_token(7)
    assert security.verify_access_token(dev_token) == 7  # Windows oturumları bozulmaz
    settings_env(ENVIRONMENT="test", SECRET_KEY=STRONG)
    assert security.verify_access_token(dev_token) is None
    assert security.verify_access_token(security.create_access_token(7)) == 7


def test_explicit_cors_origins(settings_env):
    settings_env(ENVIRONMENT="test", SECRET_KEY=STRONG, CORS_ORIGINS="https://teklif-test.example.com")
    with TestClient(create_app()) as client:
        res = client.get("/api/v1/health", headers={"Origin": "https://teklif-test.example.com"})
        assert res.headers.get("access-control-allow-origin") == "https://teklif-test.example.com"
