package main

import (
"context"
"encoding/json"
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
CreatedAt        string `json:"created_at"`
}

var (
memHealthMu sync.RWMutex
memHealth   = map[string][]healthRecordDTO{}
)

func registerHealthRecordsRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil && repo.Pool() != nil {
_, _ = repo.Pool().Exec(context.Background(), `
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
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_dog_health_dog_id ON dog_health_records(dog_id);
`)
}

mux.HandleFunc("GET /api/v1/health-records", func(w http.ResponseWriter, r *http.Request) {
dogID := strings.TrimSpace(r.URL.Query().Get("dog_id"))
userID, _ := extractUserIDFromAuth(r, repo)

if repo != nil && repo.Pool() != nil {
var (
rows interface {
Next() bool
Scan(dest ...any) error
Close()
}
qErr error
)
if dogID != "" {
rows, qErr = repo.Pool().Query(r.Context(), `
SELECT id::text, dog_id, record_type, title, result_or_status, cert_number,
       administered_date, next_due_date, notes, source_system, source_reference, created_at::text
FROM dog_health_records
WHERE dog_id = $1
ORDER BY created_at DESC`, dogID)
} else {
rows, qErr = repo.Pool().Query(r.Context(), `
SELECT id::text, dog_id, record_type, title, result_or_status, cert_number,
       administered_date, next_due_date, notes, source_system, source_reference, created_at::text
FROM dog_health_records
WHERE user_id = $1
ORDER BY created_at DESC`, userID)
}
if qErr == nil && rows != nil {
defer rows.Close()
out := []healthRecordDTO{}
for rows.Next() {
var rec healthRecordDTO
if err := rows.Scan(
&rec.ID, &rec.DogID, &rec.RecordType, &rec.Title,
&rec.ResultOrStatus, &rec.CertNumber, &rec.AdministeredDate,
&rec.NextDueDate, &rec.Notes, &rec.SourceSystem, &rec.SourceReference, &rec.CreatedAt,
); err == nil {
out = append(out, rec)
}
}
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(out)
return
}
}

memHealthMu.RLock()
list := append([]healthRecordDTO{}, memHealth[dogID]...)
memHealthMu.RUnlock()
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(list)
})

mux.HandleFunc("POST /api/v1/health-records", func(w http.ResponseWriter, r *http.Request) {
userID, _ := extractUserIDFromAuth(r, repo)
var in healthRecordDTO
if err := json.NewDecoder(r.Body).Decode(&in); err != nil {
http.Error(w, `{"error":"invalid json"}`, http.StatusBadRequest)
return
}
if strings.TrimSpace(in.ID) == "" {
in.ID = uuid.New().String()
}
if strings.TrimSpace(in.RecordType) == "" {
in.RecordType = "ofa_clearance"
}
if strings.TrimSpace(in.Title) == "" {
in.Title = "Health Record"
}
in.CreatedAt = time.Now().UTC().Format(time.RFC3339)

if repo != nil && repo.Pool() != nil {
_, err := repo.Pool().Exec(r.Context(), `
INSERT INTO dog_health_records (
id, user_id, dog_id, record_type, title, result_or_status,
cert_number, administered_date, next_due_date, notes, source_system, source_reference
) VALUES ($1::uuid, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)`,
in.ID, userID, in.DogID, in.RecordType, in.Title, in.ResultOrStatus,
in.CertNumber, in.AdministeredDate, in.NextDueDate, in.Notes, in.SourceSystem, in.SourceReference,
)
if err == nil {
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
_ = json.NewEncoder(w).Encode(in)
return
}
}

memHealthMu.Lock()
memHealth[in.DogID] = append([]healthRecordDTO{in}, memHealth[in.DogID]...)
memHealthMu.Unlock()
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
_ = json.NewEncoder(w).Encode(in)
})

mux.HandleFunc("DELETE /api/v1/health-records/{id}", func(w http.ResponseWriter, r *http.Request) {
recID := strings.TrimSpace(r.PathValue("id"))
if repo != nil && repo.Pool() != nil {
_, _ = repo.Pool().Exec(r.Context(), `DELETE FROM dog_health_records WHERE id::text = $1`, recID)
}
memHealthMu.Lock()
for k, list := range memHealth {
filtered := make([]healthRecordDTO, 0, len(list))
for _, item := range list {
if item.ID != recID {
filtered = append(filtered, item)
}
}
memHealth[k] = filtered
}
memHealthMu.Unlock()
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]string{"status": "deleted"})
})
}