package main

import (
"bytes"
"context"
"encoding/json"`n`t"log"
"fmt"
"io"
"net/http"
"os"
"sort"
"strconv"
"strings"
"sync"
"time"

"github.com/google/uuid"
)

type TrialEvent struct {
ID                string   `json:"id"`
Title             string   `json:"title"`
HostClub          string   `json:"host_club"`
CityState         string   `json:"city_state"`
State             string   `json:"state"`
DistanceMiles     int      `json:"distance_miles"`
DateRange         string   `json:"date_range"`
ClosesIn          string   `json:"closes_in"`
RegistrationSite  string   `json:"registration_site"`
RegistrationURL   string   `json:"registration_url"`
SportsOffered     []string `json:"sports_offered"`
Judges            []string `json:"judges"`
IsMajorCluster    bool     `json:"is_major_cluster"`
IsFeaturedSponsor bool     `json:"is_featured_sponsor"`
AIMatchReason     string   `json:"ai_match_reason,omitempty"`
NeededForDogs     []string `json:"needed_for_dogs,omitempty"`
}

type DogGoalInput struct {
CallName     string   `json:"call_name"`
Breed        string   `json:"breed"`
ActiveSport  string   `json:"active_sport"`
TargetCode   string   `json:"target_code"`
Earned       int      `json:"earned"`
Required     int      `json:"required"`
MajorsEarned int      `json:"majors_earned"`
SeenJudges   []string `json:"seen_judges"`
}

type AIDiscoverRequest struct {
OriginLocation string         `json:"origin_location"`
	UserLat        float64        `json:"user_lat"`
	UserLng        float64        `json:"user_lng"`
State          string         `json:"state"`
MaxMiles       int            `json:"max_miles"`
Scope          string         `json:"scope"`
Sport          string         `json:"sport"`
Dogs           []DogGoalInput `json:"dogs"`
}

type GroundingSource struct {
Title string `json:"title"`
URL   string `json:"url"`
}

