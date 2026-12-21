package main

import (
"bytes"
"crypto/rand"
"crypto/sha256"
"encoding/base64"
"encoding/json"
"fmt"
"html"
"io"
"net/http"
"net/url"
"os"
"strings"
"sync"
"context"
	"log"
	"time"

	"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

type SocialFeedLinks struct {
Facebook string `json:"facebook"`
X        string `json:"x"`
Bluesky  string `json:"bluesky"`
TikTok   string `json:"tiktok"`
YouTube  string `json:"youtube"`
}

type SocialProfilePayload struct {
Scope                  string          `json:"scope"` // "kennel" or "dog"
TargetID               string          `json:"target_id"`
FallbackToKennelSocial bool            `json:"fallback_to_kennel_social"`
Links                  SocialFeedLinks `json:"links"`
}

type CanvaPostRequest struct {
UserKey        string          `json:"user_key,omitempty"`
DogName        string          `json:"dog_name"`
RegisteredName string          `json:"registered_name"`
TitleCode      string          `json:"title_code"`
TitleName      string          `json:"title_name"`
StatsSummary   string          `json:"stats_summary"`
EventName      string          `json:"event_name"`
KennelName     string          `json:"kennel_name"`
Platform       string          `json:"platform"` // "facebook", "x", "bluesky", "tiktok", "youtube"
Links          SocialFeedLinks `json:"links"`
CanvaToken     string          `json:"canva_token,omitempty"`
BrandTemplate  string          `json:"brand_template_id,omitempty"`
}

type pkceAuthState struct {
CodeVerifier string
UserKey      string
RedirectURI  string
CreatedAt    time.Time
}

type canvaOAuthToken struct {
AccessToken  string    `json:"access_token"`
RefreshToken string    `json:"refresh_token"`
TokenType    string    `json:"token_type"`
ExpiresIn    int       `json:"expires_in"`
ExpiresAt    time.Time `json:"expires_at"`
Scope        string    `json:"scope"`
}

var (
socialStoreMu sync.RWMutex
socialStore   = map[string]SocialProfilePayload{}

canvaPKCEMu     sync.Mutex
canvaPKCEStates = map[string]pkceAuthState{} // keyed by OAuth state param

canvaTokensMu sync.RWMutex
canvaTokens   = map[string]canvaOAuthToken{} // keyed by user_key
)

func generateRandomBase64URL(byteLen int) (string, error) {
buf := make([]byte, byteLen)
if _, err := rand.Read(buf); err != nil {
return "", err
}
return base64.RawURLEncoding.EncodeToString(buf), nil
}

func computePKCEChallengeS256(verifier string) string {
sum := sha256.Sum256([]byte(verifier))
return base64.RawURLEncoding.EncodeToString(sum[:])
}

func canvaRedirectURI() string {
if uri := strings.TrimSpace(os.Getenv("CANVA_REDIRECT_URI")); uri != "" {
return uri
}
return "http://127.0.0.1:8080/api/v1/social/canva/callback"
}

func getValidCanvaAccessToken(userKey string) (string, bool) {
if userKey == "" || userKey == "default" { userKey = "anon" }
canvaTokensMu.RLock()
tok, ok := canvaTokens[userKey]
canvaTokensMu.RUnlock()
if !ok || tok.AccessToken == "" {
return "", false
}
if time.Now().Add(60 * time.Second).Before(tok.ExpiresAt) {
return tok.AccessToken, true
}
if tok.RefreshToken == "" {
return "", false
}

refreshed, err := refreshCanvaOAuthToken(tok.RefreshToken)
if err != nil {
return "", false
}
canvaTokensMu.Lock()
canvaTokens[userKey] = refreshed
canvaTokensMu.Unlock()
return refreshed.AccessToken, true
}

func exchangeCanvaCodeForToken(code, codeVerifier, redirectURI string) (canvaOAuthToken, error) {
clientID := strings.TrimSpace(os.Getenv("CANVA_CLIENT_ID"))
clientSecret := strings.TrimSpace(os.Getenv("CANVA_CLIENT_SECRET"))
if clientID == "" || clientSecret == "" {
return canvaOAuthToken{}, fmt.Errorf("CANVA_CLIENT_ID and CANVA_CLIENT_SECRET must be set")
}

form := url.Values{}
form.Set("grant_type", "authorization_code")
form.Set("code", code)
form.Set("code_verifier", codeVerifier)
form.Set("redirect_uri", redirectURI)

return postCanvaTokenForm(clientID, clientSecret, form)
}

func refreshCanvaOAuthToken(refreshToken string) (canvaOAuthToken, error) {
clientID := strings.TrimSpace(os.Getenv("CANVA_CLIENT_ID"))
clientSecret := strings.TrimSpace(os.Getenv("CANVA_CLIENT_SECRET"))
if clientID == "" || clientSecret == "" {
return canvaOAuthToken{}, fmt.Errorf("CANVA_CLIENT_ID and CANVA_CLIENT_SECRET must be set")
}

form := url.Values{}
form.Set("grant_type", "refresh_token")
form.Set("refresh_token", refreshToken)

return postCanvaTokenForm(clientID, clientSecret, form)
}

func postCanvaTokenForm(clientID, clientSecret string, form url.Values) (canvaOAuthToken, error) {
req, err := http.NewRequest("POST", "https://api.canva.com/rest/v1/oauth/token", strings.NewReader(form.Encode()))
if err != nil {
return canvaOAuthToken{}, err
}
basic := base64.StdEncoding.EncodeToString([]byte(clientID + ":" + clientSecret))
req.Header.Set("Authorization", "Basic "+basic)
req.Header.Set("Content-Type", "application/x-www-form-urlencoded")

client := &http.Client{Timeout: 12 * time.Second}
resp, err := client.Do(req)
if err != nil {
return canvaOAuthToken{}, err
}
defer resp.Body.Close()

body, _ := io.ReadAll(resp.Body)
if resp.StatusCode < 200 || resp.StatusCode >= 300 {
return canvaOAuthToken{}, fmt.Errorf("canva token endpoint (%d): %s", resp.StatusCode, string(body))
}

var tok canvaOAuthToken
if err := json.Unmarshal(body, &tok); err != nil {
return canvaOAuthToken{}, err
}
if tok.ExpiresIn <= 0 {
tok.ExpiresIn = 14400
}
tok.ExpiresAt = time.Now().Add(time.Duration(tok.ExpiresIn) * time.Second)
return tok, nil
}

func registerSocialAndCanvaRoutes(mux *http.ServeMux, repo *db.Repository) {
if repo != nil && repo.Pool() != nil {
_, err := repo.Pool().Exec(context.Background(), `
CREATE TABLE IF NOT EXISTS social_links_profiles (
profile_key TEXT PRIMARY KEY,
scope TEXT NOT NULL,
target_id TEXT NOT NULL,
fallback_to_kennel_social BOOLEAN NOT NULL DEFAULT TRUE,
links JSONB NOT NULL DEFAULT '{}'::jsonb,
updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
`)
if err != nil {
log.Printf("Warning: social_links_profiles schema init failed: %v", err)
}
}

mux.HandleFunc("GET /api/v1/social/links", func(w http.ResponseWriter, r *http.Request) {
scope := strings.TrimSpace(r.URL.Query().Get("scope"))
if scope == "" {
scope = "kennel"
}
id := strings.TrimSpace(r.URL.Query().Get("id"))
if id == "" || id == "default" {
if authUID, err := extractUserIDFromAuth(r, repo); err == nil && authUID != "" {
id = authUID
} else {
id = "default"
}
}
key := scope + ":" + id

profile := SocialProfilePayload{
Scope:                  scope,
TargetID:               id,
FallbackToKennelSocial: true,
}

loadedFromDB := false
if repo != nil && repo.Pool() != nil {
var linksBytes []byte
err := repo.Pool().QueryRow(r.Context(), `
SELECT fallback_to_kennel_social, links
FROM social_links_profiles
WHERE profile_key = $1
`, key).Scan(&profile.FallbackToKennelSocial, &linksBytes)
if err == nil {
_ = json.Unmarshal(linksBytes, &profile.Links)
loadedFromDB = true
}
}
if !loadedFromDB {
socialStoreMu.RLock()
if memP, ok := socialStore[key]; ok {
profile = memP
}
socialStoreMu.RUnlock()
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(profile)
})

mux.HandleFunc("PUT /api/v1/social/links", func(w http.ResponseWriter, r *http.Request) {
var req SocialProfilePayload
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid social profile payload", http.StatusBadRequest)
return
}
if req.Scope == "" {
req.Scope = "kennel"
}
if req.TargetID == "" || req.TargetID == "default" {
if authUID, err := extractUserIDFromAuth(r, repo); err == nil && authUID != "" {
req.TargetID = authUID
} else {
req.TargetID = "default"
}
}
key := req.Scope + ":" + req.TargetID

if repo != nil && repo.Pool() != nil {
linksBytes, _ := json.Marshal(req.Links)
_, _ = repo.Pool().Exec(r.Context(), `
INSERT INTO social_links_profiles (profile_key, scope, target_id, fallback_to_kennel_social, links, updated_at)
VALUES ($1, $2, $3, $4, $5::jsonb, NOW())
ON CONFLICT (profile_key) DO UPDATE
SET fallback_to_kennel_social = EXCLUDED.fallback_to_kennel_social,
    links = EXCLUDED.links,
    updated_at = NOW()
`, key, req.Scope, req.TargetID, req.FallbackToKennelSocial, string(linksBytes))
}

socialStoreMu.Lock()
socialStore[key] = req
socialStoreMu.Unlock()

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(req)
})
// GET /api/v1/social/canva/status?user_key=...
mux.HandleFunc("GET /api/v1/social/canva/status", func(w http.ResponseWriter, r *http.Request) {
userKey := scopeCanvaUserKey(r, repo, r.URL.Query().Get("user_key"))
if userKey == "" || userKey == "default" { userKey = "anon" }
_, connected := getValidCanvaAccessToken(userKey)
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"canva_connect_configured": strings.TrimSpace(os.Getenv("CANVA_CLIENT_ID")) != "",
"connected":                connected,
"user_key":                 userKey,
})
})

