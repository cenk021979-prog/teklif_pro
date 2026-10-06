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
    sınayan testlerde her TestClient'ın uygulamasında get_current_user sahte
    kullanıcıyla değiştirilir. Böylece kimlik adımı hiçbir veritabanına
    bağlanmaz (ne gerçek yerel DB'ye ne DATABASE_URL'siz ortamda). Gerçek token
    doğrulaması test_api_auth_required.py ve test_auth_api.py'de sınanır."""
    if request.module.__name__.rsplit(".", 1)[-1] in REAL_AUTH_MODULES:
        return
    from app.routers.auth import get_current_user

    async def fake_user():
        # Uç davranışını sınayan testler Yönetici ile çalışır; yetki kapısı
        # test_user_roles.py'de rol rol sınanır.
        return SimpleNamespace(id=1, username="test", is_active=True, roles=["admin"], start_screen=None)

    original_init = TestClient.__init__

    def init_authenticated(self, app, *args, **kwargs):
        overrides = getattr(app, "dependency_overrides", None)
        if overrides is not None:
            overrides.setdefault(get_current_user, fake_user)
        original_init(self, app, *args, **kwargs)

    monkeypatch.setattr(TestClient, "__init__", init_authenticated)
