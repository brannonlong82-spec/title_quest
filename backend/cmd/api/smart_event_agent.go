package main

import (
"bytes"
"context"
"encoding/json"
"fmt"
"html"
"io"
"log"
"net/http"
"net/url"
"os"
"path/filepath"
"regexp"
"sort"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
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
type LearnedSiteSource struct {
ID           string    `json:"id"`
Domain       string    `json:"domain"`
StartURL     string    `json:"start_url"`
Label        string    `json:"label"`
SportsHint   []string  `json:"sports_hint,omitempty"`
StateHint    string    `json:"state_hint,omitempty"`
RegionsHint  []string  `json:"regions_hint,omitempty"`
AddedByUser  bool      `json:"added_by_user"`
EventsFound  int       `json:"events_found"`
UniqueWins   int       `json:"unique_wins"`
DupHits      int       `json:"dup_hits"`
UserPicks    int       `json:"user_picks"`
TrustScore   float64   `json:"trust_score"`
LastStatus   string    `json:"last_status"`
LastSearched time.Time `json:"last_searched,omitempty"`
CreatedAt    time.Time `json:"created_at"`
}

type AgentSearchRequest struct {
OriginLocation   string            `json:"origin_location"`
State            string            `json:"state"`
MaxMiles         int               `json:"max_miles"`
Scope            string            `json:"scope"`
SportsNeeded     []string          `json:"sports_needed"`
Dogs             []aiTrialDogInput `json:"dogs"`
MaxSites         int               `json:"max_sites"`
AutoSyncCalendar bool              `json:"auto_sync_calendar"`
DefaultDayLabel  string            `json:"default_day_label,omitempty"`
}

type AgentEventResult struct {
TrialEvent
MatchedBySites   []string `json:"matched_by_sites"`
AlternateURLs    []string `json:"alternate_urls,omitempty"`
DuplicatesMerged int      `json:"duplicates_merged"`
LinkVerified     bool     `json:"link_verified"`
LinkStatus       string   `json:"link_status,omitempty"`
IsFastFill       bool     `json:"is_fast_fill"`
UrgencyScore     int      `json:"urgency_score"`
AlertReason      string   `json:"alert_reason,omitempty"`
}

type SiteSearchReport struct {
Domain       string   `json:"domain"`
Label        string   `json:"label"`
TrustScore   float64  `json:"trust_score"`
TargetStates []string `json:"target_states,omitempty"`
RawFound     int      `json:"raw_found"`
UniqueAdded  int      `json:"unique_added"`
MergedDups   int      `json:"merged_dups"`
Status       string   `json:"status"`
}

type siteAddPayload struct {
URL         string   `json:"url"`
Label       string   `json:"label"`
StateHint   string   `json:"state_hint"`
RegionsHint []string `json:"regions_hint"`
SportsHint  []string `json:"sports_hint"`
}

type siteFeedbackPayload struct {
Domain      string `json:"domain"`
PickedEvent bool   `json:"picked_event"`
FoundCount  int    `json:"found_count"`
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
type ProactiveEventAlert struct {
EventID      string   `json:"event_id"`
Title        string   `json:"title"`
CityState    string   `json:"city_state"`
DateRange    string   `json:"date_range"`
ClosesIn     string   `json:"closes_in"`
UrgencyScore int      `json:"urgency_score"`
IsFastFill   bool     `json:"is_fast_fill"`
Reason       string   `json:"reason"`
NeededDogs   []string `json:"needed_dogs,omitempty"`
RegisterURL  string   `json:"register_url"`
}

var (
agentMu      sync.RWMutex
agentSources []LearnedSiteSource
agentLoaded  bool
agentRepo    *db.Repository

reStripNoiseBlocks = regexp.MustCompile(`(?is)<(script|style|svg|noscript|nav|footer)[^>]*>.*?</(script|style|svg|noscript|nav|footer)>`)
reStripHTMLTags    = regexp.MustCompile(`(?s)<[^>]+>`)
reMultiSpaces      = regexp.MustCompile(`\s+`)
)

const browserUserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"

var usStateNeighbors = map[string][]string{
"AL": {"GA", "TN", "MS", "FL"},
"AR": {"MO", "OK", "TX", "LA", "MS", "TN"},
"AZ": {"CA", "NV", "UT", "NM"},
"CA": {"OR", "NV", "AZ"},
"CO": {"WY", "NE", "KS", "OK", "NM", "UT"},
"CT": {"NY", "MA", "RI"},
"DC": {"MD", "VA"},
"DE": {"MD", "PA", "NJ"},
"FL": {"GA", "AL"},
"GA": {"FL", "AL", "TN", "NC", "SC"},
"IA": {"MN", "WI", "IL", "MO", "NE", "SD"},
"ID": {"WA", "OR", "NV", "UT", "WY", "MT"},
"IL": {"WI", "IN", "KY", "MO", "IA"},
"IN": {"MI", "OH", "KY", "IL"},
"KS": {"NE", "MO", "OK", "CO"},
"KY": {"IN", "OH", "WV", "VA", "TN", "MO", "IL"},
"LA": {"TX", "AR", "MS"},
"MA": {"NH", "VT", "NY", "CT", "RI"},
"MD": {"PA", "DE", "VA", "DC", "WV"},
"ME": {"NH"},
"MI": {"OH", "IN", "WI"},
"MN": {"WI", "IA", "SD", "ND"},
"MO": {"AR", "KS", "OK", "IL", "IA", "KY", "TN", "NE"},
"MS": {"TN", "AL", "LA", "AR"},
"MT": {"ID", "WY", "SD", "ND"},
"NC": {"VA", "TN", "GA", "SC"},
"ND": {"MN", "SD", "MT"},
"NE": {"SD", "IA", "MO", "KS", "CO", "WY"},
"NH": {"ME", "MA", "VT"},
"NJ": {"NY", "PA", "DE"},
"NM": {"CO", "OK", "TX", "AZ"},
"NV": {"OR", "ID", "UT", "AZ", "CA"},
"NY": {"VT", "MA", "CT", "NJ", "PA"},
"OH": {"MI", "PA", "WV", "KY", "IN"},
"OK": {"KS", "MO", "AR", "TX", "NM", "CO"},
"OR": {"WA", "ID", "NV", "CA"},
"PA": {"NY", "NJ", "DE", "MD", "WV", "OH"},
"RI": {"MA", "CT"},
"SC": {"NC", "GA"},
"SD": {"ND", "MN", "IA", "NE", "WY", "MT"},
"TN": {"KY", "VA", "NC", "GA", "AL", "MS", "AR", "MO"},
"TX": {"OK", "AR", "LA", "NM"},
"UT": {"ID", "WY", "CO", "AZ", "NV"},
"VA": {"MD", "DC", "NC", "TN", "KY", "WV"},
"VT": {"NH", "MA", "NY"},
"WA": {"ID", "OR"},
"WI": {"MN", "IA", "IL", "MI"},
"WV": {"OH", "PA", "MD", "VA", "KY"},
"WY": {"MT", "SD", "NE", "CO", "UT", "ID"},
}

func sourcesStorePath() string {
if p := strings.TrimSpace(os.Getenv("EVENT_AGENT_SOURCES_FILE")); p != "" {
return p
}
return filepath.Join(".", "data", "event_finder_sources.json")
}

func defaultSeedSites() []LearnedSiteSource {
now := time.Now().UTC()
allRegions := []string{"northeast", "mid_atlantic_southeast", "south_central", "midwest", "west"}
allSports := []string{"conformation", "agility", "rally", "obedience", "scent_work", "fast_cat"}
seeds := []struct {
domain  string
url     string
label   string
sports  []string
regions []string
score   float64
}{
{"showdogcentral.com", "https://showdogcentral.com/events", "ShowDogCentral AKC Events", allSports, allRegions, 1.50},
{"webapps.akc.org", "https://webapps.akc.org/event-search/", "AKC Event Search", allSports, allRegions, 1.38},
{"perfdog.com", "https://app.perfdog.com/events", "PerfDog Trials", []string{"agility", "rally", "obedience", "scent_work", "fast_cat"}, allRegions, 1.32},
{"secreterrier.com", "https://secreterrier.com/events", "Secreterrier Scent Work & Trials", []string{"scent_work", "agility", "obedience", "rally"}, allRegions, 1.30},
{"infodog.com", "https://www.infodog.com/show/state_shows.htm", "InfoDog / MB-F", []string{"conformation", "obedience", "rally"}, []string{"midwest", "mid_atlantic_southeast", "northeast"}, 1.26},
{"onofrio.com", "https://www.onofrio.com/execpgm/fndindex", "Jack Onofrio Dog Shows", []string{"conformation", "obedience", "rally"}, []string{"south_central", "midwest"}, 1.26},
{"foytrentdogshows.com", "https://www.foytrentdogshows.com/", "Foy Trent Dog Shows", []string{"conformation", "obedience", "rally"}, []string{"midwest", "south_central"}, 1.22},
{"barayevents.com", "https://barayevents.com/entered-shows", "BaRay Events", []string{"conformation", "obedience", "rally"}, []string{"west", "south_central", "midwest"}, 1.20},
}
out := make([]LearnedSiteSource, 0, len(seeds))
for i, s := range seeds {
out = append(out, LearnedSiteSource{
ID:          fmt.Sprintf("seed-site-%d", i+1),
Domain:      s.domain,
StartURL:    s.url,
Label:       s.label,
SportsHint:  s.sports,
RegionsHint: s.regions,
AddedByUser: false,
TrustScore:  s.score,
LastStatus:  "ready",
CreatedAt:   now,
})
}
return out
}

func hasPostgresPool() bool {
return agentRepo != nil && agentRepo.Pool() != nil
}

func ensureEventAgentSchema(ctx context.Context) error {
if !hasPostgresPool() {
return nil
}
_, err := agentRepo.Pool().Exec(ctx, `
CREATE TABLE IF NOT EXISTS event_agent_sources (
id TEXT PRIMARY KEY,
domain TEXT UNIQUE NOT NULL,
start_url TEXT NOT NULL,
label TEXT NOT NULL,
sports_hint JSONB NOT NULL DEFAULT '[]'::jsonb,
state_hint TEXT NOT NULL DEFAULT '',
regions_hint JSONB NOT NULL DEFAULT '[]'::jsonb,
added_by_user BOOLEAN NOT NULL DEFAULT FALSE,
events_found INT NOT NULL DEFAULT 0,
unique_wins INT NOT NULL DEFAULT 0,
dup_hits INT NOT NULL DEFAULT 0,
user_picks INT NOT NULL DEFAULT 0,
trust_score DOUBLE PRECISION NOT NULL DEFAULT 1.25,
last_status TEXT NOT NULL DEFAULT 'ready',
last_searched TIMESTAMPTZ,
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
ALTER TABLE event_agent_sources
ADD COLUMN IF NOT EXISTS state_hint TEXT NOT NULL DEFAULT '',
ADD COLUMN IF NOT EXISTS regions_hint JSONB NOT NULL DEFAULT '[]'::jsonb,
ADD COLUMN IF NOT EXISTS sports_hint JSONB NOT NULL DEFAULT '[]'::jsonb,
ADD COLUMN IF NOT EXISTS unique_wins INT NOT NULL DEFAULT 0,
ADD COLUMN IF NOT EXISTS dup_hits INT NOT NULL DEFAULT 0,
ADD COLUMN IF NOT EXISTS user_picks INT NOT NULL DEFAULT 0,
ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
CREATE INDEX IF NOT EXISTS idx_event_agent_sources_trust
ON event_agent_sources (trust_score DESC);
`)
return err
}

func loadSourcesFromPostgres(ctx context.Context) ([]LearnedSiteSource, error) {
if !hasPostgresPool() {
return nil, fmt.Errorf("postgres pool unavailable")
}
rows, err := agentRepo.Pool().Query(ctx, `
SELECT
id,
domain,
start_url,
label,
COALESCE(sports_hint, '[]'::jsonb),
COALESCE(state_hint, ''),
COALESCE(regions_hint, '[]'::jsonb),
added_by_user,
events_found,
unique_wins,
dup_hits,
user_picks,
trust_score,
COALESCE(last_status, 'ready'),
last_searched,
created_at
FROM event_agent_sources
ORDER BY trust_score DESC, domain ASC
`)
if err != nil {
return nil, err
}
defer rows.Close()

var list []LearnedSiteSource
for rows.Next() {
var s LearnedSiteSource
var sportsRaw, regionsRaw []byte
var lastSearched *time.Time
if err := rows.Scan(
&s.ID, &s.Domain, &s.StartURL, &s.Label,
&sportsRaw, &s.StateHint, &regionsRaw,
&s.AddedByUser, &s.EventsFound, &s.UniqueWins, &s.DupHits, &s.UserPicks,
&s.TrustScore, &s.LastStatus, &lastSearched, &s.CreatedAt,
); err != nil {
return nil, err
}
_ = json.Unmarshal(sportsRaw, &s.SportsHint)
_ = json.Unmarshal(regionsRaw, &s.RegionsHint)
if lastSearched != nil {
s.LastSearched = lastSearched.UTC()
}
list = append(list, s)
}
return list, rows.Err()
}

func upsertSourceToPostgres(ctx context.Context, s LearnedSiteSource) error {
if !hasPostgresPool() {
return nil
}
sportsList := s.SportsHint
if sportsList == nil {
sportsList = []string{}
}
regionsList := s.RegionsHint
if regionsList == nil {
regionsList = []string{}
}
sportsBytes, _ := json.Marshal(sportsList)
regionsBytes, _ := json.Marshal(regionsList)

var lastSearchedParam any
if !s.LastSearched.IsZero() {
lastSearchedParam = s.LastSearched.UTC()
}
createdAt := s.CreatedAt
if createdAt.IsZero() {
createdAt = time.Now().UTC()
}

_, err := agentRepo.Pool().Exec(ctx, `
INSERT INTO event_agent_sources (
id, domain, start_url, label, sports_hint, state_hint, regions_hint,
added_by_user, events_found, unique_wins, dup_hits, user_picks,
trust_score, last_status, last_searched, created_at, updated_at
) VALUES (
$1, $2, $3, $4, $5::jsonb, $6, $7::jsonb,
$8, $9, $10, $11, $12,
$13, $14, $15, $16, NOW()
)
ON CONFLICT (domain) DO UPDATE SET
start_url = EXCLUDED.start_url,
label = EXCLUDED.label,
sports_hint = EXCLUDED.sports_hint,
state_hint = EXCLUDED.state_hint,
regions_hint = EXCLUDED.regions_hint,
added_by_user = EXCLUDED.added_by_user,
events_found = EXCLUDED.events_found,
unique_wins = EXCLUDED.unique_wins,
dup_hits = EXCLUDED.dup_hits,
user_picks = EXCLUDED.user_picks,
trust_score = EXCLUDED.trust_score,
last_status = EXCLUDED.last_status,
last_searched = EXCLUDED.last_searched,
updated_at = NOW()
`,
s.ID, strings.ToLower(strings.TrimSpace(s.Domain)), s.StartURL, s.Label,
string(sportsBytes), s.StateHint, string(regionsBytes),
s.AddedByUser, s.EventsFound, s.UniqueWins, s.DupHits, s.UserPicks,
s.TrustScore, s.LastStatus, lastSearchedParam, createdAt,
)
return err
}

func deleteSourceFromPostgres(ctx context.Context, domain string) error {
if !hasPostgresPool() {
return nil
}
_, err := agentRepo.Pool().Exec(ctx, `
DELETE FROM event_agent_sources
WHERE LOWER(domain) = LOWER($1)
`, strings.TrimSpace(domain))
return err
}

func syncMissingSeedsLocked() {
existing := make(map[string]bool, len(agentSources))
for _, s := range agentSources {
existing[strings.ToLower(strings.TrimSpace(s.Domain))] = true
}
var added []LearnedSiteSource
for _, seed := range defaultSeedSites() {
if !existing[strings.ToLower(seed.Domain)] {
agentSources = append(agentSources, seed)
added = append(added, seed)
}
}
if len(added) > 0 {
persistLocalJSONLocked()
if hasPostgresPool() {
ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
defer cancel()
for _, s := range added {
_ = upsertSourceToPostgres(ctx, s)
}
}
}
}

func ensureSourcesLoadedLocked() {
if agentLoaded {
return
}
agentLoaded = true

if hasPostgresPool() {
ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
defer cancel()

if err := ensureEventAgentSchema(ctx); err != nil {
log.Printf("Warning: could not ensure event_agent_sources schema: %v", err)
} else if pgList, err := loadSourcesFromPostgres(ctx); err == nil && len(pgList) > 0 {
agentSources = pgList
syncMissingSeedsLocked()
persistLocalJSONLocked()
return
}
}

path := sourcesStorePath()
raw, err := os.ReadFile(path)
if err == nil && len(raw) > 0 {
var list []LearnedSiteSource
if json.Unmarshal(raw, &list) == nil && len(list) > 0 {
agentSources = list
syncMissingSeedsLocked()
persistSourcesLocked()
return
}
}

agentSources = defaultSeedSites()
persistSourcesLocked()
}

func persistLocalJSONLocked() {
path := sourcesStorePath()
_ = os.MkdirAll(filepath.Dir(path), 0o755)
if b, err := json.MarshalIndent(agentSources, "", "  "); err == nil {
_ = os.WriteFile(path, b, 0o600)
}
}

func persistSourcesLocked() {
persistLocalJSONLocked()
if !hasPostgresPool() {
return
}
snapshot := append([]LearnedSiteSource(nil), agentSources...)
ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
defer cancel()
for _, s := range snapshot {
if err := upsertSourceToPostgres(ctx, s); err != nil {
log.Printf("Warning: failed to upsert learned source %s to PostgreSQL: %v", s.Domain, err)
}
}
}

func normalizeDomainFromInput(raw string) (domain string, startURL string, err error) {
trimmed := strings.TrimSpace(raw)
if trimmed == "" {
return "", "", fmt.Errorf("url or domain is required")
}
if !strings.HasPrefix(strings.ToLower(trimmed), "http://") && !strings.HasPrefix(strings.ToLower(trimmed), "https://") {
trimmed = "https://" + trimmed
}
parsed, pErr := url.ParseRequestURI(trimmed)
if pErr != nil || (parsed.Scheme != "http" && parsed.Scheme != "https") || parsed.Host == "" {
return "", "", fmt.Errorf("invalid website URL")
}
host := strings.ToLower(strings.TrimPrefix(parsed.Hostname(), "www."))
if host == "" {
return "", "", fmt.Errorf("missing host")
}
return host, parsed.String(), nil
}

func extractStateFromLocation(origin string) string {
trimmed := strings.TrimSpace(origin)
if trimmed == "" {
return ""
}
if strings.Contains(trimmed, ",") {
parts := strings.Split(trimmed, ",")
last := strings.Fields(strings.TrimSpace(parts[len(parts)-1]))
if len(last) > 0 {
cand := strings.ToUpper(last[0])
if _, ok := usStateNeighbors[cand]; ok {
return cand
}
}
}
tokens := strings.Fields(trimmed)
if len(tokens) >= 2 {
cand := strings.ToUpper(strings.Trim(tokens[len(tokens)-1], ",."))
if _, ok := usStateNeighbors[cand]; ok {
return cand
}
}
return ""
}

// expandTargetStates returns the list of states to search.
// When explicitState is empty/ALL and origin is near state lines (e.g. Springfield, MO -> MO, AR, OK, KS),
// it expands across neighboring states within driving range so cross-border trials like Rogers, AR are never missed.
func expandTargetStates(origin string, explicitState string, maxMiles int) []string {
st := strings.ToUpper(strings.TrimSpace(explicitState))
if st != "" && st != "ALL" {
return []string{st}
}

originSt := extractStateFromLocation(origin)
if originSt == "" {
return nil
}

states := []string{originSt}
if maxMiles > 0 && maxMiles < 35 {
return states
}

origLower := strings.ToLower(origin)
// Prioritize closest cross-border neighbors for common border metros
var priorityNeighbors []string
switch {
case originSt == "MO" && (strings.Contains(origLower, "springfield") || strings.Contains(origLower, "joplin") || strings.Contains(origLower, "branson") || strings.Contains(origLower, "monett") || strings.Contains(origLower, "ozark") || strings.Contains(origLower, "nixa")):
priorityNeighbors = []string{"AR", "OK", "KS"}
case originSt == "MO" && (strings.Contains(origLower, "st. louis") || strings.Contains(origLower, "st louis") || strings.Contains(origLower, "saint louis") || strings.Contains(origLower, "st. charles")):
priorityNeighbors = []string{"IL", "AR", "KY"}
case originSt == "MO" && (strings.Contains(origLower, "kansas city") || strings.Contains(origLower, "independence") || strings.Contains(origLower, "lee's summit")):
priorityNeighbors = []string{"KS", "IA", "NE", "AR"}
case originSt == "AR" && (strings.Contains(origLower, "rogers") || strings.Contains(origLower, "fayetteville") || strings.Contains(origLower, "bentonville") || strings.Contains(origLower, "springdale")):
priorityNeighbors = []string{"MO", "OK", "KS"}
}

for _, n := range priorityNeighbors {
if !containsFold(states, n) {
states = append(states, n)
}
}
for _, n := range usStateNeighbors[originSt] {
if !containsFold(states, n) {
states = append(states, n)
}
if len(states) >= 4 {
break
}
}
if len(states) > 4 {
states = states[:4]
}
return states
}

func regionForState(st string) string {
switch strings.ToUpper(strings.TrimSpace(st)) {
case "CT", "ME", "MA", "NH", "RI", "VT", "NJ", "NY", "PA":
return "northeast"
case "DE", "FL", "GA", "MD", "NC", "SC", "VA", "WV", "DC":
return "mid_atlantic_southeast"
case "AL", "AR", "KY", "LA", "MS", "OK", "TN", "TX":
return "south_central"
case "IL", "IN", "IA", "KS", "MI", "MN", "MO", "NE", "ND", "OH", "SD", "WI":
return "midwest"
case "AZ", "CA", "CO", "ID", "MT", "NV", "NM", "OR", "UT", "WA", "WY", "AK", "HI":
return "west"
default:
return ""
}
}

func geographicProminenceBonus(s LearnedSiteSource, targetStates []string) float64 {
if len(targetStates) == 0 {
return 0
}
best := 0.0
for idx, stUpper := range targetStates {
weight := 1.0
if idx > 0 {
weight = 0.85 // Neighboring cross-border state within radius
}
b := 0.0
if strings.EqualFold(strings.TrimSpace(s.StateHint), stUpper) {
b += 0.85
}
reg := regionForState(stUpper)
if reg != "" && containsFold(s.RegionsHint, reg) {
b += 0.45
}
if strings.Contains(s.Domain, "showdogcentral") {
b += 0.35
}
if reg == "midwest" && (strings.Contains(s.Domain, "infodog") || strings.Contains(s.Domain, "foytrent")) {
b += 0.25
}
if reg == "south_central" && (strings.Contains(s.Domain, "onofrio") || strings.Contains(s.Domain, "secreterrier")) {
b += 0.30
}
if reg == "west" && strings.Contains(s.Domain, "baray") {
b += 0.20
}
weighted := b * weight
if weighted > best {
best = weighted
}
}
return best
}

func rankSitesForQueryWithOriginLocked(sportsNeeded []string, state string, origin string, maxMiles int, maxSites int) ([]LearnedSiteSource, []string) {
ensureSourcesLoadedLocked()
targetStates := expandTargetStates(origin, state, maxMiles)

type scored struct {
site  LearnedSiteSource
score float64
}
ranked := make([]scored, 0, len(agentSources))
for _, s := range agentSources {
sc := s.TrustScore
if s.AddedByUser {
sc += 0.65
}
sc += geographicProminenceBonus(s, targetStates)
for _, sp := range sportsNeeded {
if containsFold(s.SportsHint, sp) {
sc += 0.25
}
}
// Boost scent_work-capable portals so fast-filling Scent Work trials are always checked
if containsFold(s.SportsHint, "scent_work") {
sc += 0.15
}
ranked = append(ranked, scored{site: s, score: sc})
}

sort.Slice(ranked, func(i, j int) bool {
if ranked[i].score != ranked[j].score {
return ranked[i].score > ranked[j].score
}
return ranked[i].site.Domain < ranked[j].site.Domain
})

if maxSites <= 0 {
maxSites = 6
}
if maxSites > len(ranked) {
maxSites = len(ranked)
}
out := make([]LearnedSiteSource, 0, maxSites)
for i := 0; i < maxSites; i++ {
out = append(out, ranked[i].site)
}
return out, targetStates
}

func extractCleanEventText(rawHTML string, maxChars int) string {
cleaned := reStripNoiseBlocks.ReplaceAllString(rawHTML, " ")
cleaned = reStripHTMLTags.ReplaceAllString(cleaned, " ")
cleaned = html.UnescapeString(cleaned)
cleaned = strings.TrimSpace(reMultiSpaces.ReplaceAllString(cleaned, " "))
if maxChars > 0 && len(cleaned) > maxChars {
return cleaned[:maxChars]
}
return cleaned
}

func stateScopedURLForSite(site LearnedSiteSource, st string) string {
st = strings.ToUpper(strings.TrimSpace(st))
dom := strings.ToLower(site.Domain)
switch {
case strings.Contains(dom, "showdogcentral.com") && st != "":
return "https://showdogcentral.com/events?state=" + url.QueryEscape(st)
case strings.Contains(dom, "infodog.com") && st != "":
return "https://www.infodog.com/show/state_shows.htm?state=" + url.QueryEscape(st)
case strings.Contains(dom, "perfdog.com") && st != "":
return "https://app.perfdog.com/events?q=" + url.QueryEscape(st)
default:
return site.StartURL
}
}

func fetchRawPageText(ctx context.Context, targetURL string, maxChars int) string {
client := &http.Client{Timeout: 7 * time.Second}
req, err := http.NewRequestWithContext(ctx, http.MethodGet, targetURL, nil)
if err != nil {
return ""
}
req.Header.Set("User-Agent", browserUserAgent)
req.Header.Set("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
resp, err := client.Do(req)
if err != nil {
return ""
}
defer resp.Body.Close()
if resp.StatusCode < 200 || resp.StatusCode >= 300 {
return ""
}
body, err := io.ReadAll(io.LimitReader(resp.Body, 768*1024))
if err != nil {
return ""
}
return extractCleanEventText(string(body), maxChars)
}

func fetchTargetedSiteSnippets(ctx context.Context, site LearnedSiteSource, targetStates []string) string {
dom := strings.ToLower(site.Domain)
supportsStateURL := strings.Contains(dom, "showdogcentral.com") || strings.Contains(dom, "infodog.com")

if supportsStateURL && len(targetStates) > 0 {
limitStates := targetStates
if len(limitStates) > 3 {
limitStates = limitStates[:3]
}
perStateCap := 12000 / len(limitStates)
if perStateCap < 4500 {
perStateCap = 4500
}
var sb strings.Builder
for _, st := range limitStates {
u := stateScopedURLForSite(site, st)
txt := fetchRawPageText(ctx, u, perStateCap)
if txt != "" {
sb.WriteString(fmt.Sprintf("\n--- Live %s Page (%s) ---\n%s\n", st, u, txt))
}
}
if sb.Len() > 0 {
return sb.String()
}
}

return fetchRawPageText(ctx, site.StartURL, 10000)
}

func searchSingleSiteWithGemini(ctx context.Context, apiKey string, site LearnedSiteSource, req AgentSearchRequest, targetStates []string, pageSnippet string) ([]TrialEvent, error) {
model := readEnvValue("GEMINI_MODEL")
if model == "" {
model = "gemini-3.5-flash-lite"
}
now := time.Now()
today := now.Format("January 2, 2006")
twoWeeksOut := now.AddDate(0, 0, 14).Format("January 2, 2006")

locationText := strings.TrimSpace(req.OriginLocation)
if req.State != "" && !strings.EqualFold(req.State, "ALL") {
if locationText != "" {
locationText = fmt.Sprintf("%s (Strict State Filter: %s)", locationText, strings.ToUpper(req.State))
} else {
locationText = "State: " + strings.ToUpper(req.State)
}
}
if locationText == "" {
locationText = "United States"
}

statesClause := "All U.S. states within radius"
if len(targetStates) > 0 {
statesClause = fmt.Sprintf("Include events across ALL of these states within driving range: %s (do NOT restrict only to the origin city's home state — cross-border cities like Rogers/Fayetteville, AR from Springfield, MO are ~93 miles away and MUST be included)", strings.Join(targetStates, ", "))
}

distClause := "any distance"
if req.MaxMiles > 0 {
distClause = fmt.Sprintf("within ~%d driving miles of %s", req.MaxMiles, locationText)
}

sportsList := strings.Join(req.SportsNeeded, ", ")
sportsDirective := "Include all sanctioned AKC dog sports (conformation, agility, rally, obedience, scent_work, fast_cat)."
if strings.TrimSpace(sportsList) != "" {
sportsDirective = fmt.Sprintf("Prioritize sports [%s], AND ALSO include any sanctioned AKC trials (including scent_work, fast_cat, rally, obedience, agility, conformation) occurring between %s and %s within the driving radius so imminent local weekend trials are never missed.", sportsList, today, twoWeeksOut)
}

snippetSection := ""
if strings.TrimSpace(pageSnippet) != "" {
snippetSection = fmt.Sprintf("\nLive fetched webpage text from %s:\n%s\n", site.Domain, pageSnippet)
}

defaultRegURL := site.StartURL
if len(targetStates) == 1 {
defaultRegURL = stateScopedURLForSite(site, targetStates[0])
}

prompt := fmt.Sprintf(`Today is %s. Perform a targeted search for real upcoming AKC dog shows and performance/companion trials (Conformation, Scent Work, Agility, Rally, Obedience, Fast CAT) associated with "%s" (start URL: %s) occurring on or after %s.
Origin & Radius: %s (%s).
Cross-Border State Coverage: %s.
Sports Rule: %s
Closed-Entries Rule: Do NOT omit upcoming trials whose entries have already closed — handlers still need to see this weekend's upcoming trials (e.g., %s through %s) to attend or log legs; set "closes_in" to "Entries Closed" if the closing date has passed, and skip any event explicitly marked Cancelled.
%s
Use Google Search (checking site:%s as well as club/trial listings for %s) AND parse the live fetched webpage text above carefully. Estimate "distance_miles" from %s accurately, and omit events clearly beyond %d miles when a nonzero max distance is set (0 means no limit). Do NOT invent fake events.
Return ONLY a valid JSON array of up to 8 event objects:
[
  {
    "id": "site-ev-1",
    "title": "Club Name Sport Trial",
    "host_club": "Club Name",
    "city_state": "City, ST",
    "date_range": "Dec 12–13, 2026",
    "closes_in": "Entries Closed or Closes Date",
    "distance_miles": 93,
    "sports_offered": ["scent_work"],
    "judges": [],
    "registration_site": "%s",
    "registration_url": "%s",
    "is_major_cluster": false,
    "ai_match_reason": "Why this trial matches the radius, weekend dates, and team sports"
  }
]`, today, site.Domain, site.StartURL, today, locationText, distClause, statesClause, sportsDirective, today, twoWeeksOut, snippetSection, site.Domain, strings.Join(targetStates, "/"), locationText, req.MaxMiles, site.Label, defaultRegURL)

payload := map[string]any{
"contents": []map[string]any{
{"role": "user", "parts": []map[string]string{{"text": prompt}}},
},
"tools": []map[string]any{
{"google_search": map[string]any{}},
},
"generationConfig": map[string]any{
"temperature": 0.1,
},
}
rawBody, err := json.Marshal(payload)
if err != nil {
return nil, err
}
endpoint := fmt.Sprintf("https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s", model, apiKey)
httpReq, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(rawBody))
if err != nil {
return nil, err
}
httpReq.Header.Set("Content-Type", "application/json")

client := &http.Client{Timeout: 26 * time.Second}
var resp *http.Response
for attempt := 0; attempt < 2; attempt++ {
resp, err = client.Do(httpReq)
if err != nil {
return nil, err
}
if resp.StatusCode != http.StatusTooManyRequests || attempt == 1 {
break
}
_ = resp.Body.Close()
select {
case <-ctx.Done():
return nil, ctx.Err()
case <-time.After(4 * time.Second):
}
httpReq, err = http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(rawBody))
if err != nil {
return nil, err
}
httpReq.Header.Set("Content-Type", "application/json")
}
if err != nil {
return nil, err
}
defer resp.Body.Close()
bodyBytes, err := io.ReadAll(resp.Body)
if err != nil {
return nil, err
}
if resp.StatusCode != http.StatusOK {
return nil, fmt.Errorf("gemini %s status %d", site.Domain, resp.StatusCode)
}

var parsed struct {
Candidates []struct {
Content struct {
Parts []struct {
Text string `json:"text"`
} `json:"parts"`
} `json:"content"`
} `json:"candidates"`
}
if err := json.Unmarshal(bodyBytes, &parsed); err != nil || len(parsed.Candidates) == 0 {
return nil, fmt.Errorf("empty response for %s", site.Domain)
}

var sb strings.Builder
for _, p := range parsed.Candidates[0].Content.Parts {
sb.WriteString(p.Text)
}
arrStr := extractJSONArray(sb.String())
if arrStr == "" {
return []TrialEvent{}, nil
}

var events []TrialEvent
if err := json.Unmarshal([]byte(arrStr), &events); err != nil {
return nil, err
}

filtered := make([]TrialEvent, 0, len(events))
for i := range events {
if strings.TrimSpace(events[i].Title) == "" {
continue
}
// Enforce radius guard with small 15% buffer if model returned a distant event
if req.MaxMiles > 0 && events[i].DistanceMiles > int(float64(req.MaxMiles)*1.15) {
continue
}
if strings.TrimSpace(events[i].ID) == "" {
events[i].ID = fmt.Sprintf("%s-%d", strings.ReplaceAll(site.Domain, ".", "-"), i+1)
}
evState := extractStateFromLocation(events[i].CityState)
fallbackReg := stateScopedURLForSite(site, evState)
if strings.TrimSpace(events[i].RegistrationURL) == "" {
events[i].RegistrationURL = fallbackReg
} else {
events[i].RegistrationURL = normalizeRegistrationURL(site.Label, events[i].RegistrationURL)
}
if strings.TrimSpace(events[i].RegistrationSite) == "" {
events[i].RegistrationSite = site.Label
}
events[i].NeededForDogs = matchDogsForSports(req.Dogs, events[i].SportsOffered)
filtered = append(filtered, events[i])
}
return filtered, nil
}

func canonicalEventKey(ev TrialEvent) string {
dashNorm := strings.NewReplacer("–", "-", "—", "-")
titleNorm := strings.ToLower(strings.Join(strings.Fields(ev.Title), " "))
dateNorm := strings.ToLower(strings.Join(strings.Fields(dashNorm.Replace(ev.DateRange)), " "))
locNorm := strings.ToLower(strings.Join(strings.Fields(ev.CityState), " "))
return titleNorm + "|" + dateNorm + "|" + locNorm
}

func mergeEventMetadata(base *AgentEventResult, incoming TrialEvent, siteDomain string) {
if !containsFold(base.MatchedBySites, siteDomain) {
base.MatchedBySites = append(base.MatchedBySites, siteDomain)
}
if incoming.RegistrationURL != "" && incoming.RegistrationURL != base.RegistrationURL && !containsFold(base.AlternateURLs, incoming.RegistrationURL) {
base.AlternateURLs = append(base.AlternateURLs, incoming.RegistrationURL)
}
for _, sp := range incoming.SportsOffered {
if !containsFold(base.SportsOffered, sp) {
base.SportsOffered = append(base.SportsOffered, sp)
}
}
for _, j := range incoming.Judges {
if !containsFold(base.Judges, j) {
base.Judges = append(base.Judges, j)
}
}
for _, d := range incoming.NeededForDogs {
if !containsFold(base.NeededForDogs, d) {
base.NeededForDogs = append(base.NeededForDogs, d)
}
}
if strings.TrimSpace(base.ClosesIn) == "" || strings.EqualFold(base.ClosesIn, "Check Premium") {
if strings.TrimSpace(incoming.ClosesIn) != "" {
base.ClosesIn = incoming.ClosesIn
}
}
if incoming.DistanceMiles > 0 && (base.DistanceMiles == 0 || incoming.DistanceMiles < base.DistanceMiles) {
base.DistanceMiles = incoming.DistanceMiles
}
if incoming.IsMajorCluster {
base.IsMajorCluster = true
}
base.DuplicatesMerged++
}

func deconflictSiteEvents(perSiteResults map[string][]TrialEvent) ([]AgentEventResult, map[string][2]int) {
stats := make(map[string][2]int)
indexByKey := make(map[string]int)
var merged []AgentEventResult

domains := make([]string, 0, len(perSiteResults))
for d := range perSiteResults {
domains = append(domains, d)
}
sort.Strings(domains)

dashNorm := strings.NewReplacer("–", "-", "—", "-")
for _, dom := range domains {
var uniqCount, dupCount int
for _, ev := range perSiteResults[dom] {
if strings.TrimSpace(ev.Title) == "" {
continue
}
key := canonicalEventKey(ev)
if existingIdx, ok := indexByKey[key]; ok {
mergeEventMetadata(&merged[existingIdx], ev, dom)
dupCount++
continue
}

fuzzyMatchedIdx := -1
tNorm := strings.ToLower(strings.Join(strings.Fields(ev.Title), " "))
dNorm := strings.ToLower(strings.Join(strings.Fields(dashNorm.Replace(ev.DateRange)), " "))
cNorm := strings.ToLower(strings.Join(strings.Fields(ev.CityState), " "))
hNorm := strings.ToLower(strings.Join(strings.Fields(ev.HostClub), " "))
if dNorm != "" {
for idx, existing := range merged {
exT := strings.ToLower(strings.Join(strings.Fields(existing.Title), " "))
exD := strings.ToLower(strings.Join(strings.Fields(dashNorm.Replace(existing.DateRange)), " "))
exC := strings.ToLower(strings.Join(strings.Fields(existing.CityState), " "))
exH := strings.ToLower(strings.Join(strings.Fields(existing.HostClub), " "))
if exD == dNorm && (exT == tNorm || (hNorm != "" && exH == hNorm && exC == cNorm)) {
fuzzyMatchedIdx = idx
break
}
}
}

if fuzzyMatchedIdx >= 0 {
mergeEventMetadata(&merged[fuzzyMatchedIdx], ev, dom)
dupCount++
continue
}

item := AgentEventResult{
TrialEvent:     ev,
MatchedBySites: []string{dom},
}
indexByKey[key] = len(merged)
merged = append(merged, item)
uniqCount++
}
stats[dom] = [2]int{uniqCount, dupCount}
}

return merged, stats
}

func isValidPublicHTTPURL(raw string) bool {
u, err := url.ParseRequestURI(strings.TrimSpace(raw))
if err != nil || u.Host == "" {
return false
}
scheme := strings.ToLower(u.Scheme)
return scheme == "http" || scheme == "https"
}

func probeSingleURL(ctx context.Context, rawURL string) (bool, string) {
if !isValidPublicHTTPURL(rawURL) {
return false, "invalid_url"
}
client := &http.Client{
Timeout: 6 * time.Second,
CheckRedirect: func(req *http.Request, via []*http.Request) error {
if len(via) >= 6 {
return fmt.Errorf("too many redirects")
}
return nil
},
}

headReq, err := http.NewRequestWithContext(ctx, http.MethodHead, rawURL, nil)
if err == nil {
headReq.Header.Set("User-Agent", browserUserAgent)
if resp, hErr := client.Do(headReq); hErr == nil {
_ = resp.Body.Close()
if resp.StatusCode >= 200 && resp.StatusCode < 400 {
return true, fmt.Sprintf("%d", resp.StatusCode)
}
// Cloudflare / WAF bot blocks on datacenter IPs return 403/429 even when valid in user browsers
if resp.StatusCode == http.StatusForbidden || resp.StatusCode == http.StatusTooManyRequests {
return true, fmt.Sprintf("waf_protected_%d", resp.StatusCode)
}
if resp.StatusCode == http.StatusNotFound || resp.StatusCode == http.StatusGone || resp.StatusCode >= 500 {
return false, fmt.Sprintf("http_%d", resp.StatusCode)
}
}
}

getReq, gErr := http.NewRequestWithContext(ctx, http.MethodGet, rawURL, nil)
if gErr != nil {
return false, "request_error"
}
getReq.Header.Set("User-Agent", browserUserAgent)
resp, doErr := client.Do(getReq)
if doErr != nil {
return false, "unreachable"
}
defer resp.Body.Close()
_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, 4096))

