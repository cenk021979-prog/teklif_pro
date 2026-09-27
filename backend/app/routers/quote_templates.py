from fastapi import APIRouter, Depends, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.routing import APIRoute
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.schemas.quote_template import QuoteTemplateCreate, QuoteTemplatePreview, QuoteTemplateResponse
from app.services import quote_template_service as service


class QuoteTemplateRoute(APIRoute):
    def get_route_handler(self):
        handler = super().get_route_handler()

        async def validated(request: Request):
            try:
                return await handler(request)
            except RequestValidationError as exc:
                # NaN/Infinity inputs must remain validation errors, not fail JSON encoding.
                return JSONResponse(status_code=422, content={"detail": [
                    {"type": error["type"], "loc": error["loc"], "msg": error["msg"]}
                    for error in exc.errors()
                ]})
        return validated


router = APIRouter(prefix="/quote-templates", tags=["quote-templates"], route_class=QuoteTemplateRoute)


@router.get("", response_model=list[QuoteTemplateResponse])
@router.get("/", response_model=list[QuoteTemplateResponse], include_in_schema=False)
async def list_templates(session: AsyncSession = Depends(get_session)):
    return await service.list_templates(session)


@router.post("", response_model=QuoteTemplateResponse, status_code=201)
@router.post("/", response_model=QuoteTemplateResponse, status_code=201, include_in_schema=False)
async def create_template(payload: QuoteTemplateCreate, session: AsyncSession = Depends(get_session)):
    return await service.save_template(session, payload)


@router.get("/{template_id}", response_model=QuoteTemplateResponse)
async def get_template(template_id: int, session: AsyncSession = Depends(get_session)):
    return await service.get_template(session, template_id)


@router.put("/{template_id}", response_model=QuoteTemplateResponse)
async def update_template(template_id: int, payload: QuoteTemplateCreate, session: AsyncSession = Depends(get_session)):
    return await service.save_template(session, payload, template_id)


@router.delete("/{template_id}")
async def delete_template(template_id: int, session: AsyncSession = Depends(get_session)):
    await service.delete_template(session, template_id)
    return {"status": "deactivated", "id": template_id}


@router.get("/{template_id}/preview", response_model=QuoteTemplatePreview)
async def preview_template(template_id: int, session: AsyncSession = Depends(get_session)):
    return await service.preview_template(session, template_id)
