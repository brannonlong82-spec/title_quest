package main

import (
"bytes"
"encoding/json"
"fmt"
"io"
"log"
"net/http"
"os"
"strings"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/ocr"
)

type OCRScanRequest struct {
UserKey     string `json:"user_key"`
Tier        string `json:"tier"`
RawText     string `json:"raw_text"`
ImageBase64 string `json:"image_base64"`
MimeType    string `json:"mime_type"`
}

type geminiVisionExtract struct {
FullText       string  `json:"full_text"`
DocumentType   string  `json:"document_type"`
CallNameHint   string  `json:"call_name_hint"`
RegisteredName string  `json:"registered_name"`
AKCNumber      string  `json:"akc_number"`
Breed          string  `json:"breed"`
Sex            string  `json:"sex"`
DateOfBirth    string  `json:"date_of_birth"`
SireName       string  `json:"sire_name"`
DamName        string  `json:"dam_name"`
Sport          string  `json:"sport"`
TitleCode      string  `json:"title_code"`
EventName      string  `json:"event_name"`
ClassName      string  `json:"class_name"`
JudgeName      string  `json:"judge_name"`
DogsDefeated   int     `json:"dogs_defeated"`
Score          float64 `json:"score"`
}

func registerOCRRoutes(mux *http.ServeMux) {
mux.HandleFunc("GET /api/v1/ocr/quota", func(w http.ResponseWriter, r *http.Request) {
userKey := strings.TrimSpace(r.URL.Query().Get("user_key"))
if userKey == "" {
userKey = "default-user"
}
tier := strings.TrimSpace(r.URL.Query().Get("tier"))
if tier == "" {
tier = "free"
}

status := ocr.GetQuota(userKey, tier)
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(status)
})

mux.HandleFunc("POST /api/v1/ocr/scan", func(w http.ResponseWriter, r *http.Request) {
// Allow up to 20 MB request bodies so full-resolution full-page photos never truncate
r.Body = http.MaxBytesReader(w, r.Body, 20<<20)

var req OCRScanRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusBadRequest)
json.NewEncoder(w).Encode(map[string]any{
"error": fmt.Sprintf("invalid request payload: %v", err),
})
return
}
if req.UserKey == "" {
req.UserKey = "default-user"
}
if req.Tier == "" {
req.Tier = "free"
}

quota, err := ocr.ConsumeScanQuota(req.UserKey, req.Tier)
if err != nil {
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusPaymentRequired)
json.NewEncoder(w).Encode(map[string]any{
"error": err.Error(),
"quota": quota,
})
return
}

combinedText := strings.TrimSpace(req.RawText)
var visionData *geminiVisionExtract
var visionWarning string

cleanB64 := strings.TrimSpace(req.ImageBase64)
if idx := strings.Index(cleanB64, ","); idx != -1 && strings.Contains(cleanB64[:idx], "base64") {
cleanB64 = cleanB64[idx+1:]
}

log.Printf("[OCR_SCAN] user=%s tier=%s mime=%s rawTextLen=%d b64Len=%d geminiKeySet=%t",
req.UserKey, req.Tier, req.MimeType, len(strings.TrimSpace(req.RawText)), len(cleanB64), strings.TrimSpace(os.Getenv("GEMINI_API_KEY")) != "")

if cleanB64 != "" {
mime := strings.TrimSpace(req.MimeType)
if mime == "" {
mime = "image/jpeg"
}
extracted, vErr := extractFullDocumentWithGemini(cleanB64, mime)
if vErr != nil {
log.Printf("OCR Gemini Vision warning: %v", vErr)
visionWarning = vErr.Error()
} else if extracted != nil {
visionData = extracted
if strings.TrimSpace(extracted.FullText) != "" {
if combinedText != "" {
combinedText = combinedText + "\n" + strings.TrimSpace(extracted.FullText)
} else {
combinedText = strings.TrimSpace(extracted.FullText)
}
}
}
}

// Run existing rule/regex parser on the combined text first
baseParsed := ocr.ParseDocumentText(combinedText)
parsedBytes, _ := json.Marshal(baseParsed)
parsedMap := map[string]any{}
_ = json.Unmarshal(parsedBytes, &parsedMap)

// Overlay high-accuracy full-page Vision fields whenever present
if visionData != nil {
setIfNonEmpty(parsedMap, "document_type", visionData.DocumentType)
setIfNonEmpty(parsedMap, "call_name_hint", visionData.CallNameHint)
setIfNonEmpty(parsedMap, "registered_name", visionData.RegisteredName)
setIfNonEmpty(parsedMap, "akc_number", visionData.AKCNumber)
setIfNonEmpty(parsedMap, "breed", visionData.Breed)
setIfNonEmpty(parsedMap, "sex", normalizeSexCode(visionData.Sex))
setIfNonEmpty(parsedMap, "date_of_birth", visionData.DateOfBirth)
setIfNonEmpty(parsedMap, "sire_name", visionData.SireName)
setIfNonEmpty(parsedMap, "dam_name", visionData.DamName)
setIfNonEmpty(parsedMap, "sport", visionData.Sport)
setIfNonEmpty(parsedMap, "title_code", visionData.TitleCode)
setIfNonEmpty(parsedMap, "event_name", visionData.EventName)
setIfNonEmpty(parsedMap, "class_name", visionData.ClassName)
setIfNonEmpty(parsedMap, "judge_name", visionData.JudgeName)
if visionData.DogsDefeated > 0 {
parsedMap["dogs_defeated"] = visionData.DogsDefeated
}
if visionData.Score > 0 {
parsedMap["score"] = visionData.Score
}
}

