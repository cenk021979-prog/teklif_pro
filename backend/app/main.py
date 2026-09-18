from fastapi import APIRouter, FastAPI

from .config import get_settings
from .routers import products_router, quotes_router


def create_app() -> FastAPI:
    settings = get_settings()
    application = FastAPI(
        title=settings.app_name,
        version=settings.app_version,
    )

    router = APIRouter(prefix=settings.api_prefix)

    @router.get("/health", tags=["system"])
    async def health() -> dict[str, str]:
        return {
            "status": "ok",
            "service": "teklif-pro-api",
            "version": settings.app_version,
        }

    router.include_router(products_router)
    router.include_router(quotes_router)
    application.include_router(router)
    return application


app = create_app()

