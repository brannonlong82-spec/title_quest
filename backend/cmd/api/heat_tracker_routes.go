package main

import (
"encoding/json"
"net/http"
"sync"
"time"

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
heatCycles = []HeatCycle{}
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

func registerHeatTrackerRoutes(mux *http.ServeMux) {
mux.HandleFunc("GET /api/v1/heat-cycles", func(w http.ResponseWriter, r *http.Request) {
dogID := r.URL.Query().Get("dog_id")
heatMu.RLock()
defer heatMu.RUnlock()

var out []HeatCycle
for _, c := range heatCycles {
if dogID == "" || c.DogID == dogID {
out = append(out, c)
}
}
if out == nil {
out = []HeatCycle{}
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(out)
})

mux.HandleFunc("POST /api/v1/heat-cycles", func(w http.ResponseWriter, r *http.Request) {
var req HeatCycle
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}
startDt, err := time.Parse("2006-01-02", req.StartDate)
if err != nil {
startDt = time.Now().UTC()
req.StartDate = startDt.Format("2006-01-02")
}

req.ID = uuid.New().String()
req.PrimeWindowStart = startDt.AddDate(0, 0, 9).Format("2006-01-02")
req.PrimeWindowEnd = startDt.AddDate(0, 0, 14).Format("2006-01-02")
req.NextExpectedHeat = startDt.AddDate(0, 0, 180).Format("2006-01-02")
if req.ProgesteroneLogs == nil {
req.ProgesteroneLogs = []ProgesteroneReading{}
}

heatMu.Lock()
heatCycles = append([]HeatCycle{req}, heatCycles...)
heatMu.Unlock()

w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(req)
})

mux.HandleFunc("POST /api/v1/heat-cycles/{id}/progesterone", func(w http.ResponseWriter, r *http.Request) {
cycleID := r.PathValue("id")
var reading ProgesteroneReading
if err := json.NewDecoder(r.Body).Decode(&reading); err != nil {
http.Error(w, "invalid progesterone reading", http.StatusBadRequest)
return
}

testDt, err := time.Parse("2006-01-02", reading.TestDate)
if err != nil {
testDt = time.Now().UTC()
reading.TestDate = testDt.Format("2006-01-02")
}

reading.ID = uuid.New().String()
reading.CycleID = cycleID
reading.StatusLabel = classifyProgesterone(reading.LevelNgMl)

heatMu.Lock()
defer heatMu.Unlock()

for i := range heatCycles {
if heatCycles[i].ID == cycleID {
heatCycles[i].ProgesteroneLogs = append(heatCycles[i].ProgesteroneLogs, reading)
// When progesterone reaches >= 5.0 ng/mL, lock ovulation & refine prime mating + 63-day whelping dates
if reading.LevelNgMl >= 5.0 && heatCycles[i].OvulationDate == "" {
heatCycles[i].OvulationDate = reading.TestDate
heatCycles[i].PrimeWindowStart = testDt.AddDate(0, 0, 1).Format("2006-01-02")
heatCycles[i].PrimeWindowEnd = testDt.AddDate(0, 0, 3).Format("2006-01-02")
heatCycles[i].ProjectedWhelpingDate = testDt.AddDate(0, 0, 63).Format("2006-01-02")
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(heatCycles[i])
return
}
}
http.Error(w, "heat cycle not found", http.StatusNotFound)
})
}