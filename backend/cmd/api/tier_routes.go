package main

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"sync"

	"github.com/brannonlong82-spec/title_quest/backend/internal/db"
	"github.com/google/uuid"
)

var (
	memTierMu sync.RWMutex
	memTiers  = map[string]string{}
)

func handleUpdateSubscriptionTier(repo *db.Repository) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		userID, err := extractVerifiedUserID(r)
		if err != nil {
			writeBillingError(w, http.StatusUnauthorized, "unauthorized: "+err.Error())
			return
		}

		var req struct {
			Tier         string `json:"tier"`
			BillingCycle string `json:"billing_cycle"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeBillingError(w, http.StatusBadRequest, "invalid request body")
			return
		}

		tier := strings.ToLower(strings.TrimSpace(req.Tier))
		if tier == "" {
			tier = "free"
		}

		// Paid tiers must only be granted by verified Stripe webhooks (web) or mobile store receipt validation.
		switch tier {
		case "basic", "silver", "gold":
			writeBillingError(w, http.StatusPaymentRequired, "paid tiers require verified checkout via Stripe (web), Google Play, or Apple App Store")
			return
		case "beta":
			if !isBetaTierEnabled() {
				writeBillingError(w, http.StatusForbidden, "beta tier is currently closed")
				return
			}
		case "free", "trial":
			tier = "free"
		default:
			writeBillingError(w, http.StatusBadRequest, "tier must be free or beta (use checkout for paid tiers)")
			return
		}

		var updatedUser any
		if repo != nil {
			uid, parseErr := uuid.Parse(userID)
			if parseErr == nil {
				if u, err := repo.UpdateUserTier(r.Context(), uid, tier); err == nil {
					updatedUser = u
				} else {
					writeBillingError(w, http.StatusInternalServerError, "failed to update tier: "+err.Error())
					return
				}
			} else if err := repo.SaveUserSubscriptionTier(r.Context(), userID, tier); err != nil {
				writeBillingError(w, http.StatusInternalServerError, "failed to update tier: "+err.Error())
				return
			}
		} else {
			memTierMu.Lock()
			memTiers[userID] = tier
			memTierMu.Unlock()
			mu.Lock()
			for email, u := range memoryUsers {
				if u.ID.String() == userID {
					u.Tier = tier
					memoryUsers[email] = u
					updatedUser = u
					break
				}
			}
			mu.Unlock()
		}

		resp := map[string]any{
			"status":   "updated",
			"tier":     tier,
			"max_dogs": maxDogsForTier(tier),
		}
		if updatedUser != nil {
			resp["user"] = updatedUser
		}
		writeBillingJSON(w, http.StatusOK, resp)
	}
}

func registerTierRoutes(mux *http.ServeMux, repo *db.Repository) {
	if repo != nil {
		repo.EnsureTierEnumValues(context.Background())
	}

	handler := handleUpdateSubscriptionTier(repo)
	mux.HandleFunc("POST /api/v1/users/tier", handler)
	mux.HandleFunc("PUT /api/v1/users/tier", handler)
	mux.HandleFunc("POST /api/v1/auth/tier", handler)
	mux.HandleFunc("PUT /api/v1/auth/tier", handler)
}
