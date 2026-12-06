package main

import (
"context"
"encoding/json"
"fmt"
"net/http"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
"github.com/google/uuid"
)

func monthlyFileImportLimitForTier(tier string) int {
switch strings.ToLower(strings.TrimSpace(tier)) {
case "basic", "trial", "free":
return 25
case "silver":
return 75
case "beta":
return 250
case "gold", "lifetime_gold":
return 9999
default:
return 25
}
}

type fileImportUsage struct {
MonthKey string
Used     int
}

var (
fileImportMu       sync.Mutex
fileImportUsageMap = map[string]fileImportUsage{}
)

func currentMonthKeyUTC() string {
return time.Now().UTC().Format("2006-01")
}

func checkAndConsumeFileImportQuota(ctx context.Context, repo *db.Repository, userID, tier string, count int) (used int, limit int, allowed bool) {
if count <= 0 {
count = 1
}
limit = monthlyFileImportLimitForTier(tier)
monthKey := currentMonthKeyUTC()

if repo != nil && repo.Pool() != nil {
if _, parseErr := uuid.Parse(userID); parseErr == nil {
_, _ = repo.Pool().Exec(ctx, `
CREATE TABLE IF NOT EXISTS user_monthly_file_imports (
user_id UUID NOT NULL,
month_key TEXT NOT NULL,
imports_used INT NOT NULL DEFAULT 0,
updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
PRIMARY KEY (user_id, month_key)
)
`)

var currentUsed int
_ = repo.Pool().QueryRow(ctx, `
SELECT COALESCE(imports_used, 0)
FROM user_monthly_file_imports
WHERE user_id = $1::uuid AND month_key = $2
`, userID, monthKey).Scan(&currentUsed)

if currentUsed+count > limit {
return currentUsed, limit, false
}

var updatedUsed int
err := repo.Pool().QueryRow(ctx, `
INSERT INTO user_monthly_file_imports (user_id, month_key, imports_used, updated_at)
VALUES ($1::uuid, $2, $3, NOW())
ON CONFLICT (user_id, month_key) DO UPDATE
SET imports_used = user_monthly_file_imports.imports_used + EXCLUDED.imports_used,
    updated_at = NOW()
RETURNING imports_used
`, userID, monthKey, count).Scan(&updatedUsed)
if err == nil {
return updatedUsed, limit, true
}
}
}

fileImportMu.Lock()
defer fileImportMu.Unlock()

key := userID + ":" + monthKey
entry := fileImportUsageMap[key]
if entry.MonthKey != monthKey {
entry = fileImportUsage{MonthKey: monthKey, Used: 0}
}
if entry.Used+count > limit {
fileImportUsageMap[key] = entry
return entry.Used, limit, false
}
entry.Used += count
fileImportUsageMap[key] = entry
return entry.Used, limit, true
}

func resolveUserTierForRequest(ctx context.Context, repo *db.Repository, userID, fallbackTier string) string {
tier := strings.TrimSpace(fallbackTier)
if repo != nil && userID != "" {
if uid, err := uuid.Parse(userID); err == nil {
if u, uErr := repo.GetUserByID(ctx, uid); uErr == nil && strings.TrimSpace(u.Tier) != "" {
tier = strings.TrimSpace(u.Tier)
}
}
}
if tier == "" {
tier = "basic"
}
return strings.ToLower(tier)
}

func registerFileImportQuotaRoutes(mux *http.ServeMux, repo *db.Repository) {
mux.HandleFunc("GET /api/v1/imports/quota", func(w http.ResponseWriter, r *http.Request) {
userID, _ := extractUserIDFromAuth(r, repo)
if strings.TrimSpace(userID) == "" {
userID = strings.TrimSpace(r.URL.Query().Get("user_key"))
}
if userID == "" {
userID = "anonymous"
}
tier := resolveUserTierForRequest(r.Context(), repo, userID, r.URL.Query().Get("tier"))
limit := monthlyFileImportLimitForTier(tier)
monthKey := currentMonthKeyUTC()

used := 0
if repo != nil && repo.Pool() != nil {
if _, err := uuid.Parse(userID); err == nil {
_ = repo.Pool().QueryRow(r.Context(), `
SELECT COALESCE(imports_used, 0)
FROM user_monthly_file_imports
WHERE user_id = $1::uuid AND month_key = $2
`, userID, monthKey).Scan(&used)
}
} else {
fileImportMu.Lock()
if entry, ok := fileImportUsageMap[userID+":"+monthKey]; ok && entry.MonthKey == monthKey {
used = entry.Used
}
fileImportMu.Unlock()
}

remaining := limit - used
if remaining < 0 {
remaining = 0
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"tier":       tier,
"month_key":  monthKey,
"used":       used,
"limit":      limit,
"unlimited":  limit >= 9999,
"remaining":  remaining,
})
})

mux.HandleFunc("POST /api/v1/imports/consume", func(w http.ResponseWriter, r *http.Request) {
userID, _ := extractUserIDFromAuth(r, repo)
var req struct {
UserKey string `json:"user_key"`
Tier    string `json:"tier"`
Count   int    `json:"count"`
}
_ = json.NewDecoder(r.Body).Decode(&req)
if strings.TrimSpace(userID) == "" {
userID = strings.TrimSpace(req.UserKey)
}
if userID == "" {
userID = "anonymous"
}
if req.Count <= 0 {
req.Count = 1
}

tier := resolveUserTierForRequest(r.Context(), repo, userID, req.Tier)
used, limit, allowed := checkAndConsumeFileImportQuota(r.Context(), repo, userID, tier, req.Count)
if !allowed {
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusPaymentRequired)
_ = json.NewEncoder(w).Encode(map[string]any{
"error": fmt.Sprintf("monthly file import limit reached: %s plan allows up to %d file import(s)/month", strings.ToUpper(tier), limit),
"tier":  tier,
"used":  used,
"limit": limit,
})
return
}

remaining := limit - used
if remaining < 0 {
remaining = 0
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"tier":      tier,
"month_key": currentMonthKeyUTC(),
"used":      used,
"limit":     limit,
"unlimited": limit >= 9999,
"remaining": remaining,
})
})
}