// GET /api/v1/social/canva/auth-url?user_key=...
// Generates PKCE code_verifier + SHA-256 code_challenge + CSRF state and returns the Canva OAuth authorize URL
mux.HandleFunc("GET /api/v1/social/canva/auth-url", func(w http.ResponseWriter, r *http.Request) {
clientID := strings.TrimSpace(os.Getenv("CANVA_CLIENT_ID"))
if clientID == "" {
w.Header().Set("Content-Type", "application/json")
w.WriteHeader(http.StatusBadRequest)
json.NewEncoder(w).Encode(map[string]any{
"canva_connect_configured": false,
"error":                    "CANVA_CLIENT_ID is not set in backend/.env",
})
return
}

userKey := scopeCanvaUserKey(r, repo, r.URL.Query().Get("user_key"))
if userKey == "" || userKey == "default" { userKey = "anon" }

codeVerifier, err := generateRandomBase64URL(64) // 86-char URL-safe PKCE verifier (valid 43..128 chars)
if err != nil {
http.Error(w, "failed to generate PKCE verifier", http.StatusInternalServerError)
return
}
stateToken, err := generateRandomBase64URL(32)
if err != nil {
http.Error(w, "failed to generate OAuth state", http.StatusInternalServerError)
return
}

codeChallenge := computePKCEChallengeS256(codeVerifier)
redirectURI := canvaRedirectURI()

canvaPKCEMu.Lock()
// Prune expired PKCE states older than 15 minutes
for k, v := range canvaPKCEStates {
if time.Since(v.CreatedAt) > 15*time.Minute {
delete(canvaPKCEStates, k)
}
}
canvaPKCEStates[stateToken] = pkceAuthState{
CodeVerifier: codeVerifier,
UserKey:      userKey,
RedirectURI:  redirectURI,
CreatedAt:    time.Now(),
}
canvaPKCEMu.Unlock()

scopes := "design:content:write design:content:read design:meta:read brandtemplate:content:read brandtemplate:meta:read asset:write asset:read profile:read"
q := url.Values{}
q.Set("response_type", "code")
q.Set("client_id", clientID)
q.Set("redirect_uri", redirectURI)
q.Set("scope", scopes)
q.Set("state", stateToken)
q.Set("code_challenge", codeChallenge)
q.Set("code_challenge_method", "S256")

authURL := "https://www.canva.com/api/oauth/authorize?" + q.Encode()

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"canva_connect_configured": true,
"auth_url":                 authURL,
"state":                    stateToken,
"redirect_uri":             redirectURI,
})
})

