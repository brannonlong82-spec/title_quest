package main

import (
"context"
"encoding/json"
"log"
"net/http"
"os"
	"github.com/joho/godotenv"
"path/filepath"
"strconv"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/akcengine"
"github.com/brannonlong82-spec/title_quest/backend/internal/auth"
"github.com/brannonlong82-spec/title_quest/backend/internal/db"
"github.com/brannonlong82-spec/title_quest/backend/internal/models"
"github.com/brannonlong82-spec/title_quest/backend/internal/rules"
"github.com/google/uuid"
)

var (
mu          sync.RWMutex
memoryLogs  = []models.ShowLog{}
memoryUsers = map[string]models.User{} // keyed by lowercase email
)

func isBetaTierEnabled() bool {
v := strings.ToLower(strings.TrimSpace(os.Getenv("BETA_TIER_ENABLED")))
return v == "" || v == "1" || v == "true" || v == "yes"
}
func main() {
	_ = godotenv.Load()
ctx := context.Background()

rulesDir := os.Getenv("RULES_DATA_DIR")
if rulesDir == "" {
rulesDir = filepath.Join("..", "rules_data")
}
catalog, err := rules.LoadCatalog(rulesDir)
if err != nil {
log.Fatalf("Failed to load AKC rules catalog from %s: %v", rulesDir, err)
}
log.Printf("Loaded %d AKC titles and %d Conformation point schedules", len(catalog.Titles), len(catalog.PointSchedules))

var repo *db.Repository
if dbURL := os.Getenv("DATABASE_URL"); dbURL != "" {
r, err := db.NewRepository(ctx, dbURL)
if err != nil {
log.Fatalf("Failed to connect to PostgreSQL: %v", err)
}
defer r.Close()
if err := r.SeedAKCRules(ctx, catalog); err != nil {
log.Fatalf("Failed to seed AKC rules into PostgreSQL: %v", err)
}
repo = r
log.Println("Connected to PostgreSQL and seeded AKC rules")
} else {
log.Println("DATABASE_URL not set — running with in-memory store + JSON rules catalog")
}

mux := http.NewServeMux()
	registerSmartEventAgentRoutes(mux, repo)

mux.HandleFunc("GET /health", func(w http.ResponseWriter, r *http.Request) {
w.Header().Set("Content-Type", "application/json")
w.Write([]byte(`{"status":"ok","service":"K9 Atlas-api"}`))
})

// 1. User Registration
mux.HandleFunc("POST /api/v1/auth/register", func(w http.ResponseWriter, r *http.Request) {
var req models.AuthRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}
email := strings.ToLower(strings.TrimSpace(req.Email))
if email == "" || len(req.Password) < 6 || strings.TrimSpace(req.FullName) == "" {
http.Error(w, "full_name, valid email, and password (min 6 chars) are required", http.StatusBadRequest)
return
}

hash, err := auth.HashPassword(req.Password)
if err != nil {
http.Error(w, "failed to secure password", http.StatusInternalServerError)
return
}

newUser := models.User{
ID:           uuid.New(),
Email:        email,
PasswordHash: hash,
FullName:     strings.TrimSpace(req.FullName),
KennelName:   strings.TrimSpace(req.KennelName),
AKCDivision:  strings.TrimSpace(req.AKCDivision),
Tier:         "beta",
CreatedAt:    time.Now(),
}

if repo != nil {
created, err := repo.CreateUser(r.Context(), newUser)
if err != nil {
http.Error(w, "email already registered or database error", http.StatusConflict)
return
}
newUser = created
} else {
mu.Lock()
if _, exists := memoryUsers[email]; exists {
mu.Unlock()
http.Error(w, "an account with that email already exists", http.StatusConflict)
return
}
memoryUsers[email] = newUser
mu.Unlock()
}

token, err := auth.GenerateToken(newUser.ID, newUser.Email)
if err != nil {
http.Error(w, "failed to generate session token", http.StatusInternalServerError)
return
}

w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(models.AuthResponse{Token: token, User: newUser})
})

