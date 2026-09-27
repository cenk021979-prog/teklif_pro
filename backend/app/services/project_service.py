from datetime import datetime, timezone
from decimal import Decimal

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.models.customer import Customer
from app.models.project import Project, ProjectQuote
from app.models.quote import Quote
from app.schemas.project import ProjectCreate, ProjectQuoteAttach, ProjectQuoteOrder, ProjectUpdate

TOTALS_NOTE = "Toplamlara reddedilmiş ve iptal edilmiş teklifler dahil tüm aktif alt teklifler katılır. Pasif teklifler hariçtir. TL toplamı her teklifin kaydedilmiş kur karşılığından oluşur."


async def get_project(session: AsyncSession, project_id: int, *, include_inactive=False, lock=False) -> Project:
    statement = select(Project).where(Project.id == project_id).options(
        selectinload(Project.customer), selectinload(Project.sections).selectinload(ProjectQuote.quote)
    ).execution_options(populate_existing=True)
    if lock:
        statement = statement.with_for_update()
    project = await session.scalar(statement)
    if project is None or (not project.is_active and not include_inactive):
        raise HTTPException(404, "Proje bulunamadı.")
    return project


async def active_customer(session: AsyncSession, customer_id: int):
    customer = await session.get(Customer, customer_id)
    if customer is None or not customer.is_active:
        raise HTTPException(404, "Aktif müşteri bulunamadı.")
    return customer


async def document_snapshot(session: AsyncSession, project_id: int):
    project = await get_project(session, project_id, include_inactive=True)
    sections = sorted(project.sections, key=lambda section: (section.sort_order, section.id))
    included = [section for section in sections if section.quote.is_active]
    if not included:
        raise HTTPException(409, "Belge için en az bir aktif alt teklif gereklidir.")
    # Serialize the same loaded quote objects used by project totals. Never read
    # current catalog prices or substitute the customer's current contact data.
    return {"project": view(project), "sections": [
        {"section_title": section.section_title, "quote": section.quote}
        for section in included
    ]}


def view(project: Project) -> dict:
    active = [section.quote for section in project.sections if section.quote.is_active]
    return {
        "id": project.id, "customer_id": project.customer_id,
        "customer_company_name": project.customer.company_name,
        "title": project.title, "description": project.description, "status": project.status,
        "is_active": project.is_active, "created_at": project.created_at, "updated_at": project.updated_at,
        "total_amount_usd": sum((quote.total_amount_usd for quote in active), Decimal(0)),
        "total_amount": sum((quote.total_amount for quote in active), Decimal(0)),
        "included_quote_count": len(active), "excluded_quote_count": len(project.sections) - len(active),
        "missing_exchange_rate_count": sum(1 for quote in active if not quote.exchange_rate or quote.exchange_rate <= 0),
        "totals_note": TOTALS_NOTE,
        "sections": [{
            "id": section.id, "quote_id": section.quote_id,
            "section_title": section.section_title, "sort_order": section.sort_order,
            "quote_code": section.quote.quote_code, "quote_title": section.quote.title,
            "quote_status": section.quote.status, "quote_is_active": section.quote.is_active,
            "included_in_totals": section.quote.is_active,
            "total_amount_usd": section.quote.total_amount_usd, "total_amount": section.quote.total_amount,
            "has_exchange_rate": bool(section.quote.exchange_rate and section.quote.exchange_rate > 0),
        } for section in sorted(project.sections, key=lambda section: (section.sort_order, section.id))],
    }


async def persist(session: AsyncSession, project: Project):
    project.updated_at = datetime.now(timezone.utc)
    session.add(project)
    try:
        await session.commit()
    except IntegrityError as exc:
        await session.rollback()
        raise HTTPException(409, "Teklif başka bir projeye bağlı veya ilişkili kayıt değişti.") from exc
    return view(await get_project(session, project.id, include_inactive=True))


async def list_projects(session: AsyncSession, *, customer_id=None, include_inactive=False):
    statement = select(Project)
    if not include_inactive:
        statement = statement.where(Project.is_active.is_(True))
    if customer_id is not None:
        statement = statement.where(Project.customer_id == customer_id)
    projects = await session.scalars(statement.order_by(Project.created_at.desc(), Project.id.desc()))
    return [view(project) for project in projects]


async def create_project(session: AsyncSession, payload: ProjectCreate):
    customer = await active_customer(session, payload.customer_id)
    return await persist(session, Project(**payload.model_dump(), customer=customer, sections=[]))


async def update_project(session: AsyncSession, project_id: int, payload: ProjectUpdate):
    project = await get_project(session, project_id, include_inactive=True, lock=True)
    values = payload.model_dump(exclude_unset=True)
    if "customer_id" in values and values["customer_id"] != project.customer_id:
        if project.sections:
            raise HTTPException(409, "Alt teklifleri bağlı projenin müşterisi değiştirilemez.")
        project.customer = await active_customer(session, values["customer_id"])
    for field, value in values.items():
        setattr(project, field, value)
    return await persist(session, project)


async def attach_quote(session: AsyncSession, project_id: int, payload: ProjectQuoteAttach):
    project = await get_project(session, project_id, lock=True)
    quote = await session.get(Quote, payload.quote_id)
    if quote is None or not quote.is_active:
        raise HTTPException(404, "Aktif teklif bulunamadı.")
    if quote.customer_id != project.customer_id:
        raise HTTPException(409, "Proje ve alt teklif aynı müşteriye ait olmalıdır.")
    if await session.scalar(select(ProjectQuote.id).where(ProjectQuote.quote_id == quote.id)) is not None:
        raise HTTPException(409, "Bu teklif zaten bir projeye bağlı.")
    project.sections.append(ProjectQuote(
        quote=quote, quote_id=quote.id, section_title=payload.section_title,
        sort_order=max((section.sort_order for section in project.sections), default=-1) + 1,
    ))
    return await persist(session, project)


async def update_section(session: AsyncSession, project_id: int, quote_id: int, title: str):
    project = await get_project(session, project_id, lock=True)
    section = next((row for row in project.sections if row.quote_id == quote_id), None)
    if section is None:
        raise HTTPException(404, "Proje alt teklifi bulunamadı.")
    section.section_title = title
    return await persist(session, project)


async def detach_quote(session: AsyncSession, project_id: int, quote_id: int):
    project = await get_project(session, project_id, lock=True)
    section = next((row for row in project.sections if row.quote_id == quote_id), None)
    if section is None:
        raise HTTPException(404, "Proje alt teklifi bulunamadı.")
    project.sections.remove(section)
    return await persist(session, project)


async def reorder_quotes(session: AsyncSession, project_id: int, payload: ProjectQuoteOrder):
    project = await get_project(session, project_id, lock=True)
    expected = {section.quote_id for section in project.sections}
    if len(payload.quote_ids) != len(expected) or set(payload.quote_ids) != expected:
        raise HTTPException(422, "Sıralama bağlı tekliflerin tümünü birer kez içermelidir.")
    rank = {quote_id: index for index, quote_id in enumerate(payload.quote_ids)}
    for section in project.sections:
        section.sort_order = rank[section.quote_id]
    return await persist(session, project)
