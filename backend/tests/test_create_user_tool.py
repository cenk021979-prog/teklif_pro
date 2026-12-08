"""Sunucu handoff: ilk kullanıcı aracı (tools/create_user.py)."""
import asyncio

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import select

from app.config import get_settings
from app.core.security import verify_password
from app.database import create_engine, create_session_factory
from app.models.user import User
from tools import create_user


@pytest.fixture
def db_url(tmp_path, monkeypatch):
    path = tmp_path / "server.db"
    url = f"sqlite+aiosqlite:///{path.as_posix()}"
    monkeypatch.setenv("DATABASE_URL", url)
    get_settings.cache_clear()
    command.upgrade(Config("alembic.ini"), "head")
    yield url
    get_settings.cache_clear()


def fetch(url, username):
    async def go():
        engine = create_engine(url)
        async with create_session_factory(engine)() as s:
            user = await s.scalar(select(User).where(User.username == username))
        await engine.dispose()
        return user
    return asyncio.run(go())


def test_create_set_password_list_and_deactivate(db_url, monkeypatch, capsys):
    monkeypatch.setenv("TEKLIFPRO_NEW_PASSWORD", "kisa")
    assert create_user.main(["create", "--username", "pilot", "--email", "pilot@example.com",
                             "--full-name", "Pilot Kullanıcı", "--company", "Güde"]) == 0
    user = fetch(db_url, "pilot")
    assert verify_password("kisa", user.password_hash)
    assert "kisa" not in capsys.readouterr().out  # şifre yazdırılmaz

    with pytest.raises(SystemExit, match="zaten var"):
        create_user.main(["create", "--username", "pilot", "--email", "x@example.com", "--full-name", "X"])

    monkeypatch.setenv("TEKLIFPRO_NEW_PASSWORD", "123456789")
    with pytest.raises(SystemExit, match="en az 10"):
        create_user.main(["set-password", "--username", "pilot"])
    assert verify_password("kisa", fetch(db_url, "pilot").password_hash)

    monkeypatch.setenv("TEKLIFPRO_NEW_PASSWORD", "yeni-sifre")
    create_user.main(["set-password", "--username", "pilot"])
    assert verify_password("yeni-sifre", fetch(db_url, "pilot").password_hash)

    create_user.main(["list"])
    assert "pilot" in capsys.readouterr().out

    create_user.main(["deactivate", "--username", "pilot"])
    assert fetch(db_url, "pilot").is_active is False


def test_short_initial_password_is_refused(db_url, monkeypatch):
    monkeypatch.setenv("TEKLIFPRO_NEW_PASSWORD", "abc")
    with pytest.raises(SystemExit, match="en az 4"):
        create_user.main(["create", "--username", "a", "--email", "a@example.com", "--full-name", "A"])
