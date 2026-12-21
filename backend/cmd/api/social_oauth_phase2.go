package main

import (
"bytes"
"context"
"crypto/rand"
"crypto/sha256"
"encoding/base64"
"encoding/json"
"fmt"
"io"
"net/http"
"net/url"
"os"
"strings"
"sync"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

type socialPKCEState struct {
CodeVerifier string
ProfileKey   string
Platform     string
RedirectURI  string
CreatedAt    time.Time
}

var (
socialPKCEMu     sync.Mutex
socialPKCEStates = map[string]socialPKCEState{}
)

func randBase64URL(n int) string {
b := make([]byte, n)
_, _ = rand.Read(b)
return base64.RawURLEncoding.EncodeToString(b)
}

func pkceS256(verifier string) string {
sum := sha256.Sum256([]byte(verifier))
return base64.RawURLEncoding.EncodeToString(sum[:])
}

func appReturnURL() string {
if u := strings.TrimSpace(os.Getenv("APP_RETURN_URL")); u != "" {
return u
}
if u := strings.TrimSpace(os.Getenv("CANVA_APP_RETURN_URL")); u != "" {
return u
}
return "https://brannonlong82-spec.github.io/title_quest/"
}

func xRedirectURI() string {
if u := strings.TrimSpace(os.Getenv("X_REDIRECT_URI")); u != "" {
return u
}
return "https://titlequest-production.up.railway.app/api/v1/social/callback/x"
}

func redditRedirectURI() string {
if u := strings.TrimSpace(os.Getenv("REDDIT_REDIRECT_URI")); u != "" {
return u
}
return "https://titlequest-production.up.railway.app/api/v1/social/callback/reddit"
}

func publishToX(ctx context.Context, repo *db.Repository, c socialOAuthConn, caption string) (string, error) {
token := c.AccessToken
if !c.ExpiresAt.IsZero() && time.Now().Add(60*time.Second).After(c.ExpiresAt) && c.RefreshToken != "" {
clientID := strings.TrimSpace(os.Getenv("X_CLIENT_ID"))
clientSecret := strings.TrimSpace(os.Getenv("X_CLIENT_SECRET"))
if clientID != "" {
form := url.Values{}
form.Set("grant_type", "refresh_token")
form.Set("refresh_token", c.RefreshToken)
form.Set("client_id", clientID)
req, _ := http.NewRequest("POST", "https://api.x.com/2/oauth2/token", strings.NewReader(form.Encode()))
req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
if clientSecret != "" {
basic := base64.StdEncoding.EncodeToString([]byte(clientID + ":" + clientSecret))
req.Header.Set("Authorization", "Basic "+basic)
}
resp, err := (&http.Client{Timeout: 12 * time.Second}).Do(req)
if err == nil {
defer resp.Body.Close()
if resp.StatusCode >= 200 && resp.StatusCode < 300 {
var tr struct {
AccessToken  string `json:"access_token"`
RefreshToken string `json:"refresh_token"`
ExpiresIn    int    `json:"expires_in"`
}
if json.NewDecoder(resp.Body).Decode(&tr) == nil && tr.AccessToken != "" {
token = tr.AccessToken
c.AccessToken = tr.AccessToken
if tr.RefreshToken != "" {
c.RefreshToken = tr.RefreshToken
}
if tr.ExpiresIn > 0 {
c.ExpiresAt = time.Now().Add(time.Duration(tr.ExpiresIn) * time.Second)
}
_ = saveSocialOAuthConn(ctx, repo, c)
}
}
}
}
}

text := caption
if len([]rune(text)) > 280 {
text = string([]rune(text)[:277]) + "..."
}
body, _ := json.Marshal(map[string]string{"text": text})
req, err := http.NewRequest("POST", "https://api.x.com/2/tweets", bytes.NewReader(body))
if err != nil {
return "", err
}
req.Header.Set("Authorization", "Bearer "+token)
req.Header.Set("Content-Type", "application/json")

resp, err := (&http.Client{Timeout: 12 * time.Second}).Do(req)
if err != nil {
return "", err
}
defer resp.Body.Close()
raw, _ := io.ReadAll(resp.Body)
if resp.StatusCode < 200 || resp.StatusCode >= 300 {
return "", fmt.Errorf("x post failed (%d): %s", resp.StatusCode, string(raw))
}
var out struct {
Data struct {
ID string `json:"id"`
} `json:"data"`
}
_ = json.Unmarshal(raw, &out)
return out.Data.ID, nil
}

func publishToReddit(ctx context.Context, repo *db.Repository, c socialOAuthConn, caption string) (string, error) {
sr := "u_" + strings.TrimPrefix(strings.TrimPrefix(c.AccountHandle, "u/"), "U/")
title := strings.Split(strings.TrimSpace(caption), "\n")[0]
if len([]rune(title)) > 120 {
title = string([]rune(title)[:117]) + "..."
}
if title == "" {
title = "Title Quest Update"
}

form := url.Values{}
form.Set("api_type", "json")
form.Set("kind", "self")
form.Set("sr", sr)
form.Set("title", title)
form.Set("text", caption)

req, err := http.NewRequest("POST", "https://oauth.reddit.com/api/submit", strings.NewReader(form.Encode()))
if err != nil {
return "", err
}
req.Header.Set("Authorization", "Bearer "+c.AccessToken)
req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
req.Header.Set("User-Agent", "TitleQuest/1.0")

resp, err := (&http.Client{Timeout: 12 * time.Second}).Do(req)
if err != nil {
return "", err
}
defer resp.Body.Close()
raw, _ := io.ReadAll(resp.Body)
if resp.StatusCode < 200 || resp.StatusCode >= 300 {
return "", fmt.Errorf("reddit post failed (%d): %s", resp.StatusCode, string(raw))
}
return string(raw), nil
}

func registerSocialOAuthPhase2Routes(mux *http.ServeMux, repo *db.Repository) {
// --- X (Twitter) OAuth 2.0 PKCE ---
mux.HandleFunc("GET /api/v1/social/connect/x", func(w http.ResponseWriter, r *http.Request) {
clientID := strings.TrimSpace(os.Getenv("X_CLIENT_ID"))
if clientID == "" {
writeJSONError(w, http.StatusBadRequest, "X_CLIENT_ID is not configured on the server.")
return
}
profileKey := strings.TrimSpace(r.URL.Query().Get("profile_key"))
if profileKey == "" {
profileKey = "role:owner"
}
verifier := randBase64URL(64)
state := randBase64URL(24)
redirectURI := xRedirectURI()

socialPKCEMu.Lock()
socialPKCEStates[state] = socialPKCEState{
CodeVerifier: verifier,
ProfileKey:   profileKey,
Platform:     "x",
RedirectURI:  redirectURI,
CreatedAt:    time.Now(),
}
socialPKCEMu.Unlock()

q := url.Values{}
q.Set("response_type", "code")
q.Set("client_id", clientID)
q.Set("redirect_uri", redirectURI)
q.Set("scope", "tweet.read tweet.write users.read offline.access")
q.Set("state", state)
q.Set("code_challenge", pkceS256(verifier))
q.Set("code_challenge_method", "S256")

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"auth_url": "https://x.com/i/oauth2/authorize?" + q.Encode(),
"state":    state,
})
})

