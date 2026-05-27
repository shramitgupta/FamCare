from __future__ import annotations
"""
Caregiver repository — DB queries related to the Caregiver entity.
"""

import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.models.caregiver import Caregiver, caregiver_services
from app.models.service import Service
from app.exceptions import CaregiverNotFoundError, CaregiverServiceMismatchError


class CaregiverRepository:
    def __init__(self, db: AsyncSession):
        self.db = db

    async def get_by_id(self, caregiver_id: uuid.UUID) -> Caregiver:
        result = await self.db.execute(
            select(Caregiver).where(Caregiver.id == caregiver_id)
        )
        caregiver = result.scalar_one_or_none()
        if caregiver is None:
            raise CaregiverNotFoundError(str(caregiver_id))
        return caregiver

    async def get_caregivers_for_service(
        self, service_id: uuid.UUID
    ) -> list[Caregiver]:
        """
        Return all caregivers who can provide a given service.
        Used by the slot availability endpoint.
        """
        result = await self.db.execute(
            select(Caregiver)
            .join(
                caregiver_services,
                Caregiver.id == caregiver_services.c.caregiver_id,
            )
            .where(caregiver_services.c.service_id == service_id)
            .order_by(Caregiver.name)
        )
        return list(result.scalars().all())

    async def verify_caregiver_offers_service(
        self, caregiver_id: uuid.UUID, service_id: uuid.UUID
    ) -> None:
        """
        Verify that caregiver offers the service.
        Raises CaregiverServiceMismatchError if not.

        Called during checkout validation — before any lock is acquired.
        """
        result = await self.db.execute(
            select(caregiver_services).where(
                caregiver_services.c.caregiver_id == caregiver_id,
                caregiver_services.c.service_id == service_id,
            )
        )
        row = result.first()
        if row is None:
            raise CaregiverServiceMismatchError(str(caregiver_id), str(service_id))
