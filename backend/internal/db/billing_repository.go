package db

import (
	"context"
	"strings"
	"time"
)

type UserBillingRecord struct {
	UserID               string
	Email                string
	FullName             string
	Tier                 string
	BillingCycle         string
	Status               string
	TrialEndsAt          *time.Time
	CurrentPeriodEnd     *time.Time
	CancelAtPeriodEnd    bool
	PaymentLast4         string
	PaymentBrand         string
	BillingProvider      string
	StripeCustomerID     string
	StripeSubscriptionID string
	StripePriceID        string
	TOSVersion           string
	TOSAcceptedAt        *time.Time
	AutoRenewConsentAt   *time.Time
}

func (r *Repository) EnsureBillingSchema(ctx context.Context) error {
	if r == nil || r.pool == nil {
		return nil
	}
	_, err := r.pool.Exec(ctx, `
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

		CREATE TABLE IF NOT EXISTS stripe_webhook_events (
			event_id TEXT PRIMARY KEY,
			event_type TEXT NOT NULL DEFAULT '',
			processed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
		);
	`)
	return err
}

const userBillingSelectCols = `
	id::text,
	email,
	COALESCE(full_name, ''),
	tier::text,
	COALESCE(billing_cycle, 'annual'),
	COALESCE(subscription_status, ''),
	trial_ends_at,
	current_period_end,
	COALESCE(cancel_at_period_end, FALSE),
	COALESCE(payment_method_last4, ''),
	COALESCE(payment_method_brand, ''),
	COALESCE(billing_provider, 'stripe'),
	COALESCE(stripe_customer_id, ''),
	COALESCE(stripe_subscription_id, ''),
	COALESCE(stripe_price_id, ''),
	COALESCE(tos_version, ''),
	tos_accepted_at,
	auto_renew_consent_at
`

func (r *Repository) scanUserBilling(row interface{ Scan(dest ...any) error }) (UserBillingRecord, error) {
	var rec UserBillingRecord
	err := row.Scan(
		&rec.UserID,
		&rec.Email,
		&rec.FullName,
		&rec.Tier,
		&rec.BillingCycle,
		&rec.Status,
		&rec.TrialEndsAt,
		&rec.CurrentPeriodEnd,
		&rec.CancelAtPeriodEnd,
		&rec.PaymentLast4,
		&rec.PaymentBrand,
		&rec.BillingProvider,
		&rec.StripeCustomerID,
		&rec.StripeSubscriptionID,
		&rec.StripePriceID,
		&rec.TOSVersion,
		&rec.TOSAcceptedAt,
		&rec.AutoRenewConsentAt,
	)
	return rec, err
}

func (r *Repository) GetUserBilling(ctx context.Context, userID string) (UserBillingRecord, error) {
	row := r.pool.QueryRow(ctx, `SELECT `+userBillingSelectCols+` FROM users WHERE id = $1::uuid`, userID)
	return r.scanUserBilling(row)
}

func (r *Repository) GetUserBillingByStripeCustomer(ctx context.Context, customerID string) (UserBillingRecord, error) {
	row := r.pool.QueryRow(ctx, `
		SELECT `+userBillingSelectCols+`
		FROM users
		WHERE stripe_customer_id = $1
		LIMIT 1
	`, strings.TrimSpace(customerID))
	return r.scanUserBilling(row)
}

func (r *Repository) GetUserBillingByStripeSubscription(ctx context.Context, subscriptionID string) (UserBillingRecord, error) {
	row := r.pool.QueryRow(ctx, `
		SELECT `+userBillingSelectCols+`
		FROM users
		WHERE stripe_subscription_id = $1
		LIMIT 1
	`, strings.TrimSpace(subscriptionID))
	return r.scanUserBilling(row)
}

func (r *Repository) SaveStripeCustomerID(ctx context.Context, userID, customerID string) error {
	if r == nil || r.pool == nil {
		return nil
	}
	_, err := r.pool.Exec(ctx, `
		UPDATE users
		SET stripe_customer_id = $1,
		    updated_at = NOW()
		WHERE id = $2::uuid
	`, strings.TrimSpace(customerID), userID)
	return err
}

func (r *Repository) SaveBillingConsent(ctx context.Context, userID, tosVersion string, acceptedAt time.Time) error {
	if r == nil || r.pool == nil {
		return nil
	}
	_, err := r.pool.Exec(ctx, `
		UPDATE users
		SET tos_version = $1,
		    tos_accepted_at = $2,
		    auto_renew_consent_at = $2,
		    updated_at = NOW()
		WHERE id = $3::uuid
	`, strings.TrimSpace(tosVersion), acceptedAt.UTC(), userID)
	return err
}

