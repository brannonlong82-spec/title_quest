package ocr

import (
"bytes"
"context"
"encoding/json"
"fmt"
"io"
"net/http"
"os"
"strings"
"time"
)

type ExtractedHealthItem struct {
Category       string `json:"category"` // ofa_clearance, dna_panel, vaccine, vet_exam, license
Title          string `json:"title"`
ResultValue    string `json:"result_value"`
RegistryNumber string `json:"registry_number"`
RecordedDate   string `json:"recorded_date"`
ExpiresDate    string `json:"expires_date"`
ProviderName   string `json:"provider_name"`
Notes          string `json:"notes"`
}

type ExtractedAssessment struct {
Sport            string            `json:"sport"`
EventName        string            `json:"event_name"`
HostClubOrEvent  string            `json:"host_club_or_event"`
EventDate        string            `json:"event_date"`
EntryNumber      string            `json:"entry_number"`
ClassOrTitle     string            `json:"class_or_title"`
TitleCode        string            `json:"title_code"`
ClassName        string            `json:"class_name"`
Score            string            `json:"score"`
MaxPossibleScore string            `json:"max_possible_score"`
IsSubtotal       bool              `json:"is_subtotal"`
ScoreBreakdown   map[string]string `json:"score_breakdown,omitempty"`
HeightMeasured   string            `json:"height_measured"`
WeightMeasured   string            `json:"weight_measured"`
EvaluatorName    string            `json:"evaluator_name"`
Outcome          string            `json:"outcome"`
CircledTraits    []string          `json:"circled_traits,omitempty"`
EvaluatorComment string            `json:"evaluator_comment"`
Notes            string            `json:"notes"`
}

type ExtractedSupplyItem struct {
Description string `json:"description"`
Quantity    string `json:"quantity"`
UnitPrice   string `json:"unit_price"`
Amount      string `json:"amount"`
}

type ExtractedDocument struct {
DocumentKind     string                `json:"document_kind"` // dog_record, health_clearance, assessment_or_title, kennel_supply
SourceSystem     string                `json:"source_system"`
SourceReference  string                `json:"source_reference"`
ImportedAt       string                `json:"imported_at"`
ExtractedText    string                `json:"extracted_text"`
CallName         string                `json:"call_name"`
CallNameHint     string                `json:"call_name_hint"`
RegisteredName   string                `json:"registered_name"`
Breed            string                `json:"breed"`
Color            string                `json:"color"`
Sex              string                `json:"sex"`
IsAltered        bool                  `json:"is_altered"`
DateOfBirth      string                `json:"date_of_birth"`
Height           string                `json:"height"`
Weight           string                `json:"weight"`
AKCNumber        string                `json:"akc_number"`
MicrochipNumber  string                `json:"microchip_number"`
DNAProfileNumber string                `json:"dna_profile_number"`
CHICNumber       string                `json:"chic_number"`
SireName         string                `json:"sire_name"`
DamName          string                `json:"dam_name"`
BreederName      string                `json:"breeder_name"`
Owners           []string              `json:"owners"`
VendorOrClinic   string                `json:"vendor_or_clinic"`
OrderOrDocNumber string                `json:"order_or_doc_number"`
TotalAmount      string                `json:"total_amount"`
HealthRecords    []ExtractedHealthItem `json:"health_records"`
Assessment       *ExtractedAssessment  `json:"assessment,omitempty"`
SupplyItems      []ExtractedSupplyItem `json:"supply_items,omitempty"`
Notes            string                `json:"notes"`
}

func ExtractFromMediaOrText(ctx context.Context, rawText, imageBase64, mimeType, sourceSystem, sourceReference string) (ExtractedDocument, string, error) {
nowUTC := time.Now().UTC().Format(time.RFC3339)
sys := strings.TrimSpace(sourceSystem)
if sys == "" {
if strings.TrimSpace(imageBase64) != "" {
sys = "ocr_photo"
} else {
sys = "ocr_text"
}
}
ref := strings.TrimSpace(sourceReference)

cleanB64 := strings.TrimSpace(imageBase64)
if idx := strings.Index(cleanB64, ","); idx != -1 && strings.Contains(cleanB64[:idx], "base64") {
cleanB64 = cleanB64[idx+1:]
}

apiKey := strings.TrimSpace(os.Getenv("GEMINI_API_KEY"))
if cleanB64 != "" && apiKey != "" {
mime := strings.TrimSpace(mimeType)
if mime == "" {
mime = "image/jpeg"
}
doc, err := callGeminiVisionExtractor(ctx, apiKey, rawText, cleanB64, mime, sys, ref, nowUTC)
if err == nil {
normalizeExtractedDocument(&doc)
doc.SourceSystem = sys
doc.SourceReference = ref
doc.ImportedAt = nowUTC
return doc, "", nil
}
fallback := buildFallbackFromText(rawText, sys, ref, nowUTC)
return fallback, "Vision extraction fallback used: " + err.Error(), nil
}

doc := buildFallbackFromText(rawText, sys, ref, nowUTC)
warning := ""
if cleanB64 != "" && apiKey == "" {
warning = "GEMINI_API_KEY is not configured on backend; used text fallback."
}
return doc, warning, nil
}

