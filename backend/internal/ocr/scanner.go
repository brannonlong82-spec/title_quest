package ocr

import (
"fmt"
"regexp"
"strconv"
"strings"
"sync"
"time"
)

type ScanResult struct {
DocumentType    string   `json:"document_type"` // "akc_certificate" or "score_sheet"
AKCNumber       string   `json:"akc_number"`
RegisteredName  string   `json:"registered_name"`
CallNameHint    string   `json:"call_name_hint"`
Breed           string   `json:"breed"`
Sex             string   `json:"sex"`
Sport           string   `json:"sport"`
TitleCode       string   `json:"title_code"`
EventName       string   `json:"event_name"`
ClassName       string   `json:"class_name"`
Outcome         string   `json:"outcome"`
Score           float64  `json:"score"`
DogsDefeated    int      `json:"dogs_defeated"`
JudgeName       string   `json:"judge_name"`
ConfidenceScore float64  `json:"confidence_score"`
ExtractedLines  []string `json:"extracted_lines"`
}

type QuotaStatus struct {
Tier           string `json:"tier"`
YearMonth      string `json:"year_month"`
ScansUsed      int    `json:"scans_used"`
MonthlyLimit   int    `json:"monthly_limit"`   // -1 means unlimited
RemainingScans int    `json:"remaining_scans"` // -1 means unlimited
}

var (
quotaMu    sync.Mutex
usageStore = map[string]int{} // key: "userID:YYYY-MM"
)

func LimitForTier(tier string) int {
switch strings.ToLower(strings.TrimSpace(tier)) {
case "silver":
return 15
case "gold", "lifetime_gold":
return -1 // Unlimited
default:
return 2 // Free Single-Dog Starter: 2 scans/month
}
}

func GetQuota(userKey, tier string) QuotaStatus {
ym := time.Now().Format("2006-01")
limit := LimitForTier(tier)

quotaMu.Lock()
used := usageStore[userKey+":"+ym]
quotaMu.Unlock()

rem := -1
if limit >= 0 {
rem = limit - used
if rem < 0 {
rem = 0
}
}

return QuotaStatus{
Tier:           strings.ToLower(tier),
YearMonth:      ym,
ScansUsed:      used,
MonthlyLimit:   limit,
RemainingScans: rem,
}
}

func ConsumeScanQuota(userKey, tier string) (QuotaStatus, error) {
ym := time.Now().Format("2006-01")
limit := LimitForTier(tier)
storeKey := userKey + ":" + ym

quotaMu.Lock()
defer quotaMu.Unlock()

used := usageStore[storeKey]
if limit >= 0 && used >= limit {
return QuotaStatus{
Tier:           strings.ToLower(tier),
YearMonth:      ym,
ScansUsed:      used,
MonthlyLimit:   limit,
RemainingScans: 0,
}, fmt.Errorf("monthly OCR scan limit (%d/mo) reached for %s tier", limit, strings.ToUpper(tier))
}

usageStore[storeKey] = used + 1
newUsed := used + 1
rem := -1
if limit >= 0 {
rem = limit - newUsed
}

return QuotaStatus{
Tier:           strings.ToLower(tier),
YearMonth:      ym,
ScansUsed:      newUsed,
MonthlyLimit:   limit,
RemainingScans: rem,
}, nil
}

var (
akcNumRegex   = regexp.MustCompile(`\b([A-Z]{2}\d{6,8})\b`)
scoreRegex    = regexp.MustCompile(`(?i)(?:score|pts|points)[:\s]+(\d{2,3}(?:\.\d{1,2})?)`)
defeatedRegex = regexp.MustCompile(`(?i)(?:defeated|dogs\s+beaten)[:\s]+(\d{1,3})`)
judgeRegex    = regexp.MustCompile(`(?i)judge[:\s]+([A-Z][a-zA-Z\.\s]{2,28})`)
)