if resp.StatusCode >= 200 && resp.StatusCode < 400 {
return true, fmt.Sprintf("%d", resp.StatusCode)
}
if resp.StatusCode == http.StatusForbidden || resp.StatusCode == http.StatusTooManyRequests {
return true, fmt.Sprintf("waf_protected_%d", resp.StatusCode)
}
return false, fmt.Sprintf("http_%d", resp.StatusCode)
}

func fallbackPortalForEvent(item AgentEventResult, sitesByDomain map[string]LearnedSiteSource) string {
evState := extractStateFromLocation(item.CityState)
for _, dom := range item.MatchedBySites {
if s, ok := sitesByDomain[strings.ToLower(dom)]; ok {
return stateScopedURLForSite(s, evState)
}
}
if evState != "" {
return "https://showdogcentral.com/events?state=" + url.QueryEscape(evState)
}
return ""
}

func verifyEventLinks(ctx context.Context, events []AgentEventResult, sites []LearnedSiteSource) ([]AgentEventResult, int) {
if len(events) == 0 {
return events, 0
}

sitesByDomain := make(map[string]LearnedSiteSource, len(sites))
for _, s := range sites {
sitesByDomain[strings.ToLower(s.Domain)] = s
}

type checkRes struct {
idx     int
alive   bool
bestURL string
alts    []string
status  string
}

outCh := make(chan checkRes, len(events))
sem := make(chan struct{}, 5)
var wg sync.WaitGroup

for i, ev := range events {
wg.Add(1)
go func(idx int, item AgentEventResult) {
defer wg.Done()
sem <- struct{}{}
defer func() { <-sem }()

pCtx, cancel := context.WithTimeout(ctx, 8*time.Second)
defer cancel()

candidates := make([]string, 0, 2+len(item.AlternateURLs))
if strings.TrimSpace(item.RegistrationURL) != "" {
candidates = append(candidates, strings.TrimSpace(item.RegistrationURL))
}
for _, alt := range item.AlternateURLs {
a := strings.TrimSpace(alt)
if a != "" && !containsFold(candidates, a) {
candidates = append(candidates, a)
}
}
if fb := fallbackPortalForEvent(item, sitesByDomain); fb != "" && !containsFold(candidates, fb) {
candidates = append(candidates, fb)
}

var aliveList []string
var lastStatus string
for _, c := range candidates {
ok, st := probeSingleURL(pCtx, c)
lastStatus = st
if ok {
aliveList = append(aliveList, c)
}
}

if len(aliveList) == 0 {
outCh <- checkRes{
idx:    idx,
alive:  false,
status: lastStatus,
}
return
}

var remainingAlts []string
if len(aliveList) > 1 {
remainingAlts = append(remainingAlts, aliveList[1:]...)
}
outCh <- checkRes{
idx:     idx,
alive:   true,
bestURL: aliveList[0],
alts:    remainingAlts,
status:  "verified",
}
}(i, ev)
}

go func() {
wg.Wait()
close(outCh)
}()

checked := make(map[int]checkRes, len(events))
for r := range outCh {
checked[r.idx] = r
}

verifiedEvents := make([]AgentEventResult, 0, len(events))
deadFiltered := 0
for i, ev := range events {
res, ok := checked[i]
if !ok || !res.alive {
deadFiltered++
continue
}
ev.RegistrationURL = res.bestURL
ev.AlternateURLs = res.alts
ev.LinkVerified = true
ev.LinkStatus = res.status
verifiedEvents = append(verifiedEvents, ev)
}

return verifiedEvents, deadFiltered
}

