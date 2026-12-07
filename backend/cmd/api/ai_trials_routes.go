package main

import (
"context"
"encoding/json"
"fmt"
"net/http"
"net/url"
"strings"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

type aiTrialDogInput struct {
CallName     string   `json:"call_name"`
Breed        string   `json:"breed"`
ActiveSport  string   `json:"active_sport"`
TargetCode   string   `json:"target_code"`
Earned       int      `json:"earned"`
Required     int      `json:"required"`
MajorsEarned int      `json:"majors_earned"`
SeenJudges   []string `json:"seen_judges"`
}

type aiDiscoverRequest struct {
OriginLocation string            `json:"origin_location"`
UserLat        float64           `json:"user_lat"`
UserLng        float64           `json:"user_lng"`
State          string            `json:"state"`
MaxMiles       int               `json:"max_miles"`
Scope          string            `json:"scope"` // "needed" or "all"
Sport          string            `json:"sport"`
Dogs           []aiTrialDogInput `json:"dogs"`
}

type verifiedTrialCard struct {
ID                string   `json:"id"`
Title             string   `json:"title"`
HostClub          string   `json:"host_club"`
CityState         string   `json:"city_state"`
DateRange         string   `json:"date_range"`
ClosesIn          string   `json:"closes_in"`
DistanceMiles     int      `json:"distance_miles"`
SportsOffered     []string `json:"sports_offered"`
Judges            []string `json:"judges"`
NeededForDogs     []string `json:"needed_for_dogs"`
AIMatchReason     string   `json:"ai_match_reason"`
RegistrationSite  string   `json:"registration_site"`
RegistrationURL   string   `json:"registration_url"`
IsMajorCluster    bool     `json:"is_major_cluster"`
IsFeaturedSponsor bool     `json:"is_featured_sponsor"`
DataSource        string   `json:"data_source"` // "verified_db" or "live_portal_link"
}

func registerAITrialsRoutes(mux *http.ServeMux, repo *db.Repository) {
mux.HandleFunc("POST /api/v1/trials/ai-discover", func(w http.ResponseWriter, r *http.Request) {
var req aiDiscoverRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request payload", http.StatusBadRequest)
return
}

stateFilter := strings.ToUpper(strings.TrimSpace(req.State))
if stateFilter == "ALL" {
stateFilter = ""
}


var results []verifiedTrialCard

// 1. Query real, verified events from PostgreSQL via repo
if repo != nil {
ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
defer cancel()

if dbEvents, err := repo.ListUpcomingEvents(ctx, stateFilter); err == nil {
for _, ev := range dbEvents {
if req.Sport != "" && !containsFold(ev.SportsOffered, req.Sport) {
continue
}
neededDogs := matchDogsForSports(req.Dogs, ev.SportsOffered)
if req.Scope == "needed" && len(req.Dogs) > 0 && len(neededDogs) == 0 {
continue
}

dateDisp := ev.StartDate
if ev.EndDate != "" && ev.EndDate != ev.StartDate {
dateDisp = ev.StartDate + " – " + ev.EndDate
}

siteLabel := detectRegSite(ev.RegistrationURL)
reason := "Verified club trial imported from official schedule feed."
if len(neededDogs) > 0 {
reason = fmt.Sprintf("Matches active %s goal for %s.", strings.Join(ev.SportsOffered, "/"), strings.Join(neededDogs, ", "))
}

results = append(results, verifiedTrialCard{
ID:                ev.ID,
Title:             ev.Title,
HostClub:          ev.HostClub,
CityState:         fmt.Sprintf("%s, %s", ev.City, ev.State),
DateRange:         dateDisp,
ClosesIn:          "Closes " + ev.ClosesAt,
SportsOffered:     ev.SportsOffered,
Judges:            ev.Judges,
NeededForDogs:     neededDogs,
AIMatchReason:     reason,
RegistrationSite:  siteLabel,
RegistrationURL:   ev.RegistrationURL,
IsMajorCluster:    containsFold(ev.SportsOffered, "conformation"),
IsFeaturedSponsor: ev.IsFeaturedSponsor,
DataSource:        "verified_db",
})
}
}
}

// 2. Append live, deep-linked AKC, InfoDog (MB-F), BaRay Events & PerfDog portals
locationLabel := strings.TrimSpace(req.OriginLocation)
if locationLabel == "" {
if stateFilter != "" {
locationLabel = stateFilter
} else {
locationLabel = "United States"
}
}

showDogCentralURL := "https://showdogcentral.com/events"
if stateFilter != "" {
showDogCentralURL = "https://showdogcentral.com/events?state=" + url.QueryEscape(stateFilter)
}

akcSearchURL := "https://webapps.akc.org/event-search/"

infoDogURL := "https://www.infodog.com/show/state_shows.htm"
if stateFilter != "" {
infoDogURL = "https://www.infodog.com/show/state_shows.htm?state=" + url.QueryEscape(stateFilter)
}

baRayURL := "https://barayevents.com/entered-shows"

perfDogURL := "https://app.perfdog.com/events"
if stateFilter != "" {
perfDogURL = "https://app.perfdog.com/events?q=" + url.QueryEscape(stateFilter)
}

allPortals := []verifiedTrialCard{
{
ID:               "live-showdogcentral-portal",
Title:            fmt.Sprintf("Live ShowDogCentral Event Search (%s)", locationLabel),
HostClub:         "ShowDogCentral AKC Events & Judges",
CityState:        locationLabel,
DateRange:        "Live Upcoming Dates",
ClosesIn:         "Real-Time Dates, Judges & PLs",
SportsOffered:    []string{"conformation", "agility", "rally", "obedience", "scent_work", "fast_cat"},
NeededForDogs:    matchDogsForSports(req.Dogs, []string{"conformation", "agility", "rally", "obedience", "scent_work", "fast_cat"}),
AIMatchReason:    "Search upcoming AKC conformation and performance events, judge assignments, and premium lists on ShowDogCentral.",
RegistrationSite: "ShowDogCentral.com",
RegistrationURL:  showDogCentralURL,
IsMajorCluster:   true,
DataSource:       "live_portal_link",
},
{
ID:               "live-akc-portal",
Title:            fmt.Sprintf("Live AKC Event Search (%s)", locationLabel),
HostClub:         "American Kennel Club Official Calendar",
CityState:        locationLabel,
DateRange:        "Live Upcoming Dates",
ClosesIn:         "Real-Time Closing Dates",
SportsOffered:    []string{"conformation", "agility", "rally", "obedience", "scent_work", "fast_cat"},
NeededForDogs:    matchDogsForSports(req.Dogs, []string{"conformation", "agility", "rally", "obedience", "scent_work", "fast_cat"}),
AIMatchReason:    "Official AKC national event calendar across all Conformation and Performance sports.",
RegistrationSite: "AKC.org",
RegistrationURL:  akcSearchURL,
IsMajorCluster:   true,
DataSource:       "live_portal_link",
},
{
ID:               "live-infodog-portal",
Title:            fmt.Sprintf("Live InfoDog / MB-F Show Calendar (%s)", locationLabel),
HostClub:         "MB-F Superintendent & Online Entry",
CityState:        locationLabel,
DateRange:        "Live Show Clusters & Judging Programs",
ClosesIn:         "Real-Time Premiums & Closing Dates",
SportsOffered:    []string{"conformation", "obedience", "rally"},
NeededForDogs:    matchDogsForSports(req.Dogs, []string{"conformation", "obedience", "rally"}),
AIMatchReason:    "Direct state-filtered MB-F / InfoDog superintendent listings, premium lists, and judging programs.",
RegistrationSite: "InfoDog.com",
RegistrationURL:  infoDogURL,
IsMajorCluster:   true,
DataSource:       "live_portal_link",
},
{
ID:               "live-baray-portal",
Title:            fmt.Sprintf("Live BaRay Events Show Calendar (%s)", locationLabel),
HostClub:         "BaRay Event Services Superintendent",
CityState:        locationLabel,
DateRange:        "Live All-Breed & Specialty Shows",
ClosesIn:         "Real-Time Premiums & Online Entry",
SportsOffered:    []string{"conformation", "obedience", "rally"},
NeededForDogs:    matchDogsForSports(req.Dogs, []string{"conformation", "obedience", "rally"}),
AIMatchReason:    "Direct BaRay Events superintendent portal for all-breed clusters, national specialties, and judging schedules.",
RegistrationSite: "BaRayEvents.com",
RegistrationURL:  baRayURL,
IsMajorCluster:   true,
DataSource:       "live_portal_link",
},
{
ID:               "live-perfdog-portal",
Title:            fmt.Sprintf("Live PerfDog Trial & Hunt Test Search (%s)", locationLabel),
HostClub:         "PerfDog Online Entry Portal",
CityState:        locationLabel,
DateRange:        "Live Opening & Closing Dates",
ClosesIn:         "Real-Time Entry Status",
SportsOffered:    []string{"agility", "rally", "obedience", "scent_work", "hunt_test"},
NeededForDogs:    matchDogsForSports(req.Dogs, []string{"agility", "rally", "obedience", "scent_work"}),
AIMatchReason:    "Direct PerfDog search index for Agility, Rally, Obedience, Scent Work, and Hunt Tests.",
RegistrationSite: "PerfDog.com",
RegistrationURL:  perfDogURL,
DataSource:       "live_portal_link",
},
}

for _, portal := range allPortals {
if req.Sport != "" && !containsFold(portal.SportsOffered, req.Sport) {
continue
}
results = append(results, portal)
}

dbCount := 0
for _, item := range results {
if item.DataSource == "verified_db" {
dbCount++
}
}

statusMsg := fmt.Sprintf("Showing %d verified schedule entries + live ShowDogCentral, AKC, InfoDog, BaRay & PerfDog portals for %s", dbCount, locationLabel)

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"ai_powered":     false,
"status_message": statusMsg,
"events":         results,
})
})
}

func containsFold(list []string, target string) bool {
for _, item := range list {
if strings.EqualFold(strings.TrimSpace(item), strings.TrimSpace(target)) {
return true
}
}
return false
}

func matchDogsForSports(dogs []aiTrialDogInput, sports []string) []string {
var matched []string
for _, d := range dogs {
if containsFold(sports, d.ActiveSport) {
matched = append(matched, d.CallName)
}
}
return matched
}

func detectRegSite(rawURL string) string {
u := strings.ToLower(rawURL)
switch {
case strings.Contains(u, "infodog"):
return "InfoDog.com"
case strings.Contains(u, "baray"):
return "BaRayEvents.com"
case strings.Contains(u, "perfdog"):
return "PerfDog.com"
case strings.Contains(u, "eagerdog"):
return "Eager Dog"
case strings.Contains(u, "showdogcentral"):
		return "ShowDogCentral.com"
	case strings.Contains(u, "akc.org"):
return "AKC.org"
default:
return "Official Portal"
}
}