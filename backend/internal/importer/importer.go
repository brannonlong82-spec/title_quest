package importer

import (
"bufio"
"context"
"encoding/json"
"fmt"
"io"
"net/http"
"os"
"strings"
"time"

"github.com/jackc/pgx/v5/pgxpool"
)

// ImportedTrial represents a normalized trial record from any external feed or club calendar
type ImportedTrial struct {
AKCEventNumber    string     `json:"akc_event_number"`
Title             string     `json:"title"`
HostClub          string     `json:"host_club"`
City              string     `json:"city"`
State             string     `json:"state"`
VenueAddress      string     `json:"venue_address"`
Latitude          float64    `json:"latitude"`
Longitude         float64    `json:"longitude"`
StartDate         string     `json:"start_date"` // YYYY-MM-DD
EndDate           string     `json:"end_date"`   // YYYY-MM-DD
EntriesOpenAt     *time.Time `json:"entries_open_at,omitempty"`
EntriesCloseAt    *time.Time `json:"entries_close_at,omitempty"`
RegistrationURL   string     `json:"registration_url"`
SecretaryEmail    string     `json:"secretary_email"`
SportsOffered     []string   `json:"sports_offered"` // e.g. ["conformation", "agility", "rally"]
JudgePanel        []string   `json:"judge_panel"`
IsFeaturedSponsor bool       `json:"is_featured_sponsor"`
}

type SyncStats struct {
Fetched  int
Upserted int
Skipped  int
}

// FetchJSONFeed downloads or reads a local JSON array of ImportedTrial items
func FetchJSONFeed(ctx context.Context, source string) ([]ImportedTrial, error) {
var raw []byte
var err error

if strings.HasPrefix(source, "http://") || strings.HasPrefix(source, "https://") {
req, err := http.NewRequestWithContext(ctx, http.MethodGet, source, nil)
if err != nil {
return nil, err
}
req.Header.Set("User-Agent", "TitleQuest-EventSync/1.0 (+https://titlequestapp.com)")
client := &http.Client{Timeout: 20 * time.Second}
resp, err := client.Do(req)
if err != nil {
return nil, fmt.Errorf("http get %s: %w", source, err)
}
defer resp.Body.Close()
if resp.StatusCode != http.StatusOK {
return nil, fmt.Errorf("unexpected status %d from %s", resp.StatusCode, source)
}
raw, err = io.ReadAll(resp.Body)
if err != nil {
return nil, err
}
} else {
raw, err = os.ReadFile(source)
if err != nil {
return nil, fmt.Errorf("read file %s: %w", source, err)
}
}

var trials []ImportedTrial
if err := json.Unmarshal(raw, &trials); err != nil {
return nil, fmt.Errorf("decode trial JSON: %w", err)
}
return trials, nil
}

// FetchICalFeed parses a standard club .ics calendar feed into normalized ImportedTrial records
func FetchICalFeed(ctx context.Context, feedURL, defaultClub, defaultState string, defaultSports []string) ([]ImportedTrial, error) {
req, err := http.NewRequestWithContext(ctx, http.MethodGet, feedURL, nil)
if err != nil {
return nil, err
}
req.Header.Set("User-Agent", "TitleQuest-EventSync/1.0 (+https://titlequestapp.com)")
client := &http.Client{Timeout: 20 * time.Second}
resp, err := client.Do(req)
if err != nil {
return nil, err
}
defer resp.Body.Close()

var trials []ImportedTrial
var curr *ImportedTrial
scanner := bufio.NewScanner(resp.Body)

for scanner.Scan() {
line := strings.TrimSpace(scanner.Text())
switch {
case line == "BEGIN:VEVENT":
curr = &ImportedTrial{
HostClub:      defaultClub,
State:         defaultState,
SportsOffered: defaultSports,
}
case line == "END:VEVENT" && curr != nil:
if curr.Title != "" && curr.StartDate != "" {
if curr.EndDate == "" {
curr.EndDate = curr.StartDate
}
trials = append(trials, *curr)
}
curr = nil
case curr != nil && strings.HasPrefix(line, "UID:"):
curr.AKCEventNumber = strings.TrimPrefix(line, "UID:")
case curr != nil && strings.HasPrefix(line, "SUMMARY:"):
curr.Title = strings.TrimPrefix(line, "SUMMARY:")
case curr != nil && strings.HasPrefix(line, "URL:"):
curr.RegistrationURL = strings.TrimPrefix(line, "URL:")
case curr != nil && strings.HasPrefix(line, "LOCATION:"):
curr.VenueAddress = strings.TrimPrefix(line, "LOCATION:")
parts := strings.Split(curr.VenueAddress, ",")
if len(parts) >= 2 {
curr.City = strings.TrimSpace(parts[len(parts)-2])
}
case curr != nil && strings.HasPrefix(line, "DTSTART"):
val := extractICalDate(line)
if val != "" {
curr.StartDate = val
}
case curr != nil && strings.HasPrefix(line, "DTEND"):
val := extractICalDate(line)
if val != "" {
curr.EndDate = val
}
}
}
return trials, scanner.Err()
}