func normalizeExtractedDocument(doc *ExtractedDocument) {
if doc.Owners == nil {
doc.Owners = []string{}
}
if doc.HealthRecords == nil {
doc.HealthRecords = []ExtractedHealthItem{}
}
if doc.SupplyItems == nil {
doc.SupplyItems = []ExtractedSupplyItem{}
}
if doc.Assessment != nil {
a := doc.Assessment
if strings.TrimSpace(a.ClassOrTitle) == "" {
switch {
case strings.TrimSpace(a.ClassName) != "" && strings.TrimSpace(a.TitleCode) != "":
a.ClassOrTitle = strings.TrimSpace(a.TitleCode) + " - " + strings.TrimSpace(a.ClassName)
case strings.TrimSpace(a.ClassName) != "":
a.ClassOrTitle = strings.TrimSpace(a.ClassName)
case strings.TrimSpace(a.TitleCode) != "":
a.ClassOrTitle = strings.TrimSpace(a.TitleCode)
}
}
if strings.TrimSpace(a.ClassName) == "" {
a.ClassName = a.ClassOrTitle
}
if strings.TrimSpace(a.EventName) == "" && strings.TrimSpace(a.HostClubOrEvent) != "" {
a.EventName = a.HostClubOrEvent
}
if strings.TrimSpace(doc.Height) == "" && strings.TrimSpace(a.HeightMeasured) != "" {
doc.Height = a.HeightMeasured
}
if strings.TrimSpace(doc.Weight) == "" && strings.TrimSpace(a.WeightMeasured) != "" {
doc.Weight = a.WeightMeasured
}

// Build a rich, structured summary note so zero scorecard details are lost
var noteParts []string
if strings.TrimSpace(a.EntryNumber) != "" {
noteParts = append(noteParts, "Entry No. "+strings.TrimSpace(a.EntryNumber))
}
if strings.TrimSpace(a.HeightMeasured) != "" {
noteParts = append(noteParts, "Height: "+strings.TrimSpace(a.HeightMeasured))
}
if strings.TrimSpace(a.WeightMeasured) != "" {
noteParts = append(noteParts, "Weight: "+strings.TrimSpace(a.WeightMeasured))
}
if len(a.ScoreBreakdown) > 0 {
var cats []string
order := []string{"General Appearance", "Head", "Neck, Topline", "Body", "Forequarters", "Hindquarters", "Coat", "Gait", "Temperament"}
seen := map[string]bool{}
for _, k := range order {
if v, ok := a.ScoreBreakdown[k]; ok && strings.TrimSpace(v) != "" {
cats = append(cats, fmt.Sprintf("%s: %s", k, strings.TrimSpace(v)))
seen[k] = true
}
}
for k, v := range a.ScoreBreakdown {
if !seen[k] && strings.TrimSpace(v) != "" {
cats = append(cats, fmt.Sprintf("%s: %s", k, strings.TrimSpace(v)))
}
}
if len(cats) > 0 {
noteParts = append(noteParts, "Category Scores ("+strings.Join(cats, ", ")+")")
}
}
if strings.TrimSpace(a.EvaluatorComment) != "" {
noteParts = append(noteParts, "Evaluator Notes: \""+strings.TrimSpace(a.EvaluatorComment)+"\"")
}
if len(a.CircledTraits) > 0 {
noteParts = append(noteParts, "Marked Descriptors: "+strings.Join(a.CircledTraits, "; "))
}
if strings.TrimSpace(a.Notes) != "" && !strings.Contains(strings.Join(noteParts, " | "), strings.TrimSpace(a.Notes)) {
noteParts = append(noteParts, strings.TrimSpace(a.Notes))
}
richNote := strings.Join(noteParts, " | ")
if richNote != "" {
a.Notes = richNote
if strings.TrimSpace(doc.Notes) == "" || len(doc.Notes) < 12 {
doc.Notes = richNote
}
}
}
}

