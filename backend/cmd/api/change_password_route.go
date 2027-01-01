package main

import (
"context"
"encoding/json"
"net/http"
"strings"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
"golang.org/x/crypto/bcrypt"
)

func registerChangePasswordRoute(mux *http.ServeMux, repo *db.Repository) {
mux.HandleFunc("POST /api/v1/auth/change-password", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil || strings.TrimSpace(userID) == "" {
http.Error(w, "unauthorized", http.StatusUnauthorized)
return
}

var req struct {
CurrentPassword string `json:"current_password"`
NewPassword     string `json:"new_password"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}

req.CurrentPassword = strings.TrimSpace(req.CurrentPassword)
req.NewPassword = strings.TrimSpace(req.NewPassword)

if len(req.NewPassword) < 8 {
http.Error(w, "new password must be at least 8 characters", http.StatusBadRequest)
return
}

if repo == nil || repo.Pool() == nil {
http.Error(w, "database unavailable", http.StatusServiceUnavailable)
return
}

ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
defer cancel()

var existingHash string
err = repo.Pool().QueryRow(ctx, `
SELECT password_hash
FROM users
WHERE id = $1::uuid
`, userID).Scan(&existingHash)
if err != nil {
http.Error(w, "user not found", http.StatusNotFound)
return
}

if err := bcrypt.CompareHashAndPassword([]byte(existingHash), []byte(req.CurrentPassword)); err != nil {
http.Error(w, "current password is incorrect", http.StatusUnauthorized)
return
}

newHash, err := bcrypt.GenerateFromPassword([]byte(req.NewPassword), bcrypt.DefaultCost)
if err != nil {
http.Error(w, "failed to hash new password", http.StatusInternalServerError)
return
}

_, err = repo.Pool().Exec(ctx, `
UPDATE users
SET password_hash = $1, updated_at = NOW()
WHERE id = $2::uuid
`, string(newHash), userID)
if err != nil {
http.Error(w, "failed to update password", http.StatusInternalServerError)
return
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"status":  "ok",
"message": "Password updated successfully.",
})
})
}