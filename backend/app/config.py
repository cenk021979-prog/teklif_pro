from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict

# Yalnız geliştirme ortamı (Windows yerel kurulum) için. Sunucuda kullanılamaz:
# create_app() development dışındaki ortamlarda SECRET_KEY ister.
DEV_SECRET_KEY = "local_dev_secret_key_teklif_pro_auth_token"
MIN_SECRET_KEY_LENGTH = 32


class Settings(BaseSettings):
    """Runtime settings loaded from the server environment.

    Secrets deliberately have no source-controlled defaults. Database-backed
    features will refuse to start until ``DATABASE_URL`` is configured.
    """

    app_name: str = "Teklif Pro API"
    app_version: str = "0.1.0"
    # development: Windows yerel kurulum. test/production: sunucu.
    environment: str = "development"
    api_prefix: str = "/api/v1"
    database_url: str | None = None
    secret_key: str | None = None
    # 30 gün (yerel Windows). Sunucu .env'inde daha kısa verilebilir.
    access_token_expire_minutes: int = 43200
    # Virgülle ayrılmış izinli kökenler. Boş = CORS kapalı (Windows/Android
    # yerel uygulamaları CORS'a ihtiyaç duymaz; yalnız tarayıcı istemcileri).
    cors_origins: str = ""

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    @property
    def is_development(self) -> bool:
        return self.environment.strip().lower() == "development"

    @property
    def cors_origin_list(self) -> list[str]:
        if self.is_development and not self.cors_origins.strip():
            return ["*"]
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]

    def effective_secret_key(self) -> str:
        """İmza anahtarı. Sunucuda SECRET_KEY zorunludur ve eski geliştirme
        anahtarı reddedilir; geliştirmede yoksa eski anahtar kullanılır
        (mevcut Windows oturumları bozulmasın)."""
        key = (self.secret_key or "").strip()
        if self.is_development:
            return key or DEV_SECRET_KEY
        if len(key) < MIN_SECRET_KEY_LENGTH or key == DEV_SECRET_KEY or "change-me" in key:
            raise RuntimeError(
                "SECRET_KEY eksik ya da zayıf: sunucu ortamında en az "
                f"{MIN_SECRET_KEY_LENGTH} karakterlik rastgele bir SECRET_KEY gerekir."
            )
        return key


@lru_cache
def get_settings() -> Settings:
    return Settings()
