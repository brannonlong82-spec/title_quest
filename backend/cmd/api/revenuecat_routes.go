package main

import (
	"context"
	"crypto/subtle"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/url"
	"os"
	"strings"
	"time"

	"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

const revenueCatAPIBase = "https://api.revenuecat.com/v1"

var revenueCatHTTPClient = &http.Client{Timeout: 15 * time.Second}

func revenueCatWebhookAuthHeader() string {
	return strings.TrimSpace(os.Getenv("REVENUECAT_WEBHOOK_AUTH_HEADER"))
}

func revenueCatSecretAPIKey() string {
	return strings.TrimSpace(os.Getenv("REVENUECAT_SECRET_API_KEY"))
}

func revenueCatAllowSandbox() bool {
	v := strings.ToLower(strings.TrimSpace(os.Getenv("REVENUECAT_ALLOW_SANDBOX")))
	return v == "" || v == "1" || v == "true" || v == "yes"
}

func revenueCatStoreToProvider(store string) (string, bool) {
	switch strings.ToUpper(strings.TrimSpace(store)) {
	case "PLAY_STORE":
		return "google_play", true
	case "APP_STORE", "MAC_APP_STORE":
		return "apple_app_store", true
	default:
		// Ignore STRIPE / PROMOTIONAL / unknown stores here; Stripe webhooks remain authoritative for web.
		return "", false
	}
}

func revenueCatTierRank(tier string) int {
	switch strings.ToLower(strings.TrimSpace(tier)) {
	case "gold":
		return 3
	case "silver":
		return 2
	case "basic":
		return 1
	default:
		return 0
	}
}

func revenueCatTierAndCycle(entitlementIDs []string, productID string) (tier, cycle string) {
	bestTier := ""
	bestRank := 0
	for _, eid := range entitlementIDs {
		norm := strings.ToLower(strings.TrimSpace(eid))
		if r := revenueCatTierRank(norm); r > bestRank {
			bestRank = r
			bestTier = norm
		}
	}

	pid := strings.ToLower(strings.TrimSpace(productID))
	if bestTier == "" {
		switch {
		case strings.Contains(pid, "gold"):
			bestTier = "gold"
		case strings.Contains(pid, "silver"):
			bestTier = "silver"
		case strings.Contains(pid, "basic"):
			bestTier = "basic"
		}
	}

	if strings.Contains(pid, "month") {
		cycle = "monthly"
	} else {
		cycle = "annual"
	}
	if bestTier == "basic" {
		cycle = "annual"
	}
	return bestTier, cycle
}

type revenueCatWebhookPayload struct {
	APIVersion string          `json:"api_version"`
	Event      revenueCatEvent `json:"event"`
}

type revenueCatEvent struct {
	ID             string   `json:"id"`
	Type           string   `json:"type"`
	AppUserID      string   `json:"app_user_id"`
	ProductID      string   `json:"product_id"`
	EntitlementIDs []string `json:"entitlement_ids"`
	PeriodType     string   `json:"period_type"` // TRIAL, INTRO, NORMAL, PROMOTIONAL, PREPAID
	ExpirationAtMs *int64   `json:"expiration_at_ms"`
	Store          string   `json:"store"`
	Environment    string   `json:"environment"` // PRODUCTION, SANDBOX
	TransferredTo  []string `json:"transferred_to"`
}

func verifyRevenueCatAuth(headerVal, expected string) bool {
	if expected == "" {
		return false
	}
	got := strings.TrimSpace(headerVal)
	return subtle.ConstantTimeCompare([]byte(got), []byte(expected)) == 1
}

func registerRevenueCatRoutes(mux *http.ServeMux, repo *db.Repository) {
	// POST /api/v1/billing/revenuecat-webhook
	// Unified webhook for Google Play Billing & Apple App Store via RevenueCat.
	mux.HandleFunc("POST /api/v1/billing/revenuecat-webhook", func(w http.ResponseWriter, r *http.Request) {
		expectedAuth := revenueCatWebhookAuthHeader()
		if expectedAuth == "" {
			writeBillingError(w, http.StatusServiceUnavailable, "REVENUECAT_WEBHOOK_AUTH_HEADER is not configured")
			return
		}
		if !verifyRevenueCatAuth(r.Header.Get("Authorization"), expectedAuth) {
			log.Printf("RevenueCat webhook authorization rejected")
			writeBillingError(w, http.StatusUnauthorized, "unauthorized webhook")
			return
		}

		const maxBytes = 1 << 20
		body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxBytes))
		if err != nil {
			writeBillingError(w, http.StatusBadRequest, "invalid webhook body")
			return
		}

		var payload revenueCatWebhookPayload
		if err := json.Unmarshal(body, &payload); err != nil || strings.TrimSpace(payload.Event.ID) == "" {
			writeBillingError(w, http.StatusBadRequest, "malformed RevenueCat event")
			return
		}
		ev := payload.Event

		if strings.EqualFold(ev.Type, "TEST") {
			writeBillingJSON(w, http.StatusOK, map[string]any{"received": true, "test": true})
			return
		}
		if strings.EqualFold(ev.Environment, "SANDBOX") && !revenueCatAllowSandbox() {
			writeBillingJSON(w, http.StatusOK, map[string]any{"received": true, "ignored": "sandbox"})
			return
		}

		dedupKey := "rc:" + strings.TrimSpace(ev.ID)
		if repo != nil {
			isNew, err := repo.MarkStripeEventProcessed(r.Context(), dedupKey, "rc:"+ev.Type)
			if err != nil {
				log.Printf("RevenueCat webhook idempotency error for %s: %v", ev.ID, err)
				writeBillingError(w, http.StatusInternalServerError, "webhook idempotency error")
				return
			}
			if !isNew {
				writeBillingJSON(w, http.StatusOK, map[string]any{"received": true, "duplicate": true})
				return
			}
		}

		if err := handleRevenueCatEvent(r.Context(), repo, ev); err != nil {
			if repo != nil {
				_ = repo.DeleteStripeEvent(r.Context(), dedupKey)
			}
			log.Printf("RevenueCat webhook handler error (%s / %s): %v", ev.ID, ev.Type, err)
			writeBillingError(w, http.StatusInternalServerError, "failed to process RevenueCat event")
			return
		}

		writeBillingJSON(w, http.StatusOK, map[string]any{"received": true})
	})

	// POST /api/v1/billing/revenuecat-sync
	// Called right after a mobile purchase or "Restore Purchases" to verify entitlements via RevenueCat's REST API.
	mux.HandleFunc("POST /api/v1/billing/revenuecat-sync", func(w http.ResponseWriter, r *http.Request) {
		userID, err := extractVerifiedUserID(r)
		if err != nil {
			writeBillingError(w, http.StatusUnauthorized, "unauthorized")
			return
		}
		apiKey := revenueCatSecretAPIKey()
		if apiKey == "" {
			// When REVENUECAT_SECRET_API_KEY is not configured yet, return current DB state
			// so webhook updates still work smoothly without failing the client.
			rec, _ := loadUserBilling(r.Context(), repo, userID)
			writeBillingJSON(w, http.StatusOK, toBillingState(rec))
			return
		}

		updated, err := syncUserFromRevenueCatAPI(r.Context(), repo, userID, apiKey)
		if err != nil {
			log.Printf("RevenueCat sync failed for user %s: %v", userID, err)
			writeBillingError(w, http.StatusBadGateway, "could not verify mobile subscription with RevenueCat")
			return
		}
		writeBillingJSON(w, http.StatusOK, toBillingState(updated))
	})
}

