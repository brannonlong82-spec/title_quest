package main

import (
"context"
"encoding/json"
"fmt"
"log"
"net/http"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
"github.com/google/uuid"
)

type PuppyBuyerRecord struct {
ID                    string     `json:"id"`
LitterID              string     `json:"litter_id"`
PuppyCallName         string     `json:"puppy_call_name"`
PuppyRegisteredName   string     `json:"puppy_registered_name"`
Sex                   string     `json:"sex"`
PlacementType         string     `json:"placement_type"`
BuyerName             string     `json:"buyer_name"`
BuyerEmail            string     `json:"buyer_email"`
ReceiveBirthdayEmails bool       `json:"receive_birthday_emails"`
ReceiveHolidayUpdates bool       `json:"receive_holiday_updates"`
LastGreetingSentAt    *time.Time `json:"last_greeting_sent_at,omitempty"`
Accomplishments       []string   `json:"accomplishments"`
}

type BreederLitter struct {
ID          string             `json:"id"`
LitterLabel string             `json:"litter_label"`
SireName    string             `json:"sire_name"`
DamName     string             `json:"dam_name"`
WhelpedDate string             `json:"whelped_date"`
ParentNews  []string           `json:"parent_news"`
Puppies     []PuppyBuyerRecord `json:"puppies"`
}

var (
litterMu         sync.RWMutex
memLittersByUser = map[string][]BreederLitter{}
)

func loadLittersForUser(ctx context.Context, repo *db.Repository, userID string) []BreederLitter {
if repo == nil || repo.Pool() == nil {
litterMu.RLock()
defer litterMu.RUnlock()
src := memLittersByUser[userID]
out := make([]BreederLitter, len(src))
copy(out, src)
return out
}

out := []BreederLitter{}
rows, err := repo.Pool().Query(ctx, `
SELECT id::text, litter_label, sire_name, dam_name, whelped_date, parent_news
FROM kennel_litters
WHERE user_id = $1::uuid
ORDER BY whelped_date DESC, created_at DESC
`, userID)
if err != nil {
return out
}
defer rows.Close()

indexByID := map[string]int{}
for rows.Next() {
var l BreederLitter
var newsRaw []byte
if sErr := rows.Scan(&l.ID, &l.LitterLabel, &l.SireName, &l.DamName, &l.WhelpedDate, &newsRaw); sErr == nil {
_ = json.Unmarshal(newsRaw, &l.ParentNews)
if l.ParentNews == nil {
l.ParentNews = []string{}
}
l.Puppies = []PuppyBuyerRecord{}
indexByID[l.ID] = len(out)
out = append(out, l)
}
}

if len(out) == 0 {
return out
}

pRows, pErr := repo.Pool().Query(ctx, `
SELECT p.id::text, p.litter_id::text, p.puppy_call_name, p.puppy_registered_name,
       p.sex, p.placement_type, p.buyer_name, p.buyer_email,
       p.receive_birthday_emails, p.receive_holiday_updates,
       p.last_greeting_sent_at, p.accomplishments
FROM kennel_puppy_buyers p
JOIN kennel_litters l ON l.id = p.litter_id
WHERE l.user_id = $1::uuid
ORDER BY p.created_at ASC
`, userID)
if pErr == nil {
defer pRows.Close()
for pRows.Next() {
var p PuppyBuyerRecord
var accRaw []byte
if sErr := pRows.Scan(
&p.ID, &p.LitterID, &p.PuppyCallName, &p.PuppyRegisteredName,
&p.Sex, &p.PlacementType, &p.BuyerName, &p.BuyerEmail,
&p.ReceiveBirthdayEmails, &p.ReceiveHolidayUpdates,
&p.LastGreetingSentAt, &accRaw,
); sErr == nil {
_ = json.Unmarshal(accRaw, &p.Accomplishments)
if p.Accomplishments == nil {
p.Accomplishments = []string{}
}
if idx, ok := indexByID[p.LitterID]; ok {
out[idx].Puppies = append(out[idx].Puppies, p)
}
}
}
}
return out
}

func registerLitterBuyerRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil && repo.Pool() != nil {
_, err := repo.Pool().Exec(context.Background(), `
CREATE TABLE IF NOT EXISTS kennel_litters (
id UUID PRIMARY KEY,
user_id UUID NOT NULL,
litter_label TEXT NOT NULL,
sire_name TEXT NOT NULL DEFAULT '',
dam_name TEXT NOT NULL DEFAULT '',
whelped_date TEXT NOT NULL DEFAULT '',
parent_news JSONB NOT NULL DEFAULT '[]'::jsonb,
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_kennel_litters_user ON kennel_litters(user_id);

CREATE TABLE IF NOT EXISTS kennel_puppy_buyers (
id UUID PRIMARY KEY,
litter_id UUID NOT NULL REFERENCES kennel_litters(id) ON DELETE CASCADE,
puppy_call_name TEXT NOT NULL,
puppy_registered_name TEXT NOT NULL DEFAULT '',
sex TEXT NOT NULL DEFAULT 'F',
placement_type TEXT NOT NULL DEFAULT 'companion',
buyer_name TEXT NOT NULL DEFAULT '',
buyer_email TEXT NOT NULL DEFAULT '',
receive_birthday_emails BOOLEAN NOT NULL DEFAULT TRUE,
receive_holiday_updates BOOLEAN NOT NULL DEFAULT TRUE,
last_greeting_sent_at TIMESTAMPTZ,
accomplishments JSONB NOT NULL DEFAULT '[]'::jsonb,
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_kennel_puppy_buyers_litter ON kennel_puppy_buyers(litter_id);
`)
if err != nil {
log.Printf("Warning: kennel_litters schema init failed: %v", err)
}
}

