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

type vaultDocument struct {
ID              string `json:"id"`
UserID          string `json:"user_id"`
DogID           string `json:"dog_id,omitempty"`
Category        string `json:"category"`
FileName        string `json:"file_name"`
MimeType        string `json:"mime_type"`
DataURL         string `json:"data_url"`
SourceSystem    string `json:"source_system"`
SourceReference string `json:"source_reference"`
CreatedAt       string `json:"created_at"`
}

var (
memVaultMu sync.RWMutex
memVault   = map[string][]vaultDocument{}
)

func registerDocumentVaultRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
_, _ = repo.Pool().Exec(ctx, `
CREATE TABLE IF NOT EXISTS user_documents (
id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
user_id TEXT NOT NULL,
dog_id TEXT NOT NULL DEFAULT '',
category TEXT NOT NULL DEFAULT 'other',
file_name TEXT NOT NULL,
mime_type TEXT NOT NULL DEFAULT 'application/octet-stream',
data_url TEXT NOT NULL,
source_system TEXT NOT NULL DEFAULT 'manual',
source_reference TEXT NOT NULL DEFAULT '',
created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_user_documents_user ON user_documents(user_id, created_at DESC);
`)
cancel()
}

mux.HandleFunc("GET /api/v1/documents", func(w http.ResponseWriter, r *http.Request) {
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
userID = strings.TrimSpace(r.URL.Query().Get("user_key"))
}
if userID == "" {
userID = "default-user"
}
dogFilter := strings.TrimSpace(r.URL.Query().Get("dog_id"))
catFilter := strings.TrimSpace(r.URL.Query().Get("category"))

docs := []vaultDocument{}
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 8*time.Second)
defer cancel()
rows, qErr := repo.Pool().Query(ctx, `
SELECT id::text, user_id, dog_id, category, file_name, mime_type, data_url,
       source_system, source_reference, TO_CHAR(created_at, 'YYYY-MM-DD')
FROM user_documents
WHERE user_id = $1
  AND ($2 = '' OR dog_id = $2)
  AND ($3 = '' OR category = $3)
ORDER BY created_at DESC
`, userID, dogFilter, catFilter)
if qErr == nil {
defer rows.Close()
for rows.Next() {
var d vaultDocument
if err := rows.Scan(
&d.ID, &d.UserID, &d.DogID, &d.Category, &d.FileName, &d.MimeType, &d.DataURL,
&d.SourceSystem, &d.SourceReference, &d.CreatedAt,
); err == nil {
docs = append(docs, d)
}
}
}
} else {
memVaultMu.RLock()
for _, d := range memVault[userID] {
if (dogFilter == "" || d.DogID == dogFilter) && (catFilter == "" || d.Category == catFilter) {
docs = append(docs, d)
}
}
memVaultMu.RUnlock()
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{"documents": docs})
})

mux.HandleFunc("POST /api/v1/documents", func(w http.ResponseWriter, r *http.Request) {
r.Body = http.MaxBytesReader(w, r.Body, 12<<20)
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
userID = ""
}

var req struct {
UserKey         string `json:"user_key"`
DogID           string `json:"dog_id"`
Category        string `json:"category"`
FileName        string `json:"file_name"`
MimeType        string `json:"mime_type"`
DataURL         string `json:"data_url"`
SourceSystem    string `json:"source_system"`
SourceReference string `json:"source_reference"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid document payload", http.StatusBadRequest)
return
}
if userID == "" {
userID = strings.TrimSpace(req.UserKey)
}
if userID == "" {
userID = "default-user"
}
if strings.TrimSpace(req.FileName) == "" || strings.TrimSpace(req.DataURL) == "" {
http.Error(w, "file_name and data_url are required", http.StatusBadRequest)
return
}
if strings.TrimSpace(req.Category) == "" {
req.Category = "other"
}
if strings.TrimSpace(req.MimeType) == "" {
req.MimeType = "application/octet-stream"
}
if strings.TrimSpace(req.SourceSystem) == "" {
req.SourceSystem = "manual"
}

var created vaultDocument
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
defer cancel()
err := repo.Pool().QueryRow(ctx, `
INSERT INTO user_documents (
user_id, dog_id, category, file_name, mime_type, data_url, source_system, source_reference
) VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
RETURNING id::text, user_id, dog_id, category, file_name, mime_type, data_url,
          source_system, source_reference, TO_CHAR(created_at, 'YYYY-MM-DD')
`,
userID, strings.TrimSpace(req.DogID), strings.TrimSpace(req.Category),
strings.TrimSpace(req.FileName), strings.TrimSpace(req.MimeType), strings.TrimSpace(req.DataURL),
strings.TrimSpace(req.SourceSystem), strings.TrimSpace(req.SourceReference),
).Scan(
&created.ID, &created.UserID, &created.DogID, &created.Category, &created.FileName,
&created.MimeType, &created.DataURL, &created.SourceSystem, &created.SourceReference, &created.CreatedAt,
)
if err != nil {
http.Error(w, "failed to save document: "+err.Error(), http.StatusInternalServerError)
return
}
} else {
created = vaultDocument{
ID:              fmt.Sprintf("doc-%d", time.Now().UnixNano()),
UserID:          userID,
DogID:           strings.TrimSpace(req.DogID),
Category:        strings.TrimSpace(req.Category),
FileName:        strings.TrimSpace(req.FileName),
MimeType:        strings.TrimSpace(req.MimeType),
DataURL:         strings.TrimSpace(req.DataURL),
SourceSystem:    strings.TrimSpace(req.SourceSystem),
SourceReference: strings.TrimSpace(req.SourceReference),
CreatedAt:       time.Now().Format("2006-01-02"),
}
memVaultMu.Lock()
memVault[userID] = append([]vaultDocument{created}, memVault[userID]...)
memVaultMu.Unlock()
}

w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusCreated)
_ = json.NewEncoder(w).Encode(created)
})

mux.HandleFunc("DELETE /api/v1/documents/{id}", func(w http.ResponseWriter, r *http.Request) {
docID := strings.TrimSpace(r.PathValue("id"))
if docID == "" {
http.Error(w, "missing document id", http.StatusBadRequest)
return
}
userID, err := extractUserIDFromAuth(r, repo)
if err != nil {
userID = strings.TrimSpace(r.URL.Query().Get("user_key"))
}
if userID == "" {
userID = "default-user"
}

if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(r.Context(), 6*time.Second)
defer cancel()
_, _ = repo.Pool().Exec(ctx, `DELETE FROM user_documents WHERE id = $1::uuid AND user_id = $2`, docID, userID)
} else {
memVaultMu.Lock()
filtered := []vaultDocument{}
for _, d := range memVault[userID] {
if d.ID != docID {
filtered = append(filtered, d)
}
}
memVault[userID] = filtered
memVaultMu.Unlock()
}
w.WriteHeader(http.StatusNoContent)
})
}