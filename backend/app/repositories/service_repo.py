from __future__ import annotations
"""
Service repository — DB queries related to the Service entity.
"""

import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.service import Service
from app.exceptions import ServiceNotFoundError


class ServiceRepository:
    """
    All DB operations for the Service entity are centralized here.
    The service layer never writes raw SQL — it always goes through repositories.
    """

    def __init__(self, db: AsyncSession):
        self.db = db

    async def get_by_id(self, service_id: uuid.UUID) -> Service:
        """
        Fetch a service by ID.

        Raises ServiceNotFoundError if not found — never returns None.
        This keeps callers clean (no null checks scattered everywhere).
        """
        result = await self.db.execute(
            select(Service).where(Service.id == service_id)
        )
        service = result.scalar_one_or_none()

        if service is None:
            raise ServiceNotFoundError(str(service_id))

        return service

    async def get_all(self) -> list[Service]:
        result = await self.db.execute(select(Service).order_by(Service.name))
        return list(result.scalars().all())
