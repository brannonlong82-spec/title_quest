package main

import (
"context"
"encoding/json"
"log"
"net/http"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
"github.com/google/uuid"
)

type KennelTeamMember struct {
ID        string    `json:"id"`
UserID    string    `json:"user_id"`
Name      string    `json:"name"`
Email     string    `json:"email"`
Role      string    `json:"role"`
DogID     string    `json:"dog_id"`
DogName   string    `json:"dog_name"`
Status    string    `json:"status"`
CreatedAt time.Time `json:"created_at"`
}

type KennelExpense struct {
ID           string    `json:"id"`
UserID       string    `json:"user_id"`
DogID        string    `json:"dog_id"`
DogName      string    `json:"dog_name"`
Category     string    `json:"category"`
Description  string    `json:"description"`
Amount       float64   `json:"amount"`
SplitPercent float64   `json:"split_percent"`
ExpenseDate  string    `json:"expense_date"`
CreatedAt    time.Time `json:"created_at"`
}

var (
memKennelOpsMu sync.RWMutex
memTeamByUser  = map[string][]KennelTeamMember{}
memExpByUser   = map[string][]KennelExpense{}
)

func registerKennelOpsRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil && repo.Pool() != nil {
_, err := repo.Pool().Exec(context.Background(), `
CREATE TABLE IF NOT EXISTS kennel_team_members (
id UUID PRIMARY KEY,
user_id UUID NOT NULL,
name TEXT NOT NULL,
email TEXT NOT NULL DEFAULT '',
role TEXT NOT NULL DEFAULT 'Co-Owner (Full Edit)',
dog_id TEXT NOT NULL DEFAULT '',
dog_name TEXT NOT NULL DEFAULT 'All Roster Dogs',
status TEXT NOT NULL DEFAULT 'active',
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_kennel_team_user ON kennel_team_members(user_id);

CREATE TABLE IF NOT EXISTS kennel_expenses (
id UUID PRIMARY KEY,
user_id UUID NOT NULL,
dog_id TEXT NOT NULL DEFAULT '',
dog_name TEXT NOT NULL DEFAULT 'General Kennel',
category TEXT NOT NULL DEFAULT 'Entry Fees',
description TEXT NOT NULL DEFAULT '',
amount NUMERIC(10,2) NOT NULL DEFAULT 0,
split_percent NUMERIC(5,2) NOT NULL DEFAULT 100,
expense_date TEXT NOT NULL DEFAULT '',
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_kennel_expenses_user ON kennel_expenses(user_id);
`)
if err != nil {
log.Printf("Warning: kennel_ops schema init failed: %v", err)
}
}