func persistProviderBilling(ctx context.Context, repo *db.Repository, rec db.UserBillingRecord) error {
	if repo != nil {
		return repo.UpsertUserBillingFromProvider(ctx, rec)
	}
	billingMu.Lock()
	billingStore[rec.UserID] = rec
	billingMu.Unlock()
	return nil
}

func handleRevenueCatEvent(ctx context.Context, repo *db.Repository, ev revenueCatEvent) error {
	eventType := strings.ToUpper(strings.TrimSpace(ev.Type))
	if eventType == "TRANSFER" {
		// If a secret API key is configured, refresh all target users from RevenueCat's authoritative state.
		if apiKey := revenueCatSecretAPIKey(); apiKey != "" {
			for _, uid := range ev.TransferredTo {
				if uid = strings.TrimSpace(uid); uid != "" {
					if _, err := syncUserFromRevenueCatAPI(ctx, repo, uid, apiKey); err != nil {
						log.Printf("RevenueCat transfer sync failed for %s: %v", uid, err)
					}
				}
			}
		}
		return nil
	}

	userID := strings.TrimSpace(ev.AppUserID)
	if userID == "" {
		return nil
	}

	provider, supported := revenueCatStoreToProvider(ev.Store)
	if !supported {
		return nil
	}

	rec, err := loadUserBilling(ctx, repo, userID)
	if err != nil {
		log.Printf("RevenueCat webhook: ignoring unknown user %s (%v)", userID, err)
		return nil
	}

	// Never let a mobile webhook overwrite an active Stripe-managed web subscription.
	if strings.EqualFold(rec.BillingProvider, "stripe") && rec.StripeSubscriptionID != "" && isActiveSubscriptionStatus(rec.Status) {
		log.Printf("RevenueCat webhook: preserving active Stripe subscription for user %s", userID)
		return nil
	}

	var expTime *time.Time
	if ev.ExpirationAtMs != nil && *ev.ExpirationAtMs > 0 {
		t := time.UnixMilli(*ev.ExpirationAtMs).UTC()
		expTime = &t
	}

	switch eventType {
	case "INITIAL_PURCHASE", "RENEWAL", "UNCANCELLATION", "PRODUCT_CHANGE", "SUBSCRIPTION_EXTENDED", "NON_RENEWING_PURCHASE":
		tier, cycle := revenueCatTierAndCycle(ev.EntitlementIDs, ev.ProductID)
		if tier == "" {
			log.Printf("RevenueCat webhook: no mapped tier for entitlements=%v product=%s", ev.EntitlementIDs, ev.ProductID)
			return nil
		}
		status := "active"
		if strings.EqualFold(ev.PeriodType, "TRIAL") {
			status = "trialing"
			rec.TrialEndsAt = expTime
		} else {
			rec.TrialEndsAt = nil
		}
		rec.Tier = tier
		rec.BillingCycle = cycle
		rec.Status = status
		rec.CurrentPeriodEnd = expTime
		rec.CancelAtPeriodEnd = false
		rec.BillingProvider = provider
		return persistProviderBilling(ctx, repo, rec)

	case "CANCELLATION":
		// User turned off auto-renew; keep access active through expiration_at_ms.
		rec.CancelAtPeriodEnd = true
		if expTime != nil {
			rec.CurrentPeriodEnd = expTime
		}
		rec.BillingProvider = provider
		return persistProviderBilling(ctx, repo, rec)

	case "BILLING_ISSUE":
		rec.Status = "past_due"
		if expTime != nil {
			rec.CurrentPeriodEnd = expTime
		}
		rec.BillingProvider = provider
		return persistProviderBilling(ctx, repo, rec)

	case "EXPIRATION":
		if strings.EqualFold(rec.BillingProvider, provider) || rec.StripeSubscriptionID == "" {
			rec.Tier = "free"
			rec.Status = "canceled"
			rec.CancelAtPeriodEnd = true
			if expTime != nil {
				rec.CurrentPeriodEnd = expTime
			}
			rec.BillingProvider = provider
			return persistProviderBilling(ctx, repo, rec)
		}
		return nil

	default:
		return nil
	}
}

