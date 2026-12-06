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

type ProgesteroneReading struct {
ID          string  `json:"id"`
CycleID     string  `json:"cycle_id"`
TestDate    string  `json:"test_date"`
LevelNgMl   float64 `json:"level_ng_ml"`
StatusLabel string  `json:"status_label"`
Notes       string  `json:"notes"`
}

type HeatCycle struct {
ID                    string                `json:"id"`
DogID                 string                `json:"dog_id"`
StartDate             string                `json:"start_date"`
EndDate               string                `json:"end_date,omitempty"`
OvulationDate         string                `json:"ovulation_date,omitempty"`
PrimeWindowStart      string                `json:"prime_window_start"`
PrimeWindowEnd        string                `json:"prime_window_end"`
ProjectedWhelpingDate string                `json:"projected_whelping_date,omitempty"`
NextExpectedHeat      string                `json:"next_expected_heat"`
SireName              string                `json:"sire_name"`
BreedingMethod        string                `json:"breeding_method"`
Notes                 string                `json:"notes"`
ProgesteroneLogs      []ProgesteroneReading `json:"progesterone_logs"`
}

var (
heatMu     sync.RWMutex
heatCycles = map[string][]HeatCycle{} // key: userID
)

func classifyProgesterone(ng float64) string {
switch {
case ng < 2.0:
return "Baseline / Pre-LH Surge"
case ng < 5.0:
return "LH Surge / Approaching Ovulation"
case ng < 10.0:
return "Ovulation Occurring (5–8 ng/mL)"
case ng <= 25.0:
return "PRIME MATING / AI WINDOW"
default:
return "Late Estrus / Diestrus Transition"
}
}

func registerHeatTrackerRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
_, _ = repo.Pool().Exec(ctx, `
CREATE TABLE IF NOT EXISTS dog_heat_cycles (
id UUID PRIMARY KEY,
user_id TEXT NOT NULL,
dog_id TEXT NOT NULL,
start_date TEXT NOT NULL,
end_date TEXT NOT NULL DEFAULT '',
ovulation_date TEXT NOT NULL DEFAULT '',
prime_window_start TEXT NOT NULL,
prime_window_end TEXT NOT NULL,
projected_whelping_date TEXT NOT NULL DEFAULT '',
next_expected_heat TEXT NOT NULL,
sire_name TEXT NOT NULL DEFAULT '',
breeding_method TEXT NOT NULL DEFAULT 'natural',
notes TEXT NOT NULL DEFAULT '',
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_heat_cycles_user_dog ON dog_heat_cycles(user_id, dog_id);

CREATE TABLE IF NOT EXISTS dog_progesterone_logs (
id UUID PRIMARY KEY,
cycle_id UUID NOT NULL REFERENCES dog_heat_cycles(id) ON DELETE CASCADE,
user_id TEXT NOT NULL,
test_date TEXT NOT NULL,
level_ng_ml DOUBLE PRECISION NOT NULL,
status_label TEXT NOT NULL,
notes TEXT NOT NULL DEFAULT '',
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_prog_logs_cycle ON dog_progesterone_logs(cycle_id);
`)
cancel()
}

