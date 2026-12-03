package main

import (
"crypto/rand"
"encoding/json"
"fmt"
"log"
"math/big"
"net/http"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/auth"
"github.com/brannonlong82-spec/title_quest/backend/internal/db"
"github.com/brannonlong82-spec/title_quest/backend/internal/mailer"
)

type resetCodeEntry struct {
Code      string
ExpiresAt time.Time
}

var (
resetMu    sync.Mutex
resetCodes = map[string]resetCodeEntry{}
)

func generateSixDigitCode() string {
n, err := rand.Int(rand.Reader, big.NewInt(900000))
if err != nil {
return "123456"
}
return fmt.Sprintf("%06d", n.Int64()+100000)
}

func registerPasswordResetRoutes(mux *http.ServeMux, repo *db.Repository) {
// Step 1: Request a 6-digit password reset code
mux.HandleFunc("POST /api/v1/auth/forgot-password", func(w http.ResponseWriter, r *http.Request) {
var req struct {
Email string `json:"email"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

email := strings.ToLower(strings.TrimSpace(req.Email))
if email == "" {
http.Error(w, "email is required", http.StatusBadRequest)
return
}

var exists bool
if repo != nil {
if _, err := repo.GetUserByEmail(r.Context(), email); err == nil {
exists = true
}
} else {
mu.RLock()
_, exists = memoryUsers[email]
mu.RUnlock()
}

resp := map[string]any{
"status":  "ok",
"message": "If an account exists for that email, a 6-digit reset code has been sent.",
}

if exists {
code := generateSixDigitCode()
resetMu.Lock()
resetCodes[email] = resetCodeEntry{
Code:      code,
ExpiresAt: time.Now().Add(15 * time.Minute),
}
resetMu.Unlock()

if mailer.IsConfigured() {
if err := mailer.SendPasswordResetCode(email, code); err != nil {
log.Printf("[PASSWORD RESET] Failed to send email to %s: %v", email, err)
http.Error(w, "failed to send reset email, please try again", http.StatusInternalServerError)
return
}
log.Printf("[PASSWORD RESET] Reset email delivered to %s", email)
} else {
log.Printf("[PASSWORD RESET] (Dev Mode) 6-digit code for %s: %s (expires in 15m)", email, code)
resp["dev_reset_code"] = code
}
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(resp)
})

// Step 2: Verify 6-digit code and set new password
mux.HandleFunc("POST /api/v1/auth/reset-password", func(w http.ResponseWriter, r *http.Request) {
var req struct {
Email       string `json:"email"`
Code        string `json:"code"`
NewPassword string `json:"new_password"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

email := strings.ToLower(strings.TrimSpace(req.Email))
code := strings.TrimSpace(req.Code)
if email == "" || code == "" || len(req.NewPassword) < 6 {
http.Error(w, "email, 6-digit code, and new password (min 6 chars) are required", http.StatusBadRequest)
return
}

resetMu.Lock()
entry, ok := resetCodes[email]
if !ok || entry.Code != code || time.Now().After(entry.ExpiresAt) {
resetMu.Unlock()
http.Error(w, "invalid or expired reset code", http.StatusBadRequest)
return
}
delete(resetCodes, email)
resetMu.Unlock()

newHash, err := auth.HashPassword(req.NewPassword)
if err != nil {
http.Error(w, "failed to secure new password", http.StatusInternalServerError)
return
}

if repo != nil {
if err := repo.UpdateUserPassword(r.Context(), email, newHash); err != nil {
http.Error(w, "failed to update password", http.StatusInternalServerError)
return
}
} else {
mu.Lock()
if u, found := memoryUsers[email]; found {
u.PasswordHash = newHash
memoryUsers[email] = u
}
mu.Unlock()
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]string{
"status":  "ok",
"message": "Password updated. You can now sign in with your new password.",
})
})
}