package main

import (
"encoding/json"
"fmt"
"net/http"
"strings"
"sync"
"time"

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
litterMu sync.RWMutex
litters  = []BreederLitter{
{
ID:          "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
LitterLabel: "2025 Pippa x Maverick Litter",
SireName:    "GCHS Starlight's Sovereign King",
DamName:     "CH Starlight's Dancing Queen RN",
WhelpedDate: "2025-12-12",
ParentNews: []string{
"Dam (Pippa) earned 2 new Grand Champion majors and 14 GCH points in 2026",
"Sire (King) won Group 2 at the Midwest Winter Classic",
},
Puppies: []PuppyBuyerRecord{
{
ID:                    "bbbbbbbb-1111-1111-1111-111111111111",
LitterID:              "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
PuppyCallName:         "Scout",
PuppyRegisteredName:   "Starlight's Trailblazer CGC",
Sex:                   "M",
PlacementType:         "performance",
BuyerName:             "Emily & Mark Dawson",
BuyerEmail:            "edawson.agility@example.com",
ReceiveBirthdayEmails: true,
ReceiveHolidayUpdates: true,
Accomplishments:       []string{"Earned AKC Canine Good Citizen (CGC)", "2 Qs in Novice Rally"},
},
{
ID:                    "bbbbbbbb-2222-2222-2222-222222222222",
LitterID:              "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa",
PuppyCallName:         "clover",
PuppyRegisteredName:   "Starlight's Lucky Penny",
Sex:                   "F",
PlacementType:         "companion",
BuyerName:             "Sarah Jenkins",
BuyerEmail:            "sjenkins.family@example.com",
ReceiveBirthdayEmails: true,
ReceiveHolidayUpdates: true,
Accomplishments:       []string{"Graduated AKC S.T.A.R. Puppy class"},
},
},
},
}
)

func registerLitterBuyerRoutes(mux *http.ServeMux) {
mux.HandleFunc("GET /api/v1/litters", func(w http.ResponseWriter, r *http.Request) {
litterMu.RLock()
defer litterMu.RUnlock()
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(litters)
})

mux.HandleFunc("POST /api/v1/litters", func(w http.ResponseWriter, r *http.Request) {
var req BreederLitter
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid litter payload", http.StatusBadRequest)
return
}
req.ID = uuid.New().String()
if req.Puppies == nil {
req.Puppies = []PuppyBuyerRecord{}
}
if req.ParentNews == nil {
req.ParentNews = []string{}
}
litterMu.Lock()
litters = append([]BreederLitter{req}, litters...)
litterMu.Unlock()

w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(req)
})

mux.HandleFunc("POST /api/v1/litters/{id}/puppies", func(w http.ResponseWriter, r *http.Request) {
litterID := r.PathValue("id")
var pup PuppyBuyerRecord
if err := json.NewDecoder(r.Body).Decode(&pup); err != nil {
http.Error(w, "invalid puppy buyer payload", http.StatusBadRequest)
return
}
pup.ID = uuid.New().String()
pup.LitterID = litterID
if pup.Accomplishments == nil {
pup.Accomplishments = []string{}
}

litterMu.Lock()
defer litterMu.Unlock()
for i := range litters {
if litters[i].ID == litterID {
litters[i].Puppies = append(litters[i].Puppies, pup)
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(pup)
return
}
}
http.Error(w, "litter not found", http.StatusNotFound)
})

// Generates a personalized Birthday or Holiday Year-in-Review digest for a litter
mux.HandleFunc("POST /api/v1/litters/{id}/compose-greeting", func(w http.ResponseWriter, r *http.Request) {
litterID := r.PathValue("id")
var body struct {
GreetingType string `json:"greeting_type"` // birthday or holiday
KennelName   string `json:"kennel_name"`
CustomNote   string `json:"custom_note"`
}
_ = json.NewDecoder(r.Body).Decode(&body)
if body.KennelName == "" {
body.KennelName = "Starlight Kennels"
}

litterMu.Lock()
defer litterMu.Unlock()

for i := range litters {
if litters[i].ID == litterID {
l := &litters[i]
var recipients []string
var litterHighlights []string

now := time.Now().UTC()
for j := range l.Puppies {
p := &l.Puppies[j]
if body.GreetingType == "birthday" && p.ReceiveBirthdayEmails {
recipients = append(recipients, p.BuyerEmail)
p.LastGreetingSentAt = &now
} else if body.GreetingType != "birthday" && p.ReceiveHolidayUpdates {
recipients = append(recipients, p.BuyerEmail)
p.LastGreetingSentAt = &now
}
if len(p.Accomplishments) > 0 {
litterHighlights = append(litterHighlights, fmt.Sprintf("• %s (%s): %s", p.PuppyCallName, p.BuyerName, strings.Join(p.Accomplishments, "; ")))
}
}

subject := fmt.Sprintf("Happy Birthday from %s! (%s)", body.KennelName, l.LitterLabel)
if body.GreetingType != "birthday" {
subject = fmt.Sprintf("Season's Greetings & %d Year-in-Review from %s!", now.Year(), body.KennelName)
}

var sb strings.Builder
sb.WriteString(fmt.Sprintf("Hello %s Family!\n\n", l.LitterLabel))
if body.GreetingType == "birthday" {
sb.WriteString(fmt.Sprintf("Wishing our wonderful %s pups a very Happy Birthday! We love seeing photos and updates of how much they've grown.\n\n", l.LitterLabel))
} else {
sb.WriteString(fmt.Sprintf("Happy Holidays from %s! Here is what Mom, Dad, and the littermates accomplished this year:\n\n", body.KennelName))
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