func (r *Repository) UpsertUserBillingFromStripe(ctx context.Context, rec UserBillingRecord) error {
	if r == nil || r.pool == nil {
		return nil
	}
	tier := strings.ToLower(strings.TrimSpace(rec.Tier))
	if tier == "" {
		tier = "free"
	}
	cycle := strings.ToLower(strings.TrimSpace(rec.BillingCycle))
	if cycle != "monthly" && cycle != "annual" {
		cycle = "annual"
	}
	_, err := r.pool.Exec(ctx, `
		UPDATE users
		SET tier = $1::subscription_tier,
		    billing_cycle = $2,
		    subscription_status = $3,
		    trial_ends_at = $4,
		    current_period_end = $5,
		    cancel_at_period_end = $6,
		    payment_method_last4 = $7,
		    payment_method_brand = $8,
		    billing_provider = 'stripe',
		    stripe_customer_id = CASE WHEN $9 <> '' THEN $9 ELSE stripe_customer_id END,
		    stripe_subscription_id = CASE WHEN $10 <> '' THEN $10 ELSE stripe_subscription_id END,
		    stripe_price_id = $11,
		    updated_at = NOW()
		WHERE id = $12::uuid
	`,
		tier,
		cycle,
		strings.TrimSpace(rec.Status),
		rec.TrialEndsAt,
		rec.CurrentPeriodEnd,
		rec.CancelAtPeriodEnd,
		strings.TrimSpace(rec.PaymentLast4),
		strings.TrimSpace(rec.PaymentBrand),
		strings.TrimSpace(rec.StripeCustomerID),
		strings.TrimSpace(rec.StripeSubscriptionID),
		strings.TrimSpace(rec.StripePriceID),
		rec.UserID,
	)
	return err
}

// UpsertUserBillingFromProvider persists subscription state from Google Play / Apple App Store (via RevenueCat)
// without overwriting Stripe customer or subscription identifiers.
func (r *Repository) UpsertUserBillingFromProvider(ctx context.Context, rec UserBillingRecord) error {
	if r == nil || r.pool == nil {
		return nil
	}
	tier := strings.ToLower(strings.TrimSpace(rec.Tier))
	if tier == "" {
		tier = "free"
	}
	cycle := strings.ToLower(strings.TrimSpace(rec.BillingCycle))
	if cycle != "monthly" && cycle != "annual" {
		cycle = "annual"
	}
	provider := strings.ToLower(strings.TrimSpace(rec.BillingProvider))
	if provider == "" {
		provider = "google_play"
	}
	_, err := r.pool.Exec(ctx, `
		UPDATE users
		SET tier = $1::subscription_tier,
		    billing_cycle = $2,
		    subscription_status = $3,
		    trial_ends_at = $4,
		    current_period_end = $5,
		    cancel_at_period_end = $6,
		    billing_provider = $7,
		    updated_at = NOW()
		WHERE id = $8::uuid
	`,
		tier,
		cycle,
		strings.TrimSpace(rec.Status),
		rec.TrialEndsAt,
		rec.CurrentPeriodEnd,
		rec.CancelAtPeriodEnd,
		provider,
		rec.UserID,
	)
	return err
}

// MarkStripeEventProcessed records a webhook event ID once.
// Returns (true, nil) if this is the first time processing the event, or (false, nil) if duplicate.
func (r *Repository) MarkStripeEventProcessed(ctx context.Context, eventID, eventType string) (bool, error) {
	if r == nil || r.pool == nil {
		return true, nil
	}
	tag, err := r.pool.Exec(ctx, `
		INSERT INTO stripe_webhook_events (event_id, event_type)
		VALUES ($1, $2)
		ON CONFLICT (event_id) DO NOTHING
	`, strings.TrimSpace(eventID), strings.TrimSpace(eventType))
	if err != nil {
		return false, err
	}
	return tag.RowsAffected() > 0, nil
}

// DeleteStripeEvent releases an event ID after a transient handler failure so Stripe retries can proceed.
func (r *Repository) DeleteStripeEvent(ctx context.Context, eventID string) error {
	if r == nil || r.pool == nil {
		return nil
	}
	_, err := r.pool.Exec(ctx, `DELETE FROM stripe_webhook_events WHERE event_id = $1`, strings.TrimSpace(eventID))
	return err
}