// 2. User Sign-In
mux.HandleFunc("POST /api/v1/auth/login", func(w http.ResponseWriter, r *http.Request) {
var req models.AuthRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}
email := strings.ToLower(strings.TrimSpace(req.Email))

var user models.User
var found bool

if repo != nil {
u, err := repo.GetUserByEmail(r.Context(), email)
if err == nil {
user = u
found = true
}
} else {
mu.RLock()
u, ok := memoryUsers[email]
mu.RUnlock()
user = u
found = ok
}

if !found || !auth.CheckPassword(user.PasswordHash, req.Password) {
http.Error(w, "invalid email or password", http.StatusUnauthorized)
return
}

token, err := auth.GenerateToken(user.ID, user.Email)
if err != nil {
http.Error(w, "failed to generate session token", http.StatusInternalServerError)
return
}

w.Header().Set("Content-Type", "application/json")
user.Tier = normalizeBetaTier(user.Tier)
	json.NewEncoder(w).Encode(models.AuthResponse{Token: token, User: user})
})

// 3. Validate Current Session (/me)
mux.HandleFunc("GET /api/v1/auth/me", func(w http.ResponseWriter, r *http.Request) {
header := r.Header.Get("Authorization")
tokenStr := strings.TrimPrefix(header, "Bearer ")
userID, err := auth.ParseToken(strings.TrimSpace(tokenStr))
if err != nil {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}

var user models.User
var found bool
if repo != nil {
u, err := repo.GetUserByID(r.Context(), userID)
if err == nil {
user = u
found = true
}
} else {
mu.RLock()
for _, u := range memoryUsers {
if u.ID == userID {
user = u
found = true
break
}
}
mu.RUnlock()
}

if !found {
http.Error(w, "user not found", http.StatusNotFound)
return
}

w.Header().Set("Content-Type", "application/json")
user.Tier = normalizeBetaTier(user.Tier)
	json.NewEncoder(w).Encode(user)
})

// AKC Rules & Roadmaps
mux.HandleFunc("GET /api/v1/rules/titles", func(w http.ResponseWriter, r *http.Request) {
sportFilter := strings.ToLower(strings.TrimSpace(r.URL.Query().Get("sport")))
var out []rules.TitleDefinition
for _, t := range catalog.Titles {
if sportFilter == "" || strings.ToLower(t.Sport) == sportFilter {
out = append(out, t)
}
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(out)
})

mux.HandleFunc("GET /api/v1/rules/roadmap/{code}", func(w http.ResponseWriter, r *http.Request) {
code := r.PathValue("code")
upperCode := strings.ToUpper(strings.TrimSpace(code))
if upperCode == "GCHB" || upperCode == "GCHS" || upperCode == "GCHG" || upperCode == "GCHP" {
ptsMap := map[string]int{"GCHB": 100, "GCHS": 200, "GCHG": 400, "GCHP": 800}
nameMap := map[string]string{
"GCHB": "Grand Champion Bronze",
"GCHS": "Grand Champion Silver",
"GCHG": "Grand Champion Gold",
"GCHP": "Grand Champion Platinum",
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"code":           upperCode,
"name":           nameMap[upperCode],
"sport":          "conformation",
"required_count": ptsMap[upperCode],
"steps": []map[string]any{
{"step": 1, "title": "Complete AKC Grand Champion (GCH)", "description": "25 GCH points including 3 majors under 3 different judges."},
{"step": 2, "title": "Accumulate Grand Championship Level Points", "description": "Earn required cumulative GCH points in Best of Breed competition."},
},
})
return
}
roadmap, err := catalog.BuildGoalRoadmap(code)
if err != nil {
http.Error(w, err.Error(), http.StatusNotFound)
return
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"target_code": strings.ToUpper(code),
"total_steps": len(roadmap),
"steps":       roadmap,
})
})

