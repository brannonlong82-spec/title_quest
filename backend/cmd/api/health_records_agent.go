package main

import (
"bytes"
"context"
"encoding/json"
"fmt"
"io"
"net/http"
"net/url"
"regexp"
"strings"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

var (
reOFACertCode  = regexp.MustCompile(`\b([A-Z]{2,4}-(?:CA|EL|PA|TH|EYE|DNA|LP|DM|ICH|PRA)?\d{2,8}[A-Z0-9/-]*)\b`)
reOFADetail    = regexp.MustCompile(`^([A-Z]{2,4})-(?:(CA|EL|PA|TH|EYE))?(\d+)([EGFN])?(\d{2})([MF])(?:-(VPI|PI|NOPI))?$`)
reCHICCode     = regexp.MustCompile(`(?i)\bCHIC\s*#?\s*(\d{4,8})\b`)
reNonDigits    = regexp.MustCompile(`\D+`)
reISOChip      = regexp.MustCompile(`\b(9\d{14})\b`)
reFirstHTTPURL = regexp.MustCompile(`https?://[^\s"'<>]+`)
)

type HealthAuditRequest struct {
DogID           string `json:"dog_id"`
CallName        string `json:"call_name"`
Breed           string `json:"breed"`
RegisteredName  string `json:"registered_name"`
AKCNumber       string `json:"akc_number"`
MicrochipNumber string `json:"microchip_number"`
}

type CHICChecklistItem struct {
Code        string `json:"code"`
Name        string `json:"name"`
Required    bool   `json:"required"`
Status      string `json:"status"` // met | missing | expiring_soon | expired
CertNumber  string `json:"cert_number,omitempty"`
DueDate     string `json:"next_due_date,omitempty"`
Requirement string `json:"requirement"`
}

type HealthAuditResponse struct {
DogID            string              `json:"dog_id"`
Breed            string              `json:"breed"`
CHICEligible     bool                `json:"chic_eligible"`
CHICNumber       string              `json:"chic_number,omitempty"`
CompletedCount   int                 `json:"completed_count"`
RequiredCount    int                 `json:"required_count"`
Checklist        []CHICChecklistItem `json:"checklist"`
DueAlerts        []string            `json:"due_alerts"`
IdentityWarnings []string            `json:"identity_warnings"`
SupersededCount  int                 `json:"superseded_count"`
}

type HealthAgentExtractResponse struct {
DetectedDogName   string            `json:"detected_dog_name,omitempty"`
DetectedAKCNumber string            `json:"detected_akc_number,omitempty"`
DetectedMicrochip string            `json:"detected_microchip,omitempty"`
CHICNumber        string            `json:"chic_number,omitempty"`
VendorOrClinic    string            `json:"vendor_or_clinic,omitempty"`
ExtractionNotice  string            `json:"extraction_notice,omitempty"`
IdentityWarnings  []string          `json:"identity_warnings"`
Records           []healthRecordDTO `json:"records"`
}

func decodeOFACertSummary(cert string) string {
upper := strings.ToUpper(strings.TrimSpace(cert))
m := reOFADetail.FindStringSubmatch(upper)
if len(m) == 0 {
return ""
}
ratingMap := map[string]string{
"E": "Excellent",
"G": "Good",
"F": "Fair",
"N": "Normal",
}
var parts []string
if r, ok := ratingMap[m[4]]; ok {
parts = append(parts, "OFA Rating: "+r)
}
if m[5] != "" {
parts = append(parts, "Age at Eval: "+m[5]+" mos")
}
if m[7] == "VPI" {
parts = append(parts, "Permanent ID Verified (VPI)")
} else if m[7] == "NOPI" {
parts = append(parts, "No Permanent ID (NOPI)")
}
return strings.Join(parts, " • ")
}

func normalizeHealthRecordWithAgent(rec *healthRecordDTO) {
if rec == nil {
return
}
rec.Title = strings.TrimSpace(rec.Title)
if rec.Title == "" {
rec.Title = "Health Record"
}
rec.CertNumber = strings.TrimSpace(rec.CertNumber)
rec.ResultOrStatus = strings.TrimSpace(rec.ResultOrStatus)

combined := rec.Title + " " + rec.ResultOrStatus + " " + rec.CertNumber + " " + rec.Notes
if rec.CertNumber == "" {
if m := reOFACertCode.FindStringSubmatch(strings.ToUpper(combined)); len(m) > 1 {
rec.CertNumber = m[1]
}
}
if rec.CertNumber != "" {
if decoded := decodeOFACertSummary(rec.CertNumber); decoded != "" && !strings.Contains(rec.Notes, decoded) {
if strings.TrimSpace(rec.Notes) == "" {
rec.Notes = decoded
} else {
rec.Notes = strings.TrimSpace(rec.Notes) + "\n" + decoded
}
}
}

lowType := strings.ToLower(strings.TrimSpace(rec.RecordType))
lowTitle := strings.ToLower(rec.Title)
if lowType == "" || lowType == "health_record" {
switch {
case strings.Contains(lowTitle, "ofa") || strings.Contains(lowTitle, "hip") || strings.Contains(lowTitle, "elbow") || strings.Contains(lowTitle, "caer") || strings.Contains(lowTitle, "cardiac") || strings.Contains(lowTitle, "chic") || strings.Contains(lowTitle, "patella") || strings.Contains(lowTitle, "thyroid"):
rec.RecordType = "ofa_clearance"
case strings.Contains(lowTitle, "dna") || strings.Contains(lowTitle, "embark") || strings.Contains(lowTitle, "genetic") || strings.Contains(lowTitle, "mdr1") || strings.Contains(lowTitle, "prcd") || strings.Contains(lowTitle, "ict") || strings.Contains(lowTitle, "ich") || strings.Contains(lowTitle, "eic") || strings.Contains(lowTitle, "ncl"):
rec.RecordType = "dna_panel"
case strings.Contains(lowTitle, "rabies") || strings.Contains(lowTitle, "dhpp") || strings.Contains(lowTitle, "da2pp") || strings.Contains(lowTitle, "bordetella") || strings.Contains(lowTitle, "lepto") || strings.Contains(lowTitle, "vacc") || strings.Contains(lowTitle, "titer"):
rec.RecordType = "vaccine"
default:
rec.RecordType = "vet_exam"
}
}

if rec.NextDueDate == "" && rec.AdministeredDate != "" {
if adm, err := time.Parse("2006-01-02", rec.AdministeredDate); err == nil {
switch {
case strings.Contains(lowTitle, "caer") || strings.Contains(lowTitle, "eye"):
rec.NextDueDate = adm.AddDate(1, 0, 0).Format("2006-01-02")
case (strings.Contains(lowTitle, "rabies") || strings.Contains(lowTitle, "dhpp") || strings.Contains(lowTitle, "da2pp")) && strings.Contains(lowTitle, "3"):
rec.NextDueDate = adm.AddDate(3, 0, 0).Format("2006-01-02")
case strings.Contains(lowTitle, "rabies") || strings.Contains(lowTitle, "bordetella") || strings.Contains(lowTitle, "lepto") || strings.Contains(lowTitle, "influenza") || strings.Contains(lowTitle, "heartworm") || strings.Contains(lowTitle, "4dx") || strings.Contains(lowTitle, "fecal"):
rec.NextDueDate = adm.AddDate(1, 0, 0).Format("2006-01-02")
}
}
}
}

// checkHealthIdentityMismatch only warns when a DIFFERENT microchip, AKC #, or dog name is detected.
// Documents or URLs that simply omit a microchip/AKC # do not trigger false alarms.
func checkHealthIdentityMismatch(req HealthAuditRequest, detectedAKC, detectedChip, detectedName, textBlob string) []string {
var warnings []string

if chip := strings.TrimSpace(req.MicrochipNumber); chip != "" {
expectedDigits := reNonDigits.ReplaceAllString(chip, "")
foundDigits := reNonDigits.ReplaceAllString(detectedChip, "")
if len(expectedDigits) >= 9 {
if len(foundDigits) >= 9 && foundDigits != expectedDigits {
warnings = append(warnings, fmt.Sprintf("Microchip mismatch: document lists %s, but %s has %s.", detectedChip, firstNonEmpty(req.CallName, "selected dog"), chip))
} else if len(foundDigits) == 0 {
for _, m := range reISOChip.FindAllStringSubmatch(textBlob, 4) {
if len(m) > 1 && m[1] != expectedDigits {
warnings = append(warnings, fmt.Sprintf("Microchip mismatch: document contains %s, but %s has %s.", m[1], firstNonEmpty(req.CallName, "selected dog"), chip))
break
}
}
}
}
}

if akc := strings.ToUpper(strings.TrimSpace(req.AKCNumber)); akc != "" {
detAKC := strings.ToUpper(strings.TrimSpace(detectedAKC))
if detAKC != "" && detAKC != akc && !strings.Contains(detAKC, akc) && !strings.Contains(akc, detAKC) {
warnings = append(warnings, fmt.Sprintf("AKC # mismatch: document lists %s, but %s has %s.", detAKC, firstNonEmpty(req.CallName, "selected dog"), akc))
}
}

detName := strings.TrimSpace(detectedName)
if detName != "" && (strings.TrimSpace(req.CallName) != "" || strings.TrimSpace(req.RegisteredName) != "") {
known := strings.ToLower(req.CallName + " " + req.RegisteredName)
words := strings.Fields(strings.ToLower(regexp.MustCompile(`[^a-zA-Z0-9\s]+`).ReplaceAllString(detName, " ")))
hasSignificantWords := false
matchedAnyWord := false
for _, w := range words {
if len(w) >= 3 && w != "the" && w != "for" && w != "and" && w != "dog" {
hasSignificantWords = true
if strings.Contains(known, w) {
matchedAnyWord = true
break
}
}
}
if hasSignificantWords && !matchedAnyWord {
warnings = append(warnings, fmt.Sprintf("Name check: document appears to be for \"%s\", while selected dog is %s.", detName, firstNonEmpty(req.RegisteredName, req.CallName)))
}
}

return warnings
}

func fetchHealthURLPageContext(ctx context.Context, targetURL string) string {
var sections []string
if rich := fetchRichEventPageContext(ctx, targetURL); strings.TrimSpace(rich) != "" {
sections = append(sections, rich)
}

client := &http.Client{Timeout: 10 * time.Second}
httpReq, err := http.NewRequestWithContext(ctx, http.MethodGet, targetURL, nil)
if err == nil {
httpReq.Header.Set("User-Agent", browserUserAgent)
httpReq.Header.Set("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8")
if resp, doErr := client.Do(httpReq); doErr == nil {
defer resp.Body.Close()
if resp.StatusCode >= 200 && resp.StatusCode < 400 {
if bodyBytes, rErr := io.ReadAll(io.LimitReader(resp.Body, 1536*1024)); rErr == nil {
structured := stripHTMLToText(string(bodyBytes))
if len(structured) > 12000 {
structured = structured[:12000]
}
if strings.TrimSpace(structured) != "" {
sections = append(sections, "Structured Page Lines:\n"+structured)
}
}
}
}
}
return strings.Join(sections, "\n\n")
}

func chicSpecsForBreed(breed string) []struct {
Code string
Name string
Req  string
} {
b := strings.ToLower(strings.TrimSpace(breed))
switch {
case strings.Contains(b, "golden retriever"):
return []struct {
Code string
Name string
Req  string
}{
{"HIPS", "OFA Hip Dysplasia", "OFA Hip evaluation at 24+ months"},
{"ELBOWS", "OFA Elbow Dysplasia", "OFA Elbow evaluation at 24+ months"},
{"EYES", "CAER Eye Exam", "Annual Canine Eye Registry exam"},
{"CARDIAC", "OFA Cardiac Evaluation", "Congenital cardiac clearance at 12+ months"},
}
case strings.Contains(b, "australian shepherd"):
return []struct {
Code string
Name string
Req  string
}{
{"HIPS", "OFA Hip Dysplasia", "OFA Hip evaluation at 24+ months"},
{"ELBOWS", "OFA Elbow Dysplasia", "OFA Elbow evaluation at 24+ months"},
{"EYES", "CAER Eye Exam", "Annual Canine Eye Registry exam"},
{"DNA", "HSF4 / MDR1 / DNA Panel", "Genetic/DNA clearance or panel on file"},
}
case strings.Contains(b, "border collie"):
return []struct {
Code string
Name string
Req  string
}{
{"HIPS", "OFA Hip Dysplasia", "OFA Hip evaluation at 24+ months"},
{"EYES", "CAER Eye Exam", "Annual Canine Eye Registry exam"},
{"DNA", "CEA / TNS / DNA Panel", "Genetic/DNA panel on file"},
}
case strings.Contains(b, "labrador"):
return []struct {
Code string
Name string
Req  string
}{
{"HIPS", "OFA Hip Dysplasia", "OFA Hip evaluation at 24+ months"},
{"ELBOWS", "OFA Elbow Dysplasia", "OFA Elbow evaluation at 24+ months"},
{"EYES", "CAER Eye Exam", "Annual Canine Eye Registry exam"},
{"EIC", "EIC / Genetic Clearance", "Exercise-Induced Collapse or DNA test on file"},
}
default:
return []struct {
Code string
Name string
Req  string
}{
{"HIPS", "OFA Hip Dysplasia", "OFA Hip evaluation (typically 24+ months)"},
{"EYES", "CAER Eye Exam", "Canine Eye Registry exam"},
{"CARDIAC", "OFA Cardiac Evaluation", "Cardiac clearance on file"},
}
}
}

func auditDogHealthVault(dogID, breed, akc, chip string, records []healthRecordDTO) HealthAuditResponse {
specs := chicSpecsForBreed(breed)
checklist := make([]CHICChecklistItem, 0, len(specs))
dueAlerts := []string{}
warnings := []string{}
var chicNum string
completed := 0
superseded := 0

now := time.Now().UTC()
soonCutoff := now.AddDate(0, 0, 45)

for _, rec := range records {
if chicNum == "" {
if m := reCHICCode.FindStringSubmatch(rec.Title + " " + rec.CertNumber + " " + rec.Notes); len(m) > 1 {
chicNum = m[1]
}
}
if strings.Contains(strings.ToLower(rec.Notes), "superseded") {
superseded++
}
if rec.NextDueDate != "" {
if due, err := time.Parse("2006-01-02", rec.NextDueDate); err == nil {
if due.Before(now) {
dueAlerts = append(dueAlerts, rec.Title+" expired on "+rec.NextDueDate)
} else if due.Before(soonCutoff) {
dueAlerts = append(dueAlerts, rec.Title+" due soon on "+rec.NextDueDate)
}
}
}
}

for _, sp := range specs {
status := "missing"
matchedCert := ""
matchedDue := ""

for _, rec := range records {
hay := strings.ToLower(rec.Title + " " + rec.RecordType + " " + rec.Notes)
hit := false
switch sp.Code {
case "HIPS":
hit = strings.Contains(hay, "hip")
case "ELBOWS":
hit = strings.Contains(hay, "elbow")
case "EYES":
hit = strings.Contains(hay, "caer") || strings.Contains(hay, "eye")
case "CARDIAC":
hit = strings.Contains(hay, "cardiac") || strings.Contains(hay, "heart")
case "DNA":
hit = strings.Contains(hay, "dna") || strings.Contains(hay, "genetic") || strings.Contains(hay, "embark") || strings.Contains(hay, "mdr1") || strings.Contains(hay, "cea")
case "EIC":
hit = strings.Contains(hay, "eic") || strings.Contains(hay, "dna") || strings.Contains(hay, "genetic")
}
if hit {
status = "met"
matchedCert = rec.CertNumber
matchedDue = rec.NextDueDate
if rec.NextDueDate != "" {
if due, err := time.Parse("2006-01-02", rec.NextDueDate); err == nil {
if due.Before(now) {
status = "expired"
} else if due.Before(soonCutoff) {
status = "expiring_soon"
}
}
}
break
}
}

if status == "met" || status == "expiring_soon" {
completed++
}
checklist = append(checklist, CHICChecklistItem{
Code:        sp.Code,
Name:        sp.Name,
Required:    true,
Status:      status,
CertNumber:  matchedCert,
DueDate:     matchedDue,
Requirement: sp.Req,
})
}

if (akc != "" || chip != "") && len(records) > 0 {
var combined strings.Builder
for _, r := range records {
combined.WriteString(r.Title + " " + r.CertNumber + " " + r.Notes + "\n")
}
warnings = append(warnings, checkHealthIdentityMismatch(HealthAuditRequest{
AKCNumber:       akc,
MicrochipNumber: chip,
}, "", "", "", combined.String())...)
}

return HealthAuditResponse{
DogID:            dogID,
Breed:            breed,
CHICEligible:     chicNum != "" || (len(specs) > 0 && completed >= len(specs)),
CHICNumber:       chicNum,
CompletedCount:   completed,
RequiredCount:    len(specs),
Checklist:        checklist,
DueAlerts:        dueAlerts,
IdentityWarnings: warnings,
SupersededCount:  superseded,
}
}

func extractMedicalWithGemini(ctx context.Context, apiKey string, dogCtx HealthAuditRequest, targetURL, fetchedURLText, rawText, imageBase64, mimeType string) (*HealthAgentExtractResponse, error) {
model := readEnvValue("GEMINI_VISION_MODEL")
if model == "" {
model = readEnvValue("GEMINI_MODEL")
}
if model == "" {
model = "gemini-3.5-flash-lite"
}

appNum := ""
if targetURL != "" {
if u, err := url.Parse(targetURL); err == nil {
appNum = strings.TrimSpace(u.Query().Get("appnum"))
}
}

prompt := `You are a precision veterinary, OFA health clearance, K9-Data, CHIC, and canine genetic DNA extractor.
CRITICAL ACCURACY RULE: NEVER invent, guess, or fabricate health clearances, certificate numbers, or dates. Only extract tests explicitly present in the provided text/image/webpage or verified verbatim via Google Search for the exact URL / OFA appnum / registered dog below. If no specific test results are readable, return "records": [].
Split multi-item vet invoices, vaccine histories, OFA tables, K9-Data clearances, or DNA panels into distinct structured items in "records".
For vaccines, note whether 1-year or 3-year duration applies and calculate next_due_date (YYYY-MM-DD) if shown or standard.
For OFA clearances, capture exact OFA certificate strings (e.g. GR-113404F26F-VPI, GR-EL..., GR-EYE..., GR-CA...) in cert_number and ratings (Excellent, Good, Fair, Normal, Clear, Carrier, Equivocal) in result_or_status.
Return ONLY a valid JSON object matching this exact schema (no markdown prose outside JSON):
{
  "detected_dog_name": "Registered or Call Name on document (empty if not shown)",
  "detected_akc_number": "AKC or registry number if present",
  "detected_microchip": "Microchip number if present",
  "chic_number": "CHIC number if present",
  "vendor_or_clinic": "OFA, K9-Data, Veterinary Clinic, Embark, UC Davis, etc.",
  "records": [
    {
      "record_type": "ofa_clearance | dna_panel | vaccine | vet_exam",
      "title": "Specific Test or Vaccine Name (e.g. OFA Hips, OFA Elbows, CAER Eye Exam, OFA Cardiac, Rabies 3-Yr)",
      "result_or_status": "Result, Grade, or Administered",
      "cert_number": "OFA / Cert / Lot #",
      "administered_date": "YYYY-MM-DD",
      "next_due_date": "YYYY-MM-DD or empty",
      "notes": "Evaluator, veterinarian, age at evaluation, or genetic marker details"
    }
  ]
}`

if targetURL != "" {
prompt += fmt.Sprintf("\n\nTarget Registry / Health URL: %s", targetURL)
if appNum != "" {
prompt += fmt.Sprintf("\nOFA Application Number (appnum): %s", appNum)
}
if dogCtx.RegisteredName != "" || dogCtx.AKCNumber != "" || dogCtx.CallName != "" {
prompt += fmt.Sprintf("\nSelected Dog Context (use ONLY to locate/confirm matching public records for this URL, NEVER invent tests): Call=%s | Registered=%s | Breed=%s | AKC=%s",
dogCtx.CallName, dogCtx.RegisteredName, dogCtx.Breed, dogCtx.AKCNumber)
}
}
if strings.TrimSpace(fetchedURLText) != "" {
prompt += "\n\nFetched Webpage Text:\n" + fetchedURLText
}
if strings.TrimSpace(rawText) != "" {
prompt += "\n\nUser Input Text:\n" + rawText
}

callOnce := func(withSearch bool) (*HealthAgentExtractResponse, error) {
parts := []map[string]any{{"text": prompt}}
if strings.TrimSpace(imageBase64) != "" {
mt := strings.TrimSpace(mimeType)
if mt == "" {
mt = "image/jpeg"
}
parts = append(parts, map[string]any{
"inline_data": map[string]string{
"mime_type": mt,
"data":      imageBase64,
},
})
}

genCfg := map[string]any{
"temperature": 0.1,
}
if !withSearch {
genCfg["responseMimeType"] = "application/json"
}

payload := map[string]any{
"contents": []map[string]any{
{"role": "user", "parts": parts},
},
"generationConfig": genCfg,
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

client := &http.Client{Timeout: 28 * time.Second}
resp, err := client.Do(httpReq)
if err != nil {
return nil, err
}
defer resp.Body.Close()
bodyBytes, _ := io.ReadAll(resp.Body)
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
if err := json.Unmarshal(bodyBytes, &gemResp); err != nil || len(gemResp.Candidates) == 0 {
return nil, fmt.Errorf("empty medical extraction response")
}

var combined strings.Builder
for _, p := range gemResp.Candidates[0].Content.Parts {
combined.WriteString(p.Text)
}
objStr := extractJSONObject(combined.String())
if objStr == "" {
return nil, fmt.Errorf("no JSON object returned by medical extractor")
}

var out HealthAgentExtractResponse
if err := json.Unmarshal([]byte(objStr), &out); err != nil {
return nil, err
}
return &out, nil
}

if targetURL != "" && strings.TrimSpace(imageBase64) == "" {
if res, err := callOnce(true); err == nil && res != nil && len(res.Records) > 0 {
return res, nil
}
}
return callOnce(false)
}

func registerHealthRecordsAgentRoutes(mux *http.ServeMux, repo *db.Repository) {
mux.HandleFunc("GET /api/v1/health-records/audit", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
writeJSONError(w, http.StatusUnauthorized, "unauthorized: "+err.Error())
return
}
dogID := strings.TrimSpace(r.URL.Query().Get("dog_id"))
breed := strings.TrimSpace(r.URL.Query().Get("breed"))
akc := strings.TrimSpace(r.URL.Query().Get("akc_number"))
chip := strings.TrimSpace(r.URL.Query().Get("microchip_number"))

var recs []healthRecordDTO
if repo != nil && repo.Pool() != nil {
rows, qErr := repo.Pool().Query(r.Context(), `
SELECT id::text, COALESCE(dog_id::text, ''), COALESCE(record_type, 'ofa_clearance'),
       COALESCE(title, 'Health Record'), COALESCE(result_or_status, ''),
       COALESCE(cert_number, ''), COALESCE(administered_date::text, ''),
       COALESCE(next_due_date::text, ''), COALESCE(notes, ''),
       COALESCE(source_system, ''), COALESCE(source_reference, ''),
       COALESCE(TO_CHAR(imported_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), ''),
       COALESCE(TO_CHAR(created_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), '')
FROM dog_health_records
WHERE user_id::text = $1 AND ($2 = '' OR dog_id::text = $2)
ORDER BY created_at DESC`, userID, dogID)
if qErr != nil {
writeJSONError(w, http.StatusInternalServerError, "failed to audit health records")
return
}
defer rows.Close()
for rows.Next() {
var item healthRecordDTO
if sErr := rows.Scan(
&item.ID, &item.DogID, &item.RecordType, &item.Title,
&item.ResultOrStatus, &item.CertNumber, &item.AdministeredDate,
&item.NextDueDate, &item.Notes, &item.SourceSystem, &item.SourceReference,
&item.ImportedAt, &item.CreatedAt,
); sErr == nil {
recs = append(recs, item)
}
}
} else {
memHealthMu.RLock()
if uMap, ok := memHealth[userID]; ok {
if dogID != "" {
recs = append(recs, uMap[dogID]...)
} else {
for _, list := range uMap {
recs = append(recs, list...)
}
}
}
memHealthMu.RUnlock()
}

audit := auditDogHealthVault(dogID, breed, akc, chip, recs)
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(audit)
})

mux.HandleFunc("POST /api/v1/health-records/agent/extract", func(w http.ResponseWriter, r *http.Request) {
if _, err := extractUserIDFromAuth(r, repo); err != nil {
writeJSONError(w, http.StatusUnauthorized, "unauthorized: "+err.Error())
return
}
r.Body = http.MaxBytesReader(w, r.Body, 12<<20)
var req struct {
HealthAuditRequest
RawText         string `json:"raw_text"`
ImageBase64     string `json:"image_base64"`
MimeType        string `json:"mime_type"`
SourceSystem    string `json:"source_system"`
SourceReference string `json:"source_reference"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
writeJSONError(w, http.StatusBadRequest, "invalid json payload")
return
}

cleanB64 := strings.TrimSpace(req.ImageBase64)
if idx := strings.Index(cleanB64, ","); idx != -1 && strings.Contains(cleanB64[:idx], "base64") {
cleanB64 = strings.TrimSpace(cleanB64[idx+1:])
}

apiKey := resolveGeminiAPIKey()
if apiKey == "" {
writeJSONError(w, http.StatusServiceUnavailable, "GEMINI_API_KEY is not configured")
return
}

ctx, cancel := context.WithTimeout(r.Context(), 36*time.Second)
defer cancel()

detectedURL := ""
fetchedURLText := ""
if m := reFirstHTTPURL.FindString(req.RawText); m != "" {
detectedURL = strings.TrimRight(m, ".,;)")
fetchCtx, fCancel := context.WithTimeout(ctx, 10*time.Second)
fetchedURLText = fetchHealthURLPageContext(fetchCtx, detectedURL)
fCancel()
}

extracted, err := extractMedicalWithGemini(ctx, apiKey, req.HealthAuditRequest, detectedURL, fetchedURLText, req.RawText, cleanB64, req.MimeType)
if err != nil {
writeJSONError(w, http.StatusBadGateway, "medical extraction failed: "+err.Error())
return
}

sourceRef := strings.TrimSpace(req.SourceReference)
if detectedURL != "" && (sourceRef == "" || sourceRef == "Pasted Medical Text") {
sourceRef = detectedURL
}

nowISO := time.Now().UTC().Format(time.RFC3339)
for i := range extracted.Records {
rec := &extracted.Records[i]
rec.DogID = strings.TrimSpace(req.DogID)
normAdm, _ := parseFlexibleDate(rec.AdministeredDate)
rec.AdministeredDate = normAdm
normDue, _ := parseFlexibleDate(rec.NextDueDate)
rec.NextDueDate = normDue
if extracted.VendorOrClinic != "" && !strings.Contains(rec.Notes, extracted.VendorOrClinic) {
if strings.TrimSpace(rec.Notes) == "" {
rec.Notes = "Clinic / Registry: " + extracted.VendorOrClinic
} else {
rec.Notes = "Clinic / Registry: " + extracted.VendorOrClinic + "\n" + rec.Notes
}
}
rec.SourceSystem = firstNonEmpty(req.SourceSystem, "health_agent_ocr")
rec.SourceReference = sourceRef
rec.ImportedAt = nowISO
normalizeHealthRecordWithAgent(rec)
}

if len(extracted.Records) == 0 && detectedURL != "" {
lowURL := strings.ToLower(detectedURL)
if strings.Contains(lowURL, "ofa.org") {
extracted.ExtractionNotice = "OFA's search page loads clearance tables via live browser scripts that block server reading. Open that OFA page in your browser, copy & paste the test results text into the box above (or upload a screenshot / OFA PDF certificate), and tap Analyze!"
} else {
extracted.ExtractionNotice = "This webpage loads its medical records dynamically in the browser and blocked direct server reading. Copy & paste the visible test results text from the page (or upload a screenshot/PDF) above!"
}
}

verifyBlob := req.RawText
if fetchedURLText != "" {
verifyBlob += "\n" + fetchedURLText
}
extracted.IdentityWarnings = checkHealthIdentityMismatch(
req.HealthAuditRequest,
extracted.DetectedAKCNumber,
extracted.DetectedMicrochip,
extracted.DetectedDogName,
verifyBlob,
)
if extracted.IdentityWarnings == nil {
extracted.IdentityWarnings = []string{}
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(extracted)
})
}