mux.HandleFunc("GET /api/v1/social/callback/x", func(w http.ResponseWriter, r *http.Request) {
code := strings.TrimSpace(r.URL.Query().Get("code"))
state := strings.TrimSpace(r.URL.Query().Get("state"))
socialPKCEMu.Lock()
pending, ok := socialPKCEStates[state]
if ok {
delete(socialPKCEStates, state)
}
socialPKCEMu.Unlock()
if !ok || code == "" || time.Since(pending.CreatedAt) > 15*time.Minute {
http.Error(w, "Invalid or expired X OAuth state", http.StatusBadRequest)
return
}

clientID := strings.TrimSpace(os.Getenv("X_CLIENT_ID"))
clientSecret := strings.TrimSpace(os.Getenv("X_CLIENT_SECRET"))
form := url.Values{}
form.Set("code", code)
form.Set("grant_type", "authorization_code")
form.Set("client_id", clientID)
form.Set("redirect_uri", pending.RedirectURI)
form.Set("code_verifier", pending.CodeVerifier)

req, _ := http.NewRequest("POST", "https://api.x.com/2/oauth2/token", strings.NewReader(form.Encode()))
req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
if clientSecret != "" {
basic := base64.StdEncoding.EncodeToString([]byte(clientID + ":" + clientSecret))
req.Header.Set("Authorization", "Basic "+basic)
}

resp, err := (&http.Client{Timeout: 12 * time.Second}).Do(req)
if err != nil {
http.Error(w, "X token exchange failed: "+err.Error(), http.StatusBadGateway)
return
}
defer resp.Body.Close()
var tr struct {
AccessToken  string `json:"access_token"`
RefreshToken string `json:"refresh_token"`
ExpiresIn    int    `json:"expires_in"`
}
if err := json.NewDecoder(resp.Body).Decode(&tr); err != nil || tr.AccessToken == "" {
http.Error(w, "Invalid X token response", http.StatusBadGateway)
return
}

handle := "@x_account"
extID := ""
meReq, _ := http.NewRequest("GET", "https://api.x.com/2/users/me", nil)
meReq.Header.Set("Authorization", "Bearer "+tr.AccessToken)
if meResp, err := (&http.Client{Timeout: 8 * time.Second}).Do(meReq); err == nil {
defer meResp.Body.Close()
var me struct {
Data struct {
ID       string `json:"id"`
Username string `json:"username"`
} `json:"data"`
}
if json.NewDecoder(meResp.Body).Decode(&me) == nil && me.Data.Username != "" {
handle = "@" + me.Data.Username
extID = me.Data.ID
}
}

_ = saveSocialOAuthConn(r.Context(), repo, socialOAuthConn{
ProfileKey:    pending.ProfileKey,
Platform:      "x",
AccountHandle: handle,
ExternalID:    extID,
AccessToken:   tr.AccessToken,
RefreshToken:  tr.RefreshToken,
ExpiresAt:     time.Now().Add(time.Duration(tr.ExpiresIn) * time.Second),
})
http.Redirect(w, r, appReturnURL()+"?connected=x", http.StatusFound)
})

