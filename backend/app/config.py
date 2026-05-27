from __future__ import annotations
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """
    Application settings loaded from environment variables.
    Using pydantic-settings ensures type safety and validation at startup.
    """

    DATABASE_URL: str = "postgresql+asyncpg://postgres:postgres@localhost:5432/famcare"
    APP_ENV: str = "development"
    APP_TITLE: str = "FamCARE Multi-Service Bulk Scheduler"
    APP_VERSION: str = "1.0.0"

    # Booking constraints
    BOOKING_SLOT_INTERVAL_MINUTES: int = 30  # Granularity for slot generation
    MAX_CART_ITEMS: int = 20  # Prevent abuse — max services per checkout

    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8")


settings = Settings()
