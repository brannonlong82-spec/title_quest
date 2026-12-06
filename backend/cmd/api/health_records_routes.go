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

type healthRecordDTO struct {
ID               string `json:"id"`
DogID            string `json:"dog_id"`
RecordType       string `json:"record_type"`
Title            string `json:"title"`
ResultOrStatus   string `json:"result_or_status"`
CertNumber       string `json:"cert_number"`
AdministeredDate string `json:"administered_date"`
NextDueDate      string `json:"next_due_date"`
Notes            string `json:"notes"`
SourceSystem     string `json:"source_system,omitempty"`
SourceReference  string `json:"source_reference,omitempty"`
ImportedAt       string `json:"imported_at,omitempty"`
CreatedAt        string `json:"created_at"`
}

var (
memHealthMu sync.RWMutex
memHealth   = map[string]map[string][]healthRecordDTO{} // userID -> dogID -> records
)

func writeJSONError(w http.ResponseWriter, status int, msg string) {
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(status)
_ = json.NewEncoder(w).Encode(map[string]string{"error": msg})
}

func normalizeOptionalDate(raw string) (string, any, error) {
trimmed := strings.TrimSpace(raw)
if trimmed == "" {
return "", nil, nil
}
parsed, err := time.Parse("2006-01-02", trimmed)
if err != nil {
return "", nil, fmt.Errorf("expected YYYY-MM-DD date, got %q", trimmed)
}
formatted := parsed.Format("2006-01-02")
return formatted, formatted, nil
}

func registerHealthRecordsRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
_, _ = repo.Pool().Exec(ctx, `
CREATE TABLE IF NOT EXISTS dog_health_records (
id UUID PRIMARY KEY,
user_id TEXT NOT NULL,
dog_id TEXT NOT NULL,
record_type TEXT NOT NULL DEFAULT 'ofa_clearance',
title TEXT NOT NULL,
result_or_status TEXT NOT NULL DEFAULT '',
cert_number TEXT NOT NULL DEFAULT '',
administered_date TEXT NOT NULL DEFAULT '',
next_due_date TEXT NOT NULL DEFAULT '',
notes TEXT NOT NULL DEFAULT '',
source_system TEXT NOT NULL DEFAULT '',
source_reference TEXT NOT NULL DEFAULT '',
imported_at TIMESTAMPTZ,
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE dog_health_records
ADD COLUMN IF NOT EXISTS source_system TEXT NOT NULL DEFAULT '',
ADD COLUMN IF NOT EXISTS source_reference TEXT NOT NULL DEFAULT '',
ADD COLUMN IF NOT EXISTS imported_at TIMESTAMPTZ;
CREATE INDEX IF NOT EXISTS idx_dog_health_dog_id ON dog_health_records(dog_id);
CREATE INDEX IF NOT EXISTS idx_dog_health_user_id ON dog_health_records(user_id);
`)
cancel()
}

mux.HandleFunc("GET /api/v1/health-records", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
writeJSONError(w, http.StatusUnauthorized, "unauthorized: "+err.Error())
return
}
dogID := strings.TrimSpace(r.URL.Query().Get("dog_id"))

if repo != nil && repo.Pool() != nil {
var rows interface {
Next() bool
Scan(dest ...any) error
Close()
Err() error
}
var qErr error
if dogID != "" {
rows, qErr = repo.Pool().Query(r.Context(), `
SELECT id::text, dog_id, record_type, title, result_or_status, cert_number,
       administered_date::text, next_due_date::text, notes,
       COALESCE(source_system, ''), COALESCE(source_reference, ''),
       COALESCE(TO_CHAR(imported_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), ''),
       TO_CHAR(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
FROM dog_health_records
WHERE user_id = $1 AND dog_id = $2
ORDER BY created_at DESC`, userID, dogID)
} else {
rows, qErr = repo.Pool().Query(r.Context(), `
SELECT id::text, dog_id, record_type, title, result_or_status, cert_number,
       administered_date::text, next_due_date::text, notes,
       COALESCE(source_system, ''), COALESCE(source_reference, ''),
       COALESCE(TO_CHAR(imported_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), ''),
       TO_CHAR(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
FROM dog_health_records
WHERE user_id = $1
ORDER BY created_at DESC`, userID)
}
if qErr != nil {
writeJSONError(w, http.StatusInternalServerError, "failed to query health records")
return
}
defer rows.Close()

out := []healthRecordDTO{}
for rows.Next() {
var rec healthRecordDTO
if err := rows.Scan(
&rec.ID, &rec.DogID, &rec.RecordType, &rec.Title,
&rec.ResultOrStatus, &rec.CertNumber, &rec.AdministeredDate,
&rec.NextDueDate, &rec.Notes, &rec.SourceSystem, &rec.SourceReference,
&rec.ImportedAt, &rec.CreatedAt,
); err == nil {
out = append(out, rec)
}
}
if err := rows.Err(); err != nil {
writeJSONError(w, http.StatusInternalServerError, "failed reading health records")
return
}
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(out)
return
}

memHealthMu.RLock()
var list []healthRecordDTO
if userMap, ok := memHealth[userID]; ok {
if dogID != "" {
list = append(list, userMap[dogID]...)
} else {
for _, recs := range userMap {
list = append(list, recs...)
}
}
}
memHealthMu.RUnlock()
if list == nil {
list = []healthRecordDTO{}
}
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(list)
})

