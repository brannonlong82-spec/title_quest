package main

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

func annualPlanPriceCents(tier string) int64 {
	switch strings.ToLower(strings.TrimSpace(tier)) {
	case "gold":
		return 7999 // $79.99/yr
	case "silver":
		return 4999 // $49.99/yr
	case "basic":
		return 999 // $9.99/yr
	default:
		return 0
	}
}

func generateClaimCode() string {
	b := make([]byte, 6)
	_, _ = rand.Read(b)
	return "K9-" + strings.ToUpper(hex.EncodeToString(b))
}

func registerPuppyGiftRoutes(mux *http.ServeMux, repo *db.Repository) {
	// POST /api/v1/gifts/send — Breeder generates a 6-month free Basic gift link
	mux.HandleFunc("POST /api/v1/gifts/send", func(w http.ResponseWriter, r *http.Request) {
		breederID, err := extractVerifiedUserID(r)
		if err != nil {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		if repo == nil || repo.Pool() == nil {
			http.Error(w, "database unavailable", http.StatusServiceUnavailable)
			return
		}
		var req struct {
			LitterID   string `json:"litter_id"`
			DogID      string `json:"dog_id"`
			BuyerEmail string `json:"buyer_email"`
			BuyerName  string `json:"buyer_name"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			http.Error(w, "invalid body", http.StatusBadRequest)
			return
		}
		if strings.TrimSpace(req.DogID) == "" || strings.TrimSpace(req.BuyerEmail) == "" {
			http.Error(w, "dog_id and buyer_email are required", http.StatusBadRequest)
			return
		}

		code := generateClaimCode()
		var litterPtr *string
		if strings.TrimSpace(req.LitterID) != "" {
			l := strings.TrimSpace(req.LitterID)
			litterPtr = &l
		}

		var inviteID string
		err = repo.Pool().QueryRow(r.Context(), `
			INSERT INTO puppy_gift_invites (claim_code, breeder_user_id, litter_id, dog_id, buyer_email, buyer_name)
			VALUES ($1, $2::uuid, $3::uuid, $4::uuid, $5, $6)
			RETURNING id::text
		`, code, breederID, litterPtr, req.DogID, strings.ToLower(strings.TrimSpace(req.BuyerEmail)), strings.TrimSpace(req.BuyerName)).Scan(&inviteID)
		if err != nil {
			http.Error(w, "failed to create gift invite: "+err.Error(), http.StatusInternalServerError)
			return
		}

		webBase := strings.TrimRight(os.Getenv("APP_WEB_URL"), "/")
		if webBase == "" {
			webBase = "https://brannonlong82-spec.github.io/title_quest"
		}
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusCreated)
		json.NewEncoder(w).Encode(map[string]any{
			"id":         inviteID,
			"claim_code": code,
			"claim_url":  fmt.Sprintf("%s/?claim=%s", webBase, code),
			"status":     "pending",
		})
	})

	// POST /api/v1/gifts/claim — New owner claims puppy + 6-month free Basic tier
	mux.HandleFunc("POST /api/v1/gifts/claim", func(w http.ResponseWriter, r *http.Request) {
		buyerID, err := extractVerifiedUserID(r)
		if err != nil {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		if repo == nil || repo.Pool() == nil {
			http.Error(w, "database unavailable", http.StatusServiceUnavailable)
			return
		}
		var req struct {
			ClaimCode string `json:"claim_code"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || strings.TrimSpace(req.ClaimCode) == "" {
			http.Error(w, "claim_code is required", http.StatusBadRequest)
			return
		}

		ctx := r.Context()
		tx, err := repo.Pool().Begin(ctx)
		if err != nil {
			http.Error(w, "db error", http.StatusInternalServerError)
			return
		}
		defer tx.Rollback(ctx)

		var inviteID, dogID, breederID string
		err = tx.QueryRow(ctx, `
			SELECT id::text, dog_id::text, breeder_user_id::text
			FROM puppy_gift_invites
			WHERE claim_code = $1 AND status = 'pending'
			FOR UPDATE
		`, strings.ToUpper(strings.TrimSpace(req.ClaimCode))).Scan(&inviteID, &dogID, &breederID)
		if err != nil {
			http.Error(w, "invite not found or already claimed", http.StatusNotFound)
			return
		}

		// Grant buyer owner access to the puppy (keeping breeder view-only if present)
		_, _ = tx.Exec(ctx, `
			INSERT INTO dog_access (dog_id, user_id, role, invited_by)
			VALUES ($1::uuid, $2::uuid, 'owner', $3::uuid)
			ON CONFLICT (dog_id, user_id) DO UPDATE SET role = 'owner'
		`, dogID, buyerID, breederID)

		expiresAt := time.Now().UTC().AddDate(0, 6, 0)
		_, err = tx.Exec(ctx, `
			UPDATE puppy_gift_invites
			SET status = 'claimed', claimed_by_user_id = $1::uuid, claimed_at = NOW(), gift_expires_at = $2
			WHERE id = $3::uuid
		`, buyerID, expiresAt, inviteID)
		if err != nil {
			http.Error(w, "failed to claim invite", http.StatusInternalServerError)
			return
		}

		// Grant 6-month complimentary basic tier (do not downgrade existing silver/gold/beta)
		_, _ = tx.Exec(ctx, `
			UPDATE users
			SET tier = CASE WHEN LOWER(tier::text) IN ('silver', 'gold', 'beta', 'lifetime_gold') THEN tier ELSE 'basic'::subscription_tier END,
			    updated_at = NOW()
			WHERE id = $1::uuid
		`, buyerID)

		if err := tx.Commit(ctx); err != nil {
			http.Error(w, "failed to commit claim", http.StatusInternalServerError)
			return
		}

		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(map[string]any{
			"dog_id":          dogID,
			"tier_granted":    "basic",
			"gift_expires_at": expiresAt.Format(time.RFC3339),
			"status":          "claimed",
		})
	})

	// GET /api/v1/gifts/credits — Breeder's earned 5% credits (capped at 100%)
	mux.HandleFunc("GET /api/v1/gifts/credits", func(w http.ResponseWriter, r *http.Request) {
		breederID, err := extractVerifiedUserID(r)
		if err != nil {
			http.Error(w, "unauthorized", http.StatusUnauthorized)
			return
		}
		if repo == nil || repo.Pool() == nil {
			http.Error(w, "database unavailable", http.StatusServiceUnavailable)
			return
		}
		year := time.Now().UTC().Year()
		var totalPct, totalCents int
		_ = repo.Pool().QueryRow(r.Context(), `
			SELECT COALESCE(SUM(discount_percent), 0), COALESCE(SUM(credit_amount_cents), 0)
			FROM breeder_referral_credits
			WHERE breeder_user_id = $1::uuid AND credit_year = $2
		`, breederID, year).Scan(&totalPct, &totalCents)
		if totalPct > 100 {
			totalPct = 100
		}

		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(map[string]any{
			"year":                year,
			"discount_percent":    totalPct,
			"cap_percent":         100,
			"credit_amount_cents": totalCents,
		})
	})
}

// ApplyBreederReferralCredit is called from your Stripe invoice.paid webhook
// ONLY when the buyer's paid subscription invoice is an annual plan.
func ApplyBreederReferralCredit(ctx context.Context, repo *db.Repository, buyerUserID string, stripeInvoiceID string) error {
	if repo == nil || repo.Pool() == nil {
		return nil
	}
	var inviteID, breederID string
	err := repo.Pool().QueryRow(ctx, `
		SELECT id::text, breeder_user_id::text
		FROM puppy_gift_invites
		WHERE claimed_by_user_id = $1::uuid
		  AND status = 'claimed'
		  AND breeder_credit_applied = FALSE
		LIMIT 1
	`, buyerUserID).Scan(&inviteID, &breederID)
	if err != nil {
		return nil // Not a referred puppy buyer or already credited
	}

	// Mark invite converted
	err = repo.Pool().QueryRow(ctx, `
		UPDATE puppy_gift_invites
		SET status = 'converted', converted_at = NOW(), breeder_credit_applied = TRUE
		WHERE id = $1::uuid
		RETURNING id::text
	`, inviteID).Scan(&inviteID)
	if err != nil {
		return err
	}

	// Look up breeder's tier and Stripe customer ID
	var breederTier, breederStripeCustID string
	_ = repo.Pool().QueryRow(ctx, `
		SELECT COALESCE(tier::text, 'basic'), COALESCE(stripe_customer_id, '')
		FROM users
		WHERE id = $1::uuid
	`, breederID).Scan(&breederTier, &breederStripeCustID)

	year := time.Now().UTC().Year()
	var usedPct int
	_ = repo.Pool().QueryRow(ctx, `
		SELECT COALESCE(SUM(discount_percent), 0)
		FROM breeder_referral_credits
		WHERE breeder_user_id = $1::uuid AND credit_year = $2
	`, breederID, year).Scan(&usedPct)

	// Cap at 100% of the breeder's annual plan per year
	grantPct := 5
	if usedPct >= 100 {
		grantPct = 0
	} else if usedPct+grantPct > 100 {
		grantPct = 100 - usedPct
	}

	annualCents := annualPlanPriceCents(breederTier)
	creditCents := (annualCents * int64(grantPct)) / 100

	var txnID string
	if creditCents > 0 && breederStripeCustID != "" {
		// Negative amount = credit toward breeder's next Stripe invoice
		id, sErr := stripeCreateCustomerBalanceTransaction(
			ctx,
			breederStripeCustID,
			-creditCents,
			"usd",
			fmt.Sprintf("K9 Atlas %d%% puppy referral credit (invite %s)", grantPct, inviteID),
		)
		if sErr != nil {
			log.Printf("Warning: Stripe balance credit failed for breeder %s (invite %s): %v", breederID, inviteID, sErr)
		} else {
			txnID = id
		}
	}

	_, err = repo.Pool().Exec(ctx, `
		INSERT INTO breeder_referral_credits
			(breeder_user_id, puppy_gift_invite_id, credit_year, discount_percent, credit_amount_cents, stripe_balance_txn_id, applied_to_invoice_id)
		VALUES ($1::uuid, $2::uuid, $3, $4, $5, $6, $7)
	`, breederID, inviteID, year, grantPct, creditCents, txnID, stripeInvoiceID)
	return err
}