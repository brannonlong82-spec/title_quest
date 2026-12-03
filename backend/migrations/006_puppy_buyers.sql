CREATE TABLE IF NOT EXISTS litter_puppies (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    litter_id UUID NOT NULL REFERENCES litters(id) ON DELETE CASCADE,
    dog_id UUID REFERENCES dogs(id) ON DELETE SET NULL, -- Optional link if puppy is tracked in Title Quest
    puppy_call_name TEXT NOT NULL,
    puppy_registered_name TEXT NOT NULL DEFAULT '',
    sex CHAR(1) CHECK (sex IN ('M', 'F')),
    placement_type TEXT NOT NULL DEFAULT 'companion', -- show_prospect, performance, companion, co_own
    buyer_name TEXT NOT NULL,
    buyer_email TEXT NOT NULL,
    buyer_phone TEXT NOT NULL DEFAULT '',
    receive_birthday_emails BOOLEAN NOT NULL DEFAULT TRUE,
    receive_holiday_updates BOOLEAN NOT NULL DEFAULT TRUE,
    last_greeting_sent_at TIMESTAMPTZ,
    notes TEXT NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_litter_puppies_litter_id ON litter_puppies(litter_id);
CREATE INDEX IF NOT EXISTS idx_litter_puppies_buyer_email ON litter_puppies(buyer_email);