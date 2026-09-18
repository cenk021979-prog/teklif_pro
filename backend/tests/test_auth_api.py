import asyncio
import pytest
from fastapi.testclient import TestClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.pool import StaticPool

from app.core.security import hash_password, verify_password
from app.database import Base, get_session
from app.main import create_app
from app.services.auth_service import AuthService


@pytest.fixture
def auth_client():
    engine = create_async_engine(
        "sqlite+aiosqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    session_factory = async_sessionmaker(engine, expire_on_commit=False)

    app = create_app()

    async def override_get_session():
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        async with session_factory() as session:
            yield session

    app.dependency_overrides[get_session] = override_get_session

    async def init_user():
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        async with session_factory() as session:
            service = AuthService(session)
            await service.ensure_local_test_user(
                username="cenk",
                password="test1234",
                email="cenk@gudeteknoloji.com.tr",
                full_name="Cenk",
                company_name="Güde Teknoloji",
            )

    asyncio.run(init_user())

    with TestClient(app) as client:
        yield client


def test_password_hashing_and_verification():
    h1 = hash_password("test1234")
    h2 = hash_password("test1234")
    assert h1 != h2, "Salts must be unique per hash!"
    assert verify_password("test1234", h1) is True
    assert verify_password("test1234", h2) is True
    assert verify_password("wrongpass", h1) is False
    assert verify_password("test12345", h2) is False


def test_login_with_username_success(auth_client: TestClient):
    resp = auth_client.post(
        "/api/v1/auth/login",
        json={"email": "cenk", "password": "test1234"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert "access_token" in data
    assert data["token_type"] == "bearer"
    assert data["user"]["email"] == "cenk@gudeteknoloji.com.tr"
    assert data["user"]["full_name"] == "Cenk"
    assert data["user"]["company_name"] == "Güde Teknoloji"


def test_login_with_email_success(auth_client: TestClient):
    resp = auth_client.post(
        "/api/v1/auth/login",
        json={"email": "cenk@gudeteknoloji.com.tr", "password": "test1234"},
    )
    assert resp.status_code == 200
    data = resp.json()
    assert "access_token" in data
    assert data["user"]["full_name"] == "Cenk"


def test_login_wrong_password_rejected(auth_client: TestClient):
    resp = auth_client.post(
        "/api/v1/auth/login",
        json={"email": "cenk", "password": "wrongpassword999"},
    )
    assert resp.status_code == 401
    assert "Geçersiz" in resp.json()["detail"]


def test_login_nonexistent_user_rejected(auth_client: TestClient):
    resp = auth_client.post(
        "/api/v1/auth/login",
        json={"email": "bilinmeyen_kullanici", "password": "test1234"},
    )
    assert resp.status_code == 401


def test_me_authenticated_and_unauthenticated(auth_client: TestClient):
    # Unauthenticated
    unauth_resp = auth_client.get("/api/v1/auth/me")
    assert unauth_resp.status_code == 401

    # Login first
    login_resp = auth_client.post(
        "/api/v1/auth/login",
        json={"email": "cenk", "password": "test1234"},
    )
    token = login_resp.json()["access_token"]

    # Authenticated
    auth_resp = auth_client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert auth_resp.status_code == 200
    assert auth_resp.json()["email"] == "cenk@gudeteknoloji.com.tr"


def test_logout_endpoint(auth_client: TestClient):
    resp = auth_client.post("/api/v1/auth/logout")
    assert resp.status_code == 200
    assert resp.json()["status"] == "ok"