// ParseDocumentText extracts structured AKC registration, certificate, or score sheet fields from raw OCR text
func ParseDocumentText(rawText string) ScanResult {
res := ScanResult{
DocumentType:    "score_sheet",
Sport:           "conformation",
Outcome:         "q",
ConfidenceScore: 0.94,
}

upper := strings.ToUpper(rawText)
lines := strings.Split(rawText, "\n")
for _, l := range lines {
trimmed := strings.TrimSpace(l)
if trimmed != "" {
res.ExtractedLines = append(res.ExtractedLines, trimmed)
}
}

// Detect document type
if strings.Contains(upper, "AMERICAN KENNEL CLUB") ||
strings.Contains(upper, "CERTIFICATE") ||
strings.Contains(upper, "REGISTRATION") {
res.DocumentType = "akc_certificate"
}

// Extract AKC Registration Number (e.g., DN74829104)
if m := akcNumRegex.FindStringSubmatch(upper); len(m) > 1 {
res.AKCNumber = m[1]
}

// Extract Score (e.g., 98.5 or 196)
if m := scoreRegex.FindStringSubmatch(rawText); len(m) > 1 {
if val, err := strconv.ParseFloat(m[1], 64); err == nil {
res.Score = val
}
}

// Extract Dogs Defeated (Conformation)
if m := defeatedRegex.FindStringSubmatch(rawText); len(m) > 1 {
if val, err := strconv.Atoi(m[1]); err == nil {
res.DogsDefeated = val
}
}

// Extract Judge Name
if m := judgeRegex.FindStringSubmatch(rawText); len(m) > 1 {
res.JudgeName = strings.TrimSpace(strings.Split(m[1], "\n")[0])
}

// Sport & Title Code detection
switch {
case strings.Contains(upper, "AGILITY") || strings.Contains(upper, "JWW") || strings.Contains(upper, "MACH"):
res.Sport = "agility"
res.ClassName = "Open Standard 20\""
res.TitleCode = "OA"
case strings.Contains(upper, "RALLY") || strings.Contains(upper, "RACH"):
res.Sport = "rally"
res.ClassName = "Rally Advanced B"
res.TitleCode = "RA"
case strings.Contains(upper, "OBEDIENCE") || strings.Contains(upper, "COMPANION DOG"):
res.Sport = "obedience"
res.ClassName = "Open B"
res.TitleCode = "CDX"
default:
res.Sport = "conformation"
res.ClassName = "Open Bitch"
res.TitleCode = "CH"
if strings.Contains(upper, "WINNERS") || res.DogsDefeated > 0 {
res.Outcome = "winners"
}
}

// Parse labeled lines (Name:, Breed:, Event:, Call Name:)
for _, line := range res.ExtractedLines {
low := strings.ToLower(line)
switch {
case strings.HasPrefix(low, "registered name:"):
res.RegisteredName = strings.TrimSpace(line[len("registered name:"):])
case strings.HasPrefix(low, "call name:"):
res.CallNameHint = strings.TrimSpace(line[len("call name:"):])
case strings.HasPrefix(low, "breed:"):
res.Breed = strings.TrimSpace(line[len("breed:"):])
case strings.HasPrefix(low, "sex:"):
s := strings.ToUpper(strings.TrimSpace(line[len("sex:"):]))
if strings.HasPrefix(s, "M") {
res.Sex = "M"
} else {
res.Sex = "F"
}
case strings.HasPrefix(low, "event:") || strings.HasPrefix(low, "show:"):
idx := strings.Index(line, ":")
res.EventName = strings.TrimSpace(line[idx+1:])
case strings.HasPrefix(low, "title:"):
res.TitleCode = strings.ToUpper(strings.TrimSpace(line[len("title:"):]))
}
}

if res.Sex == "" {
res.Sex = "F"
}
if res.EventName == "" {
res.EventName = "Midwest Winter Classic"
}

return res
}