// --- Reddit OAuth 2.0 ---
mux.HandleFunc("GET /api/v1/social/connect/reddit", func(w http.ResponseWriter, r *http.Request) {
clientID := strings.TrimSpace(os.Getenv("REDDIT_CLIENT_ID"))
if clientID == "" {
writeJSONError(w, http.StatusBadRequest, "REDDIT_CLIENT_ID is not configured on the server.")
return
}
profileKey := strings.TrimSpace(r.URL.Query().Get("profile_key"))
if profileKey == "" {
profileKey = "role:owner"
}
state := randBase64URL(24)
redirectURI := redditRedirectURI()

socialPKCEMu.Lock()
socialPKCEStates[state] = socialPKCEState{
ProfileKey:  profileKey,
Platform:    "reddit",
RedirectURI: redirectURI,
CreatedAt:   time.Now(),
}
socialPKCEMu.Unlock()

q := url.Values{}
q.Set("client_id", clientID)
q.Set("response_type", "code")
q.Set("state", state)
q.Set("redirect_uri", redirectURI)
q.Set("duration", "permanent")
q.Set("scope", "identity submit")

w.Header().Set("Content-Type", "application/json")
_ = json.NewEncoder(w).Encode(map[string]any{
"auth_url": "https://www.reddit.com/api/v1/authorize?" + q.Encode(),
"state":    state,
})
})

mux.HandleFunc("GET /api/v1/social/callback/reddit", func(w http.ResponseWriter, r *http.Request) {
code := strings.TrimSpace(r.URL.Query().Get("code"))
state := strings.TrimSpace(r.URL.Query().Get("state"))
socialPKCEMu.Lock()
pending, ok := socialPKCEStates[state]
if ok {
delete(socialPKCEStates, state)
}
socialPKCEMu.Unlock()
if !ok || code == "" || time.Since(pending.CreatedAt) > 15*time.Minute {
http.Error(w, "Invalid or expired Reddit OAuth state", http.StatusBadRequest)
return
}

clientID := strings.TrimSpace(os.Getenv("REDDIT_CLIENT_ID"))
clientSecret := strings.TrimSpace(os.Getenv("REDDIT_CLIENT_SECRET"))
form := url.Values{}
form.Set("grant_type", "authorization_code")
form.Set("code", code)
form.Set("redirect_uri", pending.RedirectURI)

req, _ := http.NewRequest("POST", "https://www.reddit.com/api/v1/access_token", strings.NewReader(form.Encode()))
basic := base64.StdEncoding.EncodeToString([]byte(clientID + ":" + clientSecret))
req.Header.Set("Authorization", "Basic "+basic)
req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
req.Header.Set("User-Agent", "TitleQuest/1.0")

resp, err := (&http.Client{Timeout: 12 * time.Second}).Do(req)
if err != nil {
http.Error(w, "Reddit token exchange failed: "+err.Error(), http.StatusBadGateway)
return
}
defer resp.Body.Close()
var tr struct {
AccessToken  string `json:"access_token"`
RefreshToken string `json:"refresh_token"`
ExpiresIn    int    `json:"expires_in"`
}
if err := json.NewDecoder(resp.Body).Decode(&tr); err != nil || tr.AccessToken == "" {
http.Error(w, "Invalid Reddit token response", http.StatusBadGateway)
return
}

handle := "u/reddit_user"
extID := ""
meReq, _ := http.NewRequest("GET", "https://oauth.reddit.com/api/v1/me", nil)
meReq.Header.Set("Authorization", "Bearer "+tr.AccessToken)
meReq.Header.Set("User-Agent", "TitleQuest/1.0")
if meResp, err := (&http.Client{Timeout: 8 * time.Second}).Do(meReq); err == nil {
defer meResp.Body.Close()
var me struct {
ID   string `json:"id"`
Name string `json:"name"`
}
if json.NewDecoder(meResp.Body).Decode(&me) == nil && me.Name != "" {
handle = "u/" + me.Name
extID = me.ID
}
}

_ = saveSocialOAuthConn(r.Context(), repo, socialOAuthConn{
ProfileKey:    pending.ProfileKey,
Platform:      "reddit",
AccountHandle: handle,
ExternalID:    extID,
AccessToken:   tr.AccessToken,
RefreshToken:  tr.RefreshToken,
ExpiresAt:     time.Now().Add(time.Duration(tr.ExpiresIn) * time.Second),
})
http.Redirect(w, r, appReturnURL()+"?connected=reddit", http.StatusFound)
})
}