// GET /api/v1/social/canva/callback?code=...&state=...
// Exchanges the authorization code + PKCE code_verifier for an access_token & refresh_token
mux.HandleFunc("GET /api/v1/social/canva/callback", func(w http.ResponseWriter, r *http.Request) {
if errParam := strings.TrimSpace(r.URL.Query().Get("error")); errParam != "" {
errDesc := strings.TrimSpace(r.URL.Query().Get("error_description"))
renderCanvaCallbackHTML(w, http.StatusBadRequest, false,
fmt.Sprintf("Canva authorization was denied (%s): %s", errParam, errDesc), "")
return
}

code := strings.TrimSpace(r.URL.Query().Get("code"))
state := strings.TrimSpace(r.URL.Query().Get("state"))
if code == "" || state == "" {
renderCanvaCallbackHTML(w, http.StatusBadRequest, false,
"Missing OAuth code or state parameter in callback URL.", "")
return
}

canvaPKCEMu.Lock()
pending, ok := canvaPKCEStates[state]
if ok {
delete(canvaPKCEStates, state)
}
canvaPKCEMu.Unlock()

if !ok || time.Since(pending.CreatedAt) > 15*time.Minute {
renderCanvaCallbackHTML(w, http.StatusBadRequest, false,
"Invalid or expired OAuth state. Please click Connect Canva in K9 Atlas and try again.", "")
return
}

tok, err := exchangeCanvaCodeForToken(code, pending.CodeVerifier, pending.RedirectURI)
if err != nil {
renderCanvaCallbackHTML(w, http.StatusBadGateway, false,
"Canva token exchange failed: "+err.Error(), "")
return
}

canvaTokensMu.Lock()
canvaTokens[pending.UserKey] = tok
canvaTokensMu.Unlock()

// Optional frontend redirect if configured; otherwise render a clean confirmation page
if appReturn := strings.TrimSpace(os.Getenv("CANVA_APP_RETURN_URL")); appReturn != "" {
sep := "?"
if strings.Contains(appReturn, "?") {
sep = "&"
}
http.Redirect(w, r, appReturn+sep+"canva_connected=1", http.StatusFound)
return
}

renderCanvaCallbackHTML(w, http.StatusOK, true,
"Your Canva account is now connected to K9 Atlas! You can close this browser tab and return to the app.",
tok.AccessToken)
})

