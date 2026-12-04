package main

import (
"context"
"encoding/json"
"fmt"
"net/http"
"strings"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

type dogGoalItem struct {
ID            string `json:"id"`
DogID         string `json:"dog_id"`
Sport         string `json:"sport"`
TargetCode    string `json:"target_code"`
TargetName    string `json:"target_name"`
RequiredCount int    `json:"required_count"`
Status        string `json:"status"`
}

func maxActiveGoalsPerDogForTier(tier string) int {
switch strings.ToLower(strings.TrimSpace(tier)) {
case "silver":
return 3
case "gold", "beta", "lifetime_gold":
return 9999
case "basic", "trial", "free":
return 1
default:
return 1
}
}

func registerDogGoalsRoutes(mux *http.ServeMux, repo *db.Repository) {
wrapAuth := func(h http.HandlerFunc) http.HandlerFunc {
return func(w http.ResponseWriter, r *http.Request) {
if _, err := extractUserIDFromAuth(r, repo); err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
h(w, r)
}
}

// GET /api/v1/dogs/{id}/goals
mux.HandleFunc("GET /api/v1/dogs/{id}/goals", func(w http.ResponseWriter, r *http.Request) {
dogID := strings.TrimSpace(r.PathValue("id"))
if dogID == "" {
http.Error(w, "missing dog id", http.StatusBadRequest)
return
}

var goals []dogGoalItem
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
defer cancel()

rows, err := repo.Pool().Query(ctx, `
SELECT id::text, dog_id::text, sport, target_code, target_name, required_count, status
FROM dog_goals
WHERE dog_id = $1::uuid
ORDER BY created_at ASC
`, dogID)
if err == nil {
defer rows.Close()
for rows.Next() {
var g dogGoalItem
if err := rows.Scan(&g.ID, &g.DogID, &g.Sport, &g.TargetCode, &g.TargetName, &g.RequiredCount, &g.Status); err == nil {
goals = append(goals, g)
}
}
}
}

if goals == nil {
goals = []dogGoalItem{}
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{"goals": goals})
})

// POST /api/v1/dogs/{id}/goals (enforces 1 Basic / 3 Silver / Unlimited Gold & Beta)
mux.HandleFunc("POST /api/v1/dogs/{id}/goals", wrapAuth(func(w http.ResponseWriter, r *http.Request) {
dogID := strings.TrimSpace(r.PathValue("id"))
var req struct {
Sport         string `json:"sport"`
TargetCode    string `json:"target_code"`
TargetName    string `json:"target_name"`
RequiredCount int    `json:"required_count"`
SetPrimary    bool   `json:"set_primary"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid payload", http.StatusBadRequest)
return
}

req.TargetCode = strings.ToUpper(strings.TrimSpace(req.TargetCode))
req.Sport = strings.ToLower(strings.TrimSpace(req.Sport))
if req.RequiredCount <= 0 {
if req.Sport == "conformation" {
req.RequiredCount = 15
} else {
req.RequiredCount = 3
}
}

var created dogGoalItem
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
defer cancel()

// Check user tier & current active goals on this dog
userTier := "basic"
if uid, uidErr := extractUserIDFromAuth(r, repo); uidErr == nil && uid != "" {
_ = repo.Pool().QueryRow(ctx, `SELECT COALESCE(tier, 'basic') FROM users WHERE id = $1::uuid`, uid).Scan(&userTier)
} else {
_ = repo.Pool().QueryRow(ctx, `
SELECT COALESCE(u.tier, 'basic')
FROM dog_access da
JOIN users u ON u.id = da.user_id
WHERE da.dog_id = $1::uuid AND da.role = 'owner'
LIMIT 1
`, dogID).Scan(&userTier)
}

maxGoals := maxActiveGoalsPerDogForTier(userTier)

var alreadyExists bool
_ = repo.Pool().QueryRow(ctx, `
SELECT EXISTS(
SELECT 1 FROM dog_goals WHERE dog_id = $1::uuid AND UPPER(target_code) = $2
)
`, dogID, req.TargetCode).Scan(&alreadyExists)

if !alreadyExists {
var activeCount int
_ = repo.Pool().QueryRow(ctx, `
SELECT COUNT(*) FROM dog_goals WHERE dog_id = $1::uuid AND status = 'active'
`, dogID).Scan(&activeCount)

if activeCount >= maxGoals {
http.Error(
w,
fmt.Sprintf(
"Active goal limit reached: %s plan allows %d active goal(s) per dog. Upgrade to Silver (up to 3 goals/dog) or Gold (Unlimited goals/dog)!",
strings.ToUpper(userTier),
maxGoals,
),
http.StatusPaymentRequired,
)
return
}
}

err := repo.Pool().QueryRow(ctx, `
INSERT INTO dog_goals (dog_id, sport, target_code, target_name, required_count, status)
VALUES ($1::uuid, $2, $3, $4, $5, 'active')
ON CONFLICT (dog_id, target_code) DO UPDATE SET
sport = EXCLUDED.sport,
target_name = EXCLUDED.target_name,
required_count = EXCLUDED.required_count,
status = 'active'
RETURNING id::text, dog_id::text, sport, target_code, target_name, required_count, status
`, dogID, req.Sport, req.TargetCode, req.TargetName, req.RequiredCount).Scan(
&created.ID, &created.DogID, &created.Sport, &created.TargetCode, &created.TargetName, &created.RequiredCount, &created.Status,
)
if err != nil {
http.Error(w, "failed to save goal: "+err.Error(), http.StatusInternalServerError)
return
}

if req.SetPrimary {
_, _ = repo.Pool().Exec(ctx, `
UPDATE dogs
SET active_sport = $1, target_code = $2, target_name = $3, updated_at = NOW()
WHERE id = $4::uuid
`, req.Sport, req.TargetCode, req.TargetName, dogID)
}
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(created)
}))

// DELETE /api/v1/dogs/{id}/goals/{goalId}
mux.HandleFunc("DELETE /api/v1/dogs/{id}/goals/{goalId}", wrapAuth(func(w http.ResponseWriter, r *http.Request) {
dogID := strings.TrimSpace(r.PathValue("id"))
goalID := strings.TrimSpace(r.PathValue("goalId"))
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
defer cancel()
_, _ = repo.Pool().Exec(ctx, `DELETE FROM dog_goals WHERE id = $1::uuid AND dog_id = $2::uuid`, goalID, dogID)
}
w.WriteHeader(http.StatusNoContent)
}))
}