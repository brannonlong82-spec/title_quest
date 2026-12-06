package main

import (
"encoding/json"
"net/http"
"strconv"
"strings"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

func registerChangeLogRoutes(mux *http.ServeMux, repo *db.Repository) {
mux.HandleFunc("GET /api/v1/dogs/{id}/change-logs", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
http.Error(w, "unauthorized: "+err.Error(), http.StatusUnauthorized)
return
}
dogID := strings.TrimSpace(r.PathValue("id"))
if dogID == "" {
http.Error(w, "dog id is required", http.StatusBadRequest)
return
}

limit := 50
if rawLimit := strings.TrimSpace(r.URL.Query().Get("limit")); rawLimit != "" {
if parsed, convErr := strconv.Atoi(rawLimit); convErr == nil && parsed > 0 {
limit = parsed
}
}

if repo == nil {
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{"change_logs": []db.DogChangeLogEntry{}})
return
}

entries, err := repo.ListDogChangeLogs(r.Context(), userID, dogID, limit)
if err != nil {
http.Error(w, "failed to load change logs: "+err.Error(), http.StatusInternalServerError)
return
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{"change_logs": entries})
})
}