// POST /api/v1/social/canva/create-post
mux.HandleFunc("POST /api/v1/social/canva/create-post", func(w http.ResponseWriter, r *http.Request) {
var req CanvaPostRequest
if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
http.Error(w, "invalid request", http.StatusBadRequest)
return
}

caption := buildSocialCaption(req)
canvaClientID := strings.TrimSpace(os.Getenv("CANVA_CLIENT_ID"))
templateID := strings.TrimSpace(req.BrandTemplate)
if templateID == "" {
templateID = strings.TrimSpace(os.Getenv("CANVA_TITLE_BRAG_TEMPLATE_ID"))
}

// Resolve bearer token: explicit token from request OR stored PKCE OAuth session token
bearerToken := strings.TrimSpace(req.CanvaToken)
if bearerToken == "" {
if storedTok, ok := getValidCanvaAccessToken(strings.TrimSpace(req.UserKey)); ok {
bearerToken = storedTok
}
}

// 1. If connected via Canva Connect OAuth + Brand Template ID is set, run Brand Template Autofill
if bearerToken != "" && templateID != "" {
editURL, jobID, err := callCanvaConnectAutofill(bearerToken, templateID, req)
if err == nil {
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"mode":            "canva_connect_autofill",
"canva_job_id":    jobID,
"canva_edit_url":  editURL,
"caption":         caption,
"platform":        req.Platform,
"platform_intent": buildPlatformShareIntent(req.Platform, caption, editURL),
})
return
}
}

// 2. If connected via Canva Connect OAuth (no Brand Template required), create a blank social design via REST API
if bearerToken != "" {
editURL, designID, err := callCanvaCreateDesign(bearerToken, req)
if err == nil {
w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"mode":            "canva_connect_design",
"canva_design_id": designID,
"canva_edit_url":  editURL,
"caption":         caption,
"platform":        req.Platform,
"platform_intent": buildPlatformShareIntent(req.Platform, caption, editURL),
})
return
}
}

