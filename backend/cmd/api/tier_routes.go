package main

import (
"context"
"encoding/json"
"net/http"
"os"
"strings"
"sync"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

var (
memTierMu sync.RWMutex
memTiers  = map[string]string{}
)

func isBetaTierEnabled() bool {
val := strings.ToLower(strings.TrimSpace(os.Getenv("BETA_TIER_ENABLED")))
return val != "false" && val != "0" // Enabled by default during beta phase
}

func maxDogsForTier(tier string) int {
switch strings.ToLower(strings.TrimSpace(tier)) {
case "basic":
return 1
case "silver":
return 3
case "gold", "beta", "lifetime_gold":
return 9999
case "trial", "free":
// Trial/free aligns with chosen tier; defaults to Basic (1) if unspecified
return 1
default:
return 1
}
}
}
}

func handleUpdateSubscriptionTier(repo *db.Repository) http.HandlerFunc {
return func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}

var req struct {
Tier         string `json:"tier"`
BillingCycle string `json:"billing_cycle"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

tier := strings.ToLower(strings.TrimSpace(req.Tier))
if tier == "free" || tier == "" {
tier = "trial"
}
if tier == "beta" && !isBetaTierEnabled() {
http.Error(w, "beta testing period has ended", http.StatusForbidden)
return
}
if tier != "beta" && tier != "trial" && tier != "basic" && tier != "silver" && tier != "gold" {
http.Error(w, "tier must be beta, trial, basic, silver, or gold", http.StatusBadRequest)
return
}

if repo != nil {
if err := repo.SaveUserSubscriptionTier(r.Context(), userID, tier); err != nil {
http.Error(w, "failed to update tier: "+err.Error(), http.StatusInternalServerError)
return
}
} else {
memTierMu.Lock()
memTiers[userID] = tier
memTierMu.Unlock()
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"status":   "updated",
"tier":     tier,
"max_dogs": maxDogsForTier(tier),
})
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