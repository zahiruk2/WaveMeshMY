import os

from dotenv import load_dotenv

load_dotenv()


class Settings:
    admin_token: str = os.getenv("ADMIN_TOKEN", "dev-admin-token")
    supabase_url: str | None = os.getenv("SUPABASE_URL") or None
    supabase_service_key: str | None = os.getenv("SUPABASE_SERVICE_ROLE_KEY") or None
    allow_origins: list[str] = ["*"]


settings = Settings()