func updateSiteStatsAfterSearch(reports []SiteSearchReport) {
agentMu.Lock()
defer agentMu.Unlock()
ensureSourcesLoadedLocked()

byDomain := make(map[string]SiteSearchReport, len(reports))
for _, rep := range reports {
byDomain[strings.ToLower(rep.Domain)] = rep
}

now := time.Now().UTC()
var touched []LearnedSiteSource
for i := range agentSources {
rep, ok := byDomain[strings.ToLower(agentSources[i].Domain)]
if !ok {
continue
}
agentSources[i].LastStatus = rep.Status
agentSources[i].LastSearched = now
isPortalFallback := strings.HasPrefix(rep.Status, "portal_link_only") || strings.HasPrefix(rep.Status, "error:")
delta := 0.0
if !isPortalFallback {
agentSources[i].EventsFound += rep.RawFound
agentSources[i].UniqueWins += rep.UniqueAdded
agentSources[i].DupHits += rep.MergedDups
delta = float64(rep.UniqueAdded)*0.12 - float64(rep.MergedDups)*0.03
if rep.RawFound == 0 {
delta -= 0.03
}
}
nextScore := agentSources[i].TrustScore + delta
if nextScore < 0.25 {
nextScore = 0.25
} else if nextScore > 5.0 {
nextScore = 5.0
}
agentSources[i].TrustScore = nextScore
touched = append(touched, agentSources[i])
}

persistLocalJSONLocked()
if hasPostgresPool() && len(touched) > 0 {
ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
defer cancel()
for _, s := range touched {
_ = upsertSourceToPostgres(ctx, s)
}
}
}

