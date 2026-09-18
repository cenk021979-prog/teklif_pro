from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.security import hash_password, verify_password
from app.models.user import User


class AuthService:
    def __init__(self, session: AsyncSession) -> None:
        self.session = session

    async def authenticate(self, identifier: str, password: str) -> User | None:
        """Authenticate by username or email and password."""
        stmt = select(User).where(
            or_(User.username == identifier, User.email == identifier),
            User.is_active == True,
        )
        result = await self.session.execute(stmt)
        user = result.scalars().first()
        if not user:
            return None
        if not verify_password(password, user.password_hash):
            return None
        return user

    async def get_by_id(self, user_id: int) -> User | None:
        """Fetch active user by primary key ID."""
        stmt = select(User).where(User.id == user_id, User.is_active == True)
        result = await self.session.execute(stmt)
        return result.scalars().first()

    async def ensure_local_test_user(
        self,
        username: str = "cenk",
        password: str = "test1234",
        email: str = "cenk@gudeteknoloji.com.tr",
        full_name: str = "Cenk",
        company_name: str = "Güde Teknoloji",
        phone: str = "05437956044",
    ) -> User:
        """Idempotently ensure a local development test user exists with hashed password."""
        stmt = select(User).where(or_(User.username == username, User.email == email))
        result = await self.session.execute(stmt)
        user = result.scalars().first()
        if user:
            # Update password hash if needed to guarantee test1234 works
            user.password_hash = hash_password(password)
            user.is_active = True
            await self.session.commit()
            await self.session.refresh(user)
            return user

        user = User(
            username=username,
            email=email,
            password_hash=hash_password(password),
            full_name=full_name,
            company_name=company_name,
            phone=phone,
            is_active=True,
        )
        self.session.add(user)
        await self.session.commit()
        await self.session.refresh(user)
        return user
