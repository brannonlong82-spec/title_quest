CREATE TABLE IF NOT EXISTS puppy_gift_invites (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    claim_code TEXT UNIQUE NOT NULL,
    breeder_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    litter_id UUID REFERENCES kennel_litters(id) ON DELETE SET NULL,
    dog_id UUID NOT NULL REFERENCES dogs(id) ON DELETE CASCADE,
    buyer_email TEXT NOT NULL,
    buyer_name TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'claimed', 'converted', 'expired')),
    claimed_by_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
    claimed_at TIMESTAMPTZ,
    gift_expires_at TIMESTAMPTZ,
    converted_at TIMESTAMPTZ,
    breeder_credit_applied BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS breeder_referral_credits (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    breeder_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    puppy_gift_invite_id UUID NOT NULL UNIQUE REFERENCES puppy_gift_invites(id) ON DELETE CASCADE,
    credit_year INT NOT NULL, -- Calendar/renewal year bucket for the 100% cap
    discount_percent INT NOT NULL DEFAULT 5,
    credit_amount_cents INT NOT NULL,
    stripe_balance_txn_id TEXT,
    applied_to_invoice_id TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_puppy_gift_invites_code ON puppy_gift_invites(claim_code);
CREATE INDEX IF NOT EXISTS idx_puppy_gift_invites_breeder ON puppy_gift_invites(breeder_user_id);
CREATE INDEX IF NOT EXISTS idx_puppy_gift_invites_buyer ON puppy_gift_invites(claimed_by_user_id);
CREATE INDEX IF NOT EXISTS idx_breeder_credits_year ON breeder_referral_credits(breeder_user_id, credit_year);