package main

import (
"context"
"encoding/json"
"net/http"
"strings"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

func fetchGoalsByDogMap(ctx context.Context, repo *db.Repository, dogs []db.DogRecord) map[string][]dogGoalItem {
out := make(map[string][]dogGoalItem, len(dogs))
if repo == nil || repo.Pool() == nil {
for _, d := range dogs {
req := d.RequiredCount
if req <= 0 {
if d.ActiveSport == "conformation" {
req = 15
} else {
req = 3
}
}
out[d.ID] = []dogGoalItem{{
ID:            "primary-" + d.ID,
DogID:         d.ID,
Sport:         d.ActiveSport,
TargetCode:    d.TargetCode,
TargetName:    d.TargetName,
RequiredCount: req,
Status:        "active",
}}
}
return out
}

for _, d := range dogs {
req := d.RequiredCount
if req <= 0 {
if d.ActiveSport == "conformation" {
req = 15
} else {
req = 3
}
}
// Ensure primary goal is always present in dog_goals for cross-platform consistency
if strings.TrimSpace(d.TargetCode) != "" {
_, _ = repo.Pool().Exec(ctx, `
INSERT INTO dog_goals (dog_id, sport, target_code, target_name, required_count, status)
VALUES ($1::uuid, $2, $3, $4, $5, 'active')
ON CONFLICT (dog_id, target_code) DO NOTHING
`, d.ID, strings.ToLower(strings.TrimSpace(d.ActiveSport)), strings.ToUpper(strings.TrimSpace(d.TargetCode)), d.TargetName, req)
}

rows, err := repo.Pool().Query(ctx, `
SELECT id::text, dog_id::text, sport, target_code, target_name, required_count, status
FROM dog_goals
WHERE dog_id = $1::uuid
ORDER BY created_at ASC
`, d.ID)
list := []dogGoalItem{}
if err == nil {
for rows.Next() {
var g dogGoalItem
if scanErr := rows.Scan(&g.ID, &g.DogID, &g.Sport, &g.TargetCode, &g.TargetName, &g.RequiredCount, &g.Status); scanErr == nil {
list = append(list, g)
}
}
rows.Close()
}
if len(list) == 0 {
list = append(list, dogGoalItem{
ID:            "primary-" + d.ID,
DogID:         d.ID,
Sport:         d.ActiveSport,
TargetCode:    d.TargetCode,
TargetName:    d.TargetName,
RequiredCount: req,
Status:        "active",
})
}
out[d.ID] = list
}
return out
}

func registerLogUpdateRoutes(mux *http.ServeMux, repo *db.Repository) {
// PUT /api/v1/logs/{id} — edit an existing show log (class, judge, points, major/Q, date, notes)
mux.HandleFunc("PUT /api/v1/logs/{id}", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
logID := strings.TrimSpace(r.PathValue("id"))
if logID == "" {
http.Error(w, "missing log id", http.StatusBadRequest)
return
}

var req struct {
EventName    string  `json:"event_name"`
EventDate    string  `json:"event_date"`
Sport        string  `json:"sport"`
ClassName    string  `json:"class_name"`
Outcome      string  `json:"outcome"`
Score        float64 `json:"score"`
PointsEarned int     `json:"points_earned"`
IsMajor      bool    `json:"is_major"`
JudgeName    string  `json:"judge_name"`
Notes        string  `json:"notes"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 6*time.Second)
defer cancel()

// Verify user owns or has access to the dog associated with this show_log
var allowed bool
_ = repo.Pool().QueryRow(ctx, `
SELECT EXISTS(
SELECT 1
FROM show_logs sl
JOIN dog_access da ON da.dog_id = sl.dog_id
WHERE sl.id = $1::uuid AND da.user_id = $2::uuid
)
`, logID, userID).Scan(&allowed)
if !allowed {
http.Error(w, "not authorized to update this log", http.StatusForbidden)
return
}

if strings.TrimSpace(req.EventDate) == "" {
req.EventDate = time.Now().Format("2006-01-02")
}
if strings.TrimSpace(req.Sport) == "" {
req.Sport = "conformation"
}
if strings.TrimSpace(req.Outcome) == "" {
req.Outcome = "shown"
}

_, execErr := repo.Pool().Exec(ctx, `
UPDATE show_logs
SET event_name = $1,
    event_date = $2::date,
    sport = $3,
    class_name = $4,
    outcome = $5,
    score = $6,
    points_earned = $7,
    is_major = $8,
    judge_name = $9,
    notes = $10,
    updated_at = NOW()
WHERE id = $11::uuid
`,
strings.TrimSpace(req.EventName),
strings.TrimSpace(req.EventDate),
strings.ToLower(strings.TrimSpace(req.Sport)),
strings.TrimSpace(req.ClassName),
strings.ToLower(strings.TrimSpace(req.Outcome)),
req.Score,
req.PointsEarned,
req.IsMajor,
strings.TrimSpace(req.JudgeName),
strings.TrimSpace(req.Notes),
logID,
)
if execErr != nil {
http.Error(w, "failed to update show log: "+execErr.Error(), http.StatusBadRequest)
return
}
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]string{"status": "updated", "id": logID})
})
}