func collectAllSeenJudges(dogs []aiTrialDogInput) map[string]bool {
seen := make(map[string]bool)
for _, d := range dogs {
for _, j := range d.SeenJudges {
norm := strings.ToLower(strings.TrimSpace(j))
if norm != "" {
seen[norm] = true
}
}
}
return seen
}

func enrichUrgencyAndCalendar(
req AgentSearchRequest,
events []AgentEventResult,
) ([]AgentEventResult, []ProactiveEventAlert, []ScheduledRunItem) {
seenJudges := collectAllSeenJudges(req.Dogs)
var alerts []ProactiveEventAlert
var calAdditions []ScheduledRunItem

dayLabel := strings.TrimSpace(req.DefaultDayLabel)
if dayLabel == "" {
dayLabel = time.Now().Format("Mon, Jan 2")
}

for i := range events {
ev := &events[i]
score := 20
var reasons []string

fastFillSport := false
for _, sp := range ev.SportsOffered {
sLower := strings.ToLower(strings.TrimSpace(sp))
if sLower == "scent_work" || sLower == "agility" || sLower == "fast_cat" {
fastFillSport = true
break
}
}
if fastFillSport {
score += 30
reasons = append(reasons, "Fast-filling performance/scent sport")
}
if ev.IsMajorCluster {
score += 20
reasons = append(reasons, "Multi-show / major cluster opportunity")
}
if len(ev.NeededForDogs) > 0 {
score += 20
reasons = append(reasons, "Matches needed goals/legs for "+strings.Join(ev.NeededForDogs, ", "))
}

unseenCount := 0
for _, j := range ev.Judges {
jNorm := strings.ToLower(strings.TrimSpace(j))
if jNorm != "" && !seenJudges[jNorm] {
unseenCount++
}
}
if unseenCount > 0 {
score += 15
reasons = append(reasons, fmt.Sprintf("%d unseen judge(s)", unseenCount))
}

closeLower := strings.ToLower(ev.ClosesIn)
if strings.Contains(closeLower, "soon") || strings.Contains(closeLower, "today") || (strings.Contains(closeLower, "closes") && !strings.Contains(closeLower, "closed")) {
score += 15
reasons = append(reasons, "Entry window active ("+ev.ClosesIn+")")
}

if score > 100 {
score = 100
}
ev.UrgencyScore = score
ev.IsFastFill = score >= 65 || (fastFillSport && len(ev.NeededForDogs) > 0)
if len(reasons) > 0 {
ev.AlertReason = strings.Join(reasons, " • ")
}

if ev.IsFastFill || len(ev.NeededForDogs) > 0 || unseenCount > 0 {
alerts = append(alerts, ProactiveEventAlert{
EventID:      ev.ID,
Title:        ev.Title,
CityState:    ev.CityState,
DateRange:    ev.DateRange,
ClosesIn:     ev.ClosesIn,
UrgencyScore: ev.UrgencyScore,
IsFastFill:   ev.IsFastFill,
Reason:       firstNonEmpty(ev.AlertReason, ev.AIMatchReason, "Matched by Smart Event Agent"),
NeededDogs:   ev.NeededForDogs,
RegisterURL:  ev.RegistrationURL,
})
}

if req.AutoSyncCalendar && (len(ev.NeededForDogs) > 0 || ev.IsFastFill) {
sport := "conformation"
if len(ev.SportsOffered) > 0 {
sport = ev.SportsOffered[0]
}
dogName := "Roster Dog"
if len(ev.NeededForDogs) > 0 {
dogName = ev.NeededForDogs[0]
} else if len(req.Dogs) > 0 && strings.TrimSpace(req.Dogs[0].CallName) != "" {
dogName = req.Dogs[0].CallName
}
judge := ""
if len(ev.Judges) > 0 {
judge = ev.Judges[0]
}
slotMin := 540 + (len(calAdditions) * 45)
hr := slotMin / 60
mn := slotMin % 60
ampm := "AM"
dispHr := hr
if hr >= 12 {
ampm = "PM"
if hr > 12 {
dispHr = hr - 12
}
}
calAdditions = append(calAdditions, ScheduledRunItem{
ID:              fmt.Sprintf("agent-cal-%d-%d", time.Now().UnixNano(), len(calAdditions)+1),
EventName:       ev.Title,
DayLabel:        firstNonEmpty(ev.DateRange, dayLabel),
RingNumber:      "TBD",
TimeDisplay:     fmt.Sprintf("%d:%02d %s", dispHr, mn, ampm),
MinutesFromMid:  slotMin,
DogName:         dogName,
Sport:           sport,
ClassName:       strings.ToUpper(sport) + " Entry",
JudgeName:       judge,
AssignedHandler: "Me",
})
}
}

return events, alerts, calAdditions
}