type ScheduledRunItem struct {
ID              string `json:"id"`
EventName       string `json:"event_name"`
DayLabel        string `json:"day_label"`
RingNumber      string `json:"ring_number"`
TimeDisplay     string `json:"time_display"`
MinutesFromMid  int    `json:"minutes_from_mid"`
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
trialsMu   sync.RWMutex
seedEvents = []TrialEvent{
{
ID:                "evt-101",
Title:             "Midwest Winter Classic 4-Show Cluster",
HostClub:          "Greater St. Louis Kennel Club",
CityState:         "Gray Summit, MO",
State:             "MO",
DistanceMiles:     38,
DateRange:         "Dec 11–14, 2026",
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
DateRange:         "Dec 19–20, 2026",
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
DateRange:         "Jan 9–11, 2027",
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
DateRange:         "Jan 23–25, 2027",
ClosesIn:          "Closes Jan 7",
RegistrationSite:  "Foy Trent Dog Shows",
RegistrationURL:   "https://foytrentdogshows.com",
SportsOffered:     []string{"conformation", "obedience", "rally"},
Judges:            []string{"M. Faulkner", "P. Simmons"},
IsMajorCluster:    true,
IsFeaturedSponsor: false,
AIMatchReason:     "Strong Midwest entry counts for 3–5 pt Conformation majors plus Utility/Open Obedience.",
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
}
)

func readEnvValue(key string) string {
if val := strings.TrimSpace(os.Getenv(key)); val != "" {
return val
}
raw, err := os.ReadFile(".env")
if err != nil {
return ""
}
for _, line := range strings.Split(string(raw), "\n") {
trimmed := strings.TrimSpace(line)
if trimmed == "" || strings.HasPrefix(trimmed, "#") {
continue
}
parts := strings.SplitN(trimmed, "=", 2)
if len(parts) == 2 && strings.TrimSpace(parts[0]) == key {
return strings.Trim(strings.TrimSpace(parts[1]), `"'`)
}
}
return ""
}

func resolveGeminiAPIKey() string {
for _, k := range []string{"GEMINI_API_KEY", "GOOGLE_AI_API_KEY", "GOOGLE_API_KEY"} {
if v := readEnvValue(k); v != "" && v != "PASTE_YOUR_GOOGLE_AI_KEY_HERE" {
return v
}
}
return ""
}

func extractJSONArray(raw string) string {
start := strings.Index(raw, "[")
end := strings.LastIndex(raw, "]")
if start >= 0 && end > start {
return raw[start : end+1]
}
return ""
}

func normalizeRegistrationURL(site, rawURL string) string {
u := strings.TrimSpace(rawURL)
if strings.HasPrefix(strings.ToLower(u), "http://") || strings.HasPrefix(strings.ToLower(u), "https://") {
return u
}
lowerSite := strings.ToLower(site)
switch {
case strings.Contains(lowerSite, "infodog") || strings.Contains(lowerSite, "mb-f"):
return "https://www.infodog.com/show/state_shows.htm"
case strings.Contains(lowerSite, "foy"):
return "https://foytrentdogshows.com"
case strings.Contains(lowerSite, "onofrio"):
return "https://www.onofrio.com"
case strings.Contains(lowerSite, "baray"):
return "https://www.barayevents.com"
case strings.Contains(lowerSite, "perfdog"):
return "https://www.perfdog.com"
default:
return "https://webapps.akc.org/event-search/"
}
}

func queryGeminiEvents(ctx context.Context, apiKey string, req AIDiscoverRequest) ([]TrialEvent, []GroundingSource, error) {
model := readEnvValue("GEMINI_MODEL")
if model == "" {
model = "gemini-3.5-flash-lite"
}

today := time.Now().Format("January 2, 2006")
origin := strings.TrimSpace(req.OriginLocation)
if req.UserLat != 0 && req.UserLng != 0 {
origin = fmt.Sprintf("GPS coordinates (%.4f, %.4f)", req.UserLat, req.UserLng)
if req.OriginLocation != "" && !strings.HasPrefix(req.OriginLocation, "Current GPS") {
origin += " near " + strings.TrimSpace(req.OriginLocation)
}
} else if origin == "" {
origin = "United States"
}

locationRule := fmt.Sprintf("Origin location for distance calculation: %s.", origin)
if req.State != "" && !strings.EqualFold(req.State, "ALL") {
locationRule += fmt.Sprintf(" ONLY include events located in the US state '%s'.", strings.ToUpper(req.State))
} else {
locationRule += " Include matching events across US states."
}
if req.MaxMiles > 0 {
locationRule += fmt.Sprintf(" ONLY include events within approximately %d driving miles of %s.", req.MaxMiles, origin)
}

var goalSummary strings.Builder
if strings.EqualFold(req.Scope, "all") || len(req.Dogs) == 0 {
goalSummary.WriteString("User selected ALL EVENTS mode: include upcoming AKC Conformation, Agility, Obedience, Rally, Scent Work, and Fast CAT trials.")
} else {
goalSummary.WriteString("User selected NEEDED FOR MY DOGS mode. Prioritize upcoming events offering the sports, majors, or new judges needed by these dogs:\n")
for _, d := range req.Dogs {
remaining := d.Required - d.Earned
if remaining < 0 {
remaining = 0
}
goalSummary.WriteString(fmt.Sprintf(
"- %s (%s): chasing %s in %s (%d remaining; %d majors so far; already seen judges: %s)\n",
d.CallName, d.Breed, d.TargetCode, d.ActiveSport, remaining, d.MajorsEarned, strings.Join(d.SeenJudges, ", "),
))
}
}
if req.Sport != "" {
goalSummary.WriteString(fmt.Sprintf("\nFilter specifically to events offering sport: %s.", req.Sport))
}

prompt := fmt.Sprintf(`Today is %s. Use Google Search to find 6 to 10 real upcoming AKC dog shows, clusters, and performance trials occurring after %s.
%s
%s

Look up official AKC Event Search listings and superintendents/secretaries (InfoDog/MB-F, Foy Trent, Onofrio, BaRay, PerfDog).
Return ONLY a valid JSON array (no markdown prose outside the JSON array) where each object has this exact schema:
[
  {
    "id": "ai-evt-1",
    "title": "Official Event or Cluster Name",
    "host_club": "Hosting Kennel or Agility Club",
    "city_state": "City, ST",
    "state": "2-letter US state code e.g. MO",
    "distance_miles": 45,
    "date_range": "e.g. Jan 15-17, 2027",
    "closes_in": "Entry closing date or Open status",
    "registration_site": "e.g. InfoDog / MB-F, Foy Trent, Onofrio, PerfDog, or AKC Events",
    "registration_url": "Direct https:// URL to register or view premium list",
    "sports_offered": ["conformation", "agility", "rally", "obedience", "scent_work", "fast_cat"],
    "judges": ["Judge Name 1", "Judge Name 2"],
    "is_major_cluster": true,
    "ai_match_reason": "1 concise sentence explaining why this trial helps the user's dogs finish their titles or matches their search",
    "needed_for_dogs": ["Dog Call Name"]
  }
]`, today, today, locationRule, goalSummary.String())

callGemini := func(withSearchTool bool) ([]byte, error) {
payload := map[string]any{
"contents": []map[string]any{
{
"role":  "user",
"parts": []map[string]string{{"text": prompt}},
},
},
"generationConfig": map[string]any{
"temperature": 0.3,
},
}
if withSearchTool {
payload["tools"] = []map[string]any{
{"google_search": map[string]any{}},
}
}

reqBytes, _ := json.Marshal(payload)
endpoint := fmt.Sprintf("https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s", model, apiKey)
httpReq, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(reqBytes))
if err != nil {
return nil, err
}
httpReq.Header.Set("Content-Type", "application/json")

client := &http.Client{Timeout: 35 * time.Second}
resp, err := client.Do(httpReq)
if err != nil {
return nil, err
}
defer resp.Body.Close()
body, _ := io.ReadAll(resp.Body)
if resp.StatusCode != http.StatusOK {
return nil, fmt.Errorf("gemini status %d: %s", resp.StatusCode, string(body))
}
return body, nil
}

respBytes, err := callGemini(true)
if err != nil {
respBytes, err = callGemini(false)
if err != nil {
return nil, nil, err
}
}

var parsedResp struct {
Candidates []struct {
Content struct {
Parts []struct {
Text string `json:"text"`
} `json:"parts"`
} `json:"content"`
GroundingMetadata struct {
GroundingChunks []struct {
Web struct {
URI   string `json:"uri"`
Title string `json:"title"`
} `json:"web"`
} `json:"groundingChunks"`
} `json:"groundingMetadata"`
} `json:"candidates"`
}

if err := json.Unmarshal(respBytes, &parsedResp); err != nil || len(parsedResp.Candidates) == 0 {
return nil, nil, fmt.Errorf("empty AI response")
}

var combinedText strings.Builder
for _, p := range parsedResp.Candidates[0].Content.Parts {
combinedText.WriteString(p.Text)
}

jsonArrStr := extractJSONArray(combinedText.String())
if jsonArrStr == "" {
return nil, nil, fmt.Errorf("AI did not return a JSON event list")
}

var events []TrialEvent
if err := json.Unmarshal([]byte(jsonArrStr), &events); err != nil {
return nil, nil, fmt.Errorf("decode AI events: %w", err)
}

var sources []GroundingSource
seenURLs := map[string]bool{}
for _, ch := range parsedResp.Candidates[0].GroundingMetadata.GroundingChunks {
if ch.Web.URI != "" && !seenURLs[ch.Web.URI] {
seenURLs[ch.Web.URI] = true
sources = append(sources, GroundingSource{
Title: ch.Web.Title,
URL:   ch.Web.URI,
})
}
}

for i := range events {
if events[i].ID == "" {
events[i].ID = fmt.Sprintf("ai-evt-%d", i+1)
}
events[i].RegistrationURL = normalizeRegistrationURL(events[i].RegistrationSite, events[i].RegistrationURL)
if events[i].State == "" && strings.Contains(events[i].CityState, ",") {
parts := strings.Split(events[i].CityState, ",")
events[i].State = strings.TrimSpace(parts[len(parts)-1])
}
}

return events, sources, nil
}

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
json.NewEncoder(w).Encode(out)
})

