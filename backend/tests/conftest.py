from __future__ import annotations
"""
pytest configuration and fixtures.

Uses an in-memory SQLite async engine for unit tests.

NOTE on SELECT FOR UPDATE:
  SQLite does not support row-level locking. The BookingRepository._for_update()
  helper detects the dialect and skips the lock clause when running under SQLite.
  Overlap logic correctness is still fully tested — only the locking mechanism
  is absent in unit tests. For concurrency/locking integration tests, run against
  a real PostgreSQL instance:

    TEST_DATABASE_URL=postgresql+asyncpg://... pytest -m integration

For integration tests that need real PostgreSQL behaviour (SELECT FOR UPDATE,
partial indexes), tests are marked @pytest.mark.integration and require
a real DB via TEST_DATABASE_URL env var.
"""

import asyncio
import uuid
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from typing import AsyncGenerator

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from app.database import Base, get_db
from app.main import app
from app.models import Patient, Caregiver, Service, Booking, BookingStatus
from app.models.caregiver import caregiver_services

# ---------------------------------------------------------------------------
# Use SQLite for unit tests (fast, no external dependency)
# For real PostgreSQL tests: TEST_DATABASE_URL=postgresql+asyncpg://... pytest -m integration
# ---------------------------------------------------------------------------
TEST_DB_URL = "sqlite+aiosqlite:///:memory:"


@pytest.fixture(scope="session")
def event_loop():
    """Single event loop for the entire test session."""
    loop = asyncio.get_event_loop_policy().new_event_loop()
    yield loop
    loop.close()


@pytest_asyncio.fixture(scope="session")
async def engine():
    engine = create_async_engine(TEST_DB_URL, echo=False)
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    yield engine
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
    await engine.dispose()


@pytest_asyncio.fixture
async def db_session(engine) -> AsyncGenerator[AsyncSession, None]:
    """
    Provides a clean DB session for each test, rolled back after.
    This ensures test isolation without truncating tables.
    """
    session_factory = async_sessionmaker(
        bind=engine,
        class_=AsyncSession,
        expire_on_commit=False,
        autoflush=False,
    )
    async with session_factory() as session:
        yield session
        await session.rollback()


@pytest_asyncio.fixture
async def client(db_session: AsyncSession) -> AsyncGenerator[AsyncClient, None]:
    """AsyncClient with the DB session overridden to use our test session."""

    async def override_get_db():
        yield db_session

    app.dependency_overrides[get_db] = override_get_db
    async with AsyncClient(
        transport=ASGITransport(app=app), base_url="http://test"
    ) as ac:
        yield ac
    app.dependency_overrides.clear()


# ---------------------------------------------------------------------------
# Helper fixtures: reusable DB objects
# ---------------------------------------------------------------------------

@pytest_asyncio.fixture
async def sample_service(db_session: AsyncSession) -> Service:
    """A 60-minute service for testing."""
    service = Service(
        id=uuid.uuid4(),
        name="Test Physiotherapy",
        duration_minutes=60,  # Always from DB
        price=Decimal("800.00"),
    )
    db_session.add(service)
    await db_session.flush()
    return service


@pytest_asyncio.fixture
async def short_service(db_session: AsyncSession) -> Service:
    """A 30-minute service for overlap edge case testing."""
    service = Service(
        id=uuid.uuid4(),
        name="Test Checkup",
        duration_minutes=30,
        price=Decimal("500.00"),
    )
    db_session.add(service)
    await db_session.flush()
    return service


@pytest_asyncio.fixture
async def sample_caregiver(db_session: AsyncSession) -> Caregiver:
    caregiver = Caregiver(id=uuid.uuid4(), name="Dr. Test")
    db_session.add(caregiver)
    await db_session.flush()
    return caregiver


@pytest_asyncio.fixture
async def sample_patient(db_session: AsyncSession) -> Patient:
    patient = Patient(
        id=uuid.uuid4(),
        name="Test Patient",
        email=f"test_{uuid.uuid4().hex[:8]}@example.com",
    )
    db_session.add(patient)
    await db_session.flush()
    return patient


@pytest_asyncio.fixture
async def linked_caregiver_service(
    db_session: AsyncSession, sample_caregiver: Caregiver, sample_service: Service
) -> tuple[Caregiver, Service]:
    """Caregiver with the sample service linked via caregiver_services."""
    await db_session.execute(
        caregiver_services.insert().values(
            caregiver_id=sample_caregiver.id,
            service_id=sample_service.id,
        )
    )
    await db_session.flush()
    return sample_caregiver, sample_service


# ---------------------------------------------------------------------------
# Time helpers
# ---------------------------------------------------------------------------

def future_dt(hours_ahead: int = 24, hour: int = 9, minute: int = 0) -> datetime:
    """Return a timezone-aware UTC datetime in the future."""
    base = datetime.now(tz=timezone.utc) + timedelta(days=hours_ahead)
    return base.replace(hour=hour, minute=minute, second=0, microsecond=0)
