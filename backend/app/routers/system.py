"""Yedek & Sistem durumu (TP-020). Yalnız yerel dosya işlemleri; bulut yok."""
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field
from starlette.concurrency import run_in_threadpool

from app.config import get_settings
from app.services import backup_service as backups

router = APIRouter(prefix="/system", tags=["system"])


class ExternalBackupSettings(BaseModel):
    enabled: bool
    path: str | None = Field(default=None, max_length=1000)


class ExternalTarget(BaseModel):
    path: str = Field(min_length=1, max_length=1000)


class FeedbackNote(BaseModel):
    screen: str = Field(default="", max_length=200)
    text: str = Field(min_length=1, max_length=5000)
    app_version: str | None = Field(default=None, max_length=100)


@router.get("/status")
async def status():
    return await run_in_threadpool(backups.system_status)


@router.post("/backup-now")
async def backup_now():
    """Yeni manuel yerel kopya + (açıksa) bu haftanın harici snapshot'ı."""
    try:
        db_path = backups.resolve_db_path()
        result = await run_in_threadpool(backups.backup_now, backups.local_root(), db_path)
    except (SystemExit, FileNotFoundError) as exc:
        raise HTTPException(409, f"Yerel yedek alınamadı: {exc}") from exc
    return {**result, "status": await run_in_threadpool(backups.system_status)}


def _local_only() -> None:
    """Harici klasör seçimi yalnız yerel (Windows) kurulum içindir. Sunucuda
    kimliği doğrulanmış bir kullanıcı bile sunucu diskinde rastgele bir yola
    yazdıramamalı; sunucu yedeği yöneticinin backup.sh/timer düzenindedir."""
    if not get_settings().is_development:
        raise HTTPException(403, "Harici yedek ayarı sunucu kurulumunda kapalıdır.")


@router.put("/external-backup")
async def set_external_backup(payload: ExternalBackupSettings):
    _local_only()
    if payload.enabled:
        if not (payload.path or "").strip():
            raise HTTPException(422, "Harici yedeği açmak için klasör seçin.")
        check = await run_in_threadpool(backups.check_external_target, payload.path)
        if not check["ok"]:
            raise HTTPException(409, check["error"])
    backups.save_external_config(payload.enabled, payload.path)
    return await run_in_threadpool(backups.system_status)


@router.post("/external-backup/test")
async def test_external_backup(payload: ExternalTarget):
    _local_only()
    return await run_in_threadpool(backups.check_external_target, payload.path)


@router.post("/feedback", status_code=201)
async def feedback(payload: FeedbackNote):
    path = await run_in_threadpool(
        backups.append_feedback, payload.screen, payload.text.strip(), payload.app_version
    )
    return {"saved_to": str(path)}