func extractICalDate(line string) string {
idx := strings.Index(line, ":")
if idx == -1 || idx+1 >= len(line) {
return ""
}
raw := strings.TrimSpace(line[idx+1:])
if len(raw) >= 8 {
return fmt.Sprintf("%s-%s-%s", raw[0:4], raw[4:6], raw[6:8])
}
return ""
}

// UpsertTrials writes imported trials into PostgreSQL + PostGIS idempotently
func UpsertTrials(ctx context.Context, pool *pgxpool.Pool, trials []ImportedTrial) (SyncStats, error) {
stats := SyncStats{Fetched: len(trials)}

for _, t := range trials {
if strings.TrimSpace(t.Title) == "" || strings.TrimSpace(t.StartDate) == "" {
stats.Skipped++
continue
}
if t.AKCEventNumber == "" {
// Deterministic fallback key from title + start date
t.AKCEventNumber = strings.ToLower(strings.ReplaceAll(t.Title+"_"+t.StartDate, " ", "_"))
}
if t.EndDate == "" {
t.EndDate = t.StartDate
}
if len(t.SportsOffered) == 0 {
t.SportsOffered = []string{"other"}
}

judgesJSON, err := json.Marshal(t.JudgePanel)
if err != nil {
return stats, err
}

query := `
INSERT INTO events (
akc_event_number, title, host_club, city, state, venue_address,
location, start_date, end_date, entries_open_at, entries_close_at,
registration_url, secretary_email, sports_offered, judge_panel, is_featured_sponsor
) VALUES (
$1, $2, $3, $4, $5, $6,
CASE WHEN $7::float8 != 0 AND $8::float8 != 0
     THEN ST_SetSRID(ST_MakePoint($8, $7), 4326)::geography
     ELSE NULL
END,
$9::date, $10::date, $11, $12,
$13, $14, $15::sport_category[], $16::jsonb, $17
)
ON CONFLICT (akc_event_number) DO UPDATE SET
title = EXCLUDED.title,
host_club = EXCLUDED.host_club,
city = EXCLUDED.city,
state = EXCLUDED.state,
venue_address = EXCLUDED.venue_address,
location = COALESCE(EXCLUDED.location, events.location),
start_date = EXCLUDED.start_date,
end_date = EXCLUDED.end_date,
entries_open_at = EXCLUDED.entries_open_at,
entries_close_at = EXCLUDED.entries_close_at,
registration_url = EXCLUDED.registration_url,
secretary_email = EXCLUDED.secretary_email,
sports_offered = EXCLUDED.sports_offered,
judge_panel = EXCLUDED.judge_panel
`

_, err = pool.Exec(ctx, query,
t.AKCEventNumber, t.Title, t.HostClub, t.City, t.State, t.VenueAddress,
t.Latitude, t.Longitude, t.StartDate, t.EndDate, t.EntriesOpenAt, t.EntriesCloseAt,
t.RegistrationURL, t.SecretaryEmail, t.SportsOffered, string(judgesJSON), t.IsFeaturedSponsor,
)
if err != nil {
return stats, fmt.Errorf("upsert event %s (%s): %w", t.AKCEventNumber, t.Title, err)
}
stats.Upserted++
}

return stats, nil
}