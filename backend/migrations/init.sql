-- =============================================================================
-- FamCARE Multi-Service Bulk Scheduler — Database Schema
-- PostgreSQL 14+
-- =============================================================================

-- Extensions
CREATE EXTENSION IF NOT EXISTS "pgcrypto";  -- gen_random_uuid()

-- =============================================================================
-- ENUMS
-- =============================================================================
DO $$ BEGIN
    CREATE TYPE booking_status AS ENUM ('confirmed', 'cancelled');
EXCEPTION
    WHEN duplicate_object THEN NULL;
END $$;

-- =============================================================================
-- TABLES
-- =============================================================================

CREATE TABLE IF NOT EXISTS patients (
    id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    name        VARCHAR(255) NOT NULL,
    email       VARCHAR(255) NOT NULL UNIQUE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS caregivers (
    id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
    name        VARCHAR(255) NOT NULL,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS services (
    id                  UUID            PRIMARY KEY DEFAULT gen_random_uuid(),
    name                VARCHAR(255)    NOT NULL,
    description         VARCHAR(1000),
    -- duration_minutes is NEVER hardcoded in application code.
    -- It is always read from this column at query time.
    duration_minutes    INTEGER         NOT NULL CHECK (duration_minutes > 0),
    price               NUMERIC(10, 2)  NOT NULL CHECK (price >= 0),
    created_at          TIMESTAMPTZ     NOT NULL DEFAULT NOW()
);

-- Caregiver ↔ Service: which caregivers can provide which services
CREATE TABLE IF NOT EXISTS caregiver_services (
    caregiver_id    UUID NOT NULL REFERENCES caregivers(id) ON DELETE CASCADE,
    service_id      UUID NOT NULL REFERENCES services(id)   ON DELETE CASCADE,
    PRIMARY KEY (caregiver_id, service_id)
);

CREATE TABLE IF NOT EXISTS bookings (
    id              UUID            PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id      UUID            NOT NULL REFERENCES patients(id)   ON DELETE CASCADE,
    caregiver_id    UUID            NOT NULL REFERENCES caregivers(id) ON DELETE RESTRICT,
    service_id      UUID            NOT NULL REFERENCES services(id)   ON DELETE RESTRICT,

    -- Stored as TIMESTAMPTZ — always UTC
    start_time      TIMESTAMPTZ     NOT NULL,

    -- end_time is stored (not computed at read time) so that:
    -- 1. Overlap queries can use an index on (caregiver_id, start_time, end_time)
    -- 2. No JOIN to services table needed during conflict detection
    -- 3. Historical records remain accurate even if service duration changes
    end_time        TIMESTAMPTZ     NOT NULL,

    status          booking_status  NOT NULL DEFAULT 'confirmed',
    created_at      TIMESTAMPTZ     NOT NULL DEFAULT NOW(),

    CONSTRAINT end_after_start CHECK (end_time > start_time)
);

-- =============================================================================
-- INDEXES
-- =============================================================================

-- Primary overlap detection index — partial index on confirmed bookings only.
-- Partial indexes are smaller and faster; cancelled bookings never conflict.
--
-- Supports queries of the form:
--   WHERE caregiver_id = ? AND status = 'confirmed'
--     AND start_time < new_end AND end_time > new_start
CREATE INDEX IF NOT EXISTS idx_bookings_caregiver_overlap
    ON bookings (caregiver_id, start_time, end_time)
    WHERE status = 'confirmed';

-- Patient overlap detection index
CREATE INDEX IF NOT EXISTS idx_bookings_patient_overlap
    ON bookings (patient_id, start_time, end_time)
    WHERE status = 'confirmed';

-- General lookup indexes
CREATE INDEX IF NOT EXISTS idx_bookings_patient_id  ON bookings (patient_id);
CREATE INDEX IF NOT EXISTS idx_bookings_caregiver_id ON bookings (caregiver_id);
CREATE INDEX IF NOT EXISTS idx_bookings_service_id   ON bookings (service_id);
CREATE INDEX IF NOT EXISTS idx_caregiver_services_service ON caregiver_services (service_id);

-- =============================================================================
-- SEED DATA — for local development and testing
-- =============================================================================

INSERT INTO patients (id, name, email) VALUES
    ('a1000000-0000-0000-0000-000000000001', 'Alice Johnson', 'alice@example.com'),
    ('a1000000-0000-0000-0000-000000000002', 'Bob Smith',     'bob@example.com'),
    ('a1000000-0000-0000-0000-000000000003', 'Carol White',   'carol@example.com')
ON CONFLICT DO NOTHING;

INSERT INTO caregivers (id, name) VALUES
    ('b2000000-0000-0000-0000-000000000001', 'Dr. Sarah Lee'),
    ('b2000000-0000-0000-0000-000000000002', 'Nurse Mike Chen'),
    ('b2000000-0000-0000-0000-000000000003', 'Therapist Priya Roy')
ON CONFLICT DO NOTHING;

-- duration_minutes comes from DB — never from application code
INSERT INTO services (id, name, description, duration_minutes, price) VALUES
    ('c3000000-0000-0000-0000-000000000001', 'General Checkup',      'Routine health checkup',          30,  500.00),
    ('c3000000-0000-0000-0000-000000000002', 'Physiotherapy Session', 'One-on-one physiotherapy',        60,  800.00),
    ('c3000000-0000-0000-0000-000000000003', 'Blood Test',            'Complete blood count + panels',   20,  300.00),
    ('c3000000-0000-0000-0000-000000000004', 'Mental Health Consult', 'Initial psychological evaluation', 90, 1200.00)
ON CONFLICT DO NOTHING;

-- Caregiver service capabilities
INSERT INTO caregiver_services (caregiver_id, service_id) VALUES
    -- Dr. Sarah Lee: Checkup + Blood Test
    ('b2000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000001'),
    ('b2000000-0000-0000-0000-000000000001', 'c3000000-0000-0000-0000-000000000003'),
    -- Nurse Mike: Physiotherapy + Blood Test
    ('b2000000-0000-0000-0000-000000000002', 'c3000000-0000-0000-0000-000000000002'),
    ('b2000000-0000-0000-0000-000000000002', 'c3000000-0000-0000-0000-000000000003'),
    -- Therapist Priya: Mental Health
    ('b2000000-0000-0000-0000-000000000003', 'c3000000-0000-0000-0000-000000000004')
ON CONFLICT DO NOTHING;
