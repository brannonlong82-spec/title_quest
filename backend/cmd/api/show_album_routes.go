package main

import (
"context"
"encoding/json"
"fmt"
"net/http"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

type showAlbumItem struct {
ID        string `json:"id"`
DogID     string `json:"dog_id"`
LogKey    string `json:"log_key"`
Category  string `json:"category"`
FileName  string `json:"file_name"`
MimeType  string `json:"mime_type"`
DataURL   string `json:"data_url"`
CreatedAt string `json:"created_at"`
}

var (
memAlbumMu sync.RWMutex
memAlbum   = map[string][]showAlbumItem{}
)

func registerShowAlbumRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil && repo.Pool() != nil {
_, _ = repo.Pool().Exec(context.Background(), `
CREATE TABLE IF NOT EXISTS show_album_items (
id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
dog_id UUID NOT NULL REFERENCES dogs(id) ON DELETE CASCADE,
log_key TEXT NOT NULL,
category TEXT NOT NULL DEFAULT 'show_photo',
file_name TEXT NOT NULL DEFAULT '',
mime_type TEXT NOT NULL DEFAULT 'image/png',
data_url TEXT NOT NULL,
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_show_album_dog_log ON show_album_items(dog_id, log_key);
`)
}

mux.HandleFunc("GET /api/v1/dogs/{id}/album", func(w http.ResponseWriter, r *http.Request) {
dogID := strings.TrimSpace(r.PathValue("id"))
logKey := strings.TrimSpace(r.URL.Query().Get("log_key"))
items := []showAlbumItem{}
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 8*time.Second)
defer cancel()
rows, err := repo.Pool().Query(ctx, `
SELECT id::text, dog_id::text, log_key, category, file_name, mime_type, data_url, TO_CHAR(created_at, 'YYYY-MM-DD')
FROM show_album_items
WHERE dog_id = $1::uuid AND ($2 = '' OR log_key = $2)
ORDER BY created_at DESC`, dogID, logKey)
if err == nil {
defer rows.Close()
for rows.Next() {
var it showAlbumItem
if err := rows.Scan(&it.ID, &it.DogID, &it.LogKey, &it.Category, &it.FileName, &it.MimeType, &it.DataURL, &it.CreatedAt); err == nil {
items = append(items, it)
}
}
}
} else {
memAlbumMu.RLock()
for _, it := range memAlbum[dogID] {
if logKey == "" || it.LogKey == logKey {
items = append(items, it)
}
}
memAlbumMu.RUnlock()
}
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{"items": items})
})

mux.HandleFunc("POST /api/v1/dogs/{id}/album", func(w http.ResponseWriter, r *http.Request) {
r.Body = http.MaxBytesReader(w, r.Body, 12<<20)
dogID := strings.TrimSpace(r.PathValue("id"))
var req struct {
LogKey   string `json:"log_key"`
Category string `json:"category"`
FileName string `json:"file_name"`
MimeType string `json:"mime_type"`
DataURL  string `json:"data_url"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid upload payload", http.StatusBadRequest)
return
}
if strings.TrimSpace(req.LogKey) == "" {
req.LogKey = "general"
}
if strings.TrimSpace(req.Category) == "" {
req.Category = "show_photo"
}
if strings.TrimSpace(req.FileName) == "" {
req.FileName = "Attachment"
}
if strings.TrimSpace(req.MimeType) == "" {
req.MimeType = "application/octet-stream"
}

var created showAlbumItem
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
defer cancel()
err := repo.Pool().QueryRow(ctx, `
INSERT INTO show_album_items (dog_id, log_key, category, file_name, mime_type, data_url)
VALUES ($1::uuid, $2, $3, $4, $5, $6)
RETURNING id::text, dog_id::text, log_key, category, file_name, mime_type, data_url, TO_CHAR(created_at, 'YYYY-MM-DD')
`, dogID, req.LogKey, req.Category, req.FileName, req.MimeType, req.DataURL).Scan(
&created.ID, &created.DogID, &created.LogKey, &created.Category, &created.FileName, &created.MimeType, &created.DataURL, &created.CreatedAt,
)
if err == nil {
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
_ = json.NewEncoder(w).Encode(created)
return
}
}
created = showAlbumItem{
ID: fmt.Sprintf("alb-%d", time.Now().UnixNano()), DogID: dogID,
LogKey: req.LogKey, Category: req.Category, FileName: req.FileName,
MimeType: req.MimeType, DataURL: req.DataURL, CreatedAt: time.Now().Format("2006-01-02"),
}
memAlbumMu.Lock()
memAlbum[dogID] = append([]showAlbumItem{created}, memAlbum[dogID]...)
memAlbumMu.Unlock()
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
_ = json.NewEncoder(w).Encode(created)
})

mux.HandleFunc("DELETE /api/v1/dogs/{id}/album/{itemId}", func(w http.ResponseWriter, r *http.Request) {
dogID := strings.TrimSpace(r.PathValue("id"))
itemID := strings.TrimSpace(r.PathValue("itemId"))
if repo != nil && repo.Pool() != nil {
_, _ = repo.Pool().Exec(r.Context(), `DELETE FROM show_album_items WHERE id = $1::uuid AND dog_id = $2::uuid`, itemID, dogID)
}
w.WriteHeader(http.StatusNoContent)
})
}