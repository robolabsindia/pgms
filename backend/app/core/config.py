from __future__ import annotations

from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_prefix="PGMS_", extra="ignore")

    app_name: str = "PGMS API"
    api_v1_prefix: str = "/api/v1"
    secret_key: str = "dev-secret-change-me-in-production"
    algorithm: str = "HS256"
    access_token_minutes: int = 120
    refresh_token_days: int = 30
    database_url: str = "sqlite:///./pgms.db"
    upload_dir: str = "./uploads"
    cors_origins: list[str] = ["*"]
    seed_on_startup: bool = False
    audit_enabled: bool = True

    upi_vpa: str = "sunrisestays@upi"
    upi_payee_name: str = "Sunrise Stays PG"
    reminder_lookahead_days: int = 7


@lru_cache
def get_settings() -> Settings:
    return Settings()