func registerSmartEventAgentRoutes(mux *http.ServeMux, repo ...*db.Repository) {

mux.HandleFunc("POST /api/v1/trials/ai-discover", func(w http.ResponseWriter, r *http.Request) {
var req AgentSearchRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}
if strings.TrimSpace(req.Scope) == "" {
req.Scope = "all"
}
if req.MaxSites <= 0 {
		req.MaxSites = 3
	}

agentMu.Lock()
if hasPostgresPool() {
if pgList, err := loadSourcesFromPostgres(r.Context()); err == nil && len(pgList) > 0 {
agentSources = pgList
syncMissingSeedsLocked()
}
}
sites, targetStates := rankSitesForQueryWithOriginLocked(req.SportsNeeded, req.State, req.OriginLocation, req.MaxMiles, req.MaxSites)
agentMu.Unlock()

apiKey := resolveGeminiAPIKey()
ctx, cancel := context.WithTimeout(r.Context(), 42*time.Second)
defer cancel()

perSiteEvents := make(map[string][]TrialEvent, len(sites))
statusMsg := ""
		for _, s := range sites {
sCtx, sCancel := context.WithTimeout(ctx, 25*time.Second)
snippet := fetchTargetedSiteSnippets(sCtx, s, targetStates)
if apiKey != "" {
if found, err := searchSingleSiteWithGemini(sCtx, apiKey, s, req, targetStates, snippet); err != nil {
statusMsg = fmt.Sprintf("Smart Event Agent rate-limited or error on %s: %v", s.Domain, err)
} else {
perSiteEvents[s.Domain] = found
}
}
sCancel()
}

deduped, _ := deconflictSiteEvents(perSiteEvents)
deduped, deadFiltered := verifyEventLinks(ctx, deduped, sites)
deduped, alerts, _ := enrichUrgencyAndCalendar(req, deduped)

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"ai_powered":          apiKey != "",
"status_message":      firstNonEmpty(statusMsg, fmt.Sprintf("Smart Event Agent searched %d sites (%d verified events)", len(sites), len(deduped))),
"target_states":       targetStates,
"dead_links_filtered": deadFiltered,
"proactive_alerts":    alerts,
"events":              deduped,
})
})
	registerTrialFromURLRoute(mux)
