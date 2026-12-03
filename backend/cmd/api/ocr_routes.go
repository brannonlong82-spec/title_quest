package main

import (
"encoding/json"
"net/http"
"strings"

"github.com/brannonlong82-spec/title_quest/backend/internal/ocr"
)

type OCRScanRequest struct {
UserKey string `json:"user_key"`
Tier    string `json:"tier"`
RawText string `json:"raw_text"`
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
var req OCRScanRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request payload", http.StatusBadRequest)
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

parsed := ocr.ParseDocumentText(req.RawText)

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"parsed": parsed,
"quota":  quota,
})
})
}