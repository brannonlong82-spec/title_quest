package db

import (
"context"
"fmt"
"strings"
)

type KennelRecord struct {
ID            string `json:"id"`
Name          string `json:"name"`
OwnerUserID   string `json:"owner_user_id"`
AKCDivision   string `json:"akc_division"`
Tier          string `json:"tier"`
Role          string `json:"role"`
AllDogsAccess bool   `json:"all_dogs_access"`
}

type KennelMemberRecord struct {
ID            string `json:"id"`
KennelID      string `json:"kennel_id"`
UserID        string `json:"user_id"`
Email         string `json:"email"`
FullName      string `json:"full_name"`
Role          string `json:"role"`
AllDogsAccess bool   `json:"all_dogs_access"`
Status        string `json:"status"`
}

func (r *Repository) ListKennelsForUser(ctx context.Context, userID string) ([]KennelRecord, error) {
rows, err := r.pool.Query(ctx, `
SELECT
k.id::text,
k.name,
k.owner_user_id::text,
COALESCE(k.akc_division, ''),
k.tier::text,
km.role::text,
km.all_dogs_access
FROM kennels k
JOIN kennel_memberships km ON km.kennel_id = k.id
WHERE km.user_id = $1::uuid
  AND km.status = 'active'
ORDER BY (km.role = 'owner') DESC, k.name ASC
`, userID)
if err != nil {
return nil, err
}
defer rows.Close()

out := []KennelRecord{}
for rows.Next() {
var k KennelRecord
if err := rows.Scan(
&k.ID, &k.Name, &k.OwnerUserID, &k.AKCDivision,
&k.Tier, &k.Role, &k.AllDogsAccess,
); err != nil {
return nil, err
}
out = append(out, k)
}
return out, rows.Err()
}

func (r *Repository) CreateKennel(ctx context.Context, ownerUserID, name, akcDivision string) (*KennelRecord, error) {
name = strings.TrimSpace(name)
if name == "" {
return nil, fmt.Errorf("kennel name is required")
}

tx, err := r.pool.Begin(ctx)
if err != nil {
return nil, err
}
defer tx.Rollback(ctx)

var k KennelRecord
err = tx.QueryRow(ctx, `
INSERT INTO kennels (name, owner_user_id, akc_division)
VALUES ($1, $2::uuid, $3)
RETURNING id::text, name, owner_user_id::text, COALESCE(akc_division, ''), tier::text
`, name, ownerUserID, strings.TrimSpace(akcDivision)).Scan(
&k.ID, &k.Name, &k.OwnerUserID, &k.AKCDivision, &k.Tier,
)
if err != nil {
return nil, err
}

_, err = tx.Exec(ctx, `
INSERT INTO kennel_memberships (kennel_id, user_id, role, all_dogs_access, status)
VALUES ($1::uuid, $2::uuid, 'owner'::kennel_role, TRUE, 'active')
`, k.ID, ownerUserID)
if err != nil {
return nil, err
}

if err := tx.Commit(ctx); err != nil {
return nil, err
}

k.Role = "owner"
k.AllDogsAccess = true
return &k, nil
}

func (r *Repository) ListKennelMembers(ctx context.Context, requesterUserID, kennelID string) ([]KennelMemberRecord, error) {
var allowed bool
if err := r.pool.QueryRow(ctx, `
SELECT EXISTS (
SELECT 1 FROM kennel_memberships
WHERE kennel_id = $1::uuid AND user_id = $2::uuid AND status = 'active'
)
`, kennelID, requesterUserID).Scan(&allowed); err != nil || !allowed {
return nil, fmt.Errorf("unauthorized to view kennel members")
}

rows, err := r.pool.Query(ctx, `
SELECT
km.id::text,
km.kennel_id::text,
km.user_id::text,
u.email,
COALESCE(u.full_name, ''),
km.role::text,
km.all_dogs_access,
km.status
FROM kennel_memberships km
JOIN users u ON u.id = km.user_id
WHERE km.kennel_id = $1::uuid
  AND km.status <> 'revoked'
ORDER BY (km.role = 'owner') DESC, u.full_name ASC
`, kennelID)
if err != nil {
return nil, err
}
defer rows.Close()

out := []KennelMemberRecord{}
for rows.Next() {
var m KennelMemberRecord
if err := rows.Scan(
&m.ID, &m.KennelID, &m.UserID, &m.Email,
&m.FullName, &m.Role, &m.AllDogsAccess, &m.Status,
); err != nil {
return nil, err
}
out = append(out, m)
}
return out, rows.Err()
}

func (r *Repository) UpsertKennelMemberByEmail(ctx context.Context, requesterUserID, kennelID, email, role string, allDogsAccess bool) (*KennelMemberRecord, error) {
var canManage bool
if err := r.pool.QueryRow(ctx, `
SELECT EXISTS (
SELECT 1 FROM kennel_memberships
WHERE kennel_id = $1::uuid
  AND user_id = $2::uuid
  AND status = 'active'
  AND role IN ('owner', 'manager')
)
`, kennelID, requesterUserID).Scan(&canManage); err != nil || !canManage {
return nil, fmt.Errorf("only kennel owners or managers can add members")
}

role = strings.ToLower(strings.TrimSpace(role))
switch role {
case "manager", "trainer", "handler", "viewer":
default:
return nil, fmt.Errorf("invalid role: %q (use manager, trainer, handler, or viewer)", role)
}

var targetUserID, targetEmail, targetName string
err := r.pool.QueryRow(ctx, `
SELECT id::text, email, COALESCE(full_name, '')
FROM users
WHERE LOWER(email) = LOWER($1)
`, strings.TrimSpace(email)).Scan(&targetUserID, &targetEmail, &targetName)
if err != nil {
return nil, fmt.Errorf("no Title Quest account found for %s", email)
}

var memberID string
err = r.pool.QueryRow(ctx, `
INSERT INTO kennel_memberships (kennel_id, user_id, role, all_dogs_access, status, invited_by)
VALUES ($1::uuid, $2::uuid, $3::kennel_role, $4, 'active', $5::uuid)
ON CONFLICT (kennel_id, user_id) DO UPDATE
SET role = EXCLUDED.role,
    all_dogs_access = EXCLUDED.all_dogs_access,
    status = 'active',
    updated_at = NOW()
RETURNING id::text
`, kennelID, targetUserID, role, allDogsAccess, requesterUserID).Scan(&memberID)
if err != nil {
return nil, err
}

return &KennelMemberRecord{
ID:            memberID,
KennelID:      kennelID,
UserID:        targetUserID,
Email:         targetEmail,
FullName:      targetName,
Role:          role,
AllDogsAccess: allDogsAccess,
Status:        "active",
}, nil
}

func (r *Repository) RemoveKennelMember(ctx context.Context, requesterUserID, kennelID, targetUserID string) error {
var canManage bool
if err := r.pool.QueryRow(ctx, `
SELECT EXISTS (
SELECT 1 FROM kennel_memberships
WHERE kennel_id = $1::uuid
  AND user_id = $2::uuid
  AND status = 'active'
  AND role IN ('owner', 'manager')
)
`, kennelID, requesterUserID).Scan(&canManage); err != nil || !canManage {
return fmt.Errorf("only kennel owners or managers can remove members")
}

tag, err := r.pool.Exec(ctx, `
DELETE FROM kennel_memberships
WHERE kennel_id = $1::uuid
  AND user_id = $2::uuid
  AND role <> 'owner'
`, kennelID, targetUserID)
if err != nil {
return err
}
if tag.RowsAffected() == 0 {
return fmt.Errorf("member not found or cannot remove kennel owner")
}
return nil
}