if len(repo) > 0 && repo[0] != nil {
agentRepo = repo[0]
}

agentMu.Lock()
ensureSourcesLoadedLocked()
agentMu.Unlock()

mux.HandleFunc("GET /api/v1/trials/agent/sources", func(w http.ResponseWriter, r *http.Request) {
agentMu.Lock()
if hasPostgresPool() {
if pgList, err := loadSourcesFromPostgres(r.Context()); err == nil && len(pgList) > 0 {
agentSources = pgList
syncMissingSeedsLocked()
}
} else {
ensureSourcesLoadedLocked()
}
out := append([]LearnedSiteSource(nil), agentSources...)
agentMu.Unlock()

sort.Slice(out, func(i, j int) bool {
return out[i].TrustScore > out[j].TrustScore
})

storageMode := "json_fallback"
if hasPostgresPool() {
storageMode = "postgresql"
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"storage": storageMode,
"sources": out,
})
})

mux.HandleFunc("POST /api/v1/trials/agent/sources", func(w http.ResponseWriter, r *http.Request) {
var payload siteAddPayload
if err := json.NewDecoder(r.Body).Decode(&payload); err != nil {
http.Error(w, "invalid payload", http.StatusBadRequest)
return
}
dom, startURL, err := normalizeDomainFromInput(payload.URL)
if err != nil {
http.Error(w, err.Error(), http.StatusBadRequest)
return
}
label := strings.TrimSpace(payload.Label)
if label == "" {
label = dom
}
stateHint := strings.ToUpper(strings.TrimSpace(payload.StateHint))

agentMu.Lock()
ensureSourcesLoadedLocked()
var saved LearnedSiteSource
updated := false
for i := range agentSources {
if strings.EqualFold(agentSources[i].Domain, dom) {
agentSources[i].StartURL = startURL
agentSources[i].Label = label
agentSources[i].AddedByUser = true
if stateHint != "" {
agentSources[i].StateHint = stateHint
}
if len(payload.RegionsHint) > 0 {
agentSources[i].RegionsHint = payload.RegionsHint
}
if len(payload.SportsHint) > 0 {
agentSources[i].SportsHint = payload.SportsHint
}
if agentSources[i].TrustScore < 1.5 {
agentSources[i].TrustScore = 1.5
} else {
agentSources[i].TrustScore += 0.25
}
if agentSources[i].TrustScore > 5.0 {
agentSources[i].TrustScore = 5.0
}
saved = agentSources[i]
updated = true
break
}
}
if !updated {
saved = LearnedSiteSource{
ID:          fmt.Sprintf("site-%d", time.Now().UnixNano()),
Domain:      dom,
StartURL:    startURL,
Label:       label,
SportsHint:  payload.SportsHint,
StateHint:   stateHint,
RegionsHint: payload.RegionsHint,
AddedByUser: true,
TrustScore:  1.5,
LastStatus:  "added_by_user",
CreatedAt:   time.Now().UTC(),
}
agentSources = append(agentSources, saved)
}
persistLocalJSONLocked()
agentMu.Unlock()

if hasPostgresPool() {
if err := upsertSourceToPostgres(r.Context(), saved); err != nil {
http.Error(w, "failed to persist source to PostgreSQL: "+err.Error(), http.StatusInternalServerError)
return
}
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"source":    saved,
"updated":   updated,
"persisted": hasPostgresPool(),
})
})

mux.HandleFunc("DELETE /api/v1/trials/agent/sources", func(w http.ResponseWriter, r *http.Request) {
dom := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(r.URL.Query().Get("domain")), "www."))
if dom == "" {
http.Error(w, "domain query parameter is required", http.StatusBadRequest)
return
}

agentMu.Lock()
ensureSourcesLoadedLocked()
filtered := make([]LearnedSiteSource, 0, len(agentSources))
removed := false
for _, s := range agentSources {
if strings.EqualFold(s.Domain, dom) {
removed = true
continue
}
filtered = append(filtered, s)
}
agentSources = filtered
persistLocalJSONLocked()
agentMu.Unlock()

if hasPostgresPool() {
if err := deleteSourceFromPostgres(r.Context(), dom); err != nil {
http.Error(w, "failed to delete source from PostgreSQL: "+err.Error(), http.StatusInternalServerError)
return
}
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"status":  "deleted",
"domain":  dom,
"removed": removed,
})
})

mux.HandleFunc("POST /api/v1/trials/agent/feedback", func(w http.ResponseWriter, r *http.Request) {
var fb siteFeedbackPayload
if err := json.NewDecoder(r.Body).Decode(&fb); err != nil || strings.TrimSpace(fb.Domain) == "" {
http.Error(w, "domain is required", http.StatusBadRequest)
return
}
dom := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(fb.Domain), "www."))

var updatedSite *LearnedSiteSource
agentMu.Lock()
ensureSourcesLoadedLocked()
for i := range agentSources {
if strings.EqualFold(agentSources[i].Domain, dom) {
if fb.PickedEvent {
agentSources[i].UserPicks++
agentSources[i].TrustScore += 0.20
}
if agentSources[i].TrustScore > 5.0 {
agentSources[i].TrustScore = 5.0
}
cp := agentSources[i]
updatedSite = &cp
break
}
}
persistLocalJSONLocked()
agentMu.Unlock()

if updatedSite != nil && hasPostgresPool() {
_ = upsertSourceToPostgres(r.Context(), *updatedSite)
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{"status": "recorded"})
})

