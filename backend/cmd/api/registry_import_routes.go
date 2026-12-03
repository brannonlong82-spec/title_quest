package main

import (
"encoding/json"
"html"
"io"
"net/http"
"net/url"
"regexp"
"strings"
"time"

"github.com/google/uuid"
)

type RegistryImportRequest struct {
SourceSystem    string `json:"source_system"`
SourceReference string `json:"source_reference"`
DogID           string `json:"dog_id,omitempty"`
RawContent      string `json:"raw_content"`
}

type FetchURLRequest struct {
URL          string `json:"url"`
SourceSystem string `json:"source_system"`
DogID        string `json:"dog_id,omitempty"`
}

type ImportedHealthItem struct {
ID              string     `json:"id"`
DogID           string     `json:"dog_id"`
Category        string     `json:"category"`
Title           string     `json:"title"`
ResultValue     string     `json:"result_value"`
RegistryNumber  string     `json:"registry_number"`
RecordedDate    string     `json:"recorded_date"`
ExpiresDate     string     `json:"expires_date,omitempty"`
SourceSystem    string     `json:"source_system"`
SourceReference string     `json:"source_reference"`
ImportedAt      *time.Time `json:"imported_at"`
}

func stripHTMLToText(rawHTML string) string {
scriptRe := regexp.MustCompile(`(?is)<(script|style|noscript)[^>]*>.*?</(script|style|noscript)>`)
clean := scriptRe.ReplaceAllString(rawHTML, " ")

blockRe := regexp.MustCompile(`(?i)</?(tr|p|div|br|li|h[1-6]|td|th)[^>]*>`)
clean = blockRe.ReplaceAllString(clean, "\n")

tagRe := regexp.MustCompile(`<[^>]+>`)
clean = tagRe.ReplaceAllString(clean, " ")
clean = html.UnescapeString(clean)

var lines []string
spaceRe := regexp.MustCompile(`[ \t]+`)
for _, line := range strings.Split(clean, "\n") {
trimmed := strings.TrimSpace(spaceRe.ReplaceAllString(line, " "))
if trimmed != "" {
lines = append(lines, trimmed)
}
}
return strings.Join(lines, "\n")
}

func registerRegistryImportRoutes(mux *http.ServeMux) {
// Live Server-Side URL Fetcher for Public Dog Pages (K9-Data, OFA direct links, Embark public profiles, etc.)
mux.HandleFunc("POST /api/v1/import/fetch-url", func(w http.ResponseWriter, r *http.Request) {
var req FetchURLRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

targetURL := strings.TrimSpace(req.URL)
if !strings.HasPrefix(strings.ToLower(targetURL), "http") {
targetURL = "https://" + targetURL
}
parsedURI, err := url.Parse(targetURL)
if err != nil || parsedURI.Host == "" {
http.Error(w, "please enter a valid https:// URL", http.StatusBadRequest)
return
}

client := &http.Client{Timeout: 12 * time.Second}
httpReq, err := http.NewRequestWithContext(r.Context(), http.MethodGet, targetURL, nil)
if err != nil {
http.Error(w, "invalid URL request", http.StatusBadRequest)
return
}
httpReq.Header.Set("User-Agent", "Mozilla/5.0 (compatible; TitleQuestImporter/1.0)")

resp, err := client.Do(httpReq)
if err != nil {
http.Error(w, "could not reach that URL: "+err.Error(), http.StatusBadGateway)
return
}
defer resp.Body.Close()

bodyBytes, err := io.ReadAll(io.LimitReader(resp.Body, 2*1024*1024))
if err != nil {
http.Error(w, "failed reading page response", http.StatusBadGateway)
return
}

plainText := stripHTMLToText(string(bodyBytes))
sys := strings.ToLower(strings.TrimSpace(req.SourceSystem))
if sys == "" || sys == "custom_web" {
sys = parsedURI.Host
}

now := time.Now().UTC()
parsed := parseMultiSourceContent(sys, targetURL, plainText)
parsed["raw_text"] = plainText
parsed["source_system"] = sys
parsed["source_reference"] = targetURL
parsed["imported_at"] = now

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(parsed)
})

mux.HandleFunc("POST /api/v1/import/registry", func(w http.ResponseWriter, r *http.Request) {
var req RegistryImportRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

sys := strings.ToLower(strings.TrimSpace(req.SourceSystem))
if sys == "" {
sys = "akc_org"
}
ref := strings.TrimSpace(req.SourceReference)
now := time.Now().UTC()

parsed := parseMultiSourceContent(sys, ref, req.RawContent)
parsed["source_system"] = sys
parsed["source_reference"] = ref
parsed["imported_at"] = now

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(parsed)
})
}

