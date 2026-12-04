package main

import (
"context"
"encoding/json"
"net/http"
"strings"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

type dogExtrasPayload struct {
ProfilePhotoURL string            `json:"profile_photo_url"`
SocialHandle    string            `json:"social_handle"`
Socials         map[string]string `json:"socials"`
}

func registerDogProfileExtrasRoutes(mux *http.ServeMux, repo *db.Repository) {
// Ensure columns exist on startup
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
_, _ = repo.Pool().Exec(ctx, `
ALTER TABLE dogs
ADD COLUMN IF NOT EXISTS profile_photo_url TEXT,
ADD COLUMN IF NOT EXISTS social_handle TEXT,
ADD COLUMN IF NOT EXISTS socials JSONB NOT NULL DEFAULT '{}'::jsonb;
`)
cancel()
}

// GET /api/v1/dogs-extras -> returns photo + socials keyed by dog UUID
mux.HandleFunc("GET /api/v1/dogs-extras", func(w http.ResponseWriter, r *http.Request) {
out := map[string]dogExtrasPayload{}
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
defer cancel()

rows, err := repo.Pool().Query(ctx, `
SELECT id::text,
       COALESCE(profile_photo_url, ''),
       COALESCE(social_handle, ''),
       COALESCE(socials, '{}'::jsonb)
FROM dogs
`)
if err == nil {
defer rows.Close()
for rows.Next() {
var id, photoURL, handle string
var socialsRaw []byte
if err := rows.Scan(&id, &photoURL, &handle, &socialsRaw); err == nil {
socialsMap := map[string]string{}
_ = json.Unmarshal(socialsRaw, &socialsMap)
out[id] = dogExtrasPayload{
ProfilePhotoURL: photoURL,
SocialHandle:    handle,
Socials:         socialsMap,
}
}
}
}
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{"extras": out})
})

// PUT /api/v1/dogs/{id}/extras -> saves photo + socials for a specific dog
mux.HandleFunc("PUT /api/v1/dogs/{id}/extras", func(w http.ResponseWriter, r *http.Request) {
dogID := strings.TrimSpace(r.PathValue("id"))
if dogID == "" {
http.Error(w, "missing dog id", http.StatusBadRequest)
return
}

r.Body = http.MaxBytesReader(w, r.Body, 4*1024*1024) // up to 4MB payload
var req dogExtrasPayload
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid payload", http.StatusBadRequest)
return
}
if req.Socials == nil {
req.Socials = map[string]string{}
}
socialsBytes, _ := json.Marshal(req.Socials)

if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 5*time.Second)
defer cancel()

_, err := repo.Pool().Exec(ctx, `
UPDATE dogs
SET profile_photo_url = $1,
    social_handle = $2,
    socials = $3::jsonb,
    updated_at = NOW()
WHERE id = $4::uuid
`, strings.TrimSpace(req.ProfilePhotoURL), strings.TrimSpace(req.SocialHandle), string(socialsBytes), dogID)
if err != nil {
http.Error(w, "failed to update dog profile extras: "+err.Error(), http.StatusInternalServerError)
return
}
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(req)
})
}