// 3. Fallback / Quick Launch: Open Canva Social Editor directly with caption copied
canvaEditorURL := "https://www.canva.com/create/social-media-graphics/"
if strings.EqualFold(req.Platform, "tiktok") || strings.EqualFold(req.Platform, "youtube") {
canvaEditorURL = "https://www.canva.com/create/instagram-stories/"
}

w.Header().Set("Content-Type", "application/json")
json.NewEncoder(w).Encode(map[string]any{
"mode":                     "canva_quick_launch",
"canva_connect_configured": canvaClientID != "",
"canva_edit_url":           canvaEditorURL,
"caption":                  caption,
"platform":                 req.Platform,
"platform_intent":          buildPlatformShareIntent(req.Platform, caption, ""),
})
})
}

func renderCanvaCallbackHTML(w http.ResponseWriter, status int, success bool, message, token string) {
w.Header().Set("Content-Type", "text/html; charset=utf-8")
w.WriteHeader(status)

badgeColor := "#dc2626"
heading := "Canva Connection Failed"
if success {
badgeColor = "#059669"
heading = "Canva Connected!"
}

tokenBlock := ""
if success && token != "" {
tokenBlock = fmt.Sprintf(
`<p style="font-size:12px;color:#64748b;margin-top:16px;">Session active. Optional manual token:<br><code style="display:inline-block;margin-top:6px;padding:6px 10px;background:#f1f5f9;border-radius:6px;word-break:break-all;color:#0f172a;">%s</code></p>`,
html.EscapeString(token),
)
}

page := fmt.Sprintf(`<!doctype html>
<html>
<head><meta charset="utf-8"><title>%s — K9 Atlas</title></head>
<body style="font-family:system-ui,-apple-system,sans-serif;background:#f8fafc;display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0;padding:16px;">
  <div style="max-width:460px;background:#fff;border:1px solid #e2e8f0;border-radius:20px;padding:28px;box-shadow:0 8px 24px rgba(15,23,42,0.08);text-align:center;">
    <div style="display:inline-block;padding:6px 14px;border-radius:999px;background:%s;color:#fff;font-weight:700;font-size:12px;margin-bottom:12px;">K9 Atlas • CANVA CONNECT</div>
    <h2 style="margin:0 0 10px;color:#0f172a;">%s</h2>
    <p style="margin:0;color:#334155;line-height:1.5;font-size:15px;">%s</p>
    %s
  </div>
</body>
</html>`, html.EscapeString(heading), badgeColor, html.EscapeString(heading), html.EscapeString(message), tokenBlock)

_, _ = w.Write([]byte(page))
}

func buildSocialCaption(req CanvaPostRequest) string {
headline := fmt.Sprintf("🏆 %s (%s)", req.DogName, req.RegisteredName)
if req.TitleCode != "" {
headline += fmt.Sprintf(" — Chasing %s (%s)!", req.TitleCode, req.TitleName)
}
var b strings.Builder
b.WriteString(headline + "\n")
if req.StatsSummary != "" {
b.WriteString("📊 " + req.StatsSummary + "\n")
}
if req.EventName != "" {
b.WriteString("📍 " + req.EventName + "\n")
}
if req.KennelName != "" {
b.WriteString("🐾 " + req.KennelName + "\n")
}

var handles []string
if req.Links.Bluesky != "" {
handles = append(handles, "Bluesky: "+req.Links.Bluesky)
}
if req.Links.TikTok != "" {
handles = append(handles, "TikTok: "+req.Links.TikTok)
}
if req.Links.YouTube != "" {
handles = append(handles, "YouTube: "+req.Links.YouTube)
}
if len(handles) > 0 {
b.WriteString("\nFollow along: " + strings.Join(handles, " • ") + "\n")
}
b.WriteString("\n#TitleQuest #AKCDogSports #ShowDog #DogSports")
return b.String()
}