func parseMultiSourceContent(sourceSystem, sourceRef, text string) map[string]any {
res := map[string]any{
"record_type":     "dog_profile",
"call_name":       "",
"registered_name": "",
"akc_number":      "",
"microchip":       "",
"breed":           "",
"sex":             "F",
"sire_name":       "",
"dam_name":        "",
"chic_number":     "",
"ofa_url":         "",
"k9data_url":      "",
"health_records":  []ImportedHealthItem{},
}

akcRe := regexp.MustCompile(`\b([A-Z]{2}\d{6,8})\b`)
if m := akcRe.FindStringSubmatch(strings.ToUpper(text)); len(m) > 1 {
res["akc_number"] = m[1]
}

chipRe := regexp.MustCompile(`\b(9\d{14})\b`)
if m := chipRe.FindStringSubmatch(text); len(m) > 1 {
res["microchip"] = m[1]
}

chicRe := regexp.MustCompile(`(?i)CHIC\s*#?:?\s*(\d{5,8})`)
if m := chicRe.FindStringSubmatch(text); len(m) > 1 {
res["chic_number"] = m[1]
}

for _, line := range strings.Split(text, "\n") {
clean := strings.TrimSpace(line)
lower := strings.ToLower(clean)
if strings.HasPrefix(lower, "sire:") || strings.HasPrefix(lower, "sire ") {
res["sire_name"] = strings.TrimSpace(strings.TrimPrefix(strings.TrimPrefix(clean, "Sire:"), "Sire"))
} else if strings.HasPrefix(lower, "dam:") || strings.HasPrefix(lower, "dam ") {
res["dam_name"] = strings.TrimSpace(strings.TrimPrefix(strings.TrimPrefix(clean, "Dam:"), "Dam"))
} else if strings.HasPrefix(lower, "registered name:") || strings.HasPrefix(lower, "dog name:") || strings.HasPrefix(lower, "name:") {
idx := strings.Index(clean, ":")
if idx >= 0 {
res["registered_name"] = strings.TrimSpace(clean[idx+1:])
}
} else if strings.HasPrefix(lower, "call name:") {
res["call_name"] = strings.TrimSpace(clean[10:])
} else if strings.HasPrefix(lower, "breed:") {
res["breed"] = strings.TrimSpace(clean[6:])
}
}

now := time.Now().UTC()
var health []ImportedHealthItem

ofaPatterns := []struct {
Label string
Re    *regexp.Regexp
}{
{"OFA Hips", regexp.MustCompile(`(?i)Hips?\s*[:\-]\s*([^\n]{3,60})`)},
{"OFA Elbows", regexp.MustCompile(`(?i)Elbows?\s*[:\-]\s*([^\n]{3,60})`)},
{"OFA Eyes (CAER)", regexp.MustCompile(`(?i)Eyes?\s*[:\-]\s*([^\n]{3,60})`)},
{"OFA Cardiac", regexp.MustCompile(`(?i)(?:Cardiac|Heart)\s*[:\-]\s*([^\n]{3,60})`)},
{"MDR1 Genetic Test", regexp.MustCompile(`(?i)MDR1\s*[:\-]\s*([^\n]{3,40})`)},
}

for _, pat := range ofaPatterns {
if m := pat.Re.FindStringSubmatch(text); len(m) > 1 {
health = append(health, ImportedHealthItem{
ID:              uuid.New().String(),
Category:        "ofa_clearance",
Title:           pat.Label,
ResultValue:     strings.TrimSpace(m[1]),
RecordedDate:    now.Format("2006-01-02"),
SourceSystem:    sourceSystem,
SourceReference: sourceRef,
ImportedAt:      &now,
})
}
}

vaxPatterns := []struct {
Label string
Re    *regexp.Regexp
}{
{"Rabies Vaccine", regexp.MustCompile(`(?i)Rabies\s*[:\-]\s*([^\n]{3,60})`)},
{"DHPP / Distemper", regexp.MustCompile(`(?i)(?:DHPP|DAPP|Distemper)\s*[:\-]\s*([^\n]{3,60})`)},
{"Bordetella", regexp.MustCompile(`(?i)Bordetella\s*[:\-]\s*([^\n]{3,60})`)},
{"Heartworm / Tick Test", regexp.MustCompile(`(?i)(?:Heartworm|4Dx)\s*[:\-]\s*([^\n]{3,60})`)},
}

for _, pat := range vaxPatterns {
if m := pat.Re.FindStringSubmatch(text); len(m) > 1 {
health = append(health, ImportedHealthItem{
ID:              uuid.New().String(),
Category:        "vaccine",
Title:           pat.Label,
ResultValue:     strings.TrimSpace(m[1]),
RecordedDate:    now.Format("2006-01-02"),
SourceSystem:    sourceSystem,
SourceReference: sourceRef,
ImportedAt:      &now,
})
}
}

if strings.Contains(strings.ToLower(sourceRef), "ofa.org") {
res["ofa_url"] = sourceRef
} else if strings.Contains(strings.ToLower(sourceRef), "k9data") || strings.Contains(strings.ToLower(sourceRef), "k9-data") {
res["k9data_url"] = sourceRef
}

res["health_records"] = health
return res
}