func buildFallbackFromText(rawText, sys, ref, nowUTC string) ExtractedDocument {
parsed := ParseDocumentText(rawText)

kind := "dog_record"
lower := strings.ToLower(rawText)
if strings.Contains(lower, "shipping document") || strings.Contains(lower, "dewormer") || strings.Contains(lower, "syringe") {
kind = "kennel_supply"
}

return ExtractedDocument{
DocumentKind:    kind,
SourceSystem:    sys,
SourceReference: ref,
ImportedAt:      nowUTC,
ExtractedText:   strings.TrimSpace(rawText),
RegisteredName:  strings.TrimSpace(parsed.RegisteredName),
Breed:           strings.TrimSpace(parsed.Breed),
Sex:             strings.TrimSpace(parsed.Sex),
AKCNumber:       strings.TrimSpace(parsed.AKCNumber),
Owners:          []string{},
HealthRecords:   []ExtractedHealthItem{},
SupplyItems:     []ExtractedSupplyItem{},
Notes:           strings.TrimSpace(rawText),
}
}

func callGeminiVisionExtractor(ctx context.Context, apiKey, rawText, imageBase64, mimeType, sys, ref, nowUTC string) (ExtractedDocument, error) {
model := strings.TrimSpace(os.Getenv("GEMINI_VISION_MODEL"))
if model == "" {
model = "gemini-3.5-flash-lite"
}
endpoint := fmt.Sprintf("https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s", model, apiKey)

prompt := `You are a precision document & scorecard extractor for a dog sports, conformation, health clearance, and pedigree app (K9 Atlas).

CRITICAL ORIENTATION & HANDWRITING INSTRUCTIONS:
1. Mentally rotate sideways (90°/270°) or upside-down (180°) photos upright BEFORE reading. Read every corner, margin, ribbon, header, table, circled option, underlined word, and handwritten margin comment.
2. SEX & ALTERED CODES ON SCORE SHEETS: Many score sheets print "M  Mn  F  Fs". Look closely at which one is CIRCLED:
   - "M" circled -> sex: "M", is_altered: false
   - "Mn" circled (Male Neutered) -> sex: "M", is_altered: true
   - "F" circled -> sex: "F", is_altered: false
   - "Fs" circled (Female Spayed) -> sex: "F", is_altered: true
3. ENTRY NUMBER vs CLASS/TITLE:
   - "No. C1" (or "No. 12") at the top/left of an evaluator score sheet is the dog's catalog/entry number ("entry_number": "C1") — be careful not to misread handwritten digit "1" as letter "L" ("CL").
   - NEVER leave "class_or_title" empty on a score sheet or certificate! For a "CCA EVALUATOR SCORE SHEET" (Golden Retriever Club of America Certificate of Conformation Assessment), set:
     * "sport": "Conformation"
     * "title_code": "CCA"
     * "class_or_title": "CCA - Conformation Assessment" (append entry number e.g. "CCA Assessment (Entry C1)" if no other class name is shown)
     * "breed": "Golden Retriever" (CCA is GRCA's Golden Retriever assessment; also check any visible ribbons or headers).
4. SCORES & SUBTOTALS:
   - Read every individual category score (e.g. General Appearance: "9", Head: "8.5", Neck, Topline: "9", Body: "8.5", Forequarters: "9") into "score_breakdown".
   - If the bottom line says "Sub Total" (e.g. "44" on page 1 of a 2-page 100-point sheet), set "is_subtotal": true and format "score" clearly as "44 / 50 (Page 1 Subtotal; 100 Max)" so the user knows it is a page subtotal, not 44/100. If it is a final total, format e.g. "88 / 100" or the exact points/score.
5. HANDWRITTEN COMMENTS & CIRCLED/UNDERLINED DESCRIPTORS:
   - Summarize any handwritten evaluator comments in "evaluator_comment" (for example, vertical writing between sections like: HAS 7WK OLD BABIES SO A BIT "SOFT" / OUT OF CONDITION).
   - List every underlined or circled anatomical descriptor term in "circled_traits" (e.g. "Muzzle: Good breadth, depth, length", "Expression: Kindly", "Eyes: Dark", "Pigment: Very good", "Ears: Good, Well set", "Bite: Scissors", "Neck: Good", "Topline: Strong, Back: Level", "Croup: Correct", "Tailset: Good", "Tail: Good, Well Muscled", "Forechest: Good", "Chest: Correct", "Ribs: Good, Deep", "Loin: Strong, Short", "Scapula: Good, Well laid back", "Humerus: Good, Well angled", "Elbows: Correct", "Legs: Straight", "Pasterns: Good", "Feet: Good").
6. DATES & FRACTIONS:
   - Convert handwritten dates like "1-22-16" -> "2016-01-22" and "2-21-13" -> "2013-02-21".
   - Read handwritten mixed-fraction heights carefully, e.g., "20 1/8" -> "20 1/8 in".

Do NOT invent values that are not on the image; use "" for genuinely absent strings.
Return ONLY a single valid JSON object matching this exact structure:
{
  "document_kind": "dog_record | health_clearance | assessment_or_title | kennel_supply",
  "extracted_text": "brief factual summary of the dog name, breed, registration number, dates, and recorded scores (do not copy printed form boilerplate verbatim)",
  "call_name": "",
  "call_name_hint": "",
  "registered_name": "",
  "breed": "",
  "color": "",
  "sex": "M or F or empty",
  "is_altered": false,
  "date_of_birth": "YYYY-MM-DD or empty",
  "height": "",
  "weight": "",
  "akc_number": "",
  "microchip_number": "",
  "dna_profile_number": "",
  "chic_number": "",
  "sire_name": "",
  "dam_name": "",
  "breeder_name": "",
  "owners": [],
  "vendor_or_clinic": "",
  "order_or_doc_number": "",
  "total_amount": "",
  "health_records": [
    {
      "category": "ofa_clearance | dna_panel | vaccine | vet_exam | license",
      "title": "",
      "result_value": "",
      "registry_number": "",
      "recorded_date": "",
      "expires_date": "",
      "provider_name": "",
      "notes": ""
    }
  ],
  "assessment": {
    "sport": "Conformation | Agility | Rally | Obedience | Scent Work | Fast CAT | Barn Hunt | Field",
    "event_name": "",
    "host_club_or_event": "",
    "event_date": "YYYY-MM-DD or empty",
    "entry_number": "",
    "class_or_title": "",
    "title_code": "",
    "class_name": "",
    "score": "",
    "max_possible_score": "",
    "is_subtotal": false,
    "score_breakdown": {},
    "height_measured": "",
    "weight_measured": "",
    "evaluator_name": "",
    "outcome": "",
    "circled_traits": [],
    "evaluator_comment": "",
    "notes": ""
  },
  "supply_items": [],
  "notes": ""
}`

if strings.TrimSpace(rawText) != "" {
prompt += "\nAdditional user/client text context:\n" + rawText
}

parts := []map[string]any{
{"text": prompt},
{
"inline_data": map[string]any{
"mime_type": mimeType,
"data":      imageBase64,
},
},
}

bodyMap := map[string]any{
"contents": []map[string]any{
{"parts": parts},
},
"generationConfig": map[string]any{
"temperature":      0.1,
"responseMimeType": "application/json",
},
}

payloadBytes, err := json.Marshal(bodyMap)
if err != nil {
return ExtractedDocument{}, err
}

reqCtx, cancel := context.WithTimeout(ctx, 55*time.Second)
defer cancel()

req, err := http.NewRequestWithContext(reqCtx, http.MethodPost, endpoint, bytes.NewReader(payloadBytes))
if err != nil {
return ExtractedDocument{}, err
}
req.Header.Set("Content-Type", "application/json")

resp, err := http.DefaultClient.Do(req)
if err != nil {
return ExtractedDocument{}, err
}
defer resp.Body.Close()

respBytes, err := io.ReadAll(resp.Body)
if err != nil {
return ExtractedDocument{}, err
}
if resp.StatusCode < 200 || resp.StatusCode >= 300 {
return ExtractedDocument{}, fmt.Errorf("gemini api status %d: %s", resp.StatusCode, strings.TrimSpace(string(respBytes)))
}

var apiResp struct {
Candidates []struct {
Content struct {
Parts []struct {
Text string `json:"text"`
} `json:"parts"`
} `json:"content"`
} `json:"candidates"`
}
if err := json.Unmarshal(respBytes, &apiResp); err != nil {
return ExtractedDocument{}, err
}
if len(apiResp.Candidates) == 0 || len(apiResp.Candidates[0].Content.Parts) == 0 {
return ExtractedDocument{}, fmt.Errorf("empty response from gemini vision (model=%s, body=%.300s)", model, string(respBytes))
}

rawJSON := strings.TrimSpace(apiResp.Candidates[0].Content.Parts[0].Text)
rawJSON = strings.TrimPrefix(rawJSON, "```json")
rawJSON = strings.TrimPrefix(rawJSON, "```")
rawJSON = strings.TrimSuffix(rawJSON, "```")
rawJSON = strings.TrimSpace(rawJSON)

var out ExtractedDocument
if err := json.Unmarshal([]byte(rawJSON), &out); err != nil {
return ExtractedDocument{}, fmt.Errorf("failed to parse vision json: %w", err)
}
out.SourceSystem = sys
out.SourceReference = ref
out.ImportedAt = nowUTC
return out, nil
}