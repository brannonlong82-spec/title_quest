ALTER TABLE dogs
    ADD COLUMN IF NOT EXISTS source_system TEXT NOT NULL DEFAULT 'manual',
    ADD COLUMN IF NOT EXISTS source_reference TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS imported_at TIMESTAMPTZ;

ALTER TABLE show_logs
    ADD COLUMN IF NOT EXISTS source_system TEXT NOT NULL DEFAULT 'manual',
    ADD COLUMN IF NOT EXISTS source_reference TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS imported_at TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS dog_health_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    dog_id UUID NOT NULL REFERENCES dogs(id) ON DELETE CASCADE,
    category TEXT NOT NULL DEFAULT 'vet_exam', -- ofa_clearance, dna_panel, vaccine, vet_exam
    title TEXT NOT NULL,
    result_value TEXT NOT NULL DEFAULT '',
    registry_number TEXT NOT NULL DEFAULT '',
    recorded_date DATE NOT NULL DEFAULT CURRENT_DATE,
    expires_date DATE,
    source_system TEXT NOT NULL DEFAULT 'manual',
    source_reference TEXT NOT NULL DEFAULT '',
    imported_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_dog_health_records_dog_id ON dog_health_records(dog_id);