mux.HandleFunc("POST /api/v1/health-records", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
writeJSONError(w, http.StatusUnauthorized, "unauthorized: "+err.Error())
return
}

r.Body = http.MaxBytesReader(w, r.Body, 1<<20)
var in healthRecordDTO
if err := json.NewDecoder(r.Body).Decode(&in); err != nil {
writeJSONError(w, http.StatusBadRequest, "invalid json")
return
}

in.DogID = strings.TrimSpace(in.DogID)
if in.DogID == "" {
writeJSONError(w, http.StatusBadRequest, "dog_id is required")
return
}

if strings.TrimSpace(in.ID) == "" {
in.ID = uuid.New().String()
} else if _, parseErr := uuid.Parse(strings.TrimSpace(in.ID)); parseErr != nil {
writeJSONError(w, http.StatusBadRequest, "invalid id format")
return
} else {
in.ID = strings.TrimSpace(in.ID)
}

in.RecordType = strings.TrimSpace(in.RecordType)
if in.RecordType == "" {
in.RecordType = "ofa_clearance"
}
in.Title = strings.TrimSpace(in.Title)
if in.Title == "" {
in.Title = "Health Record"
}
in.SourceSystem = strings.TrimSpace(in.SourceSystem)
in.SourceReference = strings.TrimSpace(in.SourceReference)

normAdm, admArg, admErr := normalizeOptionalDate(in.AdministeredDate)
if admErr != nil {
writeJSONError(w, http.StatusBadRequest, "invalid administered_date: "+admErr.Error())
return
}
in.AdministeredDate = normAdm

normDue, dueArg, dueErr := normalizeOptionalDate(in.NextDueDate)
if dueErr != nil {
writeJSONError(w, http.StatusBadRequest, "invalid next_due_date: "+dueErr.Error())
return
}
in.NextDueDate = normDue

now := time.Now().UTC()
in.CreatedAt = now.Format(time.RFC3339)

var importedAtArg any
if strings.TrimSpace(in.ImportedAt) != "" {
if parsedImp, pErr := time.Parse(time.RFC3339, strings.TrimSpace(in.ImportedAt)); pErr == nil {
u := parsedImp.UTC()
in.ImportedAt = u.Format(time.RFC3339)
importedAtArg = u
} else {
importedAtArg = now
in.ImportedAt = now.Format(time.RFC3339)
}
} else if in.SourceSystem != "" && in.SourceSystem != "manual" {
importedAtArg = now
in.ImportedAt = now.Format(time.RFC3339)
}

if repo != nil && repo.Pool() != nil {
_, err := repo.Pool().Exec(r.Context(), `
INSERT INTO dog_health_records (
id, user_id, dog_id, record_type, title, result_or_status,
cert_number, administered_date, next_due_date, notes,
source_system, source_reference, imported_at
) VALUES ($1::uuid, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13)`,
in.ID, userID, in.DogID, in.RecordType, in.Title, strings.TrimSpace(in.ResultOrStatus),
strings.TrimSpace(in.CertNumber), admArg, dueArg, strings.TrimSpace(in.Notes),
in.SourceSystem, in.SourceReference, importedAtArg,
)
if err != nil {
writeJSONError(w, http.StatusInternalServerError, "failed to save health record: "+err.Error())
return
}
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
_ = json.NewEncoder(w).Encode(in)
return
}

memHealthMu.Lock()
if memHealth[userID] == nil {
memHealth[userID] = map[string][]healthRecordDTO{}
}
memHealth[userID][in.DogID] = append([]healthRecordDTO{in}, memHealth[userID][in.DogID]...)
memHealthMu.Unlock()

w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
_ = json.NewEncoder(w).Encode(in)
})

mux.HandleFunc("DELETE /api/v1/health-records/{id}", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
writeJSONError(w, http.StatusUnauthorized, "unauthorized: "+err.Error())
return
}
recID := strings.TrimSpace(r.PathValue("id"))
if _, parseErr := uuid.Parse(recID); parseErr != nil {
writeJSONError(w, http.StatusBadRequest, "invalid health record id")
return
}

if repo != nil && repo.Pool() != nil {
res, err := repo.Pool().Exec(r.Context(), `
DELETE FROM dog_health_records
WHERE id = $1::uuid AND user_id = $2`, recID, userID)
if err != nil {
writeJSONError(w, http.StatusInternalServerError, "failed to delete health record")
return
}
if res.RowsAffected() == 0 {
writeJSONError(w, http.StatusNotFound, "health record not found")
return
}
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]string{"status": "deleted"})
return
}

memHealthMu.Lock()
deleted := false
if userMap, ok := memHealth[userID]; ok {
for dogKey, list := range userMap {
filtered := make([]healthRecordDTO, 0, len(list))
for _, item := range list {
if item.ID == recID {
deleted = true
continue
}
filtered = append(filtered, item)
}
userMap[dogKey] = filtered
}
}
memHealthMu.Unlock()

if !deleted {
writeJSONError(w, http.StatusNotFound, "health record not found")
return
}
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]string{"status": "deleted"})
})
}