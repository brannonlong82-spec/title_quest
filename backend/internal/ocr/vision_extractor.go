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
Category       string `json:"category"`
Title          string `json:"title"`
ResultValue    string `json:"result_value"`
RegistryNumber string `json:"registry_number"`
RecordedDate   string `json:"recorded_date"`
ExpiresDate    string `json:"expires_date"`
ProviderName   string `json:"provider_name"`
Notes          string `json:"notes"`
}

type ExtractedAssessment struct {
EventName      string `json:"event_name"`
EventDate      string `json:"event_date"`
ClassName      string `json:"class_name"`
Score          string `json:"score"`
HeightMeasured string `json:"height_measured"`
EvaluatorName  string `json:"evaluator_name"`
Outcome        string `json:"outcome"`
Notes          string `json:"notes"`
}

type ExtractedSupplyItem struct {
Description string `json:"description"`
Quantity    string `json:"quantity"`
UnitPrice   string `json:"unit_price"`
Amount      string `json:"amount"`
}

type ExtractedDocument struct {
DocumentKind     string                `json:"document_kind"`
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

apiKey := strings.TrimSpace(os.Getenv("GEMINI_API_KEY"))
if strings.TrimSpace(imageBase64) != "" && apiKey != "" {
mime := strings.TrimSpace(mimeType)
if mime == "" {
mime = "image/jpeg"
}
doc, err := callGeminiVisionExtractor(ctx, apiKey, rawText, imageBase64, mime, sys, ref, nowUTC)
if err == nil {
if doc.Owners == nil {
doc.Owners = []string{}
}
if doc.HealthRecords == nil {
doc.HealthRecords = []ExtractedHealthItem{}
}
if doc.SupplyItems == nil {
doc.SupplyItems = []ExtractedSupplyItem{}
}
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
if strings.TrimSpace(imageBase64) != "" && apiKey == "" {
warning = "GEMINI_API_KEY is not configured on backend; used text fallback."
}
return doc, warning, nil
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
CallNameHint:    strings.TrimSpace(parsed.CallNameHint),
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
preferred := strings.TrimSpace(os.Getenv("GEMINI_VISION_MODEL"))
if preferred == "" || strings.HasPrefix(preferred, "gemini-2.5") || strings.HasPrefix(preferred, "gemini-2.0") || strings.HasPrefix(preferred, "gemini-1.5") {
preferred = strings.TrimSpace(os.Getenv("GEMINI_MODEL"))
}
candidates := []string{}
for _, m := range []string{preferred, "gemini-3.5-flash-lite", "gemini-3.5-flash", "gemini-2.5-flash"} {
if m != "" {
exists := false
for _, seen := range candidates {
if seen == m {
exists = true
break
}
}
if !exists {
candidates = append(candidates, m)
}
}
}

var lastErr error
for _, model := range candidates {
doc, err := callGeminiVisionSingleModel(ctx, model, apiKey, rawText, imageBase64, mimeType, sys, ref, nowUTC)
if err == nil {
return doc, nil
}
lastErr = err
errLower := strings.ToLower(err.Error())
if !strings.Contains(errLower, "status 404") && !strings.Contains(errLower, "status 403") && !strings.Contains(errLower, "status 400") && !strings.Contains(errLower, "not found") {
break
}
}
return ExtractedDocument{}, lastErr
}

func callGeminiVisionSingleModel(ctx context.Context, model, apiKey, rawText, imageBase64, mimeType, sys, ref, nowUTC string) (ExtractedDocument, error) {
endpoint := fmt.Sprintf("https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s", model, apiKey)

prompt := `You are a precision data extractor for a dog sports, pedigree, health clearance, and kennel management app (Title Quest).
The uploaded image may be rotated sideways or upside down, and may contain typed text, stamps, handwritten notes, or checkboxes.
Read all visible text and fields accurately. Do NOT invent or guess missing values; leave unknown strings empty ("").
Return ONLY a single valid JSON object with these exact keys:
{
  "document_kind": "dog_record | health_clearance | assessment_or_title | kennel_supply",
  "extracted_text": "full readable summary/transcription of key lines",
  "call_name": "",
  "call_name_hint": "",
  "registered_name": "",
  "breed": "",
  "color": "",
  "sex": "M or F or empty",
  "is_altered": false,
  "date_of_birth": "YYYY-MM-DD if found",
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
      "recorded_date": "YYYY-MM-DD or empty",
      "expires_date": "YYYY-MM-DD or empty",
      "provider_name": "",
      "notes": ""
    }
  ],
  "assessment": {
    "event_name": "",
    "event_date": "YYYY-MM-DD or empty",
    "class_name": "",
    "score": "",
    "height_measured": "",
    "evaluator_name": "",
    "outcome": "",
    "notes": ""
  },
  "supply_items": [
    {
      "description": "",
      "quantity": "",
      "unit_price": "",
      "amount": ""
    }
  ],
  "notes": "any important extra details, handwritten notes, or unmapped info"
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

reqCtx, cancel := context.WithTimeout(ctx, 45*time.Second)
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
return ExtractedDocument{}, fmt.Errorf("empty response from gemini vision")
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