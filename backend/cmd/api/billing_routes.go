package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/brannonlong82-spec/title_quest/backend/internal/auth"
	"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

type BillingState struct {
	UserID                string     `json:"user_id"`
	Tier                  string     `json:"tier"`
	BillingCycle          string     `json:"billing_cycle"`
	Status                string     `json:"subscription_status"` // trialing, active, past_due, canceled, free
	TrialEndsAt           *time.Time `json:"trial_ends_at,omitempty"`
	CurrentPeriodEnd      *time.Time `json:"current_period_end,omitempty"`
	CancelAtPeriodEnd     bool       `json:"cancel_at_period_end"`
	PaymentLast4          string     `json:"payment_method_last4"`
	PaymentBrand          string     `json:"payment_method_brand"`
	BillingProvider       string     `json:"billing_provider"` // stripe, google_play, apple_app_store
	PriceLabel            string     `json:"price_label"`
	StripeConfigured      bool       `json:"stripe_configured"`
	HasStripeCustomer     bool       `json:"has_stripe_customer"`
	HasActiveSubscription bool       `json:"has_active_subscription"`
	TrialEligible         bool       `json:"trial_eligible"`
}

var (
	billingMu    sync.RWMutex
	billingStore = map[string]db.UserBillingRecord{}
)

func buildPriceLabel(tier, cycle string) string {
	switch strings.ToLower(strings.TrimSpace(tier)) {
	case "beta":
		return "$0 (Beta Period)"
	case "basic":
		return "$9.99 / year"
	case "silver":
		if cycle == "monthly" {
			return "$4.99 / month"
		}
		return "$49.99 / year"
	case "gold", "lifetime_gold":
		if cycle == "monthly" {
			return "$8.99 / month"
		}
		return "$79.99 / year"
	default:
		return "$0 / Free"
	}
}

func isActiveSubscriptionStatus(status string) bool {
	switch strings.ToLower(strings.TrimSpace(status)) {
	case "trialing", "active", "past_due":
		return true
	default:
		return false
	}
}

func toBillingState(rec db.UserBillingRecord) BillingState {
	provider := strings.ToLower(strings.TrimSpace(rec.BillingProvider))
	if provider == "" {
		provider = "stripe"
	}
	cycle := strings.ToLower(strings.TrimSpace(rec.BillingCycle))
	if cycle != "monthly" && cycle != "annual" {
		cycle = "annual"
	}
	tier := normalizeBetaTier(rec.Tier)
	if tier == "" {
		tier = "free"
	}
	hasActive := (rec.StripeSubscriptionID != "" || provider == "google_play" || provider == "apple_app_store") && isActiveSubscriptionStatus(rec.Status)
	return BillingState{
		UserID:                rec.UserID,
		Tier:                  tier,
		BillingCycle:          cycle,
		Status:                strings.TrimSpace(rec.Status),
		TrialEndsAt:           rec.TrialEndsAt,
		CurrentPeriodEnd:      rec.CurrentPeriodEnd,
		CancelAtPeriodEnd:     rec.CancelAtPeriodEnd,
		PaymentLast4:          rec.PaymentLast4,
		PaymentBrand:          rec.PaymentBrand,
		BillingProvider:       provider,
		PriceLabel:            buildPriceLabel(tier, cycle),
		StripeConfigured:      stripeConfigured(),
		HasStripeCustomer:     rec.StripeCustomerID != "",
		HasActiveSubscription: hasActive,
		TrialEligible:         rec.StripeSubscriptionID == "" && provider != "google_play" && provider != "apple_app_store",
	}
}

func extractVerifiedUserID(r *http.Request) (string, error) {
	hdr := strings.TrimSpace(r.Header.Get("Authorization"))
	if !strings.HasPrefix(strings.ToLower(hdr), "bearer ") {
		return "", fmt.Errorf("missing bearer token")
	}
	tokenStr := strings.TrimSpace(hdr[7:])
	uid, err := auth.ParseToken(tokenStr)
	if err != nil {
		return "", err
	}
	return uid.String(), nil
}

func writeBillingJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}

func writeBillingError(w http.ResponseWriter, status int, message string) {
	writeBillingJSON(w, status, map[string]string{"error": message})
}

