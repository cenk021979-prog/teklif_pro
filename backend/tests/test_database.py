import asyncio
import sqlite3

from alembic import command
from alembic.config import Config
from sqlalchemy import text

from app.config import get_settings
from app.database import create_engine, create_session_factory


def test_async_database_session_executes_query() -> None:
    async def exercise_session() -> int:
        engine = create_engine("sqlite+aiosqlite:///:memory:")
        session_factory = create_session_factory(engine)
        try:
            async with session_factory() as session:
                return (await session.execute(text("SELECT 1"))).scalar_one()
        finally:
            await engine.dispose()

    assert asyncio.run(exercise_session()) == 1


def test_alembic_baseline_upgrades_and_downgrades(tmp_path, monkeypatch) -> None:
    database_path = tmp_path / "migration-test.sqlite3"
    monkeypatch.setenv(
        "DATABASE_URL",
        f"sqlite+aiosqlite:///{database_path.as_posix()}",
    )
    get_settings.cache_clear()
    config = Config("alembic.ini")

    command.upgrade(config, "0001_baseline")

    with sqlite3.connect(database_path) as connection:
        version = connection.execute(
            "SELECT version_num FROM alembic_version"
        ).fetchone()
    assert version == ("0001_baseline",)

    command.downgrade(config, "base")

    with sqlite3.connect(database_path) as connection:
        version = connection.execute(
            "SELECT version_num FROM alembic_version"
        ).fetchone()
    assert version is None
    get_settings.cache_clear()
