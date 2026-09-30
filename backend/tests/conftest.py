from types import SimpleNamespace

import pytest
from fastapi.testclient import TestClient

# Bu modüller kimlik doğrulamanın kendisini sınar; sahte oturum verilmez.
REAL_AUTH_MODULES = {"test_auth_api", "test_api_auth_required"}


@pytest.fixture(autouse=True)
def _isolated_teklifpro_config(tmp_path_factory, monkeypatch):
    """Testler kullanıcının gerçek %LOCALAPPDATA%\\TeklifPro ayarına/durumuna yazmaz."""
    monkeypatch.setenv("TEKLIFPRO_CONFIG_DIR", str(tmp_path_factory.mktemp("teklifpro_config")))


@pytest.fixture(autouse=True)
def _authenticated_api_tests(request, monkeypatch):
    """Veri uçları token ister (bkz. app.main.PROTECTED_ROUTERS). Uç davranışını
    sınayan testler oturum açılmış sayılır: TestClient varsayılan olarak bir
    Bearer başlığı gönderir ve bu başlık sahte kullanıcıya çözülür. Gerçek token
    doğrulaması test_api_auth_required.py ve test_auth_api.py'de sınanır."""
    if request.module.__name__.rsplit(".", 1)[-1] in REAL_AUTH_MODULES:
        return
    from app.routers import auth
    from app.services.auth_service import AuthService

    monkeypatch.setattr(auth, "verify_access_token", lambda token: 1)

    async def fake_get_by_id(self, user_id):
        return SimpleNamespace(id=user_id, username="test", is_active=True)

    monkeypatch.setattr(AuthService, "get_by_id", fake_get_by_id)

    original_init = TestClient.__init__

    def init_with_token(self, *args, **kwargs):
        headers = dict(kwargs.pop("headers", None) or {})
        headers.setdefault("Authorization", "Bearer test-token")
        original_init(self, *args, headers=headers, **kwargs)

    monkeypatch.setattr(TestClient, "__init__", init_with_token)