mux.HandleFunc("PUT /api/v1/kennel/profile", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
var req struct {
FullName    string `json:"full_name"`
KennelName  string `json:"kennel_name"`
AKCDivision string `json:"akc_division"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid profile payload", http.StatusBadRequest)
return
}
fullName := strings.TrimSpace(req.FullName)
kennelName := strings.TrimSpace(req.KennelName)
division := strings.TrimSpace(req.AKCDivision)

if repo != nil && repo.Pool() != nil {
_, err := repo.Pool().Exec(r.Context(), `
UPDATE users
SET full_name = COALESCE(NULLIF($2, ''), full_name),
    kennel_name = $3,
    akc_division = $4
WHERE id = $1::uuid
`, userID, fullName, kennelName, division)
if err != nil {
http.Error(w, "failed to update profile: "+err.Error(), http.StatusInternalServerError)
return
}
if uid, pErr := uuid.Parse(userID); pErr == nil {
if updated, uErr := repo.GetUserByID(r.Context(), uid); uErr == nil {
updated.Tier = normalizeBetaTier(updated.Tier)
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{"user": updated})
return
}
}
}

mu.Lock()
for k, u := range memoryUsers {
if u.ID.String() == userID {
if fullName != "" {
u.FullName = fullName
}
u.KennelName = kennelName
u.AKCDivision = division
u.Tier = normalizeBetaTier(u.Tier)
memoryUsers[k] = u
mu.Unlock()
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{"user": u})
return
}
}
mu.Unlock()

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"user": map[string]any{
"id":           userID,
"full_name":    fullName,
"kennel_name":  kennelName,
"akc_division": division,
},
})
})

mux.HandleFunc("GET /api/v1/kennel/team", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
out := []KennelTeamMember{}
if repo != nil && repo.Pool() != nil {
rows, qErr := repo.Pool().Query(r.Context(), `
SELECT id::text, user_id::text, name, email, role, dog_id, dog_name, status, created_at
FROM kennel_team_members
WHERE user_id = $1::uuid
ORDER BY created_at DESC
`, userID)
if qErr == nil {
defer rows.Close()
for rows.Next() {
var m KennelTeamMember
if sErr := rows.Scan(&m.ID, &m.UserID, &m.Name, &m.Email, &m.Role, &m.DogID, &m.DogName, &m.Status, &m.CreatedAt); sErr == nil {
out = append(out, m)
}
}
}
} else {
memKennelOpsMu.RLock()
out = append(out, memTeamByUser[userID]...)
memKennelOpsMu.RUnlock()
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(out)
})

mux.HandleFunc("POST /api/v1/kennel/team", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
var req KennelTeamMember
if err := json.NewDecoder(r.Body).Decode(&req); err != nil || strings.TrimSpace(req.Name) == "" {
http.Error(w, "member name is required", http.StatusBadRequest)
return
}
req.ID = uuid.New().String()
req.UserID = userID
req.Name = strings.TrimSpace(req.Name)
req.Email = strings.TrimSpace(req.Email)
if strings.TrimSpace(req.Role) == "" {
req.Role = "Co-Owner (Full Edit)"
}
if strings.TrimSpace(req.DogName) == "" {
req.DogName = "All Roster Dogs"
}
req.Status = "active"
req.CreatedAt = time.Now().UTC()

if repo != nil && repo.Pool() != nil {
_, dbErr := repo.Pool().Exec(r.Context(), `
INSERT INTO kennel_team_members (id, user_id, name, email, role, dog_id, dog_name, status, created_at)
VALUES ($1::uuid, $2::uuid, $3, $4, $5, $6, $7, $8, $9)
`, req.ID, userID, req.Name, req.Email, req.Role, req.DogID, req.DogName, req.Status, req.CreatedAt)
if dbErr != nil {
http.Error(w, "failed to save member: "+dbErr.Error(), http.StatusInternalServerError)
return
}
} else {
memKennelOpsMu.Lock()
memTeamByUser[userID] = append([]KennelTeamMember{req}, memTeamByUser[userID]...)
memKennelOpsMu.Unlock()
}

w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(req)
})

mux.HandleFunc("DELETE /api/v1/kennel/team/{id}", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
memberID := r.PathValue("id")
if repo != nil && repo.Pool() != nil {
_, _ = repo.Pool().Exec(r.Context(), `
DELETE FROM kennel_team_members WHERE id = $1::uuid AND user_id = $2::uuid
`, memberID, userID)
} else {
memKennelOpsMu.Lock()
list := memTeamByUser[userID]
filtered := make([]KennelTeamMember, 0, len(list))
for _, item := range list {
if item.ID != memberID {
filtered = append(filtered, item)
}
}
memTeamByUser[userID] = filtered
memKennelOpsMu.Unlock()
}
w.Header().Set("Content-Type", "application/json")
w.Write([]byte(`{"deleted":true}`))
})

mux.HandleFunc("GET /api/v1/kennel/expenses", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
out := []KennelExpense{}
if repo != nil && repo.Pool() != nil {
rows, qErr := repo.Pool().Query(r.Context(), `
SELECT id::text, user_id::text, dog_id, dog_name, category, description, amount::float8, split_percent::float8, expense_date, created_at
FROM kennel_expenses
WHERE user_id = $1::uuid
ORDER BY expense_date DESC, created_at DESC
`, userID)
if qErr == nil {
defer rows.Close()
for rows.Next() {
var e KennelExpense
if sErr := rows.Scan(&e.ID, &e.UserID, &e.DogID, &e.DogName, &e.Category, &e.Description, &e.Amount, &e.SplitPercent, &e.ExpenseDate, &e.CreatedAt); sErr == nil {
out = append(out, e)
}
}
}
} else {
memKennelOpsMu.RLock()
out = append(out, memExpByUser[userID]...)
memKennelOpsMu.RUnlock()
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(out)
})

mux.HandleFunc("POST /api/v1/kennel/expenses", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
var req KennelExpense
if err := json.NewDecoder(r.Body).Decode(&req); err != nil || !(req.Amount > 0) {
http.Error(w, "valid positive amount is required", http.StatusBadRequest)
return
}
req.ID = uuid.New().String()
req.UserID = userID
if strings.TrimSpace(req.Category) == "" {
req.Category = "Entry Fees"
}
if strings.TrimSpace(req.DogName) == "" {
req.DogName = "General Kennel"
}
req.Description = strings.TrimSpace(req.Description)
if req.Description == "" {
req.Description = req.Category
}
if req.SplitPercent <= 0 || req.SplitPercent > 100 {
req.SplitPercent = 100
}
if strings.TrimSpace(req.ExpenseDate) == "" {
req.ExpenseDate = time.Now().Format("2006-01-02")
}
req.CreatedAt = time.Now().UTC()

if repo != nil && repo.Pool() != nil {
_, dbErr := repo.Pool().Exec(r.Context(), `
INSERT INTO kennel_expenses (id, user_id, dog_id, dog_name, category, description, amount, split_percent, expense_date, created_at)
VALUES ($1::uuid, $2::uuid, $3, $4, $5, $6, $7, $8, $9, $10)
`, req.ID, userID, req.DogID, req.DogName, req.Category, req.Description, req.Amount, req.SplitPercent, req.ExpenseDate, req.CreatedAt)
if dbErr != nil {
http.Error(w, "failed to save expense: "+dbErr.Error(), http.StatusInternalServerError)
return
}
} else {
memKennelOpsMu.Lock()
memExpByUser[userID] = append([]KennelExpense{req}, memExpByUser[userID]...)
memKennelOpsMu.Unlock()
}

w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(req)
})

mux.HandleFunc("DELETE /api/v1/kennel/expenses/{id}", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
expID := r.PathValue("id")
if repo != nil && repo.Pool() != nil {
_, _ = repo.Pool().Exec(r.Context(), `
DELETE FROM kennel_expenses WHERE id = $1::uuid AND user_id = $2::uuid
`, expID, userID)
} else {
memKennelOpsMu.Lock()
list := memExpByUser[userID]
filtered := make([]KennelExpense, 0, len(list))
for _, item := range list {
if item.ID != expID {
filtered = append(filtered, item)
}
}
memExpByUser[userID] = filtered
memKennelOpsMu.Unlock()
}
w.Header().Set("Content-Type", "application/json")
w.Write([]byte(`{"deleted":true}`))
})
}