mux.HandleFunc("POST /api/v1/trials/ai-discover", func(w http.ResponseWriter, r *http.Request) {
defer func() {
if rec := recover(); rec != nil {
log.Printf("panic recovered in POST /api/v1/trials/ai-discover: %v", rec)
fallback := filterEventsLocal(seedEvents, "", "", 0)
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"ai_powered":        false,
"status_message":    "AI discovery recovered cleanly; showing local schedule results",
"events":            fallback,
"grounding_sources": []GroundingSource{},
})
}
}()
var req AIDiscoverRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

apiKey := resolveGeminiAPIKey()
if apiKey != "" {
ctx, cancel := context.WithTimeout(r.Context(), 38*time.Second)
defer cancel()

aiEvents, sources, err := queryGeminiEvents(ctx, apiKey, req)
if err != nil { log.Printf("ai-discover gemini fallback: %v", err) }`n`t`t\t\tif err == nil && len(aiEvents) > 0 {
filtered := filterEventsLocal(aiEvents, req.State, req.Sport, req.MaxMiles)
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"ai_powered":        true,
"status_message":    fmt.Sprintf("Google AI matched %d upcoming events", len(filtered)),
"events":            filtered,
"grounding_sources": sources,
})
return
}
fallback := filterEventsLocal(seedEvents, req.State, req.Sport, req.MaxMiles)
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"ai_powered":        false,
"status_message":    "AI fallback active (" + err.Error() + ")",
"events":            fallback,
"grounding_sources": []GroundingSource{},
})
return
}

fallback := filterEventsLocal(seedEvents, req.State, req.Sport, req.MaxMiles)
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"ai_powered":        false,
"status_message":    "Set GEMINI_API_KEY in backend/.env to enable live Google AI event search",
"events":            fallback,
"grounding_sources": []GroundingSource{},
})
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
json.NewEncoder(w).Encode(map[string]any{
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
json.NewEncoder(w).Encode(item)
})
}