mux.HandleFunc("GET /api/v1/heat-cycles", func(w http.ResponseWriter, r *http.Request) {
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
SELECT id::text, dog_id, start_date, end_date, ovulation_date,
       prime_window_start, prime_window_end, projected_whelping_date,
       next_expected_heat, sire_name, breeding_method, notes
FROM dog_heat_cycles
WHERE user_id = $1 AND dog_id = $2
ORDER BY start_date DESC, created_at DESC`, userID, dogID)
} else {
rows, qErr = repo.Pool().Query(r.Context(), `
SELECT id::text, dog_id, start_date, end_date, ovulation_date,
       prime_window_start, prime_window_end, projected_whelping_date,
       next_expected_heat, sire_name, breeding_method, notes
FROM dog_heat_cycles
WHERE user_id = $1
ORDER BY start_date DESC, created_at DESC`, userID)
}
if qErr != nil {
writeJSONError(w, http.StatusInternalServerError, "failed to query heat cycles")
return
}
defer rows.Close()

out := []HeatCycle{}
cycleIndex := map[string]int{}
for rows.Next() {
var c HeatCycle
c.ProgesteroneLogs = []ProgesteroneReading{}
if err := rows.Scan(
&c.ID, &c.DogID, &c.StartDate, &c.EndDate, &c.OvulationDate,
&c.PrimeWindowStart, &c.PrimeWindowEnd, &c.ProjectedWhelpingDate,
&c.NextExpectedHeat, &c.SireName, &c.BreedingMethod, &c.Notes,
); err == nil {
cycleIndex[c.ID] = len(out)
out = append(out, c)
}
}
if err := rows.Err(); err != nil {
writeJSONError(w, http.StatusInternalServerError, "failed reading heat cycles")
return
}

if len(out) > 0 {
pRows, pErr := repo.Pool().Query(r.Context(), `
SELECT id::text, cycle_id::text, test_date, level_ng_ml, status_label, notes
FROM dog_progesterone_logs
WHERE user_id = $1
ORDER BY test_date ASC, created_at ASC`, userID)
if pErr == nil {
defer pRows.Close()
for pRows.Next() {
var pr ProgesteroneReading
if err := pRows.Scan(&pr.ID, &pr.CycleID, &pr.TestDate, &pr.LevelNgMl, &pr.StatusLabel, &pr.Notes); err == nil {
if idx, ok := cycleIndex[pr.CycleID]; ok {
out[idx].ProgesteroneLogs = append(out[idx].ProgesteroneLogs, pr)
}
}
}
}
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(out)
return
}

heatMu.RLock()
var out []HeatCycle
for _, c := range heatCycles[userID] {
if dogID == "" || c.DogID == dogID {
cp := c
cp.ProgesteroneLogs = append([]ProgesteroneReading{}, c.ProgesteroneLogs...)
out = append(out, cp)
}
}
heatMu.RUnlock()
if out == nil {
out = []HeatCycle{}
}
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(out)
})

mux.HandleFunc("POST /api/v1/heat-cycles", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
writeJSONError(w, http.StatusUnauthorized, "unauthorized: "+err.Error())
return
}

var req HeatCycle
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
writeJSONError(w, http.StatusBadRequest, "invalid request body")
return
}
req.DogID = strings.TrimSpace(req.DogID)
if req.DogID == "" {
writeJSONError(w, http.StatusBadRequest, "dog_id is required")
return
}

startDt, err := time.Parse("2006-01-02", strings.TrimSpace(req.StartDate))
if err != nil {
startDt = time.Now().UTC()
req.StartDate = startDt.Format("2006-01-02")
} else {
req.StartDate = startDt.Format("2006-01-02")
}

req.ID = uuid.New().String()
req.PrimeWindowStart = startDt.AddDate(0, 0, 9).Format("2006-01-02")
req.PrimeWindowEnd = startDt.AddDate(0, 0, 14).Format("2006-01-02")
req.NextExpectedHeat = startDt.AddDate(0, 0, 180).Format("2006-01-02")
if strings.TrimSpace(req.BreedingMethod) == "" {
req.BreedingMethod = "natural"
}
req.SireName = strings.TrimSpace(req.SireName)
req.Notes = strings.TrimSpace(req.Notes)
if req.ProgesteroneLogs == nil {
req.ProgesteroneLogs = []ProgesteroneReading{}
}

if repo != nil && repo.Pool() != nil {
_, err := repo.Pool().Exec(r.Context(), `
INSERT INTO dog_heat_cycles (
id, user_id, dog_id, start_date, end_date, ovulation_date,
prime_window_start, prime_window_end, projected_whelping_date,
next_expected_heat, sire_name, breeding_method, notes
) VALUES ($1::uuid, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13)`,
req.ID, userID, req.DogID, req.StartDate, strings.TrimSpace(req.EndDate),
strings.TrimSpace(req.OvulationDate), req.PrimeWindowStart, req.PrimeWindowEnd,
strings.TrimSpace(req.ProjectedWhelpingDate), req.NextExpectedHeat, req.SireName,
req.BreedingMethod, req.Notes,
)
if err != nil {
writeJSONError(w, http.StatusInternalServerError, "failed to save heat cycle: "+err.Error())
return
}
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
_ = json.NewEncoder(w).Encode(req)
return
}

heatMu.Lock()
heatCycles[userID] = append([]HeatCycle{req}, heatCycles[userID]...)
heatMu.Unlock()

w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
_ = json.NewEncoder(w).Encode(req)
})

mux.HandleFunc("POST /api/v1/heat-cycles/{id}/progesterone", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
writeJSONError(w, http.StatusUnauthorized, "unauthorized: "+err.Error())
return
}
cycleID := strings.TrimSpace(r.PathValue("id"))
if _, parseErr := uuid.Parse(cycleID); parseErr != nil {
writeJSONError(w, http.StatusBadRequest, "invalid heat cycle id")
return
}

var reading ProgesteroneReading
if err := json.NewDecoder(r.Body).Decode(&reading); err != nil {
writeJSONError(w, http.StatusBadRequest, "invalid progesterone reading")
return
}

testDt, err := time.Parse("2006-01-02", strings.TrimSpace(reading.TestDate))
if err != nil {
testDt = time.Now().UTC()
}
reading.TestDate = testDt.Format("2006-01-02")
reading.ID = uuid.New().String()
reading.CycleID = cycleID
reading.StatusLabel = classifyProgesterone(reading.LevelNgMl)
reading.Notes = strings.TrimSpace(reading.Notes)

if repo != nil && repo.Pool() != nil {
var cyc HeatCycle
err := repo.Pool().QueryRow(r.Context(), `
SELECT id::text, dog_id, start_date, end_date, ovulation_date,
       prime_window_start, prime_window_end, projected_whelping_date,
       next_expected_heat, sire_name, breeding_method, notes
FROM dog_heat_cycles
WHERE id = $1::uuid AND user_id = $2`, cycleID, userID).Scan(
&cyc.ID, &cyc.DogID, &cyc.StartDate, &cyc.EndDate, &cyc.OvulationDate,
&cyc.PrimeWindowStart, &cyc.PrimeWindowEnd, &cyc.ProjectedWhelpingDate,
&cyc.NextExpectedHeat, &cyc.SireName, &cyc.BreedingMethod, &cyc.Notes,
)
if err != nil {
writeJSONError(w, http.StatusNotFound, "heat cycle not found")
return
}

if _, insErr := repo.Pool().Exec(r.Context(), `
INSERT INTO dog_progesterone_logs (id, cycle_id, user_id, test_date, level_ng_ml, status_label, notes)
VALUES ($1::uuid, $2::uuid, $3, $4, $5, $6, $7)`,
reading.ID, cycleID, userID, reading.TestDate, reading.LevelNgMl, reading.StatusLabel, reading.Notes,
); insErr != nil {
writeJSONError(w, http.StatusInternalServerError, "failed to save progesterone reading")
return
}

if reading.LevelNgMl >= 5.0 && cyc.OvulationDate == "" {
cyc.OvulationDate = reading.TestDate
cyc.PrimeWindowStart = testDt.AddDate(0, 0, 1).Format("2006-01-02")
cyc.PrimeWindowEnd = testDt.AddDate(0, 0, 3).Format("2006-01-02")
cyc.ProjectedWhelpingDate = testDt.AddDate(0, 0, 63).Format("2006-01-02")
_, _ = repo.Pool().Exec(r.Context(), `
UPDATE dog_heat_cycles
SET ovulation_date = $1, prime_window_start = $2, prime_window_end = $3, projected_whelping_date = $4
WHERE id = $5::uuid AND user_id = $6`,
cyc.OvulationDate, cyc.PrimeWindowStart, cyc.PrimeWindowEnd, cyc.ProjectedWhelpingDate, cycleID, userID,
)
}

cyc.ProgesteroneLogs = []ProgesteroneReading{}
pRows, pErr := repo.Pool().Query(r.Context(), `
SELECT id::text, cycle_id::text, test_date, level_ng_ml, status_label, notes
FROM dog_progesterone_logs
WHERE cycle_id = $1::uuid AND user_id = $2
ORDER BY test_date ASC, created_at ASC`, cycleID, userID)
if pErr == nil {
defer pRows.Close()
for pRows.Next() {
var pr ProgesteroneReading
if err := pRows.Scan(&pr.ID, &pr.CycleID, &pr.TestDate, &pr.LevelNgMl, &pr.StatusLabel, &pr.Notes); err == nil {
cyc.ProgesteroneLogs = append(cyc.ProgesteroneLogs, pr)
}
}
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(cyc)
return
}

heatMu.Lock()
defer heatMu.Unlock()
list := heatCycles[userID]
for i := range list {
if list[i].ID == cycleID {
list[i].ProgesteroneLogs = append(list[i].ProgesteroneLogs, reading)
if reading.LevelNgMl >= 5.0 && list[i].OvulationDate == "" {
list[i].OvulationDate = reading.TestDate
list[i].PrimeWindowStart = testDt.AddDate(0, 0, 1).Format("2006-01-02")
list[i].PrimeWindowEnd = testDt.AddDate(0, 0, 3).Format("2006-01-02")
list[i].ProjectedWhelpingDate = testDt.AddDate(0, 0, 63).Format("2006-01-02")
}
heatCycles[userID] = list
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(list[i])
return
}
}
writeJSONError(w, http.StatusNotFound, "heat cycle not found")
})
}