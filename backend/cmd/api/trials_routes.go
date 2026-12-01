package main

import (
"encoding/json"
"net/http"
"sort"
"strings"
"time"

"github.com/google/uuid"
)

type TrialEvent struct {
ID                string   `json:"id"`
Title             string   `json:"title"`
HostClub          string   `json:"host_club"`
CityState         string   `json:"city_state"`
DistanceMiles     int      `json:"distance_miles"`
DateRange         string   `json:"date_range"`
ClosesIn          string   `json:"closes_in"`
RegistrationSite  string   `json:"registration_site"`
RegistrationURL   string   `json:"registration_url"`
SportsOffered     []string `json:"sports_offered"`
Judges            []string `json:"judges"`
IsMajorCluster    bool     `json:"is_major_cluster"`
IsFeaturedSponsor bool     `json:"is_featured_sponsor"`
}

type ScheduledRunItem struct {
ID              string `json:"id"`
EventName       string `json:"event_name"`
DayLabel        string `json:"day_label"`
RingNumber      string `json:"ring_number"`
TimeDisplay     string `json:"time_display"`
MinutesFromMid  int    `json:"minutes_from_mid"` // Used for exact 20-min overlap math
DogID           string `json:"dog_id"`
DogName         string `json:"dog_name"`
Armband         string `json:"armband"`
Sport           string `json:"sport"`
ClassName       string `json:"class_name"`
JudgeName       string `json:"judge_name"`
DogsAhead       int    `json:"dogs_ahead"`
AssignedHandler string `json:"assigned_handler"`
}

var (
seedEvents = []TrialEvent{
{
ID:                "evt-101",
Title:             "Midwest Winter Classic 4-Show Cluster",
HostClub:          "Greater St. Louis Kennel Club",
CityState:         "Gray Summit, MO",
DistanceMiles:     38,
DateRange:         "Dec 11–14, 2026",
ClosesIn:          "Closes Wed 12:00 PM",
RegistrationSite:  "MB-F / Infodog",
RegistrationURL:   "https://www.infodog.com",
SportsOffered:     []string{"conformation", "rally", "obedience"},
Judges:            []string{"R. Vance", "H. Sterling", "L. Vance"},
IsMajorCluster:    true,
IsFeaturedSponsor: true,
},
{
ID:                "evt-102",
Title:             "Show-Me Indoor Agility & JWW Trial",
HostClub:          "Mound City Obedience & Agility Club",
CityState:         "St. Charles, MO",
DistanceMiles:     22,
DateRange:         "Dec 19–20, 2026",
ClosesIn:          "Closes Dec 12",
RegistrationSite:  "PerfDog Online Entry",
RegistrationURL:   "https://www.perfdog.com",
SportsOffered:     []string{"agility"},
Judges:            []string{"T. Callahan", "K. Reynolds"},
IsMajorCluster:    false,
IsFeaturedSponsor: false,
},
{
ID:                "evt-103",
Title:             "Heartland All-Breed & Specialty Weekend",
HostClub:          "Heartland Kennel Club",
CityState:         "Columbia, MO",
DistanceMiles:     112,
DateRange:         "Jan 9–11, 2027",
ClosesIn:          "Entries Open Dec 5",
RegistrationSite:  "AKC Online Entry",
RegistrationURL:   "https://www.akc.org/sports/events",
SportsOffered:     []string{"conformation", "agility", "rally", "obedience"},
Judges:            []string{"D. Montgomery", "S. Gallagher"},
IsMajorCluster:    true,
IsFeaturedSponsor: false,
},
}

scheduledRuns = []ScheduledRunItem{
{
ID:              "run-1",
EventName:       "Midwest Winter Classic",
DayLabel:        "Sat, Dec 12",
RingNumber:      "Ring 1",
TimeDisplay:     "8:30 AM",
MinutesFromMid:  510,
DogID:           "22222222-2222-2222-2222-222222222222",
DogName:         "Bowie",
Armband:         "#24104",
Sport:           "agility",
ClassName:       "Open Standard 20\"",
JudgeName:       "T. Callahan",
DogsAhead:       14,
AssignedHandler: "Me",
},
{
ID:              "run-2",
EventName:       "Midwest Winter Classic",
DayLabel:        "Sat, Dec 12",
RingNumber:      "Ring 4",
TimeDisplay:     "9:45 AM",
MinutesFromMid:  585,
DogID:           "11111111-1111-1111-1111-111111111111",
DogName:         "Pippa",
Armband:         "#118",
Sport:           "conformation",
ClassName:       "Open Bitch (Aussies)",
JudgeName:       "R. Vance",
DogsAhead:       11,
AssignedHandler: "Me",
},
{
ID:              "run-3",
EventName:       "Midwest Winter Classic",
DayLabel:        "Sat, Dec 12",
RingNumber:      "Ring 2",
TimeDisplay:     "10:00 AM",
MinutesFromMid:  600,
DogID:           "33333333-3333-3333-3333-333333333333",
DogName:         "Simba",
Armband:         "#309",
Sport:           "rally",
ClassName:       "Rally Excellent B",
JudgeName:       "H. Sterling",
DogsAhead:       6,
AssignedHandler: "Me",
},
{
ID:              "run-4",
EventName:       "Midwest Winter Classic",
DayLabel:        "Sat, Dec 12",
RingNumber:      "Ring 3",
TimeDisplay:     "1:15 PM",
MinutesFromMid:  795,
DogID:           "44444444-4444-4444-4444-444444444444",
DogName:         "Stormie",
Armband:         "#412",
Sport:           "obedience",
ClassName:       "Open B",
JudgeName:       "R. Miller",
DogsAhead:       4,
AssignedHandler: "Me",
},
}
)

