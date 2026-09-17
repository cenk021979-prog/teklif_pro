from collections.abc import AsyncIterator
from functools import lru_cache

from sqlalchemy.ext.asyncio import (
    AsyncEngine,
    AsyncSession,
    async_sessionmaker,
    create_async_engine,
)
from sqlalchemy.orm import DeclarativeBase

from .config import get_settings


class Base(DeclarativeBase):
    """Declarative base shared by every persisted domain model."""


class DatabaseNotConfiguredError(RuntimeError):
    """Raised when a database-backed feature starts without DATABASE_URL."""


def create_engine(database_url: str) -> AsyncEngine:
    if not database_url.strip():
        raise DatabaseNotConfiguredError("DATABASE_URL is required")
    return create_async_engine(database_url, pool_pre_ping=True)


def create_session_factory(
    engine: AsyncEngine,
) -> async_sessionmaker[AsyncSession]:
    return async_sessionmaker(engine, expire_on_commit=False)


@lru_cache
def get_engine() -> AsyncEngine:
    database_url = get_settings().database_url
    if database_url is None:
        raise DatabaseNotConfiguredError("DATABASE_URL is required")
    return create_engine(database_url)


@lru_cache
def get_session_factory() -> async_sessionmaker[AsyncSession]:
    return create_session_factory(get_engine())


async def get_session() -> AsyncIterator[AsyncSession]:
    async with get_session_factory()() as session:
        yield session

