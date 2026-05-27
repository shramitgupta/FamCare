.PHONY: up down logs test lint install dev

# ── Docker ───────────────────────────────────────────────────
up:
	docker compose up --build -d
	@echo "API running at http://localhost:8000/docs"

down:
	docker compose down

logs:
	docker compose logs -f api

# ── Backend local dev ────────────────────────────────────────
install:
	cd backend && pip install -r requirements.txt

dev:
	cd backend && uvicorn app.main:app --reload

# ── Tests ────────────────────────────────────────────────────
test:
	cd backend && pytest tests/ -v --cov=app --cov-report=term-missing

test-overlap:
	cd backend && pytest tests/test_overlap.py -v

test-checkout:
	cd backend && pytest tests/test_checkout.py -v

# ── Flutter ──────────────────────────────────────────────────
flutter-get:
	cd frontend && flutter pub get

flutter-run:
	cd frontend && flutter run

# ── DB ───────────────────────────────────────────────────────
db-init:
	psql -U postgres -c "CREATE DATABASE famcare;" || true
	psql -U postgres -d famcare -f backend/migrations/init.sql
	@echo "Database initialized with seed data"
