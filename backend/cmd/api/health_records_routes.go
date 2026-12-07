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
memHealth   = map[string]map[string][]healthRecordDTO{}
)

func writeJSONError(w http.ResponseWriter, status int, msg string) {
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(status)
_ = json.NewEncoder(w).Encode(map[string]string{"error": msg})
}

// parseFlexibleDate accepts YYYY-MM-DD, MM/DD/YYYY, M/D/YY, Jan 2 2006, etc.
// Returns (normalizedString, nullableDateArgForDateCol). Never errors on OCR dates.
func parseFlexibleDate(raw string) (string, any) {
trimmed := strings.TrimSpace(raw)
if trimmed == "" {
return "", nil
}
layouts := []string{
"2006-01-02",
time.RFC3339,
"01/02/2006",
"1/2/2006",
"01-02-2006",
"1-2-2006",
"01/02/06",
"1/2/06",
"Jan 2, 2006",
"January 2, 2006",
"2 Jan 2006",
"2006/01/02",
}
for _, layout := range layouts {
if parsed, err := time.Parse(layout, trimmed); err == nil {
iso := parsed.Format("2006-01-02")
return iso, iso
}
}
if len(trimmed) >= 10 {
if parsed, err := time.Parse("2006-01-02", trimmed[:10]); err == nil {
iso := parsed.Format("2006-01-02")
return iso, iso
}
}
return "", nil
}

func registerHealthRecordsRoutes(mux *http.ServeMux, repo *db.Repository) {
var admColType, dueColType string
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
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
// Check whether existing Supabase columns are DATE or TEXT so INSERT never fails!
_ = repo.Pool().QueryRow(ctx, `
SELECT COALESCE((SELECT data_type FROM information_schema.columns
WHERE table_name = 'dog_health_records' AND column_name = 'administered_date' LIMIT 1), 'text'),
       COALESCE((SELECT data_type FROM information_schema.columns
WHERE table_name = 'dog_health_records' AND column_name = 'next_due_date' LIMIT 1), 'text')
`).Scan(&admColType, &dueColType)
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
const baseSelect = `
SELECT id::text,
       COALESCE(dog_id::text, ''),
       COALESCE(record_type, 'ofa_clearance'),
       COALESCE(title, 'Health Record'),
       COALESCE(result_or_status, ''),
       COALESCE(cert_number, ''),
       COALESCE(administered_date::text, ''),
       COALESCE(next_due_date::text, ''),
       COALESCE(notes, ''),
       COALESCE(source_system, ''),
       COALESCE(source_reference, ''),
       COALESCE(TO_CHAR(imported_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), ''),
       COALESCE(TO_CHAR(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), '')
FROM dog_health_records
`
var (
qRows interface {
Next() bool
Scan(dest ...any) error
Close()
Err() error
}
qErr error
)
if dogID != "" {
qRows, qErr = repo.Pool().Query(
r.Context(),
baseSelect+" WHERE user_id::text = $1 AND dog_id::text = $2 ORDER BY created_at DESC",
userID, dogID,
)
} else {
qRows, qErr = repo.Pool().Query(
r.Context(),
baseSelect+" WHERE user_id::text = $1 ORDER BY created_at DESC",
userID,
)
}
if qErr != nil {
log.Printf("[health-records] GET query error: %v", qErr)
writeJSONError(w, http.StatusInternalServerError, "failed to query health records: "+qErr.Error())
return
}
defer qRows.Close()

out := []healthRecordDTO{}
for qRows.Next() {
var rec healthRecordDTO
if scanErr := qRows.Scan(
&rec.ID, &rec.DogID, &rec.RecordType, &rec.Title,
&rec.ResultOrStatus, &rec.CertNumber, &rec.AdministeredDate,
&rec.NextDueDate, &rec.Notes, &rec.SourceSystem, &rec.SourceReference,
&rec.ImportedAt, &rec.CreatedAt,
); scanErr != nil {
log.Printf("[health-records] row scan error: %v", scanErr)
continue
}
                dupIdx := -1
                sig := strings.ToLower(strings.TrimSpace(rec.DogID + "|" + rec.RecordType + "|" + rec.Title + "|" + rec.CertNumber + "|" + rec.ResultOrStatus))
                for idx, existing := range out {
                    exSig := strings.ToLower(strings.TrimSpace(existing.DogID + "|" + existing.RecordType + "|" + existing.Title + "|" + existing.CertNumber + "|" + existing.ResultOrStatus))
                    if exSig == sig {
                        dupIdx = idx
                        break
                    }
                }
                if dupIdx >= 0 {
                    if out[dupIdx].AdministeredDate == "" && rec.AdministeredDate != "" {
                        out[dupIdx].AdministeredDate = rec.AdministeredDate
                    }
                    if out[dupIdx].NextDueDate == "" && rec.NextDueDate != "" {
                        out[dupIdx].NextDueDate = rec.NextDueDate
                    }
                    if out[dupIdx].Notes == "" && rec.Notes != "" {
                        out[dupIdx].Notes = rec.Notes
                    }
                    if out[dupIdx].SourceReference == "" && rec.SourceReference != "" {
                        out[dupIdx].SourceReference = rec.SourceReference
                        out[dupIdx].SourceSystem = rec.SourceSystem
                    }
                    if out[dupIdx].ImportedAt == "" && rec.ImportedAt != "" {
                        out[dupIdx].ImportedAt = rec.ImportedAt
                    }
                    continue
                }
                out = append(out, rec)
}
if err := qRows.Err(); err != nil {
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
in.ID = uuid.New().String()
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

normAdm, admDateOrNil := parseFlexibleDate(in.AdministeredDate)
in.AdministeredDate = normAdm

normDue, dueDateOrNil := parseFlexibleDate(in.NextDueDate)
in.NextDueDate = normDue
normalizeHealthRecordWithAgent(&in)
if in.NextDueDate != normDue {
normDue, dueDateOrNil = parseFlexibleDate(in.NextDueDate)
in.NextDueDate = normDue
}

// Match exact column type in Postgres (DATE uses nil when empty; TEXT NOT NULL uses "")
var admArg any = in.AdministeredDate
if strings.Contains(strings.ToLower(admColType), "date") {
admArg = admDateOrNil
}
var dueArg any = in.NextDueDate
if strings.Contains(strings.ToLower(dueColType), "date") {
dueArg = dueDateOrNil
}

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
            _, _ = repo.Pool().Exec(r.Context(), `
                DELETE FROM dog_health_records
                WHERE user_id::text = $1
                  AND dog_id::text = $2
                  AND LOWER(TRIM(record_type)) = LOWER(TRIM($3))
                  AND LOWER(TRIM(title)) = LOWER(TRIM($4))
                  AND LOWER(TRIM(COALESCE(cert_number, ''))) = LOWER(TRIM($5))`,
                userID, in.DogID, in.RecordType, in.Title, strings.TrimSpace(in.CertNumber),
            )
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
log.Printf("[health-records] POST insert error for dog %s: %v", in.DogID, err)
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
WHERE id = $1::uuid AND user_id::text = $2`, recID, userID)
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