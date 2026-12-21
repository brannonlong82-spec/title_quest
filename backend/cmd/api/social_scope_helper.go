package main

import (
"net/http"
"strings"

"github.com/brannonlong82-spec/title_quest/backend/internal/db"
)

// scopeSocialProfileKey isolates role-level social OAuth keys per authenticated user
// so User B never inherits User A's 'role:owner' / 'role:trainer' / 'role:breeder' connections.
func scopeSocialProfileKey(r *http.Request, repo *db.Repository, rawKey string) string {
k := strings.TrimSpace(rawKey)
if k == "" {
k = "role:owner"
}
// Already scoped
if strings.HasPrefix(k, "u:") {
return k
}
uid, err := extractUserIDFromAuth(r, repo)
if err != nil || strings.TrimSpace(uid) == "" {
// Never fall back to a global shared 'role:owner' bucket for unauthenticated requests
if strings.HasPrefix(k, "dog:") {
return k
}
return "u:anon:" + k
}
// Dog-specific accounts stay attached to that dog UUID; personal/role accounts are user-scoped
if strings.HasPrefix(k, "dog:") {
return k
}
return "u:" + strings.TrimSpace(uid) + ":" + k
}

// scopeCanvaUserKey isolates Canva OAuth tokens per authenticated user instead of 'default'.
func scopeCanvaUserKey(r *http.Request, repo *db.Repository, rawUserKey string) string {
if uid, err := extractUserIDFromAuth(r, repo); err == nil && strings.TrimSpace(uid) != "" {
return strings.TrimSpace(uid)
}
k := strings.TrimSpace(rawUserKey)
if k == "" || k == "default" {
return "anon"
}
return k
}