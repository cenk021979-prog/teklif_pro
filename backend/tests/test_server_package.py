"""Sunucu ZIP paketi: içerik kuralları ve paketin kendi başına çalışması.

Paket git HEAD'den üretilir; git deposu yoksa (ör. git archive ile dışa
aktarılmış kopya) test atlanır.
"""
import json
import os
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parents[2]
pytestmark = pytest.mark.skipif(not (REPO / ".git").exists(), reason="git deposu yok")


@pytest.fixture(scope="module")
def package(tmp_path_factory):
    sys.path.insert(0, str(REPO / "deploy"))
    try:
        import build_server_zip
    finally:
        sys.path.pop(0)
    out = tmp_path_factory.mktemp("dist")
    return build_server_zip.build(out)


def test_zip_contains_server_files_only(package):
    with zipfile.ZipFile(package) as zf:
        names = set(zf.namelist())
        root = "TeklifPro_Server/"
        for required in ("install.sh", "update.sh", "backup.sh", "diagnose.sh", "healthcheck.sh",
                         "uninstall.sh", "import_db.sh", "install_web.sh", "teklifpro-admin", "lib/common.sh", "lib/run_with_env.py", ".env.example",
                         "README_SERVER.md", "SERVER_OWNER_FEEDBACK.md", "VERSION", "VERSION.env",
                         "systemd/teklifpro.service", "systemd/teklifpro-backup.timer",
                         "proxy/nginx.conf.example", "proxy/Caddyfile.example",
                         "backend/app/main.py", "backend/alembic.ini", "backend/requirements-server.txt",
                         "backend/tools/backup.py", "backend/tools/create_user.py",
                         "backend/tools/quick_quote_calculator.py"):
            assert root + required in names, required
        for name in names:
            assert name.startswith(root)
            assert not name.endswith((".db", ".pyc", "/.env")), name
            for banned in ("/tests/", "/.venv/", "/build/", "/backups/", "__pycache__", "lib/screens", "pubspec"):
                assert banned not in name, name
        for script in ("install.sh", "update.sh", "import_db.sh", "install_web.sh", "teklifpro-admin", "lib/common.sh"):
            info = zf.getinfo(root + script)
            data = zf.read(info)
            assert b"\r\n" not in data, script
            assert info.create_system == 3, f"{script}: unzip izinleri uygulamaz"
            if script != "lib/common.sh":
                assert (info.external_attr >> 16) & 0o111, f"{script} çalıştırılabilir değil"
        env = zf.read(root + ".env.example").decode()
        assert "\nSECRET_KEY=\n" in env and "ENVIRONMENT=test" in env
        reqs = zf.read(root + "backend/requirements-server.txt").decode()
        assert "aiosqlite==" in reqs and "asyncpg" not in reqs
        version = zf.read(root + "VERSION").decode()
        assert "channel: server" in version


def test_package_runs_on_its_own(package, tmp_path):
    """Paketi açıp YALNIZ onun dosyalarıyla: boş DB → migration → kullanıcı →
    giriş → token zorunluluğu → yedek. Repo'daki kod kullanılmaz."""
    with zipfile.ZipFile(package) as zf:
        zf.extractall(tmp_path)
    backend = tmp_path / "TeklifPro_Server" / "backend"
    data = tmp_path / "var"
    env = {
        **{k: v for k, v in os.environ.items() if not k.startswith(("TEKLIFPRO_", "PYTHON"))},
        "ENVIRONMENT": "test",
        "SECRET_KEY": "s" * 64,
        "DATABASE_URL": f"sqlite+aiosqlite:///{(data / 'teklif_pro.db').as_posix()}",
        "TEKLIFPRO_BACKUP_DIR": str(data / "backups"),
        "TEKLIFPRO_CONFIG_DIR": str(data / "config"),
        "TEKLIFPRO_CACHE_DIR": str(data / "cache"),
        "TEKLIFPRO_LOG_DIR": str(data / "log"),
        "TEKLIFPRO_NEW_PASSWORD": "pilot-sifre-123",
        "PYTHONIOENCODING": "utf-8",
    }
    data.mkdir()

    def run(*args):
        res = subprocess.run([sys.executable, *args], cwd=backend, env=env,
                             capture_output=True, text=True, encoding="utf-8", errors="replace")
        assert res.returncode == 0, res.stderr[-2000:]
        return res.stdout

    run("-m", "alembic", "upgrade", "head")
    run("tools/create_user.py", "create", "--username", "pilot", "--email", "p@example.com",
        "--full-name", "Pilot")
    out = run("-c", """
import json
from fastapi.testclient import TestClient
import app.main as m
assert str(m.__file__).startswith(r'%s'), m.__file__  # paketteki kod
c = TestClient(m.create_app())
res = {
  'health': c.get('/api/v1/health').json(),
  'no_token': c.get('/api/v1/customers/').status_code,
  'docs': c.get('/docs').status_code,
}
tok = c.post('/api/v1/auth/login', json={'email': 'pilot', 'password': 'pilot-sifre-123'}).json()['access_token']
res['with_token'] = c.get('/api/v1/customers/', headers={'Authorization': 'Bearer ' + tok}).status_code
print(json.dumps(res))
""" % str(backend))
    result = json.loads(out.strip().splitlines()[-1])
    assert result["health"]["environment"] == "test"
    assert result["no_token"] == 401 and result["with_token"] == 200 and result["docs"] == 404

    backup = json.loads(run("tools/backup.py", "run", "--no-external"))
    assert backup["created"][0].startswith("daily/")
    assert list((data / "backups" / "daily").glob("*.db.gz"))
    shutil.rmtree(tmp_path / "TeklifPro_Server", ignore_errors=True)


def test_server_mode_refuses_the_dev_secret(package, tmp_path):
    with zipfile.ZipFile(package) as zf:
        zf.extractall(tmp_path)
    env = {**os.environ, "ENVIRONMENT": "test", "SECRET_KEY": "",
           "DATABASE_URL": "sqlite+aiosqlite:///:memory:"}
    res = subprocess.run([sys.executable, "-c", "import app.main"], env=env,
                         cwd=tmp_path / "TeklifPro_Server" / "backend", capture_output=True,
                         text=True, encoding="utf-8", errors="replace")
    assert res.returncode != 0 and "SECRET_KEY" in res.stderr


def test_env_file_parser_matches_systemd_style(tmp_path):
    sys.path.insert(0, str(REPO / "deploy" / "server" / "lib"))
    try:
        import run_with_env
    finally:
        sys.path.pop(0)
    env = tmp_path / "t.env"
    env.write_text(
        "\n".join([
            "# yorum",
            "",
            "ENVIRONMENT=test",
            "SECRET_KEY='abc def'",
            'export CORS_ORIGINS="https://x"',
            "BOZUK SATIR",
            "TEKLIFPRO_PORT=8055",
        ]),
        encoding="utf-8",
    )
    assert run_with_env.parse(str(env)) == {
        "ENVIRONMENT": "test", "SECRET_KEY": "abc def",
        "CORS_ORIGINS": "https://x", "TEKLIFPRO_PORT": "8055",
    }
