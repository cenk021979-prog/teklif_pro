import pytest


@pytest.fixture(autouse=True)
def _isolated_teklifpro_config(tmp_path_factory, monkeypatch):
    """Testler kullanıcının gerçek %LOCALAPPDATA%\\TeklifPro ayarına/durumuna yazmaz."""
    monkeypatch.setenv("TEKLIFPRO_CONFIG_DIR", str(tmp_path_factory.mktemp("teklifpro_config")))
