import asyncio
import os
import sys
from alembic import command
from alembic.config import Config

BACKEND_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

from app.database import get_session_factory
from app.services.auth_service import AuthService
from app.core.security import verify_password


def run_migration():
    os.environ["DATABASE_URL"] = "sqlite+aiosqlite:///dev_teklif_pro.db"
    alembic_ini_path = os.path.join(BACKEND_DIR, "alembic.ini")
    print(f"Applying Alembic migrations from {alembic_ini_path}...")
    config = Config(alembic_ini_path)
    config.set_main_option("script_location", os.path.join(BACKEND_DIR, "alembic"))
    command.upgrade(config, "head")
    print("Alembic upgrade to head completed successfully.")




async def seed_user():
    os.environ["DATABASE_URL"] = "sqlite+aiosqlite:///dev_teklif_pro.db"
    session_factory = get_session_factory()
    async with session_factory() as session:
        service = AuthService(session)
        user = await service.ensure_local_test_user(
            username="cenk",
            password="test1234",
            email="cenk@gudeteknoloji.com.tr",
            full_name="Cenk",
            company_name="Güde Teknoloji",
            phone="05437956044",
        )
        print(f"Local test user verified: ID={user.id}, Username={user.username}, Email={user.email}")
        print(f"Password hash: {user.password_hash[:30]}...")
        assert verify_password("test1234", user.password_hash), "Password verification failed!"
        assert not verify_password("wrongpass", user.password_hash), "Wrong password unexpectedly verified!"
        print("Password hash verification test: PASS (test1234 OK, wrongpass rejected)")


if __name__ == "__main__":
    run_migration()
    asyncio.run(seed_user())
