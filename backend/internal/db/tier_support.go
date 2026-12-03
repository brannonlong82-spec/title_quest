package db

import (
"context"
"strings"
)

func (r *Repository) EnsureTierEnumValues(ctx context.Context) {
if r == nil || r.pool == nil {
return
}
_, _ = r.pool.Exec(ctx, `ALTER TYPE subscription_tier ADD VALUE IF NOT EXISTS 'beta'`)
_, _ = r.pool.Exec(ctx, `ALTER TYPE subscription_tier ADD VALUE IF NOT EXISTS 'trial'`)
_, _ = r.pool.Exec(ctx, `ALTER TYPE subscription_tier ADD VALUE IF NOT EXISTS 'basic'`)
}

func (r *Repository) SaveUserSubscriptionTier(ctx context.Context, userID, tier string) error {
if r == nil || r.pool == nil {
return nil
}
t := strings.ToLower(strings.TrimSpace(tier))
_, err := r.pool.Exec(ctx, `
UPDATE users
SET tier = $1::subscription_tier
WHERE id = $2::uuid
`, t, userID)
return err
}