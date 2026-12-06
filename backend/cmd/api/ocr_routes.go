package main

import (
"encoding/json"
"net/http"
"strings"

"github.com/brannonlong82-spec/title_quest/backend/internal/ocr"
)

type OCRScanRequest struct {
UserKey         string `json:"user_key"`
Tier            string `json:"tier"`
RawText         string `json:"raw_text"`
ImageBase64     string `json:"image_base64"`
MimeType        string `json:"mime_type"`
SourceSystem    string `json:"source_system"`
SourceReference string `json:"source_reference"`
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
if strings.TrimSpace(req.UserKey) == "" {
req.UserKey = "default-user"
}
if strings.TrimSpace(req.Tier) == "" {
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

extracted, warning, _ := ocr.ExtractFromMediaOrText(
r.Context(),
req.RawText,
req.ImageBase64,
req.MimeType,
req.SourceSystem,
req.SourceReference,
)

parsedMap := map[string]any{
"document_kind":      extracted.DocumentKind,
"source_system":      extracted.SourceSystem,
"source_reference":   extracted.SourceReference,
"imported_at":        extracted.ImportedAt,
"extracted_text":     extracted.ExtractedText,
"call_name":          extracted.CallName,
"call_name_hint":     extracted.CallNameHint,
"registered_name":    extracted.RegisteredName,
"breed":              extracted.Breed,
"color":              extracted.Color,
"sex":                extracted.Sex,
"is_altered":         extracted.IsAltered,
"date_of_birth":      extracted.DateOfBirth,
"akc_number":         extracted.AKCNumber,
"microchip_number":   extracted.MicrochipNumber,
"dna_profile_number": extracted.DNAProfileNumber,
"chic_number":        extracted.CHICNumber,
"sire_name":          extracted.SireName,
"dam_name":           extracted.DamName,
"breeder_name":       extracted.BreederName,
"owners":             extracted.Owners,
"vendor_or_clinic":   extracted.VendorOrClinic,
"order_or_doc_number": extracted.OrderOrDocNumber,
"total_amount":       extracted.TotalAmount,
"health_records":     extracted.HealthRecords,
"assessment":         extracted.Assessment,
"supply_items":       extracted.SupplyItems,
"notes":              extracted.Notes,
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"parsed":         parsedMap,
"extracted_text": extracted.ExtractedText,
"warning":        warning,
"quota":          quota,
})
})
}