mux.HandleFunc("POST /api/v1/trials/agent/search", func(w http.ResponseWriter, r *http.Request) {
var req AgentSearchRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

agentMu.Lock()
if hasPostgresPool() {
if pgList, err := loadSourcesFromPostgres(r.Context()); err == nil && len(pgList) > 0 {
agentSources = pgList
syncMissingSeedsLocked()
}
}
sites, targetStates := rankSitesForQueryWithOriginLocked(req.SportsNeeded, req.State, req.OriginLocation, req.MaxMiles, req.MaxSites)
agentMu.Unlock()

apiKey := resolveGeminiAPIKey()
ctx, cancel := context.WithTimeout(r.Context(), 42*time.Second)
defer cancel()

type siteJobOut struct {
domain string
events []TrialEvent
status string
}

const workerCount = 1
jobs := make(chan LearnedSiteSource, len(sites))
resultsCh := make(chan siteJobOut, len(sites))

var wg sync.WaitGroup
for i := 0; i < workerCount; i++ {
wg.Add(1)
go func() {
defer wg.Done()
for s := range jobs {
sCtx, sCancel := context.WithTimeout(ctx, 28*time.Second)
snippet := fetchTargetedSiteSnippets(sCtx, s, targetStates)
var evs []TrialEvent
status := "ok"
if apiKey != "" {
found, err := searchSingleSiteWithGemini(sCtx, apiKey, s, req, targetStates, snippet)
if err != nil {
status = "error: " + err.Error()
} else {
evs = found
status = fmt.Sprintf("searched (%d)", len(found))
}
} else {
status = "portal_link_only (no GEMINI_API_KEY)"
primarySt := ""
if len(targetStates) > 0 {
primarySt = targetStates[0]
}
evs = []TrialEvent{
{
ID:               "portal-" + strings.ReplaceAll(s.Domain, ".", "-"),
Title:            fmt.Sprintf("%s Targeted Search (%s)", s.Label, s.Domain),
HostClub:         s.Label,
CityState:        firstNonEmpty(req.OriginLocation, strings.Join(targetStates, "/"), "All Regions"),
DateRange:        "Live Calendar",
ClosesIn:         "Check Site",
SportsOffered:    firstNonEmptySlice(s.SportsHint, req.SportsNeeded),
NeededForDogs:    matchDogsForSports(req.Dogs, firstNonEmptySlice(s.SportsHint, req.SportsNeeded)),
AIMatchReason:    fmt.Sprintf("Targeted site source (%s) — ranked at trust %.2f.", s.Domain, s.TrustScore),
RegistrationSite: s.Label,
RegistrationURL:  stateScopedURLForSite(s, primarySt),
},
}
}
sCancel()
resultsCh <- siteJobOut{domain: s.Domain, events: evs, status: status}
}
}()
}

for _, s := range sites {
jobs <- s
}
close(jobs)

go func() {
wg.Wait()
close(resultsCh)
}()

perSiteEvents := make(map[string][]TrialEvent, len(sites))
statusByDomain := make(map[string]string, len(sites))
for out := range resultsCh {
perSiteEvents[out.domain] = out.events
statusByDomain[out.domain] = out.status
}

deduped, statsMap := deconflictSiteEvents(perSiteEvents)
deduped, deadLinksFiltered := verifyEventLinks(ctx, deduped, sites)

// Sort closest/upcoming matches first when distance is available
sort.SliceStable(deduped, func(i, j int) bool {
di, dj := deduped[i].DistanceMiles, deduped[j].DistanceMiles
if di > 0 && dj > 0 && di != dj {
return di < dj
}
if (di > 0) != (dj > 0) {
return di > 0
}
return deduped[i].UrgencyScore > deduped[j].UrgencyScore
})

deduped, proactiveAlerts, calendarAdditions := enrichUrgencyAndCalendar(req, deduped)

reports := make([]SiteSearchReport, 0, len(sites))
totalRaw := 0
totalMergedDups := 0
for _, s := range sites {
rawN := len(perSiteEvents[s.Domain])
stPair := statsMap[s.Domain]
totalRaw += rawN
totalMergedDups += stPair[1]
reports = append(reports, SiteSearchReport{
Domain:       s.Domain,
Label:        s.Label,
TrustScore:   s.TrustScore,
TargetStates: targetStates,
RawFound:     rawN,
UniqueAdded:  stPair[0],
MergedDups:   stPair[1],
Status:       statusByDomain[s.Domain],
})
}

updateSiteStatsAfterSearch(reports)

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"ai_powered":          apiKey != "",
"persisted_in_db":     hasPostgresPool(),
"target_states":       targetStates,
"sites_searched":      len(sites),
"raw_events_found":    totalRaw,
"unique_events":       len(deduped),
"dead_links_filtered": deadLinksFiltered,
"duplicates_merged":   totalMergedDups,
"proactive_alerts":    proactiveAlerts,
"calendar_additions":  calendarAdditions,
"site_reports":        reports,
"events":              deduped,
})
})
}

func firstNonEmpty(vals ...string) string {
for _, v := range vals {
if strings.TrimSpace(v) != "" {
return strings.TrimSpace(v)
}
}
return ""
}

func firstNonEmptySlice(a, b []string) []string {
if len(a) > 0 {
return a
}
return b
}

var (
reHTMLTitle  = regexp.MustCompile(`(?is)<title[^>]*>(.*?)</title>`)
reMetaTag    = regexp.MustCompile(`(?is)<meta\s+[^>]*?(?:name|property)=["']([^"']+)["'][^>]*?content=["']([^"']+)["'][^>]*>`)
reMetaTagRev = regexp.MustCompile(`(?is)<meta\s+[^>]*?content=["']([^"']+)["'][^>]*?(?:name|property)=["']([^"']+)["'][^>]*>`)
reJSONLD     = regexp.MustCompile(`(?is)<script[^>]*type=["']application/ld\+json["'][^>]*>(.*?)</script>`)
)

type trialFromURLRequest struct {
URL            string            `json:"url"`
OriginLocation string            `json:"origin_location"`
State          string            `json:"state"`
Sport          string            `json:"sport"`
Dogs           []aiTrialDogInput `json:"dogs,omitempty"`
}

func parseURLSlugHints(parsed *url.URL) (clubOrTitle string, akcEventNumber string) {
if parsed == nil {
return "", ""
}
segs := strings.Split(strings.Trim(parsed.Path, "/"), "/")
if len(segs) == 0 {
return "", ""
}
last := strings.TrimSpace(segs[len(segs)-1])
if last == "" || strings.EqualFold(last, "events") {
return "", ""
}
slug := last
parts := strings.SplitN(last, "-", 2)
if len(parts) == 2 && len(parts[0]) >= 6 && strings.Trim(parts[0], "0123456789") == "" {
akcEventNumber = parts[0]
slug = parts[1]
}
words := strings.Fields(strings.NewReplacer("-", " ", "_", " ").Replace(slug))
for i, w := range words {
lw := strings.ToLower(w)
if i > 0 && (lw == "of" || lw == "and" || lw == "the" || lw == "in" || lw == "at") {
words[i] = lw
} else if len(w) > 0 {
words[i] = strings.ToUpper(w[:1]) + strings.ToLower(w[1:])
}
}
return strings.Join(words, " "), akcEventNumber
}