func registerTrialRoutes(mux *http.ServeMux) {
// Discover upcoming trials
mux.HandleFunc("GET /api/v1/trials/discover", func(w http.ResponseWriter, r *http.Request) {
sport := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("sport")))
var out []TrialEvent
for _, ev := range seedEvents {
if sport == "" {
out = append(out, ev)
continue
}
for _, s := range ev.SportsOffered {
if strings.ToLower(s) == sport {
out = append(out, ev)
break
}
}
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(out)
})

// Get Show Day Live schedule + automated 20-minute ring conflict warnings
mux.HandleFunc("GET /api/v1/trials/schedule", func(w http.ResponseWriter, r *http.Request) {
mu.RLock()
runs := append([]ScheduledRunItem(nil), scheduledRuns...)
mu.RUnlock()

sort.Slice(runs, func(i, j int) bool {
return runs[i].MinutesFromMid < runs[j].MinutesFromMid
})

var conflicts []string
for i := 0; i < len(runs); i++ {
for j := i + 1; j < len(runs); j++ {
if runs[i].DayLabel == runs[j].DayLabel &&
runs[i].RingNumber != runs[j].RingNumber &&
runs[i].AssignedHandler == "Me" &&
runs[j].AssignedHandler == "Me" {
diff := runs[j].MinutesFromMid - runs[i].MinutesFromMid
if diff <= 20 {
conflicts = append(conflicts,
runs[i].TimeDisplay+" ("+runs[i].DogName+" in "+runs[i].RingNumber+") overlaps with "+
runs[j].TimeDisplay+" ("+runs[j].DogName+" in "+runs[j].RingNumber+")")
}
}
}
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"runs":      runs,
"conflicts": conflicts,
})
})

// Add a run/entry or update co-handler assignment
mux.HandleFunc("POST /api/v1/trials/schedule", func(w http.ResponseWriter, r *http.Request) {
var item ScheduledRunItem
if err := json.NewDecoder(r.Body).Decode(&item); err != nil {
http.Error(w, "invalid payload", http.StatusBadRequest)
return
}
if item.ID == "" {
item.ID = "run-" + uuid.New().String()[:8]
}
if item.DayLabel == "" {
item.DayLabel = time.Now().Format("Mon, Jan 2")
}
if item.AssignedHandler == "" {
item.AssignedHandler = "Me"
}

mu.Lock()
updated := false
for i := range scheduledRuns {
if scheduledRuns[i].ID == item.ID {
scheduledRuns[i] = item
updated = true
break
}
}
if !updated {
scheduledRuns = append(scheduledRuns, item)
}
mu.Unlock()

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(item)
})
}