mux.HandleFunc("GET /api/v1/rules/points", func(w http.ResponseWriter, r *http.Request) {
q := r.URL.Query()
division := q.Get("division")
breed := q.Get("breed")
sex := q.Get("sex")
defeated, _ := strconv.Atoi(q.Get("defeated"))

thresholds := catalog.LookupThresholds(division, breed, sex)
pts, isMajor := akcengine.CalculateConformationPoints(defeated, thresholds)

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"division":      division,
"breed":         breed,
"sex":           sex,
"dogs_defeated": defeated,
"points_earned": pts,
"is_major":      isMajor,
"thresholds":    thresholds,
})
})

// Ringside Quick-Log
mux.HandleFunc("POST /api/v1/logs/demo", func(w http.ResponseWriter, r *http.Request) {
var req models.ShowLog
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, err.Error(), http.StatusBadRequest)
return
}
if req.ID == uuid.Nil {
req.ID = uuid.New()
}
if req.EventDate.IsZero() {
req.EventDate = time.Now()
}

if req.Sport == "conformation" && req.DogsDefeated > 0 && req.PointsEarned == 0 {
thresholds := catalog.LookupThresholds("Division 4 (Midwest)", "Australian Shepherd", "F")
pts, major := akcengine.CalculateConformationPoints(req.DogsDefeated, thresholds)
req.PointsEarned = pts
req.IsMajor = major
}

var allLogs []models.ShowLog
if repo != nil {
saved, err := repo.InsertShowLog(r.Context(), req)
if err != nil {
http.Error(w, err.Error(), http.StatusInternalServerError)
return
}
req = saved
allLogs, err = repo.ListShowLogsByDog(r.Context(), req.DogID)
if err != nil {
http.Error(w, err.Error(), http.StatusInternalServerError)
return
}
} else {
mu.Lock()
memoryLogs = append(memoryLogs, req)
allLogs = append([]models.ShowLog(nil), memoryLogs...)
mu.Unlock()
}

progress := akcengine.EvaluateChampionProgress(allLogs)

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"saved_log": req,
"progress":  progress,
})
})

registerTrialRoutes(mux)
	registerOCRRoutes(mux)
	registerSocialAndCanvaRoutes(mux, repo)
	registerSocialPublishRoutes(mux, repo)
	registerSocialOAuthPhase2Routes(mux, repo)
	registerRegistryImportRoutes(mux)
	registerHeatTrackerRoutes(mux, repo)
	registerLitterBuyerRoutes(mux, repo)
	registerKennelOpsRoutes(mux, repo)
	registerPasswordResetRoutes(mux, repo)
	registerDogRoutes(mux, repo)
	registerKennelRoutes(mux, repo)
	registerShowAlbumRoutes(mux, repo)
	registerDocumentVaultRoutes(mux, repo)
	registerFileImportQuotaRoutes(mux, repo)
	registerDogGoalsRoutes(mux, repo)
	registerDogProfileExtrasRoutes(mux, repo)
	registerDogQuickLookRoutes(mux, repo)
	registerHealthRecordsRoutes(mux, repo)
	registerHealthRecordsAgentRoutes(mux, repo)
	registerChangeLogRoutes(mux, repo)
	registerLogUpdateRoutes(mux, repo)
	registerTierRoutes(mux, repo)
	registerBillingRoutes(mux, repo)
	registerPuppyGiftRoutes(mux, repo)

	port := os.Getenv("PORT")
if port == "" {
port = "8080"
}
log.Printf("K9 Atlas Go API listening on :%s", port)
log.Fatal(http.ListenAndServe(":"+port, corsMiddleware(mux)))
}

func normalizeBetaTier(tier string) string {
t := strings.ToLower(strings.TrimSpace(tier))
if isBetaTierEnabled() && (t == "" || t == "free" || t == "trial") {
return "beta"
}
return t
}

func corsMiddleware(next http.Handler) http.Handler {
return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
w.Header().Set("Access-Control-Allow-Origin", "*")
w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
w.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization")
if r.Method == "OPTIONS" {
w.WriteHeader(http.StatusOK)
return
}
next.ServeHTTP(w, r)
})
}
