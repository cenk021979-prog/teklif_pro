"""Production entry: existing password auth and business data, no demo routes/seeds."""
import os


def create_production_app():
    if os.environ.get('GUDE_PRODUCTION') != '1':
        raise RuntimeError('Explicit production environment required')
    from runtime_context import ROOT, check_stop
    from app.config import get_settings
    settings = get_settings()
    if settings.environment != 'production' or settings.is_configured_instance:
        raise RuntimeError('Expected existing single-company production authentication')
    settings.effective_secret_key()
    from sqlalchemy.engine import make_url
    database = make_url(settings.database_url)
    if not database.drivername.startswith('sqlite') or Path(database.database).resolve() != ROOT/'teklif_pro.db':
        raise RuntimeError('Unexpected production database location')
    check_stop()
    for name in ('documents','photos','logos','jobs','cache','uploads','config',
                 'FIS_FATURA/gelen','FIS_FATURA/arsiv',
                 'PDF_FIYAT_LISTELERI/gelen','PDF_FIYAT_LISTELERI/ciktilar'):
        (ROOT/name).mkdir(parents=True,exist_ok=True)
    from document_reader import install as install_reader
    from local_ocr import install as install_ocr
    from invoice_workflow import install as install_invoice, attach_routes as invoice_routes, current_company_tax_id, COMPANY_TAX_ID
    from web_library import install as install_library, attach_routes as library_routes
    from web_pricing import install as install_pricing, attach_routes as pricing_routes
    from quick_services import install as install_services
    from planned_services import install as install_planning, attach_routes as planning_routes
    install_reader(); install_ocr(); install_invoice(); install_library()
    install_pricing(); install_services(); install_planning()
    # The old unconfigured instance retains its HMAC tokens. Its logo storage
    # is confined explicitly, without introducing a new JWT/instance identity.
    from app.services import company_foundation
    def logo_root(config):
        root = Path(config.logo_root or ROOT/'logos').resolve()
        if root != ROOT/'logos':
            raise RuntimeError('Unexpected production logo root')
        return root
    company_foundation.checked_logo_root = logo_root
    from app.base_main import create_app
    app = create_app()
    from quote_print_author import attach_routes as print_author_routes
    print_author_routes(app)
    from expense_routes import attach_routes as expense_routes
    expense_routes(app, ROOT)
    invoice_routes(app); library_routes(app); pricing_routes(app); planning_routes(app)
    from web_company import attach_routes as company_routes
    from web_feedback import attach_routes as feedback_routes
    company_routes(app); feedback_routes(app)
    from production_accounts import install as install_accounts
    install_accounts(app, ROOT)
    from feedback_hub import install as install_feedback_hub
    install_feedback_hub(app, ROOT)
    from customer_merge import attach_routes as merge_routes
    merge_routes(app)
    # Drive setup is explicitly deferred until the remaining web work is done.
    if os.environ.get('GUDE_DRIVE_STORAGE') == '1':
        from drive_routes import install as install_drive
        install_drive(app, ROOT)
        if os.environ.get('GUDE_DRIVE_TRANSFER') == '1':
            from drive_file_service import install as install_files
            install_files(app)
    from fastapi import Request
    from fastapi.exceptions import RequestValidationError
    from fastapi.responses import JSONResponse
    from app.database import create_engine, create_session_factory
    from app.models.settings import AppSetting
    engine = create_engine(settings.database_url)
    sessions = create_session_factory(engine)
    @app.middleware('http')
    async def company_identity(request: Request, call_next):
        token = None
        if request.url.path.startswith('/api/v1/') and request.url.path != '/api/v1/health':
            async with sessions() as session:
                profile = await session.get(AppSetting, 'company_profile_v1')
                tax_id = (profile.value or {}).get('tax_id') if profile else None
                token = current_company_tax_id.set(tax_id or ('UNCONFIGURED' if os.environ.get('GUDE_TENANT_ID') else COMPANY_TAX_ID))
        try:
            response = await call_next(request)
            response.headers['Cache-Control'] = 'no-store'
            return response
        finally:
            if token is not None: current_company_tax_id.reset(token)
    @app.exception_handler(RequestValidationError)
    async def invalid(request, exc):
        return JSONResponse({'detail':'request_validation_failed','errors':[
            {'loc':list(e['loc']), 'type':e['type']} for e in exc.errors()]},422)
    return app


from pathlib import Path
