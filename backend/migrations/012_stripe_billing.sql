-- Ensure all billing & consent columns exist on users
ALTER TABLE users
    ADD COLUMN IF NOT EXISTS billing_cycle TEXT NOT NULL DEFAULT 'annual',
    ADD COLUMN IF NOT EXISTS subscription_status TEXT NOT NULL DEFAULT 'trialing',
    ADD COLUMN IF NOT EXISTS trial_ends_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS current_period_end TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS cancel_at_period_end BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN IF NOT EXISTS payment_method_last4 TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS payment_method_brand TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS billing_provider TEXT NOT NULL DEFAULT 'stripe',
    ADD COLUMN IF NOT EXISTS stripe_customer_id TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS stripe_subscription_id TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS stripe_price_id TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS tos_version TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS tos_accepted_at TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS auto_renew_consent_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_users_stripe_customer_id
    ON users (stripe_customer_id)
    WHERE stripe_customer_id <> '';

CREATE INDEX IF NOT EXISTS idx_users_stripe_subscription_id
    ON users (stripe_subscription_id)
    WHERE stripe_subscription_id <> '';

-- Idempotency table so retried Stripe webhooks are only applied once
CREATE TABLE IF NOT EXISTS stripe_webhook_events (
    event_id TEXT PRIMARY KEY,
    event_type TEXT NOT NULL DEFAULT '',
    processed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