func buildPlatformShareIntent(platform, caption, mediaURL string) string {
encodedText := url.QueryEscape(caption)
encodedURL := url.QueryEscape(mediaURL)
switch strings.ToLower(strings.TrimSpace(platform)) {
case "x", "twitter":
return "https://x.com/intent/tweet?text=" + encodedText
case "bluesky", "bsky":
return "https://bsky.app/intent/compose?text=" + encodedText
case "facebook", "fb":
if mediaURL != "" {
return "https://www.facebook.com/sharer/sharer.php?u=" + encodedURL + "&quote=" + encodedText
}
return "https://www.facebook.com/"
case "tiktok":
return "https://www.tiktok.com/upload"
case "youtube":
return "https://studio.youtube.com/"
default:
return "https://www.canva.com/"
}
}

func callCanvaCreateDesign(token string, req CanvaPostRequest) (string, string, error) {
width, height := 1080, 1080
if strings.EqualFold(req.Platform, "tiktok") || strings.EqualFold(req.Platform, "youtube") {
width, height = 1080, 1920
}

payload := map[string]any{
"design_type": map[string]any{
"type":   "custom",
"width":  width,
"height": height,
},
"title": fmt.Sprintf("%s - %s Title Brag Card", req.DogName, req.TitleCode),
}
bodyBytes, _ := json.Marshal(payload)

client := &http.Client{Timeout: 12 * time.Second}
httpReq, err := http.NewRequest("POST", "https://api.canva.com/rest/v1/designs", bytes.NewReader(bodyBytes))
if err != nil {
return "", "", err
}
httpReq.Header.Set("Authorization", "Bearer "+token)
httpReq.Header.Set("Content-Type", "application/json")

resp, err := client.Do(httpReq)
if err != nil {
return "", "", err
}
defer resp.Body.Close()

respBytes, _ := io.ReadAll(resp.Body)
if resp.StatusCode < 200 || resp.StatusCode >= 300 {
return "", "", fmt.Errorf("canva designs api status %d: %s", resp.StatusCode, string(respBytes))
}

var parsed map[string]any
if err := json.Unmarshal(respBytes, &parsed); err != nil {
return "", "", err
}
design, _ := parsed["design"].(map[string]any)
designID, _ := design["id"].(string)
urls, _ := design["urls"].(map[string]any)
editURL, _ := urls["edit_url"].(string)
if editURL == "" {
editURL = "https://www.canva.com/"
}
return editURL, designID, nil
}

func callCanvaConnectAutofill(token, templateID string, req CanvaPostRequest) (string, string, error) {
payload := map[string]any{
"brand_template_id": templateID,
"title":             fmt.Sprintf("%s - %s Brag Card", req.DogName, req.TitleCode),
"data": map[string]any{
"dog_name":        map[string]string{"type": "text", "text": req.DogName},
"registered_name": map[string]string{"type": "text", "text": req.RegisteredName},
"title_badge":     map[string]string{"type": "text", "text": req.TitleCode + " • " + req.TitleName},
"stats_summary":   map[string]string{"type": "text", "text": req.StatsSummary},
"kennel_name":     map[string]string{"type": "text", "text": req.KennelName},
},
}
bodyBytes, _ := json.Marshal(payload)

client := &http.Client{Timeout: 12 * time.Second}
httpReq, err := http.NewRequest("POST", "https://api.canva.com/rest/v1/autofills", bytes.NewReader(bodyBytes))
if err != nil {
return "", "", err
}
httpReq.Header.Set("Authorization", "Bearer "+token)
httpReq.Header.Set("Content-Type", "application/json")

resp, err := client.Do(httpReq)
if err != nil {
return "", "", err
}
defer resp.Body.Close()

respBytes, _ := io.ReadAll(resp.Body)
if resp.StatusCode < 200 || resp.StatusCode >= 300 {
return "", "", fmt.Errorf("canva autofill api status %d: %s", resp.StatusCode, string(respBytes))
}

var parsed map[string]any
if err := json.Unmarshal(respBytes, &parsed); err != nil {
return "", "", err
}
job, _ := parsed["job"].(map[string]any)
jobID, _ := job["id"].(string)
result, _ := job["result"].(map[string]any)
design, _ := result["design"].(map[string]any)
urls, _ := design["urls"].(map[string]any)
editURL, _ := urls["edit_url"].(string)
if editURL == "" {
editURL, _ = design["url"].(string)
}
if editURL == "" {
editURL = "https://www.canva.com/"
}
return editURL, jobID, nil
}