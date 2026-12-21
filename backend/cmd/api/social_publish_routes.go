package main

import (
"bytes"
"context"
"encoding/json"
"fmt"
"io"
"log"
"net/http"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

type socialOAuthConn struct {
ProfileKey    string    `json:"profile_key"`
Platform      string    `json:"platform"`
AccountHandle string    `json:"account_handle"`
ExternalID    string    `json:"external_id"`
AccessToken   string    `json:"-"`
RefreshToken  string    `json:"-"`
ExpiresAt     time.Time `json:"expires_at,omitempty"`
}

var (
socialOAuthMu  sync.RWMutex
memSocialOAuth = map[string]socialOAuthConn{} // key: profile_key|platform
)

func connMapKey(profileKey, platform string) string {
return strings.TrimSpace(profileKey) + "|" + strings.ToLower(strings.TrimSpace(platform))
}

func saveSocialOAuthConn(ctx context.Context, repo *db.Repository, c socialOAuthConn) error {
c.Platform = strings.ToLower(strings.TrimSpace(c.Platform))
socialOAuthMu.Lock()
memSocialOAuth[connMapKey(c.ProfileKey, c.Platform)] = c
socialOAuthMu.Unlock()

if repo == nil || repo.Pool() == nil {
return nil
}
var exp any
if !c.ExpiresAt.IsZero() {
exp = c.ExpiresAt
}
_, err := repo.Pool().Exec(ctx, `
INSERT INTO social_oauth_connections (
profile_key, platform, account_handle, external_id,
access_token, refresh_token, expires_at, updated_at
) VALUES ($1, $2, $3, $4, $5, $6, $7, NOW())
ON CONFLICT (profile_key, platform) DO UPDATE
SET account_handle = EXCLUDED.account_handle,
    external_id    = EXCLUDED.external_id,
    access_token   = EXCLUDED.access_token,
    refresh_token  = EXCLUDED.refresh_token,
    expires_at     = EXCLUDED.expires_at,
    updated_at     = NOW()
`, c.ProfileKey, c.Platform, c.AccountHandle, c.ExternalID, c.AccessToken, c.RefreshToken, exp)
return err
}

func getSocialOAuthConn(ctx context.Context, repo *db.Repository, profileKey, platform string) (socialOAuthConn, bool) {
platform = strings.ToLower(strings.TrimSpace(platform))
if repo != nil && repo.Pool() != nil {
var c socialOAuthConn
var exp *time.Time
err := repo.Pool().QueryRow(ctx, `
SELECT profile_key, platform, account_handle, external_id,
       access_token, refresh_token, expires_at
FROM social_oauth_connections
WHERE profile_key = $1 AND platform = $2
`, profileKey, platform).Scan(
&c.ProfileKey, &c.Platform, &c.AccountHandle, &c.ExternalID,
&c.AccessToken, &c.RefreshToken, &exp,
)
if err == nil {
if exp != nil {
c.ExpiresAt = *exp
}
return c, true
}
}
socialOAuthMu.RLock()
c, ok := memSocialOAuth[connMapKey(profileKey, platform)]
socialOAuthMu.RUnlock()
return c, ok
}

func deleteSocialOAuthConn(ctx context.Context, repo *db.Repository, profileKey, platform string) error {
platform = strings.ToLower(strings.TrimSpace(platform))
socialOAuthMu.Lock()
delete(memSocialOAuth, connMapKey(profileKey, platform))
socialOAuthMu.Unlock()

if repo == nil || repo.Pool() == nil {
return nil
}
_, err := repo.Pool().Exec(ctx, `
DELETE FROM social_oauth_connections
WHERE profile_key = $1 AND platform = $2
`, profileKey, platform)
return err
}

func createBlueskySession(identifier, appPassword string) (socialOAuthConn, error) {
bodyBytes, _ := json.Marshal(map[string]string{
"identifier": strings.TrimPrefix(strings.TrimSpace(identifier), "@"),
"password":   strings.TrimSpace(appPassword),
})
req, err := http.NewRequest("POST", "https://bsky.social/xrpc/com.atproto.server.createSession", bytes.NewReader(bodyBytes))
if err != nil {
return socialOAuthConn{}, err
}
req.Header.Set("Content-Type", "application/json")

client := &http.Client{Timeout: 12 * time.Second}
resp, err := client.Do(req)
if err != nil {
return socialOAuthConn{}, err
}
defer resp.Body.Close()

raw, _ := io.ReadAll(resp.Body)
if resp.StatusCode < 200 || resp.StatusCode >= 300 {
return socialOAuthConn{}, fmt.Errorf("bluesky login failed (%d): %s", resp.StatusCode, string(raw))
}

var parsed struct {
DID        string `json:"did"`
Handle     string `json:"handle"`
AccessJWT  string `json:"accessJwt"`
RefreshJWT string `json:"refreshJwt"`
}
if err := json.Unmarshal(raw, &parsed); err != nil {
return socialOAuthConn{}, err
}
return socialOAuthConn{
Platform:      "bluesky",
AccountHandle: "@" + strings.TrimPrefix(parsed.Handle, "@"),
ExternalID:    parsed.DID,
AccessToken:   parsed.AccessJWT,
RefreshToken:  parsed.RefreshJWT,
ExpiresAt:     time.Now().Add(90 * time.Minute),
}, nil
}

func publishToBluesky(c socialOAuthConn, caption string) (string, error) {
payload := map[string]any{
"repo":       c.ExternalID,
"collection": "app.bsky.feed.post",
"record": map[string]any{
"$type":     "app.bsky.feed.post",
"text":      caption,
"createdAt": time.Now().UTC().Format(time.RFC3339),
},
}
bodyBytes, _ := json.Marshal(payload)

req, err := http.NewRequest("POST", "https://bsky.social/xrpc/com.atproto.repo.createRecord", bytes.NewReader(bodyBytes))
if err != nil {
return "", err
}
req.Header.Set("Authorization", "Bearer "+c.AccessToken)
req.Header.Set("Content-Type", "application/json")

client := &http.Client{Timeout: 12 * time.Second}
resp, err := client.Do(req)
if err != nil {
return "", err
}
defer resp.Body.Close()

raw, _ := io.ReadAll(resp.Body)
if resp.StatusCode < 200 || resp.StatusCode >= 300 {
return "", fmt.Errorf("bluesky post failed (%d): %s", resp.StatusCode, string(raw))
}

var parsed struct {
URI string `json:"uri"`
}
_ = json.Unmarshal(raw, &parsed)
return parsed.URI, nil
}

func registerSocialPublishRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil && repo.Pool() != nil {
ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
_, err := repo.Pool().Exec(ctx, `
CREATE TABLE IF NOT EXISTS social_oauth_connections (
profile_key    TEXT NOT NULL,
platform       TEXT NOT NULL,
account_handle TEXT NOT NULL DEFAULT '',
external_id    TEXT NOT NULL DEFAULT '',
access_token   TEXT NOT NULL,
refresh_token  TEXT NOT NULL DEFAULT '',
expires_at     TIMESTAMPTZ,
updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
PRIMARY KEY (profile_key, platform)
);
ALTER TABLE social_oauth_connections ENABLE ROW LEVEL SECURITY;
`)
cancel()
if err != nil {
log.Printf("Warning: social_oauth_connections init failed: %v", err)
}
}

// GET /api/v1/social/connections?profile_key=dog:...
mux.HandleFunc("GET /api/v1/social/connections", func(w http.ResponseWriter, r *http.Request) {
rawProfileKey := strings.TrimSpace(r.URL.Query().Get("profile_key"))
		profileKey := scopeSocialProfileKey(r, repo, rawProfileKey)
conns := map[string]map[string]any{}

if repo != nil && repo.Pool() != nil {
rows, err := repo.Pool().Query(r.Context(), `
SELECT platform, account_handle, external_id
FROM social_oauth_connections
WHERE profile_key = $1
`, profileKey)
if err == nil {
defer rows.Close()
for rows.Next() {
var plat, handle, extID string
if rows.Scan(&plat, &handle, &extID) == nil {
conns[plat] = map[string]any{
"connected":      true,
"account_handle": handle,
"external_id":    extID,
}
}
}
}
} else {
socialOAuthMu.RLock()
for _, c := range memSocialOAuth {
if c.ProfileKey == profileKey {
conns[c.Platform] = map[string]any{
"connected":      true,
"account_handle": c.AccountHandle,
"external_id":    c.ExternalID,
}
}
}
socialOAuthMu.RUnlock()
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"profile_key": profileKey,
"connections": conns,
})
})

