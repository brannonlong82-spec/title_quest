package main

import (
"encoding/json"
"net/http"
"os"
"strings"
"sync"

"github.com/brannonlong82-spec/title_quest/backend/internal/ocr"
)

var (
ocrQuotaMu   sync.Mutex
ocrQuotaUsed = map[string]int{}
)

func ocrMonthlyLimitForTier(tier string) int {
if strings.EqualFold(strings.TrimSpace(os.Getenv("BETA_TIER_ENABLED")), "true") {
return 9999
}
switch strings.ToLower(strings.TrimSpace(tier)) {
case "gold", "beta", "lifetime_gold":
return 9999
case "silver":
return 25
default:
return 3
}
}

func registerOCRRoutes(mux *http.ServeMux) {
mux.HandleFunc("GET /api/v1/ocr/quota", func(w http.ResponseWriter, r *http.Request) {
userKey := strings.TrimSpace(r.URL.Query().Get("user_key"))
if userKey == "" {
userKey = "default-user"
}
tier := strings.TrimSpace(r.URL.Query().Get("tier"))
limit := ocrMonthlyLimitForTier(tier)

ocrQuotaMu.Lock()
used := ocrQuotaUsed[userKey]
ocrQuotaMu.Unlock()

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"user_key":  userKey,
"tier":      tier,
"used":      used,
"limit":     limit,
"remaining": max(0, limit-used),
})
})

mux.HandleFunc("POST /api/v1/ocr/scan", func(w http.ResponseWriter, r *http.Request) {
var req struct {
UserKey         string `json:"user_key"`
Tier            string `json:"tier"`
RawText         string `json:"raw_text"`
ImageBase64     string `json:"image_base64"`
MimeType        string `json:"mime_type"`
SourceSystem    string `json:"source_system"`
SourceReference string `json:"source_reference"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, `{"error":"invalid json body"}`, http.StatusBadRequest)
return
}

userKey := strings.TrimSpace(req.UserKey)
if userKey == "" {
userKey = "default-user"
}
limit := ocrMonthlyLimitForTier(req.Tier)

ocrQuotaMu.Lock()
used := ocrQuotaUsed[userKey]
if used >= limit {
ocrQuotaMu.Unlock()
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusPaymentRequired)
json.NewEncoder(w).Encode(map[string]any{
"error": "Monthly OCR scan limit reached for your plan.",
"used":  used,
"limit": limit,
})
return
}
ocrQuotaUsed[userKey] = used + 1
ocrQuotaMu.Unlock()

// Strip optional data:image/...;base64, prefix if present
cleanB64 := strings.TrimSpace(req.ImageBase64)
if commaIdx := strings.Index(cleanB64, ","); commaIdx != -1 && strings.Contains(cleanB64[:commaIdx], "base64") {
cleanB64 = strings.TrimSpace(cleanB64[commaIdx+1:])
}

doc, warning, err := ocr.ExtractFromMediaOrText(
r.Context(),
req.RawText,
cleanB64,
req.MimeType,
req.SourceSystem,
req.SourceReference,
)
if err != nil {
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusBadGateway)
json.NewEncoder(w).Encode(map[string]any{
"error":   err.Error(),
"warning": warning,
})
return
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"parsed":         doc,
"extracted_text": doc.ExtractedText,
"warning":        warning,
})
})
}