mux.HandleFunc("GET /api/v1/litters", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
list := loadLittersForUser(r.Context(), repo, userID)
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(list)
})

mux.HandleFunc("POST /api/v1/litters", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
var req BreederLitter
if err := json.NewDecoder(r.Body).Decode(&req); err != nil || strings.TrimSpace(req.LitterLabel) == "" {
http.Error(w, "litter_label is required", http.StatusBadRequest)
return
}
req.ID = uuid.New().String()
req.LitterLabel = strings.TrimSpace(req.LitterLabel)
req.SireName = strings.TrimSpace(req.SireName)
req.DamName = strings.TrimSpace(req.DamName)
req.WhelpedDate = strings.TrimSpace(req.WhelpedDate)
if req.Puppies == nil {
req.Puppies = []PuppyBuyerRecord{}
}
if req.ParentNews == nil {
req.ParentNews = []string{}
}

if repo != nil && repo.Pool() != nil {
newsJSON, _ := json.Marshal(req.ParentNews)
_, dbErr := repo.Pool().Exec(r.Context(), `
INSERT INTO kennel_litters (id, user_id, litter_label, sire_name, dam_name, whelped_date, parent_news)
VALUES ($1::uuid, $2::uuid, $3, $4, $5, $6, $7::jsonb)
`, req.ID, userID, req.LitterLabel, req.SireName, req.DamName, req.WhelpedDate, string(newsJSON))
if dbErr != nil {
http.Error(w, "failed to create litter: "+dbErr.Error(), http.StatusInternalServerError)
return
}
} else {
litterMu.Lock()
memLittersByUser[userID] = append([]BreederLitter{req}, memLittersByUser[userID]...)
litterMu.Unlock()
}

w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(req)
})

mux.HandleFunc("DELETE /api/v1/litters/{id}", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
litterID := r.PathValue("id")
if repo != nil && repo.Pool() != nil {
_, _ = repo.Pool().Exec(r.Context(), `
DELETE FROM kennel_litters WHERE id = $1::uuid AND user_id = $2::uuid
`, litterID, userID)
} else {
litterMu.Lock()
cur := memLittersByUser[userID]
filtered := make([]BreederLitter, 0, len(cur))
for _, item := range cur {
if item.ID != litterID {
filtered = append(filtered, item)
}
}
memLittersByUser[userID] = filtered
litterMu.Unlock()
}
w.Header().Set("Content-Type", "application/json")
w.Write([]byte(`{"deleted":true}`))
})

mux.HandleFunc("POST /api/v1/litters/{id}/puppies", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
litterID := r.PathValue("id")
var pup PuppyBuyerRecord
if err := json.NewDecoder(r.Body).Decode(&pup); err != nil || strings.TrimSpace(pup.PuppyCallName) == "" {
http.Error(w, "puppy_call_name is required", http.StatusBadRequest)
return
}
pup.ID = uuid.New().String()
pup.LitterID = litterID
pup.PuppyCallName = strings.TrimSpace(pup.PuppyCallName)
pup.PuppyRegisteredName = strings.TrimSpace(pup.PuppyRegisteredName)
pup.BuyerName = strings.TrimSpace(pup.BuyerName)
pup.BuyerEmail = strings.TrimSpace(pup.BuyerEmail)
if strings.TrimSpace(pup.Sex) == "" {
pup.Sex = "F"
}
if strings.TrimSpace(pup.PlacementType) == "" {
pup.PlacementType = "companion"
}
if pup.Accomplishments == nil {
pup.Accomplishments = []string{}
}

if repo != nil && repo.Pool() != nil {
var ownerCheck string
err := repo.Pool().QueryRow(r.Context(), `
SELECT id::text FROM kennel_litters WHERE id = $1::uuid AND user_id = $2::uuid
`, litterID, userID).Scan(&ownerCheck)
if err != nil {
http.Error(w, "litter not found", http.StatusNotFound)
return
}
accJSON, _ := json.Marshal(pup.Accomplishments)
_, dbErr := repo.Pool().Exec(r.Context(), `
INSERT INTO kennel_puppy_buyers (
id, litter_id, puppy_call_name, puppy_registered_name, sex, placement_type,
buyer_name, buyer_email, receive_birthday_emails, receive_holiday_updates, accomplishments
) VALUES ($1::uuid, $2::uuid, $3, $4, $5, $6, $7, $8, $9, $10, $11::jsonb)
`, pup.ID, litterID, pup.PuppyCallName, pup.PuppyRegisteredName, pup.Sex, pup.PlacementType,
pup.BuyerName, pup.BuyerEmail, pup.ReceiveBirthdayEmails, pup.ReceiveHolidayUpdates, string(accJSON))
if dbErr != nil {
http.Error(w, "failed to save puppy buyer: "+dbErr.Error(), http.StatusInternalServerError)
return
}
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(pup)
return
}

litterMu.Lock()
defer litterMu.Unlock()
list := memLittersByUser[userID]
for i := range list {
if list[i].ID == litterID {
list[i].Puppies = append(list[i].Puppies, pup)
memLittersByUser[userID] = list
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(pup)
return
}
}
http.Error(w, "litter not found", http.StatusNotFound)
})

