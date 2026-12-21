package main

import (
"encoding/json"
"net/http"
"strings"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

func registerKennelRoutes(mux *http.ServeMux, repo *db.Repository) {
// GET /api/v1/kennels — list all kennels/workspaces for the active user
mux.HandleFunc("GET /api/v1/kennels", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
if repo == nil {
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{"kennels": []any{}})
return
}
kennels, err := repo.ListKennelsForUser(r.Context(), userID)
if err != nil {
http.Error(w, "failed to load kennels: "+err.Error(), http.StatusInternalServerError)
return
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{"kennels": kennels})
})

// POST /api/v1/kennels — create a new kennel workspace
mux.HandleFunc("POST /api/v1/kennels", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
var body struct {
Name        string `json:"name"`
AKCDivision string `json:"akc_division"`
}
if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}
k, err := repo.CreateKennel(r.Context(), userID, body.Name, body.AKCDivision)
if err != nil {
http.Error(w, err.Error(), http.StatusBadRequest)
return
}
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(k)
})

// GET /api/v1/kennels/{id}/members — list members of a kennel
mux.HandleFunc("GET /api/v1/kennels/{id}/members", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
kennelID := strings.TrimSpace(r.PathValue("id"))
members, err := repo.ListKennelMembers(r.Context(), userID, kennelID)
if err != nil {
http.Error(w, err.Error(), http.StatusForbidden)
return
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{"members": members})
})

// POST /api/v1/kennels/{id}/members — add/update member by email
mux.HandleFunc("POST /api/v1/kennels/{id}/members", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
kennelID := strings.TrimSpace(r.PathValue("id"))
var body struct {
Email         string `json:"email"`
Role          string `json:"role"`
AllDogsAccess bool   `json:"all_dogs_access"`
}
if err := json.NewDecoder(r.Body).Decode(&body); err != nil {
http.Error(w, "invalid request body", http.StatusBadRequest)
return
}
m, err := repo.UpsertKennelMemberByEmail(r.Context(), userID, kennelID, body.Email, body.Role, body.AllDogsAccess)
if err != nil {
http.Error(w, err.Error(), http.StatusBadRequest)
return
}
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
json.NewEncoder(w).Encode(m)
})

// DELETE /api/v1/kennels/{id}/members/{userId} — remove a member
mux.HandleFunc("DELETE /api/v1/kennels/{id}/members/{userId}", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
kennelID := strings.TrimSpace(r.PathValue("id"))
targetUserID := strings.TrimSpace(r.PathValue("userId"))
if err := repo.RemoveKennelMember(r.Context(), userID, kennelID, targetUserID); err != nil {
http.Error(w, err.Error(), http.StatusBadRequest)
return
}
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]string{"status": "removed"})
})
}