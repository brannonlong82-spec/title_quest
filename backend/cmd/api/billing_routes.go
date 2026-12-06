package main

import (
"encoding/json"
"net/http"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

type BillingState struct {
UserID            string     `json:"user_id"`
Tier              string     `json:"tier"`
BillingCycle      string     `json:"billing_cycle"`
Status            string     `json:"subscription_status"` // trialing, active, canceled
TrialEndsAt       *time.Time `json:"trial_ends_at,omitempty"`
CurrentPeriodEnd  time.Time  `json:"current_period_end"`
CancelAtPeriodEnd bool       `json:"cancel_at_period_end"`
PaymentLast4      string     `json:"payment_method_last4"`
PaymentBrand      string     `json:"payment_method_brand"`
PriceLabel        string     `json:"price_label"`
}

var (
billingMu    sync.RWMutex
billingStore = map[string]BillingState{}
)

func buildPriceLabel(tier, cycle string) string {
switch strings.ToLower(strings.TrimSpace(tier)) {
case "basic":
return "$9.99 / year"
case "silver":
if cycle == "monthly" {
return "$4.99 / month"
}
return "$49.99 / year"
case "gold", "beta", "lifetime_gold":
if cycle == "monthly" {
return "$8.99 / month"
}
return "$79.99 / year"
default:
return "$9.99 / year"
}
}

func registerBillingRoutes(mux *http.ServeMux, repo *db.Repository) {
mux.HandleFunc("GET /api/v1/billing/status", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}

billingMu.RLock()
state, exists := billingStore[userID]
billingMu.RUnlock()

if !exists {
trialEnd := time.Now().UTC().AddDate(0, 0, 30)
state = BillingState{
UserID:            userID,
Tier:              "basic",
BillingCycle:      "annual",
Status:            "trialing",
TrialEndsAt:       &trialEnd,
CurrentPeriodEnd:  trialEnd,
CancelAtPeriodEnd: false,
PriceLabel:        "$9.99 / year",
}
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(state)
})

// Starts a 30-day free trial with a payment method on file that auto-renews into the chosen plan
mux.HandleFunc("POST /api/v1/billing/start-trial", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}

var req struct {
Tier         string `json:"tier"`          // basic, silver, gold
BillingCycle string `json:"billing_cycle"` // monthly, annual
CardLast4    string `json:"card_last4"`
CardBrand    string `json:"card_brand"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid billing request", http.StatusBadRequest)
return
}

tier := strings.ToLower(strings.TrimSpace(req.Tier))
if tier != "basic" && tier != "silver" && tier != "gold" {
tier = "silver"
}
cycle := strings.ToLower(strings.TrimSpace(req.BillingCycle))
if cycle != "monthly" && cycle != "annual" {
cycle = "annual"
}
if tier == "basic" {
cycle = "annual"
}

last4 := strings.TrimSpace(req.CardLast4)
if len(last4) < 4 {
last4 = "4242"
} else {
last4 = last4[len(last4)-4:]
}
brand := strings.TrimSpace(req.CardBrand)
if brand == "" {
brand = "Visa"
}

now := time.Now().UTC()
trialEnd := now.AddDate(0, 0, 30)

state := BillingState{
UserID:            userID,
Tier:              tier,
BillingCycle:      cycle,
Status:            "trialing",
TrialEndsAt:       &trialEnd,
CurrentPeriodEnd:  trialEnd,
CancelAtPeriodEnd: false,
PaymentLast4:      last4,
PaymentBrand:      brand,
PriceLabel:        buildPriceLabel(tier, cycle),
}

billingMu.Lock()
billingStore[userID] = state
billingMu.Unlock()

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(state)
})

// One-tap cancel anytime: stops auto-renewal immediately while preserving access until period end
mux.HandleFunc("POST /api/v1/billing/cancel", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}

billingMu.Lock()
state, exists := billingStore[userID]
if !exists {
end := time.Now().UTC().AddDate(0, 0, 30)
state = BillingState{
UserID:           userID,
Tier:             "basic",
BillingCycle:     "annual",
CurrentPeriodEnd: end,
PriceLabel:       "$9.99 / year",
}
}
state.Status = "canceled"
state.CancelAtPeriodEnd = true
billingStore[userID] = state
billingMu.Unlock()

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(state)
})

// One-tap resume if user decides to keep auto-renewal enabled
mux.HandleFunc("POST /api/v1/billing/resume", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}

billingMu.Lock()
state, exists := billingStore[userID]
if exists {
state.CancelAtPeriodEnd = false
if state.TrialEndsAt != nil && time.Now().UTC().Before(*state.TrialEndsAt) {
state.Status = "trialing"
} else {
state.Status = "active"
}
billingStore[userID] = state
}
billingMu.Unlock()

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(state)
})
}