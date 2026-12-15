"""One edit-open counter per tenant-local visit or quote family, outside business data."""
from datetime import datetime, timezone

from sqlalchemy import JSON, Integer, String, cast, func, literal, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.dialects.sqlite import insert as sqlite_insert

from app.models.operations import ServiceVisit
from app.models.quote import Quote
from app.models.settings import AppSetting


def _identity(kind):
    if kind == "quotes":
        return Quote, func.coalesce(Quote.root_quote_id, Quote.id), Quote.quote_code, Quote.title
    return ServiceVisit, ServiceVisit.id, ServiceVisit.service_code, ServiceVisit.customer_company_name


def _number():
    return cast(cast(AppSetting.value, String), Integer)


async def record_open(session, kind, record_id):
    model, family, _, _ = _identity(kind)
    family_id = await session.scalar(
        select(family).where(model.id == record_id, model.is_active.is_(True))
    )
    if family_id is None:
        return False
    pg = session.get_bind().dialect.name == "postgresql"
    insert = pg_insert if pg else sqlite_insert
    now = datetime.now(timezone.utc)
    statement = insert(AppSetting).values(
        key=f"edit-open:{kind}:{family_id}", value=1, updated_at=now
    )
    # Compute under the row lock. Parallel sessions must not overwrite each other.
    increment = _number() + 1
    await session.execute(statement.on_conflict_do_update(
        index_elements=[AppSetting.key],
        set_={"value": cast(increment, JSON) if pg else increment, "updated_at": now},
    ))
    await session.commit()
    return True


async def top_forms(session, kind):
    model, family, code, title = _identity(kind)
    latest = select(
        model.id.label("id"), family.label("family"), code.label("code"), title.label("title"),
        model.customer_company_name.label("customer"),
        func.row_number().over(
            partition_by=family,
            order_by=(Quote.revision_number.desc(), Quote.id.desc())
            if kind == "quotes" else model.id.desc(),
        ).label("position"),
    ).where(model.is_active.is_(True)).subquery()
    key = literal(f"edit-open:{kind}:") + cast(latest.c.family, String)
    query = (
        select(latest.c.id, latest.c.code, latest.c.title, latest.c.customer, _number().label("count"))
        .join(AppSetting, AppSetting.key == key)
        .where(latest.c.position == 1)
        .order_by(_number().desc(), AppSetting.updated_at.desc(), latest.c.id.desc()).limit(10)
    )
    return [dict(row) for row in (await session.execute(query)).mappings()]
