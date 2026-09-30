from fastapi import APIRouter, FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .config import get_settings
from .routers import auth_router, customers_router, products_router, quotes_router
from .routers.quick_quotes import router as quick_quotes_router
from .routers.operations import router as operations_router
from .routers.projects import router as projects_router
from .routers.quote_templates import router as quote_templates_router
from .routers.exchange_rates import router as exchange_rates_router
from .routers.accounting import router as accounting_router
from .routers.system import router as system_router


def create_app() -> FastAPI:
    settings = get_settings()
    application = FastAPI(
        title=settings.app_name,
        version=settings.app_version,
    )

    application.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    router = APIRouter(prefix=settings.api_prefix)

    @router.get("/health", tags=["system"])
    async def health() -> dict[str, str]:
        return {
            "status": "ok",
            "service": "teklif-pro-api",
            "version": settings.app_version,
        }

    router.include_router(auth_router)
    router.include_router(customers_router)
    router.include_router(products_router)
    router.include_router(quotes_router)
    router.include_router(quick_quotes_router)
    router.include_router(operations_router)
    router.include_router(projects_router)
    router.include_router(quote_templates_router)
    router.include_router(exchange_rates_router)
    router.include_router(accounting_router)
    router.include_router(system_router)
    application.include_router(router)
    return application



app = create_app()
