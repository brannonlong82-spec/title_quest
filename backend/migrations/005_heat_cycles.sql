CREATE TABLE IF NOT EXISTS dog_heat_cycles (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    dog_id UUID NOT NULL REFERENCES dogs(id) ON DELETE CASCADE,
    start_date DATE NOT NULL,
    end_date DATE,
    ovulation_date DATE,
    prime_window_start DATE NOT NULL,
    prime_window_end DATE NOT NULL,
    projected_whelping_date DATE,
    next_expected_heat DATE NOT NULL,
    sire_name TEXT NOT NULL DEFAULT '',
    breeding_method TEXT NOT NULL DEFAULT '', -- natural, fresh_ai, chilled_ai, frozen_surgical
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS dog_progesterone_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    cycle_id UUID NOT NULL REFERENCES dog_heat_cycles(id) ON DELETE CASCADE,
    test_date DATE NOT NULL,
    level_ng_ml NUMERIC(5,2) NOT NULL,
    status_label TEXT NOT NULL DEFAULT '',
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_dog_heat_cycles_dog_id ON dog_heat_cycles(dog_id, start_date DESC);