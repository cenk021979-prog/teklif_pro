from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.schemas.project import ProjectCreate, ProjectQuoteAttach, ProjectQuoteOrder, ProjectQuoteUpdate, ProjectResponse, ProjectUpdate
from app.services import project_service as service
from app.schemas.project import ProjectDocumentResponse

router = APIRouter(prefix="/projects", tags=["projects"])


@router.get("/{id}/document", response_model=ProjectDocumentResponse)
async def project_document(id: int, session: AsyncSession = Depends(get_session)):
    return await service.document_snapshot(session, id)


@router.get("", response_model=list[ProjectResponse], include_in_schema=False)
@router.get("/", response_model=list[ProjectResponse])
async def list_projects(customer_id: int | None = None, include_inactive: bool = False, session: AsyncSession = Depends(get_session)):
    return await service.list_projects(session, customer_id=customer_id, include_inactive=include_inactive)


@router.post("", response_model=ProjectResponse, status_code=201, include_in_schema=False)
@router.post("/", response_model=ProjectResponse, status_code=201)
async def create_project(payload: ProjectCreate, session: AsyncSession = Depends(get_session)):
    return await service.create_project(session, payload)


@router.get("/{id}", response_model=ProjectResponse)
async def get_project(id: int, include_inactive: bool = False, session: AsyncSession = Depends(get_session)):
    return service.view(await service.get_project(session, id, include_inactive=include_inactive))


@router.put("/{id}", response_model=ProjectResponse)
async def update_project(id: int, payload: ProjectUpdate, session: AsyncSession = Depends(get_session)):
    return await service.update_project(session, id, payload)


@router.delete("/{id}", response_model=ProjectResponse)
async def archive_project(id: int, session: AsyncSession = Depends(get_session)):
    return await service.update_project(session, id, ProjectUpdate(is_active=False))


@router.post("/{id}/quotes", response_model=ProjectResponse, status_code=201)
async def attach_quote(id: int, payload: ProjectQuoteAttach, session: AsyncSession = Depends(get_session)):
    return await service.attach_quote(session, id, payload)


@router.put("/{id}/quotes/order", response_model=ProjectResponse)
async def reorder_quotes(id: int, payload: ProjectQuoteOrder, session: AsyncSession = Depends(get_session)):
    return await service.reorder_quotes(session, id, payload)


@router.put("/{id}/quotes/{quote_id}", response_model=ProjectResponse)
async def update_section(id: int, quote_id: int, payload: ProjectQuoteUpdate, session: AsyncSession = Depends(get_session)):
    return await service.update_section(session, id, quote_id, payload.section_title)


@router.delete("/{id}/quotes/{quote_id}", response_model=ProjectResponse)
async def detach_quote(id: int, quote_id: int, session: AsyncSession = Depends(get_session)):
    return await service.detach_quote(session, id, quote_id)
