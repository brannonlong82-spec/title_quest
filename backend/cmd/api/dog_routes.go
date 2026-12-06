package main

import (
"context"
"encoding/base64"
"encoding/json"
"fmt"
"log"
"net/http"`n`t"os"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
"github.com/google/uuid"
)

var (
memDogsMu sync.RWMutex
memDogs   = map[string][]db.DogRecord{}
memLogs   = map[string][]db.ShowLogRecord{}
)

func extractUserIDFromAuth(r *http.Request, repo *db.Repository) (string, error) {
hdr := strings.TrimSpace(r.Header.Get("Authorization"))
if !strings.HasPrefix(strings.ToLower(hdr), "bearer ") {
return "", fmt.Errorf("missing bearer token")
}
token := strings.TrimSpace(hdr[7:])
parts := strings.Split(token, ".")
if len(parts) < 2 {
return "", fmt.Errorf("malformed token")
}
payloadBytes, err := base64.RawURLEncoding.DecodeString(parts[1])
if err != nil {
return "", fmt.Errorf("invalid token encoding")
}
var claims map[string]any
if err := json.Unmarshal(payloadBytes, &claims); err != nil {
return "", fmt.Errorf("invalid token payload")
}
for _, key := range []string{"user_id", "sub", "uid", "id"} {
if v, ok := claims[key].(string); ok && strings.TrimSpace(v) != "" {
return strings.TrimSpace(v), nil
}
}
if email, ok := claims["email"].(string); ok && strings.TrimSpace(email) != "" && repo != nil {
if u, err := repo.GetUserByEmail(r.Context(), email); err == nil {
return u.ID.String(), nil
}
}
return "", fmt.Errorf("unable to resolve user from token")
}

func applyStatsToDogs(dogs []db.DogRecord, logsByDog map[string][]db.ShowLogRecord) []db.DogRecord {
for i := range dogs {
logs := logsByDog[dogs[i].ID]
judgeSet := map[string]bool{}
judges := []string{}
earned := 0
majors := 0

for _, l := range logs {
if j := strings.TrimSpace(l.JudgeName); j != "" && !judgeSet[j] {
judgeSet[j] = true
judges = append(judges, j)
}
if dogs[i].ActiveSport == "conformation" {
earned += l.PointsEarned
if l.IsMajor || l.PointsEarned >= 3 {
majors++
}
} else {
if l.Outcome == "q" {
if l.PointsEarned > 0 {
earned += l.PointsEarned
} else {
earned++
}
}
}
}

dogs[i].Earned = earned
dogs[i].MajorsEarned = majors
dogs[i].ShowsEntered = len(logs)
dogs[i].Judges = judges
}
return dogs
}

func maxDogsForTier(tier string) int {
switch strings.ToLower(strings.TrimSpace(tier)) {
case "basic":
return 1
case "silver":
return 3
case "gold", "beta", "lifetime_gold":
return 9999
case "trial", "free":
// Trial/free aligns with chosen tier; defaults to Basic (1) if unspecified
return 1
default:
return 1
}
}
switch strings.ToLower(strings.TrimSpace(tier)) {
case "beta", "lifetime_gold", "gold":
return 9999
case "silver":
return 4
case "basic":
return 1
case "trial", "free":
return 2
default:
return 9999
}
}

func registerDogRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil {
if err := repo.EnsureDogColumns(context.Background()); err != nil {
log.Printf("Warning: could not ensure dog goal columns: %v", err)
}
}

// GET /api/v1/dogs — list authenticated user's dogs + show logs
mux.HandleFunc("GET /api/v1/dogs", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}

if repo != nil {
dogs, err := repo.ListDogsForUser(r.Context(), userID)
if err != nil {
http.Error(w, "failed to load dogs: "+err.Error(), http.StatusInternalServerError)
return
}
logsByDog, err := repo.ListShowLogsForUser(r.Context(), userID)
if err != nil {
http.Error(w, "failed to load show logs: "+err.Error(), http.StatusInternalServerError)
return
}
dogs = applyStatsToDogs(dogs, logsByDog)
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"dogs":        dogs,
"logs_by_dog":  logsByDog,
				"goals_by_dog": fetchGoalsByDogMap(r.Context(), repo, dogs),
})
return
}

memDogsMu.RLock()
dogs := append([]db.DogRecord{}, memDogs[userID]...)
logsByDog := map[string][]db.ShowLogRecord{}
for _, d := range dogs {
logsByDog[d.ID] = append([]db.ShowLogRecord{}, memLogs[d.ID]...)
}
memDogsMu.RUnlock()

dogs = applyStatsToDogs(dogs, logsByDog)
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"dogs":        dogs,
"logs_by_dog":  logsByDog,
				"goals_by_dog": fetchGoalsByDogMap(r.Context(), repo, dogs),
})
})

