from __future__ import annotations
from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession
from app.database import get_db
from app.repositories.service_repo import ServiceRepository
from app.schemas.service import ServiceInfo

router = APIRouter(prefix="/services", tags=["Services"])


@router.get(
    "",
    response_model=list[ServiceInfo],
    summary="Get all bookable services / specialties",
    responses={
        200: {"description": "List of all specialties returned"},
    },
)
async def get_all_services(db: AsyncSession = Depends(get_db)):
    """
    Returns all bookable specialties and medical services configured in database.
    """
    repo = ServiceRepository(db)
    return await repo.get_all()