type revenueCatSubscriberResp struct {
	Subscriber struct {
		Entitlements map[string]struct {
			ProductIdentifier string `json:"product_identifier"`
			ExpiresDate       string `json:"expires_date"`
		} `json:"entitlements"`
		Subscriptions map[string]struct {
			Store                  string `json:"store"`
			PeriodType             string `json:"period_type"`
			ExpiresDate            string `json:"expires_date"`
			UnsubscribeDetectedAt  string `json:"unsubscribe_detected_at"`
			BillingIssuesDetectedAt string `json:"billing_issues_detected_at"`
		} `json:"subscriptions"`
	} `json:"subscriber"`
}

func syncUserFromRevenueCatAPI(ctx context.Context, repo *db.Repository, userID, apiKey string) (db.UserBillingRecord, error) {
	rec, err := loadUserBilling(ctx, repo, userID)
	if err != nil {
		return db.UserBillingRecord{}, err
	}

	endpoint := revenueCatAPIBase + "/subscribers/" + url.PathEscape(userID)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return db.UserBillingRecord{}, err
	}
	req.Header.Set("Authorization", "Bearer "+apiKey)
	req.Header.Set("Accept", "application/json")

	resp, err := revenueCatHTTPClient.Do(req)
	if err != nil {
		return db.UserBillingRecord{}, fmt.Errorf("revenuecat request failed: %w", err)
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(io.LimitReader(resp.Body, 2<<20))
	if err != nil {
		return db.UserBillingRecord{}, err
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return db.UserBillingRecord{}, fmt.Errorf("revenuecat api error (%d)", resp.StatusCode)
	}

	var data revenueCatSubscriberResp
	if err := json.Unmarshal(body, &data); err != nil {
		return db.UserBillingRecord{}, err
	}

	now := time.Now().UTC()
	bestTier := ""
	bestRank := 0
	bestCycle := "annual"
	bestProvider := ""
	var bestExp *time.Time
	bestTrial := false
	bestCanceled := false
	bestPastDue := false

	for entID, ent := range data.Subscriber.Entitlements {
		rank := revenueCatTierRank(entID)
		if rank == 0 {
			continue
		}
		var expPtr *time.Time
		if ent.ExpiresDate != "" {
			if parsed, pErr := time.Parse(time.RFC3339, ent.ExpiresDate); pErr == nil {
				u := parsed.UTC()
				if u.Before(now) {
					continue // Expired entitlement
				}
				expPtr = &u
			}
		}
		sub, hasSub := data.Subscriber.Subscriptions[ent.ProductIdentifier]
		if !hasSub {
			continue
		}
		provider, supported := revenueCatStoreToProvider(sub.Store)
		if !supported {
			continue
		}
		if rank > bestRank {
			bestRank = rank
			bestTier = strings.ToLower(strings.TrimSpace(entID))
			_, bestCycle = revenueCatTierAndCycle([]string{bestTier}, ent.ProductIdentifier)
			bestProvider = provider
			bestExp = expPtr
			bestTrial = strings.EqualFold(sub.PeriodType, "trial")
			bestCanceled = strings.TrimSpace(sub.UnsubscribeDetectedAt) != ""
			bestPastDue = strings.TrimSpace(sub.BillingIssuesDetectedAt) != ""
		}
	}

	if bestTier == "" {
		// No active mobile entitlement found; do not disturb Stripe-managed subscriptions.
		return rec, nil
	}

	// Never overwrite an active Stripe-managed web subscription from mobile sync.
	if strings.EqualFold(rec.BillingProvider, "stripe") && rec.StripeSubscriptionID != "" && isActiveSubscriptionStatus(rec.Status) {
		return rec, nil
	}

	rec.Tier = bestTier
	rec.BillingCycle = bestCycle
	rec.BillingProvider = bestProvider
	rec.CurrentPeriodEnd = bestExp
	rec.CancelAtPeriodEnd = bestCanceled
	if bestPastDue {
		rec.Status = "past_due"
	} else if bestTrial {
		rec.Status = "trialing"
		rec.TrialEndsAt = bestExp
	} else {
		rec.Status = "active"
		rec.TrialEndsAt = nil
	}

	if err := persistProviderBilling(ctx, repo, rec); err != nil {
		return db.UserBillingRecord{}, err
	}
	return rec, nil
}
