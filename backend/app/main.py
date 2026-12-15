from fastapi import APIRouter, Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .config import get_settings
from .routers import auth_router, customers_router, products_router, quotes_router
from .routers.auth import get_current_user
from .routers.form_activity import router as form_activity_router
from .routers.quick_quotes import router as quick_quotes_router
from .routers.operations import router as operations_router
from .routers.projects import router as projects_router
from .routers.quote_templates import router as quote_templates_router
from .routers.exchange_rates import router as exchange_rates_router
from .routers.accounting import router as accounting_router
from .routers.system import router as system_router
from .routers.settings import router as settings_router
from .routers.photos import router as photos_router
from .routers.documents import router as documents_router
from .routers.document_rules import router as document_rules_router
from .routers.users import router as users_router
from .core.permissions import module_guard

# Token olmadan erişilebilen tek uçlar: /health ve auth_router içindeki
# /auth/login, /auth/logout (/auth/me kendi içinde token ister).
PROTECTED_ROUTERS = (
    customers_router,
    products_router,
    quotes_router,
    quick_quotes_router,
    operations_router,
    projects_router,
    quote_templates_router,
    exchange_rates_router,
    accounting_router,
    system_router,
    settings_router,
    photos_router,
    documents_router,
    document_rules_router,
    users_router,
)


def create_app() -> FastAPI:
    settings = get_settings()
    # Sunucuda SECRET_KEY yoksa ya da zayıfsa açılmadan dur (açık hata).
    settings.effective_secret_key()
    development = settings.is_development
    application = FastAPI(
        title=settings.app_name,
        version=settings.app_version,
        # Sunucuda API haritası herkese gösterilmez.
        docs_url="/docs" if development else None,
        redoc_url="/redoc" if development else None,
        openapi_url="/openapi.json" if development else None,
    )

    origins = settings.cors_origin_list
    if origins:
        application.add_middleware(
            CORSMiddleware,
            allow_origins=origins,
            # Kimlik çerez değil Bearer başlığıyla taşınır.
            allow_credentials=False,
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
            "environment": settings.environment,
        }

    router.include_router(auth_router)
    router.include_router(form_activity_router)  # Enforces edit permission for both methods.
    for protected in PROTECTED_ROUTERS:
        # Oturum + yetki kapısı (app.core.roles.MODULE_RULES); yetkisiz bölüm 403.
        router.include_router(protected, dependencies=[Depends(get_current_user), Depends(module_guard)])
    application.include_router(router)
    return application



app = create_app()