log.Printf("[OCR_SCAN_DONE] extractedTextLen=%d visionWarning=%q regName=%q akcNum=%q breed=%q sex=%q dob=%q",
len(combinedText), visionWarning, parsedMap["registered_name"], parsedMap["akc_number"], parsedMap["breed"], parsedMap["sex"], parsedMap["date_of_birth"])

resp := map[string]any{
"parsed":         parsedMap,
"extracted_text": combinedText,
"quota":          quota,
}
if visionWarning != "" {
resp["vision_warning"] = visionWarning
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(resp)
})
}

func setIfNonEmpty(m map[string]any, key, val string) {
v := strings.TrimSpace(val)
if v != "" {
m[key] = v
}
}

func normalizeSexCode(raw string) string {
u := strings.ToUpper(strings.TrimSpace(raw))
if strings.HasPrefix(u, "M") || u == "DOG" {
return "M"
}
if strings.HasPrefix(u, "F") || u == "BITCH" {
return "F"
}
return ""
}

func extractFullDocumentWithGemini(imageBase64, mimeType string) (*geminiVisionExtract, error) {
apiKey := strings.TrimSpace(os.Getenv("GEMINI_API_KEY"))
if apiKey == "" {
return nil, fmt.Errorf("GEMINI_API_KEY is not set in backend environment variables")
}
model := strings.TrimSpace(os.Getenv("GEMINI_MODEL"))
if model == "" {
model = "gemini-2.5-flash"
}

prompt := `Scan the ENTIRE document image from top to bottom and edge to edge, including any rotated/sideways text, headers, tables, and any perforated bottom AKC Registration Certificate section.
Transcribe ALL visible text into full_text, and extract structured AKC dog or show result fields into JSON:
- document_type: "registration_certificate", "title_certificate", or "score_sheet"
- registered_name: exact full AKC registered dog name (do NOT use owner or breeder human names or Dennis B. Sprung)
- call_name_hint: call name if shown, or a clean 1-word call name derived from the last distinctive word of registered_name
- akc_number: AKC registration number (e.g. SS12345601, DN12345678, PR12345601, WS12345601, NP12345601, HP12345601, TS12345601)
- breed: title-cased breed name (e.g. "Golden Retriever", "Australian Shepherd")
- sex: "M" for Male/Dog or "F" for Female/Bitch (empty string if not visible)
- date_of_birth: YYYY-MM-DD format if any birth/whelped date appears anywhere on the page (convert e.g. "FEBRUARY 21, 2025" to "2025-02-21")
- sire_name: sire registered name if shown
- dam_name: dam registered name if shown
- sport: "conformation", "agility", "rally", "obedience", "scent_work", or "fast_cat" if applicable
- title_code: AKC title code if shown (e.g. "CH", "GCH", "RN", "RA", "RE", "BCAT")
- event_name, class_name, judge_name, dogs_defeated (integer), score (number) if this is a show/trial result.
If a field is genuinely not visible anywhere in the image, return "" (or 0 for numbers). Return ONLY valid JSON.`

payload := map[string]any{
"contents": []map[string]any{
{
"parts": []map[string]any{
{"text": prompt},
{
"inline_data": map[string]string{
"mime_type": mimeType,
"data":      imageBase64,
},
},
},
},
},
"generationConfig": map[string]any{
"temperature":      0.1,
"responseMimeType": "application/json",
},
}

bodyBytes, err := json.Marshal(payload)
if err != nil {
return nil, err
}

endpoint := fmt.Sprintf("https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent?key=%s", model, apiKey)
client := &http.Client{Timeout: 45 * time.Second}
resp, err := client.Post(endpoint, "application/json", bytes.NewReader(bodyBytes))
if err != nil {
return nil, err
}
defer resp.Body.Close()

respBytes, _ := io.ReadAll(resp.Body)
if resp.StatusCode != http.StatusOK {
return nil, fmt.Errorf("Gemini API HTTP %d: %s", resp.StatusCode, string(respBytes))
}

var raw struct {
Candidates []struct {
Content struct {
Parts []struct {
Text string `json:"text"`
} `json:"parts"`
} `json:"content"`
} `json:"candidates"`
}
if err := json.Unmarshal(respBytes, &raw); err != nil {
return nil, err
}
if len(raw.Candidates) == 0 || len(raw.Candidates[0].Content.Parts) == 0 {
return nil, fmt.Errorf("Gemini returned no candidates")
}

jsonText := strings.TrimSpace(raw.Candidates[0].Content.Parts[0].Text)
jsonText = strings.TrimPrefix(jsonText, "```json")
jsonText = strings.TrimPrefix(jsonText, "```")
jsonText = strings.TrimSuffix(jsonText, "```")
jsonText = strings.TrimSpace(jsonText)

var out geminiVisionExtract
if err := json.Unmarshal([]byte(jsonText), &out); err != nil {
return nil, fmt.Errorf("failed to parse Gemini JSON: %w", err)
}
return &out, nil
}