func loadUserBilling(ctx context.Context, repo *db.Repository, userID string) (db.UserBillingRecord, error) {
	if repo != nil {
		return repo.GetUserBilling(ctx, userID)
	}
	billingMu.RLock()
	rec, ok := billingStore[userID]
	billingMu.RUnlock()
	if !ok {
		rec = db.UserBillingRecord{
			UserID:          userID,
			Tier:            normalizeBetaTier("free"),
			BillingCycle:    "annual",
			Status:          "free",
			BillingProvider: "stripe",
		}
	}
	return rec, nil
}

func resolveUserForStripeSub(ctx context.Context, repo *db.Repository, sub *stripeSubscription) (db.UserBillingRecord, error) {
	if repo != nil {
		if uid := strings.TrimSpace(sub.Metadata["user_id"]); uid != "" {
			if rec, err := repo.GetUserBilling(ctx, uid); err == nil {
				return rec, nil
			}
		}
		if sub.ID != "" {
			if rec, err := repo.GetUserBillingByStripeSubscription(ctx, sub.ID); err == nil {
				return rec, nil
			}
		}
		if sub.Customer != "" {
			if rec, err := repo.GetUserBillingByStripeCustomer(ctx, sub.Customer); err == nil {
				return rec, nil
			}
		}
		return db.UserBillingRecord{}, fmt.Errorf("no user matched stripe subscription %s (customer %s)", sub.ID, sub.Customer)
	}

	billingMu.RLock()
	defer billingMu.RUnlock()
	if uid := strings.TrimSpace(sub.Metadata["user_id"]); uid != "" {
		if rec, ok := billingStore[uid]; ok {
			return rec, nil
		}
		return db.UserBillingRecord{UserID: uid, BillingProvider: "stripe"}, nil
	}
	for _, rec := range billingStore {
		if sub.ID != "" && rec.StripeSubscriptionID == sub.ID {
			return rec, nil
		}
		if sub.Customer != "" && rec.StripeCustomerID == sub.Customer {
			return rec, nil
		}
	}
	return db.UserBillingRecord{}, fmt.Errorf("no in-memory user matched stripe subscription %s", sub.ID)
}

func applyStripeSubscription(ctx context.Context, repo *db.Repository, userIDHint string, sub *stripeSubscription) (db.UserBillingRecord, error) {
	var rec db.UserBillingRecord
	var err error
	if userIDHint != "" {
		rec, err = loadUserBilling(ctx, repo, userIDHint)
	} else {
		rec, err = resolveUserForStripeSub(ctx, repo, sub)
	}
	if err != nil {
		return db.UserBillingRecord{}, err
	}

	priceID := sub.priceID()
	tier, cycle, matched := stripeTierAndCycleForPrice(priceID)
	if !matched {
		if metaTier := strings.ToLower(strings.TrimSpace(sub.Metadata["tier"])); metaTier == "basic" || metaTier == "silver" || metaTier == "gold" {
			tier = metaTier
		} else if rec.Tier == "basic" || rec.Tier == "silver" || rec.Tier == "gold" {
			tier = rec.Tier
		} else {
			tier = "basic"
		}
		if metaCycle := strings.ToLower(strings.TrimSpace(sub.Metadata["billing_cycle"])); metaCycle == "monthly" || metaCycle == "annual" {
			cycle = metaCycle
		} else if iv := sub.interval(); iv != "" {
			cycle = iv
		} else {
			cycle = "annual"
		}
	}

	status := strings.ToLower(strings.TrimSpace(sub.Status))
	switch status {
	case "canceled", "incomplete_expired", "unpaid":
		tier = "free"
	}

	brand, last4 := sub.cardDetails()
	if brand == "" {
		brand = rec.PaymentBrand
	}
	if last4 == "" {
		last4 = rec.PaymentLast4
	}

	rec.Tier = tier
	rec.BillingCycle = cycle
	rec.Status = status
	rec.TrialEndsAt = sub.trialEndTime()
	rec.CurrentPeriodEnd = sub.periodEndTime()
	rec.CancelAtPeriodEnd = sub.CancelAtPeriodEnd
	rec.PaymentBrand = brand
	rec.PaymentLast4 = last4
	rec.BillingProvider = "stripe"
	if sub.Customer != "" {
		rec.StripeCustomerID = sub.Customer
	}
	if sub.ID != "" {
		rec.StripeSubscriptionID = sub.ID
	}
	rec.StripePriceID = priceID

	if repo != nil {
		if err := repo.UpsertUserBillingFromStripe(ctx, rec); err != nil {
			return db.UserBillingRecord{}, err
		}
	} else {
		billingMu.Lock()
		billingStore[rec.UserID] = rec
		billingMu.Unlock()
	}

	return rec, nil
}