mux.HandleFunc("DELETE /api/v1/litters/{id}/puppies/{puppyId}", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
litterID := r.PathValue("id")
puppyID := r.PathValue("puppyId")
if repo != nil && repo.Pool() != nil {
_, _ = repo.Pool().Exec(r.Context(), `
DELETE FROM kennel_puppy_buyers p
USING kennel_litters l
WHERE p.id = $1::uuid AND p.litter_id = $2::uuid AND l.id = p.litter_id AND l.user_id = $3::uuid
`, puppyID, litterID, userID)
} else {
litterMu.Lock()
list := memLittersByUser[userID]
for i := range list {
if list[i].ID == litterID {
filtered := make([]PuppyBuyerRecord, 0, len(list[i].Puppies))
for _, p := range list[i].Puppies {
if p.ID != puppyID {
filtered = append(filtered, p)
}
}
list[i].Puppies = filtered
}
}
memLittersByUser[userID] = list
litterMu.Unlock()
}
w.Header().Set("Content-Type", "application/json")
w.Write([]byte(`{"deleted":true}`))
})

mux.HandleFunc("POST /api/v1/litters/{id}/compose-greeting", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}
litterID := r.PathValue("id")
var body struct {
GreetingType string `json:"greeting_type"`
KennelName   string `json:"kennel_name"`
CustomNote   string `json:"custom_note"`
}
_ = json.NewDecoder(r.Body).Decode(&body)
if strings.TrimSpace(body.KennelName) == "" {
body.KennelName = "Our Kennel"
}

all := loadLittersForUser(r.Context(), repo, userID)
for i := range all {
if all[i].ID == litterID {
l := all[i]
var recipients []string
var litterHighlights []string
now := time.Now().UTC()

for _, p := range l.Puppies {
if body.GreetingType == "birthday" && p.ReceiveBirthdayEmails && p.BuyerEmail != "" {
recipients = append(recipients, p.BuyerEmail)
} else if body.GreetingType != "birthday" && p.ReceiveHolidayUpdates && p.BuyerEmail != "" {
recipients = append(recipients, p.BuyerEmail)
}
if len(p.Accomplishments) > 0 {
litterHighlights = append(litterHighlights, fmt.Sprintf("• %s (%s): %s", p.PuppyCallName, p.BuyerName, strings.Join(p.Accomplishments, "; ")))
}
}

if repo != nil && repo.Pool() != nil {
_, _ = repo.Pool().Exec(r.Context(), `
UPDATE kennel_puppy_buyers SET last_greeting_sent_at = $1 WHERE litter_id = $2::uuid
`, now, litterID)
}

subject := fmt.Sprintf("Happy Birthday from %s! (%s)", body.KennelName, l.LitterLabel)
if body.GreetingType != "birthday" {
subject = fmt.Sprintf("Season's Greetings & %d Year-in-Review from %s!", now.Year(), body.KennelName)
}

var sb strings.Builder
sb.WriteString(fmt.Sprintf("Hello %s Family!\n\n", l.LitterLabel))
if body.GreetingType == "birthday" {
sb.WriteString(fmt.Sprintf("Wishing our %s pups a very Happy Birthday! We love seeing photos and updates of how much they've grown.\n\n", l.LitterLabel))
} else {
sb.WriteString(fmt.Sprintf("Happy Holidays from %s! Here is what Mom, Dad, and the littermates accomplished this year:\n\n", body.KennelName))
}

if l.SireName != "" || l.DamName != "" {
sb.WriteString(fmt.Sprintf("PARENTS: %s x %s\n\n", l.SireName, l.DamName))
}
if len(l.ParentNews) > 0 {
sb.WriteString("PARENTS' HIGHLIGHTS:\n")
for _, news := range l.ParentNews {
sb.WriteString("• " + news + "\n")
}
sb.WriteString("\n")
}
if len(litterHighlights) > 0 {
sb.WriteString("LITTERMATES' ACCOMPLISHMENTS:\n")
sb.WriteString(strings.Join(litterHighlights, "\n") + "\n\n")
}
if strings.TrimSpace(body.CustomNote) != "" {
sb.WriteString(body.CustomNote + "\n\n")
}
sb.WriteString("Warmest wishes,\n" + body.KennelName)

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"subject":         subject,
"bcc_recipients":  recipients,
"recipient_count": len(recipients),
"body_text":       sb.String(),
"sent_at":         now,
})
return
}
}
http.Error(w, "litter not found", http.StatusNotFound)
})
}