// POST /api/v1/social/connect/bluesky
mux.HandleFunc("POST /api/v1/social/connect/bluesky", func(w http.ResponseWriter, r *http.Request) {
var req struct {
ProfileKey  string `json:"profile_key"`
Handle      string `json:"handle"`
AppPassword string `json:"app_password"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
writeJSONError(w, http.StatusBadRequest, "invalid request body")
return
}
req.ProfileKey = scopeSocialProfileKey(r, repo, req.ProfileKey)
if strings.TrimSpace(req.Handle) == "" || strings.TrimSpace(req.AppPassword) == "" {
writeJSONError(w, http.StatusBadRequest, "handle and app_password are required")
return
}

conn, err := createBlueskySession(req.Handle, req.AppPassword)
if err != nil {
writeJSONError(w, http.StatusBadGateway, err.Error())
return
}
conn.ProfileKey = scopeSocialProfileKey(r, repo, req.ProfileKey)

if err := saveSocialOAuthConn(r.Context(), repo, conn); err != nil {
writeJSONError(w, http.StatusInternalServerError, "failed to save bluesky connection: "+err.Error())
return
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"connected":      true,
"platform":       "bluesky",
"profile_key":    conn.ProfileKey,
"account_handle": conn.AccountHandle,
"external_id":    conn.ExternalID,
})
})

// DELETE /api/v1/social/connections/{platform}?profile_key=...
mux.HandleFunc("DELETE /api/v1/social/connections/{platform}", func(w http.ResponseWriter, r *http.Request) {
platform := strings.ToLower(strings.TrimSpace(r.PathValue("platform")))
rawProfileKey := strings.TrimSpace(r.URL.Query().Get("profile_key"))
		profileKey := scopeSocialProfileKey(r, repo, rawProfileKey)
if err := deleteSocialOAuthConn(r.Context(), repo, profileKey, platform); err != nil {
writeJSONError(w, http.StatusInternalServerError, "failed to disconnect: "+err.Error())
return
}
w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"disconnected": true,
"platform":     platform,
})
})

// POST /api/v1/social/publish
mux.HandleFunc("POST /api/v1/social/publish", func(w http.ResponseWriter, r *http.Request) {
var req struct {
ProfileKey string   `json:"profile_key"`
Targets    []string `json:"targets"`
Caption    string   `json:"caption"`
}
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
writeJSONError(w, http.StatusBadRequest, "invalid request body")
return
}
req.ProfileKey = scopeSocialProfileKey(r, repo, req.ProfileKey)

results := map[string]map[string]any{}
for _, rawTarget := range req.Targets {
target := strings.ToLower(strings.TrimSpace(rawTarget))
if target == "" {
continue
}
if target == "bluesky" {
conn, ok := getSocialOAuthConn(r.Context(), repo, req.ProfileKey, "bluesky")
if !ok || conn.AccessToken == "" {
results[target] = map[string]any{
"status": "not_connected",
"error":  "Connect your Bluesky account with an App Password first.",
}
continue
}
uri, err := publishToBluesky(conn, req.Caption)
if err != nil {
results[target] = map[string]any{
"status": "error",
"error":  err.Error(),
}
continue
}
results[target] = map[string]any{
"status":   "posted",
"post_uri": uri,
}
} else if target == "x" {
conn, ok := getSocialOAuthConn(r.Context(), repo, req.ProfileKey, "x")
if !ok || conn.AccessToken == "" {
results[target] = map[string]any{"status": "not_connected", "error": "Connect your X account first."}
continue
}
id, err := publishToX(r.Context(), repo, conn, req.Caption)
if err != nil {
results[target] = map[string]any{"status": "error", "error": err.Error()}
continue
}
results[target] = map[string]any{"status": "posted", "post_id": id}
} else if target == "reddit" {
conn, ok := getSocialOAuthConn(r.Context(), repo, req.ProfileKey, "reddit")
if !ok || conn.AccessToken == "" {
results[target] = map[string]any{"status": "not_connected", "error": "Connect your Reddit account first."}
continue
}
_, err := publishToReddit(r.Context(), repo, conn, req.Caption)
if err != nil {
results[target] = map[string]any{"status": "error", "error": err.Error()}
continue
}
results[target] = map[string]any{"status": "posted"}
} else {
results[target] = map[string]any{
"status": "fallback_open_composer",
}
}
}

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"profile_key": req.ProfileKey,
"results":     results,
})
})
}