func registerBillingRoutes(mux *http.ServeMux, repo *db.Repository) {
	if repo != nil {
		if err := repo.EnsureBillingSchema(context.Background()); err != nil {
			log.Printf("Warning: could not ensure billing schema: %v", err)
		}
	}
	registerRevenueCatRoutes(mux, repo)

	// GET /api/v1/billing/status
	mux.HandleFunc("GET /api/v1/billing/status", func(w http.ResponseWriter, r *http.Request) {
		userID, err := extractVerifiedUserID(r)
		if err != nil {
			writeBillingError(w, http.StatusUnauthorized, "unauthorized")
			return
		}
		rec, err := loadUserBilling(r.Context(), repo, userID)
		if err != nil {
			writeBillingError(w, http.StatusInternalServerError, "failed to load billing status")
			return
		}
		writeBillingJSON(w, http.StatusOK, toBillingState(rec))
	})

	// POST /api/v1/billing/checkout-session
	// Creates a hosted Stripe Checkout Session for web subscriptions (PCI-safe; no raw card data touches this server).
	mux.HandleFunc("POST /api/v1/billing/checkout-session", func(w http.ResponseWriter, r *http.Request) {
		userID, err := extractVerifiedUserID(r)
		if err != nil {
			writeBillingError(w, http.StatusUnauthorized, "unauthorized")
			return
		}

		var req struct {
			Tier              string `json:"tier"`          // basic, silver, gold
			BillingCycle      string `json:"billing_cycle"` // monthly, annual
			AgreedToTerms     bool   `json:"agreed_to_terms"`
			AgreedToAutoRenew bool   `json:"agreed_to_auto_renew"`
			TOSVersion        string `json:"tos_version"`
			ReturnURL         string `json:"return_url"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeBillingError(w, http.StatusBadRequest, "invalid billing request")
			return
		}
		if !req.AgreedToTerms || !req.AgreedToAutoRenew {
			writeBillingError(w, http.StatusBadRequest, "you must agree to the Terms of Service and Auto-Renewal policy")
			return
		}

		tier := strings.ToLower(strings.TrimSpace(req.Tier))
		if tier != "basic" && tier != "silver" && tier != "gold" {
			writeBillingError(w, http.StatusBadRequest, "tier must be basic, silver, or gold")
			return
		}
		cycle := strings.ToLower(strings.TrimSpace(req.BillingCycle))
		if cycle != "monthly" && cycle != "annual" {
			cycle = "annual"
		}
		if tier == "basic" {
			cycle = "annual"
		}

		if !stripeConfigured() {
			writeBillingError(w, http.StatusServiceUnavailable, "Stripe is not configured yet on the server (missing STRIPE_SECRET_KEY)")
			return
		}
		priceID := stripePriceIDForPlan(tier, cycle)
		if priceID == "" {
			writeBillingError(w, http.StatusServiceUnavailable, fmt.Sprintf("Stripe price ID is not configured for %s (%s)", tier, cycle))
			return
		}

		rec, err := loadUserBilling(r.Context(), repo, userID)
		if err != nil {
			writeBillingError(w, http.StatusInternalServerError, "failed to load user billing profile")
			return
		}

		// Prevent double-billing if already subscribed via Google Play or Apple App Store.
		provider := strings.ToLower(strings.TrimSpace(rec.BillingProvider))
		if (provider == "google_play" || provider == "apple_app_store") && isActiveSubscriptionStatus(rec.Status) {
			writeBillingError(w, http.StatusConflict, "you already have an active mobile store subscription; manage or cancel it in your app store before subscribing on the web")
			return
		}

		// Prevent duplicate Stripe subscriptions — guide existing subscribers to the Billing Portal instead.
		if rec.StripeSubscriptionID != "" && isActiveSubscriptionStatus(rec.Status) {
			writeBillingError(w, http.StatusConflict, "you already have an active Stripe subscription; use Manage Billing to change or cancel your plan")
			return
		}

		customerID := rec.StripeCustomerID
		if customerID == "" {
			customerID, err = stripeCreateCustomer(r.Context(), userID, rec.Email, rec.FullName)
			if err != nil {
				log.Printf("Stripe create customer failed for user %s: %v", userID, err)
				writeBillingError(w, http.StatusBadGateway, "could not create Stripe customer")
				return
			}
			rec.StripeCustomerID = customerID
			if repo != nil {
				if err := repo.SaveStripeCustomerID(r.Context(), userID, customerID); err != nil {
					log.Printf("Warning: failed to persist stripe_customer_id for %s: %v", userID, err)
				}
			} else {
				billingMu.Lock()
				billingStore[userID] = rec
				billingMu.Unlock()
			}
		}

		tosVer := strings.TrimSpace(req.TOSVersion)
		if tosVer == "" {
			tosVer = "2026-12-03"
		}
		if repo != nil {
			if err := repo.SaveBillingConsent(r.Context(), userID, tosVer, time.Now().UTC()); err != nil {
				log.Printf("Warning: failed to persist billing consent for %s: %v", userID, err)
			}
		}

		returnBase := resolveSafeReturnURL(req.ReturnURL)
		sessionID, checkoutURL, err := stripeCreateCheckoutSession(r.Context(), stripeCheckoutParams{
			UserID:           userID,
			CustomerID:       customerID,
			PriceID:          priceID,
			Tier:             tier,
			BillingCycle:     cycle,
			TOSVersion:       tosVer,
			EligibleForTrial: rec.StripeSubscriptionID == "",
			ReturnBaseURL:    returnBase,
		})
		if err != nil {
			log.Printf("Stripe create checkout session failed for user %s: %v", userID, err)
			writeBillingError(w, http.StatusBadGateway, "could not start Stripe checkout session")
			return
		}

		writeBillingJSON(w, http.StatusOK, map[string]string{
			"session_id": sessionID,
			"url":        checkoutURL,
		})
	})

	// POST /api/v1/billing/portal-session
	// Opens Stripe's hosted Customer Portal to update cards, download invoices, switch plans, or cancel.
	mux.HandleFunc("POST /api/v1/billing/portal-session", func(w http.ResponseWriter, r *http.Request) {
		userID, err := extractVerifiedUserID(r)
		if err != nil {
			writeBillingError(w, http.StatusUnauthorized, "unauthorized")
			return
		}
		if !stripeConfigured() {
			writeBillingError(w, http.StatusServiceUnavailable, "Stripe is not configured yet on the server")
			return
		}
		var req struct {
			ReturnURL string `json:"return_url"`
		}
		_ = json.NewDecoder(r.Body).Decode(&req)

		rec, err := loadUserBilling(r.Context(), repo, userID)
		if err != nil {
			writeBillingError(w, http.StatusInternalServerError, "failed to load billing profile")
			return
		}
		if rec.StripeCustomerID == "" {
			writeBillingError(w, http.StatusBadRequest, "no Stripe billing account found for this user")
			return
		}
		portalURL, err := stripeCreatePortalSession(r.Context(), rec.StripeCustomerID, resolveSafeReturnURL(req.ReturnURL))
		if err != nil {
			log.Printf("Stripe portal session failed for user %s: %v", userID, err)
			writeBillingError(w, http.StatusBadGateway, "could not open Stripe billing portal")
			return
		}
		writeBillingJSON(w, http.StatusOK, map[string]string{"url": portalURL})
	})

	// POST /api/v1/billing/sync-session
	// Called on web return (?billing=success&session_id=cs_...) so UI reflects the new subscription immediately.
	mux.HandleFunc("POST /api/v1/billing/sync-session", func(w http.ResponseWriter, r *http.Request) {
		userID, err := extractVerifiedUserID(r)
		if err != nil {
			writeBillingError(w, http.StatusUnauthorized, "unauthorized")
			return
		}
		if !stripeConfigured() {
			writeBillingError(w, http.StatusServiceUnavailable, "Stripe is not configured yet on the server")
			return
		}
		var req struct {
			SessionID string `json:"session_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || strings.TrimSpace(req.SessionID) == "" {
			writeBillingError(w, http.StatusBadRequest, "session_id is required")
			return
		}

		sess, err := stripeGetCheckoutSession(r.Context(), req.SessionID)
		if err != nil {
			writeBillingError(w, http.StatusBadGateway, "failed to verify checkout session with Stripe")
			return
		}
		ownerID := strings.TrimSpace(sess.ClientReferenceID)
		if ownerID == "" {
			ownerID = strings.TrimSpace(sess.Metadata["user_id"])
		}
		if ownerID != userID {
			writeBillingError(w, http.StatusForbidden, "checkout session does not belong to this user")
			return
		}
		if strings.TrimSpace(sess.Subscription) == "" {
			rec, _ := loadUserBilling(r.Context(), repo, userID)
			writeBillingJSON(w, http.StatusOK, toBillingState(rec))
			return
		}

		sub, err := stripeGetSubscription(r.Context(), sess.Subscription)
		if err != nil {
			writeBillingError(w, http.StatusBadGateway, "failed to load subscription from Stripe")
			return
		}
		updated, err := applyStripeSubscription(r.Context(), repo, userID, sub)
		if err != nil {
			writeBillingError(w, http.StatusInternalServerError, "failed to persist billing state")
			return
		}
		writeBillingJSON(w, http.StatusOK, toBillingState(updated))
	})

	// POST /api/v1/billing/cancel — stops auto-renewal on Stripe at period end
	mux.HandleFunc("POST /api/v1/billing/cancel", func(w http.ResponseWriter, r *http.Request) {
		userID, err := extractVerifiedUserID(r)
		if err != nil {
			writeBillingError(w, http.StatusUnauthorized, "unauthorized")
			return
		}
		rec, err := loadUserBilling(r.Context(), repo, userID)
		if err != nil {
			writeBillingError(w, http.StatusInternalServerError, "failed to load billing profile")
			return
		}
		provider := strings.ToLower(strings.TrimSpace(rec.BillingProvider))
		if provider == "google_play" || provider == "apple_app_store" {
			writeBillingError(w, http.StatusBadRequest, "this subscription is managed through "+provider+"; please cancel it in your app store subscriptions")
			return
		}
		if rec.StripeSubscriptionID == "" {
			writeBillingError(w, http.StatusBadRequest, "no active Stripe subscription found to cancel")
			return
		}
		sub, err := stripeUpdateCancelAtPeriodEnd(r.Context(), rec.StripeSubscriptionID, true)
		if err != nil {
			log.Printf("Stripe cancel failed for user %s: %v", userID, err)
			writeBillingError(w, http.StatusBadGateway, "could not cancel Stripe subscription")
			return
		}
		updated, err := applyStripeSubscription(r.Context(), repo, userID, sub)
		if err != nil {
			writeBillingError(w, http.StatusInternalServerError, "failed to update billing state")
			return
		}
		writeBillingJSON(w, http.StatusOK, toBillingState(updated))
	})

	// POST /api/v1/billing/resume — re-enables auto-renewal on Stripe before period end
	mux.HandleFunc("POST /api/v1/billing/resume", func(w http.ResponseWriter, r *http.Request) {
		userID, err := extractVerifiedUserID(r)
		if err != nil {
			writeBillingError(w, http.StatusUnauthorized, "unauthorized")
			return
		}
		rec, err := loadUserBilling(r.Context(), repo, userID)
		if err != nil {
			writeBillingError(w, http.StatusInternalServerError, "failed to load billing profile")
			return
		}
		if rec.StripeSubscriptionID == "" {
			writeBillingError(w, http.StatusBadRequest, "no Stripe subscription found to resume")
			return
		}
		sub, err := stripeUpdateCancelAtPeriodEnd(r.Context(), rec.StripeSubscriptionID, false)
		if err != nil {
			log.Printf("Stripe resume failed for user %s: %v", userID, err)
			writeBillingError(w, http.StatusBadGateway, "could not resume Stripe subscription")
			return
		}
		updated, err := applyStripeSubscription(r.Context(), repo, userID, sub)
		if err != nil {
			writeBillingError(w, http.StatusInternalServerError, "failed to update billing state")
			return
		}
		writeBillingJSON(w, http.StatusOK, toBillingState(updated))
	})

	// Legacy stub endpoint intentionally disabled so raw card details are never sent to this backend.
	mux.HandleFunc("POST /api/v1/billing/start-trial", func(w http.ResponseWriter, r *http.Request) {
		writeBillingError(w, http.StatusGone, "direct card submission is disabled; use POST /api/v1/billing/checkout-session for Stripe Checkout")
	})

	// POST /api/v1/billing/webhook — authoritative Stripe event listener (verified via HMAC-SHA256 Stripe-Signature).
	mux.HandleFunc("POST /api/v1/billing/webhook", func(w http.ResponseWriter, r *http.Request) {
		const maxWebhookBytes = 1 << 20 // 1 MB
		payload, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxWebhookBytes))
		if err != nil {
			writeBillingError(w, http.StatusBadRequest, "invalid webhook body")
			return
		}

		sigHeader := r.Header.Get("Stripe-Signature")
		if err := verifyStripeWebhookSignature(payload, sigHeader, stripeWebhookSecret(), 5*time.Minute); err != nil {
			log.Printf("Stripe webhook signature rejected: %v", err)
			writeBillingError(w, http.StatusBadRequest, "invalid webhook signature")
			return
		}

		var ev stripeEvent
		if err := json.Unmarshal(payload, &ev); err != nil || ev.ID == "" {
			writeBillingError(w, http.StatusBadRequest, "malformed webhook event")
			return
		}

		if repo != nil {
			isNew, err := repo.MarkStripeEventProcessed(r.Context(), ev.ID, ev.Type)
			if err != nil {
				log.Printf("Stripe webhook idempotency check failed for %s: %v", ev.ID, err)
				writeBillingError(w, http.StatusInternalServerError, "webhook idempotency error")
				return
			}
			if !isNew {
				writeBillingJSON(w, http.StatusOK, map[string]any{"received": true, "duplicate": true})
				return
			}
		}

		if err := handleStripeWebhookEvent(r.Context(), repo, ev); err != nil {
			if repo != nil {
				_ = repo.DeleteStripeEvent(r.Context(), ev.ID)
			}
			log.Printf("Stripe webhook handler error (%s / %s): %v", ev.ID, ev.Type, err)
			writeBillingError(w, http.StatusInternalServerError, "failed to process webhook event")
			return
		}
		writeBillingJSON(w, http.StatusOK, map[string]any{"received": true})
	})
}

