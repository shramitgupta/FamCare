from __future__ import annotations
"""
FastAPI application entry point.

Responsibilities:
- Create and configure the FastAPI app instance
- Register routers
- Register global exception handlers
- Configure CORS for Flutter client
- Add startup/shutdown lifecycle hooks
"""

from fastapi import FastAPI, Request, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.config import settings
from app.routers import slots_router, cart_router, services_router
from app.exceptions import (
    FamCARERootException,
    ServiceNotFoundError,
    CaregiverNotFoundError,
    BookingConflictError,
)

# ---------------------------------------------------------------------------
# App instance
# ---------------------------------------------------------------------------
app = FastAPI(
    title=settings.APP_TITLE,
    version=settings.APP_VERSION,
    description=(
        "Multi-Service Bulk Scheduler API for FamCARE. "
        "Supports atomic bulk checkout with caregiver and patient overlap validation."
    ),
    docs_url="/docs",
    redoc_url="/redoc",
)

# ---------------------------------------------------------------------------
# CORS — allow Flutter dev client
# ---------------------------------------------------------------------------
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Tighten to specific origins in production
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ---------------------------------------------------------------------------
# Routers
# ---------------------------------------------------------------------------
app.include_router(slots_router)
app.include_router(cart_router)
app.include_router(services_router)


# ---------------------------------------------------------------------------
# Global Exception Handlers
# Centralized mapping of domain exceptions → HTTP responses.
# Keeps routers clean — no try/except clutter in route handlers.
# ---------------------------------------------------------------------------
@app.exception_handler(ServiceNotFoundError)
async def service_not_found_handler(request: Request, exc: ServiceNotFoundError):
    return JSONResponse(
        status_code=status.HTTP_404_NOT_FOUND,
        content={"detail": str(exc), "service_id": exc.service_id},
    )


@app.exception_handler(CaregiverNotFoundError)
async def caregiver_not_found_handler(
    request: Request, exc: CaregiverNotFoundError
):
    return JSONResponse(
        status_code=status.HTTP_404_NOT_FOUND,
        content={"detail": str(exc), "caregiver_id": exc.caregiver_id},
    )


@app.exception_handler(BookingConflictError)
async def booking_conflict_handler(request: Request, exc: BookingConflictError):
    return JSONResponse(
        status_code=status.HTTP_409_CONFLICT,
        content={
            "detail": str(exc),
            "conflict_type": exc.conflict_type,
            "service_id": exc.service_id,
            "start_time": exc.start_time,
        },
    )


# ---------------------------------------------------------------------------
# Health check — used by Docker/k8s liveness probes
# ---------------------------------------------------------------------------
@app.get("/health", tags=["System"], summary="Health check")
async def health():
    return {"status": "ok", "version": settings.APP_VERSION}


# ---------------------------------------------------------------------------
# Root
# ---------------------------------------------------------------------------
@app.get("/", tags=["System"], include_in_schema=False)
async def root():
    return {"message": f"FamCARE Scheduler API v{settings.APP_VERSION} — /docs"}
