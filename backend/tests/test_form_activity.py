"""Offline integration test. Run with backend on PYTHONPATH."""
import asyncio
from types import SimpleNamespace
from datetime import datetime, timezone

from fastapi import FastAPI
from httpx import ASGITransport, AsyncClient
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.database import Base, get_session
from app.models import Quote, ServiceVisit
from app.routers.auth import get_current_user
from app.routers.form_activity import router


async def run():
    application = FastAPI()
    application.include_router(router)
    engines = [create_async_engine("sqlite+aiosqlite:///:memory:") for _ in range(2)]
    companies = [async_sessionmaker(e, expire_on_commit=False) for e in engines]
    for engine, company in zip(engines, companies):
        async with engine.begin() as con:
            await con.run_sync(Base.metadata.create_all)
        async with company() as db:
            for i in range(1, 14):
                db.add(ServiceVisit(id=i, service_code=f"S{i}", customer_id=1,
                                    scheduled_date=datetime.now(timezone.utc), is_active=i != 13))
            for i, rev in enumerate([0, 2, 10, 11], 1):
                db.add(Quote(id=i, customer_id=1, quote_code_base="QA", quote_code=f"QA-R{rev}",
                             root_quote_id=None if i == 1 else 1, title="QA",
                             revision_number=rev, is_active=i != 4))
            await db.commit()
    tenant = 0

    async def session():
        async with companies[tenant]() as db:
            yield db

    user = SimpleNamespace(roles=["sales"])
    application.dependency_overrides[get_session] = session
    async with AsyncClient(transport=ASGITransport(app=application),
                           base_url="http://local/form-activity/") as client:
        assert (await client.get("quotes")).status_code == 401
        application.dependency_overrides[get_current_user] = lambda: user
        assert (await client.get("visits")).status_code == 403
        assert (await client.post("visits/1")).status_code == 403
        for i in [1, 2, 3]:
            assert (await client.post(f"quotes/{i}")).status_code == 204
        assert (await client.post("quotes/4")).status_code == 404
        assert (await client.post("quotes/999")).status_code == 404
        rows = (await client.get("quotes")).json()
        assert len(rows) == 1 and rows[0]["code"] == "QA-R10" and rows[0]["count"] == 3, rows
        tenant = 1
        assert (await client.get("quotes")).json() == []
        tenant = 0
        user.roles = ["accounting"]
        assert (await client.post("visits/2")).status_code == 403
        user.roles = ["service"]
        assert (await client.get("quotes")).status_code == 403
        for i in [*range(1, 13), 2, 2, 5]:
            assert (await client.post(f"visits/{i}")).status_code == 204
        assert (await client.post("visits/13")).status_code == 404
        rows = (await client.get("visits")).json()
        assert len(rows) == 10 and [r["id"] for r in rows[:3]] == [2, 5, 12], rows
        assert [r["count"] for r in rows[:3]] == [3, 2, 1]
        user.roles = ["admin"]
        assert (await client.get("visits")).json() == rows
        assert (await client.get("quotes")).json()[0]["count"] == 3
    for engine in engines:
        await engine.dispose()
    print("PASS: edit counters, top 10, tenant isolation, permissions, active revisions, read-only ranking")


def test_activity():
    asyncio.run(run())


if __name__ == "__main__":
    test_activity()