func handleStripeWebhookEvent(ctx context.Context, repo *db.Repository, ev stripeEvent) error {
	switch ev.Type {
	case "checkout.session.completed":
		var sess stripeCheckoutSession
		if err := json.Unmarshal(ev.Data.Object, &sess); err != nil {
			return err
		}
		if strings.TrimSpace(sess.Subscription) == "" {
			return nil
		}
		sub, err := stripeGetSubscription(ctx, sess.Subscription)
		if err != nil {
			return err
		}
		uid := strings.TrimSpace(sess.ClientReferenceID)
		if uid == "" {
			uid = strings.TrimSpace(sess.Metadata["user_id"])
		}
		_, err = applyStripeSubscription(ctx, repo, uid, sub)
		return err

	case "customer.subscription.created", "customer.subscription.updated", "customer.subscription.deleted":
		var sub stripeSubscription
		if err := json.Unmarshal(ev.Data.Object, &sub); err != nil {
			return err
		}
		// Best-effort fetch to populate expanded card brand/last4 when not included in webhook payload.
		if ev.Type != "customer.subscription.deleted" {
			if b, l4 := sub.cardDetails(); b == "" || l4 == "" {
				if fresh, err := stripeGetSubscription(ctx, sub.ID); err == nil {
					sub = *fresh
				}
			}
		}
		_, err := applyStripeSubscription(ctx, repo, "", &sub)
		return err

	case "invoice.paid", "invoice.payment_failed":
		var inv stripeInvoice
		if err := json.Unmarshal(ev.Data.Object, &inv); err != nil {
			return err
		}
		subID := inv.subscriptionID()
		if subID == "" {
			return nil
		}
		sub, err := stripeGetSubscription(ctx, subID)
		if err != nil {
			return err
		}
		updated, err := applyStripeSubscription(ctx, repo, "", sub)
		if err != nil {
			return err
		}
		if ev.Type == "invoice.paid" && inv.AmountPaid > 0 && updated.BillingCycle == "annual" {
			if cErr := ApplyBreederReferralCredit(ctx, repo, updated.UserID, inv.ID); cErr != nil {
				log.Printf("Warning: failed to apply breeder referral credit for buyer %s (invoice %s): %v", updated.UserID, inv.ID, cErr)
			}
		}
		return nil

	default:
		return nil
	}
}