func fetchRichEventPageContext(ctx context.Context, targetURL string) string {
client := &http.Client{Timeout: 8 * time.Second}
req, err := http.NewRequestWithContext(ctx, http.MethodGet, targetURL, nil)
if err != nil {
return ""
}
req.Header.Set("User-Agent", browserUserAgent)
req.Header.Set("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
resp, err := client.Do(req)
if err != nil {
return ""
}
defer resp.Body.Close()
if resp.StatusCode < 200 || resp.StatusCode >= 400 {
return ""
}
bodyBytes, err := io.ReadAll(io.LimitReader(resp.Body, 768*1024))
if err != nil {
return ""
}
rawHTML := string(bodyBytes)

var sections []string
if m := reHTMLTitle.FindStringSubmatch(rawHTML); len(m) > 1 {
t := strings.TrimSpace(html.UnescapeString(reMultiSpaces.ReplaceAllString(m[1], " ")))
if t != "" {
sections = append(sections, "Page Title: "+t)
}
}
for _, m := range reMetaTag.FindAllStringSubmatch(rawHTML, 12) {
k := strings.ToLower(strings.TrimSpace(m[1]))
v := strings.TrimSpace(html.UnescapeString(m[2]))
if v != "" && (strings.Contains(k, "title") || strings.Contains(k, "description") || strings.Contains(k, "site_name")) {
sections = append(sections, fmt.Sprintf("Meta %s: %s", k, v))
}
}
for _, m := range reMetaTagRev.FindAllStringSubmatch(rawHTML, 12) {
v := strings.TrimSpace(html.UnescapeString(m[1]))
k := strings.ToLower(strings.TrimSpace(m[2]))
if v != "" && (strings.Contains(k, "title") || strings.Contains(k, "description")) {
sections = append(sections, fmt.Sprintf("Meta %s: %s", k, v))
}
}
for _, m := range reJSONLD.FindAllStringSubmatch(rawHTML, 4) {
ld := strings.TrimSpace(reMultiSpaces.ReplaceAllString(m[1], " "))
if ld != "" {
if len(ld) > 2500 {
ld = ld[:2500]
}
sections = append(sections, "JSON-LD: "+ld)
}
}
if cleanBody := extractCleanEventText(rawHTML, 5000); cleanBody != "" {
sections = append(sections, "Visible Text: "+cleanBody)
}
return strings.Join(sections, "\n")
}

func extractJSONObject(raw string) string {
start := strings.Index(raw, "{")
end := strings.LastIndex(raw, "}")
if start >= 0 && end > start {
return raw[start : end+1]
}
return ""
}

func inferSportsFromTitleOrHint(title, sportHint string) []string {
if s := strings.TrimSpace(sportHint); s != "" {
return []string{strings.ToLower(s)}
}
low := strings.ToLower(title)
switch {
case strings.Contains(low, "agility") || strings.Contains(low, "jww") || strings.Contains(low, "mach"):
return []string{"agility"}
case strings.Contains(low, "scent"):
return []string{"scent_work"}
case strings.Contains(low, "rally"):
return []string{"rally"}
case strings.Contains(low, "obedience"):
return []string{"obedience"}
case strings.Contains(low, "fast cat") || strings.Contains(low, "coursing"):
return []string{"fast_cat"}
default:
return []string{"conformation"}
}
}

func recordDomainFromURL(ctx context.Context, rawURL, label, stateHint string, sportsHint []string) {
dom, startURL, err := normalizeDomainFromInput(rawURL)
if err != nil {
return
}
agentMu.Lock()
ensureSourcesLoadedLocked()
var saved LearnedSiteSource
updated := false
for i := range agentSources {
if strings.EqualFold(agentSources[i].Domain, dom) {
agentSources[i].AddedByUser = true
if agentSources[i].StartURL == "" {
agentSources[i].StartURL = startURL
}
if stateHint != "" && agentSources[i].StateHint == "" {
agentSources[i].StateHint = strings.ToUpper(strings.TrimSpace(stateHint))
}
if len(sportsHint) > 0 && len(agentSources[i].SportsHint) == 0 {
agentSources[i].SportsHint = sportsHint
}
if agentSources[i].TrustScore < 1.5 {
agentSources[i].TrustScore = 1.5
} else if agentSources[i].TrustScore < 5.0 {
agentSources[i].TrustScore += 0.15
}
saved = agentSources[i]
updated = true
break
}
}
if !updated {
if strings.TrimSpace(label) == "" {
label = dom
}
saved = LearnedSiteSource{
ID:          fmt.Sprintf("site-%d", time.Now().UnixNano()),
Domain:      dom,
StartURL:    startURL,
Label:       label,
SportsHint:  sportsHint,
StateHint:   strings.ToUpper(strings.TrimSpace(stateHint)),
AddedByUser: true,
TrustScore:  1.5,
LastStatus:  "added_via_event_url",
CreatedAt:   time.Now().UTC(),
}
agentSources = append(agentSources, saved)
}
persistLocalJSONLocked()
agentMu.Unlock()

if hasPostgresPool() {
_ = upsertSourceToPostgres(ctx, saved)
}
}

func extractEventFromURLWithGemini(ctx context.Context, apiKey, targetURL, slugClub, akcEventNum, pageSnippet, hintState, hintSport string) (*TrialEvent, error) {
model := readEnvValue("GEMINI_MODEL")
if model == "" {
model = "gemini-3.5-flash-lite"
}
prompt := fmt.Sprintf(`Extract the real AKC dog show or trial details for this event URL.
Event URL: %s
Club / Slug Hint: %s
AKC Event Number Hint: %s
User State Filter Hint (do NOT use if event is in another state): %s
Sport Filter Hint: %s
Fetched Page Metadata & Text:
%s

If Fetched Page Metadata & Text is sparse (client-rendered page), use Google Search to look up the AKC event ("%s" %s) to find its actual city/state, event dates, closing date, superintendent/secretary, judges, and sports offered (e.g. conformation, obedience, rally, agility, scent_work, fast_cat). Do NOT list all sports unless actually offered at this event.
Return ONLY a single valid JSON object (no markdown prose) with keys:
{
  "title": "Official Event Name",
  "host_club": "Hosting Club Name",
  "city_state": "City, ST",
  "state": "ST",
  "date_range": "e.g. Mar 14-15, 2026",
  "closes_in": "e.g. Closes Feb 25, 2026 or Entries Closed",
  "registration_site": "ShowDogCentral / Superintendent Name",
  "registration_url": "%s",
  "sports_offered": ["conformation"],
  "judges": [],
  "is_major_cluster": false,
  "ai_match_reason": "1 sentence summary of the event, venue, and offered sports"
}`, targetURL, slugClub, akcEventNum, hintState, hintSport, pageSnippet, slugClub, akcEventNum, targetURL)

callOnce := func(withSearch bool) (*TrialEvent, error) {
payload := map[string]any{
"contents": []map[string]any{
{"role": "user", "parts": []map[string]string{{"text": prompt}}},
},
"generationConfig": map[string]any{
"temperature": 0.1,
},
}
if withSearch {
payload["tools"] = []map[string]any{
{"google_search": map[string]any{}},
}
}
rawBody, err := json.Marshal(payload)
if err != nil {
return nil, err
}
endpoint := fmt.Sprintf("https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s", model, apiKey)
httpReq, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(rawBody))
if err != nil {
return nil, err
}
httpReq.Header.Set("Content-Type", "application/json")

client := &http.Client{Timeout: 22 * time.Second}
resp, err := client.Do(httpReq)
if err != nil {
return nil, err
}
defer resp.Body.Close()
if resp.StatusCode != http.StatusOK {
return nil, fmt.Errorf("gemini status %d", resp.StatusCode)
}
var gemResp struct {
Candidates []struct {
Content struct {
Parts []struct {
Text string `json:"text"`
} `json:"parts"`
} `json:"content"`
} `json:"candidates"`
}
if err := json.NewDecoder(resp.Body).Decode(&gemResp); err != nil {
return nil, err
}
if len(gemResp.Candidates) == 0 || len(gemResp.Candidates[0].Content.Parts) == 0 {
return nil, fmt.Errorf("empty gemini response")
}
var combined strings.Builder
for _, p := range gemResp.Candidates[0].Content.Parts {
combined.WriteString(p.Text)
}
objText := extractJSONObject(combined.String())
if objText == "" {
return nil, fmt.Errorf("no JSON object in response")
}
var ev TrialEvent
if err := json.Unmarshal([]byte(objText), &ev); err != nil {
return nil, err
}
if strings.TrimSpace(ev.Title) == "" {
return nil, fmt.Errorf("missing extracted title")
}
if strings.TrimSpace(ev.RegistrationURL) == "" {
ev.RegistrationURL = targetURL
}
if strings.TrimSpace(ev.RegistrationSite) == "" {
ev.RegistrationSite = detectRegSite(ev.RegistrationURL)
}
if ev.State == "" {
ev.State = extractStateFromLocation(ev.CityState)
}
if len(ev.SportsOffered) == 0 {
ev.SportsOffered = inferSportsFromTitleOrHint(ev.Title+" "+ev.HostClub, hintSport)
}
if ev.ID == "" {
ev.ID = fmt.Sprintf("url-%d", time.Now().UnixMilli())
}
if ev.AIMatchReason == "" {
ev.AIMatchReason = "Extracted from pasted event link."
}
return &ev, nil
}

if ev, err := callOnce(true); err == nil && ev != nil {
return ev, nil
}
return callOnce(false)
}

func registerTrialFromURLRoute(mux *http.ServeMux) {
mux.HandleFunc("POST /api/v1/trials/from-url", func(w http.ResponseWriter, r *http.Request) {
var req trialFromURLRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}
rawURL := strings.TrimSpace(req.URL)
parsed, err := url.ParseRequestURI(rawURL)
if err != nil || (parsed.Scheme != "http" && parsed.Scheme != "https") || parsed.Host == "" {
http.Error(w, "please provide a valid http or https event URL", http.StatusBadRequest)
return
}

slugTitle, akcEventNum := parseURLSlugHints(parsed)
snippet := fetchRichEventPageContext(r.Context(), rawURL)

var created *TrialEvent
if apiKey := resolveGeminiAPIKey(); apiKey != "" {
aiCtx, aiCancel := context.WithTimeout(r.Context(), 25*time.Second)
defer aiCancel()
if extracted, aiErr := extractEventFromURLWithGemini(aiCtx, apiKey, rawURL, slugTitle, akcEventNum, snippet, req.State, req.Sport); aiErr == nil && extracted != nil {
created = extracted
}
}

host := strings.TrimPrefix(strings.ToLower(parsed.Hostname()), "www.")
if created == nil {
title := slugTitle
if title != "" && akcEventNum != "" {
title = fmt.Sprintf("%s (AKC #%s)", slugTitle, akcEventNum)
} else if title == "" {
title = fmt.Sprintf("Event Link (%s)", host)
}
hostClub := firstNonEmpty(slugTitle, host)
sports := inferSportsFromTitleOrHint(title, req.Sport)
created = &TrialEvent{
ID:               fmt.Sprintf("url-%d", time.Now().UnixMilli()),
Title:            title,
HostClub:         hostClub,
CityState:        "Verify Venue on Event Page",
State:            "",
DateRange:        "Verify Dates on Event Page",
ClosesIn:         "Check Premium / Entry Status",
SportsOffered:    sports,
NeededForDogs:    matchDogsForSports(req.Dogs, sports),
AIMatchReason:    "Parsed from event URL slug; confirm venue and closing date on the event page.",
RegistrationSite: detectRegSite(rawURL),
RegistrationURL:  rawURL,
}
} else if len(created.NeededForDogs) == 0 && len(req.Dogs) > 0 {
created.NeededForDogs = matchDogsForSports(req.Dogs, created.SportsOffered)
}

alive, linkStatus := probeSingleURL(r.Context(), created.RegistrationURL)
recordDomainFromURL(r.Context(), rawURL, created.HostClub, created.State, created.SportsOffered)

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"event":         created,
"link_verified": alive,
"link_status":   linkStatus,
})
})
}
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
case strings.Contains(lowerSite, "showdogcentral"):
return "https://showdogcentral.com/events"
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
