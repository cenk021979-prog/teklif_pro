from __future__ import annotations

import logging
from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from fastapi import HTTPException, status

from app.models.customer import Customer
from app.schemas.customer import CustomerCreate, CustomerUpdate

logger = logging.getLogger(__name__)


def _normalize_name(name: str) -> str:
    if not name:
        return ""
    # Turkish casefold mapping
    res = name.replace("İ", "i").replace("I", "ı").lower().strip()
    return " ".join(res.split())


class CustomerService:
    @staticmethod
    async def list_customers(
        session: AsyncSession,
        skip: int = 0,
        limit: int = 100,
        search: str | None = None,
        include_inactive: bool = False,
    ) -> list[Customer]:
        stmt = select(Customer)
        if not include_inactive:
            stmt = stmt.where(Customer.is_active.is_(True))

        if search and search.strip():
            tokens = search.strip().split()
            for token in tokens:
                pattern = f"%{token}%"
                stmt = stmt.where(
                    or_(
                        Customer.company_name.ilike(pattern),
                        Customer.contact_name.ilike(pattern),
                        Customer.phone.ilike(pattern),
                        Customer.email.ilike(pattern),
                        Customer.tax_number.ilike(pattern),
                        Customer.city.ilike(pattern),
                    )
                )

        stmt = stmt.order_by(Customer.company_name.asc()).offset(skip).limit(limit)
        result = await session.execute(stmt)
        return list(result.scalars().all())

    @staticmethod
    async def get_customer(session: AsyncSession, customer_id: int) -> Customer:
        stmt = select(Customer).where(Customer.id == customer_id)
        result = await session.execute(stmt)
        customer = result.scalar_one_or_none()
        if not customer:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"Customer with ID {customer_id} not found",
            )
        return customer

    @staticmethod
    async def create_customer(session: AsyncSession, data: CustomerCreate) -> Customer:
        # Duplicate protection check
        clean_tax = data.tax_number.strip() if data.tax_number else None
        clean_company = data.company_name.strip()

        if clean_tax:
            stmt = select(Customer).where(
                Customer.tax_number == clean_tax,
                Customer.is_active.is_(True),
            )
            existing = (await session.execute(stmt)).scalar_one_or_none()
            if existing:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"Bu vergi numarasına ({clean_tax}) sahip müşteri zaten mevcut: '{existing.company_name}' (ID: {existing.id})",
                )

        # Company name duplicate check (Turkish case-insensitive + spacing aware)
        norm_target = _normalize_name(clean_company)
        active_names_stmt = select(Customer.id, Customer.company_name).where(
            Customer.is_active.is_(True)
        )
        active_names = (await session.execute(active_names_stmt)).all()
        for cid, cname in active_names:
            if _normalize_name(cname) == norm_target:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"'{clean_company}' unvanına sahip müşteri zaten kayıtlı (ID: {cid})",
                )

        customer = Customer(
            company_name=clean_company,
            contact_name=data.contact_name.strip() if data.contact_name else None,
            phone=data.phone.strip() if data.phone else None,
            email=data.email.strip() if data.email else None,
            address=data.address.strip() if data.address else None,
            city=data.city.strip() if data.city else None,
            tax_number=clean_tax,
            tax_office=data.tax_office.strip() if data.tax_office else None,
            notes=data.notes.strip() if data.notes else None,
            is_active=True,
        )
        session.add(customer)
        await session.commit()
        await session.refresh(customer)
        return customer

    @staticmethod
    async def update_customer(
        session: AsyncSession, customer_id: int, data: CustomerUpdate
    ) -> Customer:
        customer = await CustomerService.get_customer(session, customer_id)

        update_dict = data.model_dump(exclude_unset=True)
        # Duplicate check if tax_number or company_name is changing
        if "tax_number" in update_dict and update_dict["tax_number"]:
            tax = update_dict["tax_number"].strip()
            stmt = select(Customer).where(
                Customer.tax_number == tax,
                Customer.id != customer_id,
                Customer.is_active.is_(True),
            )
            existing = (await session.execute(stmt)).scalar_one_or_none()
            if existing:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"Bu vergi numarası ({tax}) başka bir müşteriye ait: '{existing.company_name}'",
                )

        if "company_name" in update_dict and update_dict["company_name"]:
            name = update_dict["company_name"].strip()
            norm_target = _normalize_name(name)
            active_names_stmt = select(Customer.id, Customer.company_name).where(
                Customer.id != customer_id,
                Customer.is_active.is_(True),
            )
            active_names = (await session.execute(active_names_stmt)).all()
            for cid, cname in active_names:
                if _normalize_name(cname) == norm_target:
                    raise HTTPException(
                        status_code=status.HTTP_409_CONFLICT,
                        detail=f"'{name}' unvanına sahip başka bir müşteri zaten kayıtlı (ID: {cid})",
                    )

        for field, val in update_dict.items():
            if isinstance(val, str):
                val = val.strip()
            setattr(customer, field, val)

        await session.commit()
        await session.refresh(customer)
        return customer

    @staticmethod
    async def delete_customer(session: AsyncSession, customer_id: int) -> None:
        customer = await CustomerService.get_customer(session, customer_id)
        customer.is_active = False
        await session.commit()