// POST /api/v1/dogs — create a new dog (enforces Free=1 / Silver=3 / Gold=unlimited)
mux.HandleFunc("POST /api/v1/dogs", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
var in db.DogInput
if err := json.NewDecoder(r.Body).Decode(&in); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

if repo != nil {
existingDogs, err := repo.ListDogsForUser(r.Context(), userID)
if err == nil {
userTier := "free"
if uid, parseErr := uuid.Parse(userID); parseErr == nil {
if u, uErr := repo.GetUserByID(r.Context(), uid); uErr == nil && u.Tier != "" {
					
userTier = u.Tier
}
}
limit := maxDogsForTier(userTier)
if len(existingDogs) >= limit {
http.Error(w, fmt.Sprintf("tier limit reached: %s plan allows up to %d dog(s)", strings.ToUpper(userTier), limit), http.StatusPaymentRequired)
return
}
}

dog, err := repo.CreateDogForUser(r.Context(), userID, in)
if err != nil {
http.Error(w, "failed to create dog: "+err.Error(), http.StatusBadRequest)
return
}
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(dog)
return
}

id := fmt.Sprintf("dog-%d", time.Now().UnixNano())
dog := db.DogRecord{
ID: id, CallName: in.CallName, RegisteredName: in.RegisteredName,
AKCNumber: in.AKCNumber, MicrochipNumber: in.MicrochipNumber, Breed: in.Breed,
Sex: in.Sex, JumpHeight: in.JumpHeight, SireName: in.SireName, DamName: in.DamName,
BreederName: in.BreederName, OFAUrl: in.OFAUrl, SocialHandle: in.SocialHandle,
ActiveSport: in.ActiveSport, TargetCode: in.TargetCode, TargetName: in.TargetName,
RequiredCount: in.RequiredCount, Judges: []string{},
}
memDogsMu.Lock()
memDogs[userID] = append(memDogs[userID], dog)
memDogsMu.Unlock()
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(dog)
})

// PUT /api/v1/dogs/{id} — edit an existing dog
mux.HandleFunc("PUT /api/v1/dogs/{id}", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
dogID := r.PathValue("id")
var in db.DogInput
if err := json.NewDecoder(r.Body).Decode(&in); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

if repo != nil {
dog, err := repo.UpdateDogForUser(r.Context(), userID, dogID, in)
if err != nil {
http.Error(w, err.Error(), http.StatusBadRequest)
return
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(dog)
return
}

memDogsMu.Lock()
defer memDogsMu.Unlock()
list := memDogs[userID]
for i := range list {
if list[i].ID == dogID {
list[i].CallName = in.CallName
list[i].RegisteredName = in.RegisteredName
list[i].AKCNumber = in.AKCNumber
list[i].MicrochipNumber = in.MicrochipNumber
list[i].Breed = in.Breed
list[i].Sex = in.Sex
list[i].OFAUrl = in.OFAUrl
list[i].SocialHandle = in.SocialHandle
list[i].ActiveSport = in.ActiveSport
list[i].TargetCode = in.TargetCode
list[i].TargetName = in.TargetName
list[i].RequiredCount = in.RequiredCount
memDogs[userID] = list
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(list[i])
return
}
}
http.Error(w, "dog not found", http.StatusNotFound)
})

// DELETE /api/v1/dogs/{id} — delete a dog & its logs
mux.HandleFunc("DELETE /api/v1/dogs/{id}", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
dogID := r.PathValue("id")

if repo != nil {
if err := repo.DeleteDogForUser(r.Context(), userID, dogID); err != nil {
http.Error(w, err.Error(), http.StatusBadRequest)
return
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]string{"status": "deleted"})
return
}

memDogsMu.Lock()
list := memDogs[userID]
filtered := make([]db.DogRecord, 0, len(list))
for _, d := range list {
if d.ID != dogID {
filtered = append(filtered, d)
}
}
memDogs[userID] = filtered
delete(memLogs, dogID)
memDogsMu.Unlock()
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]string{"status": "deleted"})
})

// POST /api/v1/logs — save a show/run log to Supabase
mux.HandleFunc("POST /api/v1/logs", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
var in db.ShowLogInput
if err := json.NewDecoder(r.Body).Decode(&in); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

if repo != nil {
saved, err := repo.CreateShowLogForUser(r.Context(), userID, in)
if err != nil {
http.Error(w, "failed to save show log: "+err.Error(), http.StatusBadRequest)
return
}
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(saved)
return
}

saved := db.ShowLogRecord{
ID: fmt.Sprintf("log-%d", time.Now().UnixNano()), DogID: in.DogID,
EventName: in.EventName, EventDate: time.Now().Format("2006-01-02"),
Sport: in.Sport, ClassName: in.ClassName, Outcome: in.Outcome,
Score: in.Score, Placement: in.Placement, PointsEarned: in.PointsEarned,
IsMajor: in.IsMajor, JudgeName: in.JudgeName, Notes: in.Notes,
}
memDogsMu.Lock()
memLogs[in.DogID] = append([]db.ShowLogRecord{saved}, memLogs[in.DogID]...)
memDogsMu.Unlock()
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(saved)
})

// DELETE /api/v1/logs/{id} — delete a show log
mux.HandleFunc("DELETE /api/v1/logs/{id}", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
logID := r.PathValue("id")

if repo != nil {
if err := repo.DeleteShowLogForUser(r.Context(), userID, logID); err != nil {
http.Error(w, err.Error(), http.StatusBadRequest)
return
}
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]string{"status": "deleted"})
})
}