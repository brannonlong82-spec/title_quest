package main

import (
"context"
"encoding/json"
"fmt"
"net/http"
"os"
"strings"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
"github.com/google/uuid"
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

func maxGoalsPerDogForTier(tier string) int {
if strings.EqualFold(strings.TrimSpace(os.Getenv("BETA_TIER_ENABLED")), "true") {
return 9999
}
switch strings.ToLower(strings.TrimSpace(tier)) {
case "silver":
return 3
case "gold", "beta", "lifetime_gold":
return 9999
default:
return 1
}
}

func registerDogGoalsRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil && repo.Pool() != nil {
_, _ = repo.Pool().Exec(context.Background(), `
CREATE TABLE IF NOT EXISTS dog_goals (
id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
dog_id UUID NOT NULL REFERENCES dogs(id) ON DELETE CASCADE,
sport TEXT NOT NULL DEFAULT 'conformation',
target_code TEXT NOT NULL DEFAULT 'CH',
target_name TEXT NOT NULL DEFAULT 'Champion',
required_count INT NOT NULL DEFAULT 15,
status TEXT NOT NULL DEFAULT 'active',
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
UNIQUE (dog_id, target_code)
)
`)
}

// GET /api/v1/dogs/{id}/goals
mux.HandleFunc("GET /api/v1/dogs/{id}/goals", func(w http.ResponseWriter, r *http.Request) {
dogID := strings.TrimSpace(r.PathValue("id"))
if dogID == "" {
http.Error(w, "missing dog id", http.StatusBadRequest)
return
}

goals := []dogGoalItem{}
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

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{"goals": goals})
})

// POST /api/v1/dogs/{id}/goals
mux.HandleFunc("POST /api/v1/dogs/{id}/goals", func(w http.ResponseWriter, r *http.Request) {
userID, _ := extractUserIDFromAuth(r, repo)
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
req.TargetName = strings.TrimSpace(req.TargetName)
if req.TargetName == "" {
req.TargetName = req.TargetCode
}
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

// Enforce per-dog goal limit when adding a brand-new target_code
var alreadyExists bool
_ = repo.Pool().QueryRow(ctx, `
SELECT EXISTS(SELECT 1 FROM dog_goals WHERE dog_id = $1::uuid AND target_code = $2)
`, dogID, req.TargetCode).Scan(&alreadyExists)

if !alreadyExists && userID != "" {
userTier := "free"
if uid, parseErr := uuid.Parse(userID); parseErr == nil {
if u, uErr := repo.GetUserByID(ctx, uid); uErr == nil && u.Tier != "" {
userTier = u.Tier
}
}
limit := maxGoalsPerDogForTier(userTier)
var currentCount int
_ = repo.Pool().QueryRow(ctx, `SELECT COUNT(*) FROM dog_goals WHERE dog_id = $1::uuid`, dogID).Scan(&currentCount)
if currentCount >= limit {
http.Error(w, fmt.Sprintf("tier limit reached: %s plan allows up to %d active goal(s) per dog", strings.ToUpper(userTier), limit), http.StatusPaymentRequired)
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
SET active_sport = $1, target_code = $2, target_name = $3, required_count = $4, updated_at = NOW()
WHERE id = $5::uuid
`, req.Sport, req.TargetCode, req.TargetName, req.RequiredCount, dogID)
}
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(created)
})

// DELETE /api/v1/dogs/{id}/goals/{goalId}
mux.HandleFunc("DELETE /api/v1/dogs/{id}/goals/{goalId}", func(w http.ResponseWriter, r *http.Request) {
dogID := strings.TrimSpace(r.PathValue("id"))
goalID := strings.TrimSpace(r.PathValue("goalId"))
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
defer cancel()
_, _ = repo.Pool().Exec(ctx, `DELETE FROM dog_goals WHERE id = $1::uuid AND dog_id = $2::uuid`, goalID, dogID)
}
w.WriteHeader(http.StatusNoContent)
})
}