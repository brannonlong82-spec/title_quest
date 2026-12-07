package main

import (
"bytes"
"context"
"encoding/json"
"fmt"
"io"
"net/http"
"net/url"
"os"
"path/filepath"
"sort"
"strings"
"sync"
"time"
)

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
Domain      string  `json:"domain"`
Label       string  `json:"label"`
TrustScore  float64 `json:"trust_score"`
RawFound    int     `json:"raw_found"`
UniqueAdded int     `json:"unique_added"`
MergedDups  int     `json:"merged_dups"`
Status      string  `json:"status"`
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
)

func sourcesStorePath() string {
if p := strings.TrimSpace(os.Getenv("EVENT_AGENT_SOURCES_FILE")); p != "" {
return p
}
return filepath.Join(".", "data", "event_finder_sources.json")
}

func defaultSeedSites() []LearnedSiteSource {
now := time.Now().UTC()
seeds := []struct {
domain  string
url     string
label   string
sports  []string
regions []string
score   float64
}{
{"webapps.akc.org", "https://webapps.akc.org/event-search/", "AKC Event Search", []string{"conformation", "agility", "rally", "obedience", "scent_work", "fast_cat"}, []string{"northeast", "mid_atlantic_southeast", "south_central", "midwest", "west"}, 1.35},
{"infodog.com", "https://www.infodog.com/show/state_shows.htm", "InfoDog / MB-F", []string{"conformation", "obedience", "rally"}, []string{"midwest", "mid_atlantic_southeast", "northeast"}, 1.25},
{"barayevents.com", "https://barayevents.com/entered-shows", "BaRay Events", []string{"conformation", "obedience", "rally"}, []string{"west", "south_central", "midwest"}, 1.20},
{"perfdog.com", "https://app.perfdog.com/events", "PerfDog Trials", []string{"agility", "rally", "obedience", "scent_work"}, []string{"northeast", "mid_atlantic_southeast", "south_central", "midwest", "west"}, 1.25},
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

func ensureSourcesLoadedLocked() {
if agentLoaded {
return
}
agentLoaded = true
path := sourcesStorePath()
raw, err := os.ReadFile(path)
if err == nil && len(raw) > 0 {
var list []LearnedSiteSource
if json.Unmarshal(raw, &list) == nil && len(list) > 0 {
agentSources = list
return
}
}
agentSources = defaultSeedSites()
persistSourcesLocked()
}

func persistSourcesLocked() {
path := sourcesStorePath()
_ = os.MkdirAll(filepath.Dir(path), 0o755)
if b, err := json.MarshalIndent(agentSources, "", "  "); err == nil {
_ = os.WriteFile(path, b, 0o600)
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

func geographicProminenceBonus(s LearnedSiteSource, state string, origin string) float64 {
stUpper := strings.ToUpper(strings.TrimSpace(state))
if stUpper == "ALL" {
stUpper = ""
}
if stUpper == "" && strings.Contains(origin, ",") {
parts := strings.Split(origin, ",")
cand := strings.ToUpper(strings.TrimSpace(parts[len(parts)-1]))
if len(cand) == 2 {
stUpper = cand
}
}
if stUpper == "" {
return 0
}

bonus := 0.0
if strings.EqualFold(strings.TrimSpace(s.StateHint), stUpper) {
bonus += 0.85
}
reg := regionForState(stUpper)
if reg != "" && containsFold(s.RegionsHint, reg) {
bonus += 0.45
}
if reg == "midwest" && (strings.Contains(s.Domain, "infodog") || strings.Contains(s.Domain, "foytrent")) {
bonus += 0.25
}
if reg == "south_central" && strings.Contains(s.Domain, "onofrio") {
bonus += 0.30
}
if reg == "west" && strings.Contains(s.Domain, "baray") {
bonus += 0.20
}
return bonus
}

func rankSitesForQueryWithOriginLocked(sportsNeeded []string, state string, origin string, maxSites int) []LearnedSiteSource {
ensureSourcesLoadedLocked()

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
sc += geographicProminenceBonus(s, state, origin)
for _, sp := range sportsNeeded {
if containsFold(s.SportsHint, sp) {
sc += 0.25
}
}
ranked = append(ranked, scored{site: s, score: sc})
}

sort.Slice(ranked, func(i, j int) bool {
if ranked[i].score != ranked[j].score {
return ranked[i].score > ranked[j].score
}
return ranked[i].site.Domain < ranked[j].site.Domain
})

if maxSites <= 0 || maxSites > len(ranked) {
maxSites = len(ranked)
}
out := make([]LearnedSiteSource, 0, maxSites)
for i := 0; i < maxSites; i++ {
out = append(out, ranked[i].site)
}
return out
}

func fetchSiteSnippet(ctx context.Context, targetURL string) string {
client := &http.Client{Timeout: 7 * time.Second}
req, err := http.NewRequestWithContext(ctx, http.MethodGet, targetURL, nil)
if err != nil {
return ""
}
req.Header.Set("User-Agent", "Mozilla/5.0 (compatible; TitleQuestAgent/1.0)")
resp, err := client.Do(req)
if err != nil {
return ""
}
defer resp.Body.Close()
if resp.StatusCode < 200 || resp.StatusCode >= 300 {
return ""
}
body, err := io.ReadAll(io.LimitReader(resp.Body, 512*1024))
if err != nil {
return ""
}
return stripHTMLToText(string(body))
}

func searchSingleSiteWithGemini(ctx context.Context, apiKey string, site LearnedSiteSource, req AgentSearchRequest, pageSnippet string) ([]TrialEvent, error) {
model := readEnvValue("GEMINI_MODEL")
if model == "" {
model = "gemini-3.1-flash-lite"
}
today := time.Now().Format("January 2, 2006")
locationText := strings.TrimSpace(req.OriginLocation)
if req.State != "" && !strings.EqualFold(req.State, "ALL") {
if locationText != "" {
locationText = fmt.Sprintf("%s (State: %s)", locationText, strings.ToUpper(req.State))
} else {
locationText = "State: " + strings.ToUpper(req.State)
}
}
if locationText == "" {
locationText = "United States"
}

sportsList := strings.Join(req.SportsNeeded, ", ")
if strings.TrimSpace(sportsList) == "" {
sportsList = "all dog sports (conformation, agility, rally, obedience, scent_work, fast_cat)"
}

distClause := "any distance"
if req.MaxMiles > 0 {
distClause = fmt.Sprintf("within ~%d miles of %s", req.MaxMiles, locationText)
}

snippetSection := ""
if strings.TrimSpace(pageSnippet) != "" {
snippetSection = fmt.Sprintf("\nFetched page text excerpt from %s:\n%s\n", site.StartURL, pageSnippet)
}

prompt := fmt.Sprintf("Today is %s. Perform a targeted search ONLY on website \"%s\" (start URL: %s) for upcoming dog shows/trials after %s.\nTarget location/filter: %s, %s.\nSports / legs needed: %s.\n%s\nUse Google Search scoped to site:%s when helpful. Do NOT invent fake events; only return events grounded in actual search results or the fetched page text for %s.\nReturn ONLY a valid JSON array of up to 5 objects:\n[\n  {\n    \"id\": \"site-ev-1\",\n    \"title\": \"Event Name\",\n    \"host_club\": \"Club Name\",\n    \"city_state\": \"City, ST\",\n    \"date_range\": \"Dates\",\n    \"closes_in\": \"Closing info\",\n    \"distance_miles\": 0,\n    \"sports_offered\": [\"agility\"],\n    \"judges\": [],\n    \"registration_site\": \"%s\",\n    \"registration_url\": \"https://...\",\n    \"is_major_cluster\": false,\n    \"ai_match_reason\": \"Why it matches the target site and needed sports/legs\"\n  }\n]", today, site.Domain, site.StartURL, today, locationText, distClause, sportsList, snippetSection, site.Domain, site.Domain, site.Label)

payload := map[string]any{
"contents": []map[string]any{
{"role": "user", "parts": []map[string]string{{"text": prompt}}},
},
"tools": []map[string]any{
{"google_search": map[string]any{}},
},
"generationConfig": map[string]any{
"temperature": 0.2,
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

client := &http.Client{Timeout: 25 * time.Second}
resp, err := client.Do(httpReq)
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
for i := range events {
if strings.TrimSpace(events[i].ID) == "" {
events[i].ID = fmt.Sprintf("%s-%d", strings.ReplaceAll(site.Domain, ".", "-"), i+1)
}
events[i].RegistrationURL = normalizeRegistrationURL(site.Label, events[i].RegistrationURL)
if strings.TrimSpace(events[i].RegistrationSite) == "" {
events[i].RegistrationSite = site.Label
}
events[i].NeededForDogs = matchDogsForSports(req.Dogs, events[i].SportsOffered)
}
return events, nil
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
if tNorm != "" && dNorm != "" {
for idx, existing := range merged {
exT := strings.ToLower(strings.Join(strings.Fields(existing.Title), " "))
exD := strings.ToLower(strings.Join(strings.Fields(dashNorm.Replace(existing.DateRange)), " "))
if exT == tNorm && exD == dNorm {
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
headReq.Header.Set("User-Agent", "Mozilla/5.0 (compatible; TitleQuestLinkChecker/1.0)")
if resp, hErr := client.Do(headReq); hErr == nil {
_ = resp.Body.Close()
if resp.StatusCode >= 200 && resp.StatusCode < 400 {
return true, fmt.Sprintf("%d", resp.StatusCode)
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
getReq.Header.Set("User-Agent", "Mozilla/5.0 (compatible; TitleQuestLinkChecker/1.0)")
resp, doErr := client.Do(getReq)
if doErr != nil {
return false, "unreachable"
}
defer resp.Body.Close()
_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, 4096))

if resp.StatusCode >= 200 && resp.StatusCode < 400 {
return true, fmt.Sprintf("%d", resp.StatusCode)
}
return false, fmt.Sprintf("http_%d", resp.StatusCode)
}

func verifyEventLinks(ctx context.Context, events []AgentEventResult) ([]AgentEventResult, int) {
if len(events) == 0 {
return events, 0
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

candidates := make([]string, 0, 1+len(item.AlternateURLs))
if strings.TrimSpace(item.RegistrationURL) != "" {
candidates = append(candidates, strings.TrimSpace(item.RegistrationURL))
}
for _, alt := range item.AlternateURLs {
a := strings.TrimSpace(alt)
if a != "" && !containsFold(candidates, a) {
candidates = append(candidates, a)
}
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
for i := range agentSources {
rep, ok := byDomain[strings.ToLower(agentSources[i].Domain)]
if !ok {
continue
}
agentSources[i].LastStatus = rep.Status
agentSources[i].LastSearched = now
isPortalFallback := strings.HasPrefix(rep.Status, "portal_link_only")
delta := 0.0
if !isPortalFallback {
agentSources[i].EventsFound += rep.RawFound
agentSources[i].UniqueWins += rep.UniqueAdded
agentSources[i].DupHits += rep.MergedDups
delta = float64(rep.UniqueAdded)*0.12 - float64(rep.MergedDups)*0.03
if rep.RawFound == 0 {
delta -= 0.05
}
}
nextScore := agentSources[i].TrustScore + delta
if nextScore < 0.25 {
nextScore = 0.25
} else if nextScore > 5.0 {
nextScore = 5.0
}
agentSources[i].TrustScore = nextScore
}
persistSourcesLocked()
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
if strings.Contains(closeLower, "soon") || strings.Contains(closeLower, "today") || strings.Contains(closeLower, "closes") {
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
DayLabel:        dayLabel,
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

func registerSmartEventAgentRoutes(mux *http.ServeMux) {
mux.HandleFunc("GET /api/v1/trials/agent/sources", func(w http.ResponseWriter, r *http.Request) {
agentMu.Lock()
ensureSourcesLoadedLocked()
out := append([]LearnedSiteSource(nil), agentSources...)
agentMu.Unlock()

sort.Slice(out, func(i, j int) bool {
return out[i].TrustScore > out[j].TrustScore
})

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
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
persistSourcesLocked()
agentMu.Unlock()

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"source":  saved,
"updated": updated,
})
})

mux.HandleFunc("POST /api/v1/trials/agent/feedback", func(w http.ResponseWriter, r *http.Request) {
var fb siteFeedbackPayload
if err := json.NewDecoder(r.Body).Decode(&fb); err != nil || strings.TrimSpace(fb.Domain) == "" {
http.Error(w, "domain is required", http.StatusBadRequest)
return
}
dom := strings.ToLower(strings.TrimPrefix(strings.TrimSpace(fb.Domain), "www."))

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
break
}
}
persistSourcesLocked()
agentMu.Unlock()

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
sites := rankSitesForQueryWithOriginLocked(req.SportsNeeded, req.State, req.OriginLocation, req.MaxSites)
agentMu.Unlock()

apiKey := resolveGeminiAPIKey()
ctx, cancel := context.WithTimeout(r.Context(), 35*time.Second)
defer cancel()

type siteJobOut struct {
domain string
events []TrialEvent
status string
}

const workerCount = 3
jobs := make(chan LearnedSiteSource, len(sites))
resultsCh := make(chan siteJobOut, len(sites))

var wg sync.WaitGroup
for i := 0; i < workerCount; i++ {
wg.Add(1)
go func() {
defer wg.Done()
for s := range jobs {
sCtx, sCancel := context.WithTimeout(ctx, 24*time.Second)
snippet := fetchSiteSnippet(sCtx, s.StartURL)
var evs []TrialEvent
status := "ok"
if apiKey != "" {
found, err := searchSingleSiteWithGemini(sCtx, apiKey, s, req, snippet)
if err != nil {
status = "error: " + err.Error()
} else {
evs = found
status = fmt.Sprintf("searched (%d)", len(found))
}
} else {
status = "portal_link_only (no GEMINI_API_KEY)"
evs = []TrialEvent{
{
ID:               "portal-" + strings.ReplaceAll(s.Domain, ".", "-"),
Title:            fmt.Sprintf("%s Targeted Search (%s)", s.Label, s.Domain),
HostClub:         s.Label,
CityState:        firstNonEmpty(req.OriginLocation, req.State, "All Regions"),
DateRange:        "Live Calendar",
ClosesIn:         "Check Site",
SportsOffered:    firstNonEmptySlice(s.SportsHint, req.SportsNeeded),
NeededForDogs:    matchDogsForSports(req.Dogs, firstNonEmptySlice(s.SportsHint, req.SportsNeeded)),
AIMatchReason:    fmt.Sprintf("Targeted site source (%s) — ranked at trust %.2f.", s.Domain, s.TrustScore),
RegistrationSite: s.Label,
RegistrationURL:  s.StartURL,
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
deduped, deadLinksFiltered := verifyEventLinks(ctx, deduped)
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
Domain:      s.Domain,
Label:       s.Label,
TrustScore:  s.TrustScore,
RawFound:    rawN,
UniqueAdded: stPair[0],
MergedDups:  stPair[1],
Status:      statusByDomain[s.Domain],
})
}

updateSiteStatsAfterSearch(reports)

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"ai_powered":          apiKey != "",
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