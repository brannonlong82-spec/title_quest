package main

import (
"encoding/json"
"net/http"
"sort"
"strconv"
"strings"
"sync"
"time"

"github.com/google/uuid"
)

var (
trialsMu   sync.RWMutex
seedEvents = []TrialEvent{
{
ID:                "evt-101",
Title:             "Midwest Winter Classic 4-Show Cluster",
HostClub:          "Greater St. Louis Kennel Club",
CityState:         "Gray Summit, MO",
State:             "MO",
DistanceMiles:     38,
DateRange:         "Dec 11-14, 2026",
ClosesIn:          "Closes Soon",
RegistrationSite:  "InfoDog / MB-F",
RegistrationURL:   "https://www.infodog.com/show/state_shows.htm",
SportsOffered:     []string{"conformation", "rally", "obedience"},
Judges:            []string{"R. Vance", "H. Sterling", "L. Vance"},
IsMajorCluster:    true,
IsFeaturedSponsor: true,
AIMatchReason:     "4-day major cluster offering Conformation, Rally & Obedience within driving range.",
},
{
ID:                "evt-102",
Title:             "Show-Me Indoor Agility & JWW Trial",
HostClub:          "Mound City Obedience & Agility Club",
CityState:         "St. Charles, MO",
State:             "MO",
DistanceMiles:     22,
DateRange:         "Dec 19-20, 2026",
ClosesIn:          "Closes Dec 12",
RegistrationSite:  "PerfDog Online Entry",
RegistrationURL:   "https://www.perfdog.com",
SportsOffered:     []string{"agility"},
Judges:            []string{"T. Callahan", "K. Reynolds"},
IsMajorCluster:    false,
IsFeaturedSponsor: false,
AIMatchReason:     "Indoor AKC Agility & JWW weekend ideal for MACH/Standard/JWW qualifying legs.",
},
{
ID:                "evt-103",
Title:             "Heartland All-Breed & Specialty Weekend",
HostClub:          "Heartland Kennel Club",
CityState:         "Columbia, MO",
State:             "MO",
DistanceMiles:     112,
DateRange:         "Jan 9-11, 2027",
ClosesIn:          "Entries Open Dec 5",
RegistrationSite:  "AKC Event Search",
RegistrationURL:   "https://webapps.akc.org/event-search/",
SportsOffered:     []string{"conformation", "agility", "rally", "obedience", "fast_cat"},
Judges:            []string{"D. Montgomery", "S. Gallagher"},
IsMajorCluster:    true,
IsFeaturedSponsor: false,
AIMatchReason:     "Multi-sport winter cluster offering Conformation majors, Obedience, Rally & Fast CAT.",
},
{
ID:                "evt-104",
Title:             "Illini Winter Classic & Obedience Trial",
HostClub:          "Corn Belt Kennel Club",
CityState:         "Bloomington, IL",
State:             "IL",
DistanceMiles:     168,
DateRange:         "Jan 23-25, 2027",
ClosesIn:          "Closes Jan 7",
RegistrationSite:  "Foy Trent Dog Shows",
RegistrationURL:   "https://foytrentdogshows.com",
SportsOffered:     []string{"conformation", "obedience", "rally"},
Judges:            []string{"M. Faulkner", "P. Simmons"},
IsMajorCluster:    true,
IsFeaturedSponsor: false,
AIMatchReason:     "Strong Midwest entry counts for 3-5 pt Conformation majors plus Utility/Open Obedience.",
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
}
)

func filterEventsLocal(list []TrialEvent, state, sport string, maxMiles int) []TrialEvent {
st := strings.ToUpper(strings.TrimSpace(state))
sp := strings.ToLower(strings.TrimSpace(sport))
var out []TrialEvent

for _, ev := range list {
if st != "" && st != "ALL" && !strings.EqualFold(ev.State, st) {
continue
}
if maxMiles > 0 && ev.DistanceMiles > 0 && ev.DistanceMiles > maxMiles {
continue
}
if sp != "" {
matchedSport := false
for _, offered := range ev.SportsOffered {
if strings.EqualFold(offered, sp) {
matchedSport = true
break
}
}
if !matchedSport {
continue
}
}
out = append(out, ev)
}
if out == nil {
out = []TrialEvent{}
}
return out
}

func registerTrialRoutes(mux *http.ServeMux) {
mux.HandleFunc("GET /api/v1/trials/discover", func(w http.ResponseWriter, r *http.Request) {
sport := r.URL.Query().Get("sport")
state := r.URL.Query().Get("state")
maxMiles, _ := strconv.Atoi(r.URL.Query().Get("max_miles"))

out := filterEventsLocal(seedEvents, state, sport, maxMiles)
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(out)
})

mux.HandleFunc("GET /api/v1/trials/schedule", func(w http.ResponseWriter, r *http.Request) {
trialsMu.RLock()
runs := append([]ScheduledRunItem(nil), scheduledRuns...)
trialsMu.RUnlock()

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
_ = json.NewEncoder(w).Encode(map[string]any{
"runs":      runs,
"conflicts": conflicts,
})
})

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

trialsMu.Lock()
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
trialsMu.Unlock()

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(item)
})
}