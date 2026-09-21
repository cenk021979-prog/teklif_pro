from collections.abc import Callable

from fastapi import APIRouter, Depends, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from fastapi.routing import APIRoute
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_session
from app.schemas.quick_quote import QuickQuotePreview, QuickQuoteRequest, QuickQuoteTemplateResponse
from app.services.quick_quote_service import list_templates, preview_quick_quote


class QuickQuoteRoute(APIRoute):
    def get_route_handler(self) -> Callable:
        handler = super().get_route_handler()

        async def validated_handler(request: Request) -> Response:
            try:
                return await handler(request)
            except RequestValidationError as exc:
                # Invalid NaN/Infinity JSON must remain a 422; echoing its raw
                # input through the default JSONResponse would raise a 500.
                return JSONResponse(status_code=422, content={"detail": [
                    {"type": e["type"], "loc": e["loc"], "msg": e["msg"]}
                    for e in exc.errors()
                ]})

        return validated_handler


router = APIRouter(prefix="/quick-quotes", tags=["quick-quotes"], route_class=QuickQuoteRoute)


@router.get("/templates", response_model=list[QuickQuoteTemplateResponse])
async def get_templates() -> list[QuickQuoteTemplateResponse]:
    return list_templates()


@router.post("/preview", response_model=QuickQuotePreview)
async def preview(payload: QuickQuoteRequest, session: AsyncSession = Depends(get_session)) -> QuickQuotePreview:
    return await preview_quick_quote(session, payload)
