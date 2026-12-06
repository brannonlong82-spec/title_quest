package db

import (
"context"
"encoding/json"
"fmt"
"strings"
"time"
)

type DogRecord struct {
ID              string   `json:"id"`
CallName        string   `json:"call_name"`
RegisteredName  string   `json:"registered_name"`
AKCNumber       string   `json:"akc_number"`
MicrochipNumber string   `json:"microchip_number"`
Breed           string   `json:"breed"`
DateOfBirth     string   `json:"date_of_birth"`
DOBEstimated    bool     `json:"dob_estimated"`
Sex             string   `json:"sex"`
JumpHeight      int      `json:"jump_height_inches"`
SireName        string   `json:"sire_name"`
DamName         string   `json:"dam_name"`
BreederName     string   `json:"breeder_name"`
OFAUrl          string   `json:"ofa_url"`
SocialHandle    string   `json:"social_handle"`
ActiveSport     string   `json:"active_sport"`
TargetCode      string   `json:"target_code"`
TargetName      string   `json:"target_name"`
RequiredCount   int      `json:"required_count"`
Earned          int      `json:"earned"`
MajorsEarned    int      `json:"majors_earned"`
ShowsEntered    int      `json:"shows_entered"`
Judges          []string `json:"judges"`
}

type DogInput struct {
CallName        string `json:"call_name"`
RegisteredName  string `json:"registered_name"`
AKCNumber       string `json:"akc_number"`
MicrochipNumber string `json:"microchip_number"`
Breed           string `json:"breed"`
DateOfBirth     string `json:"date_of_birth"`
DOBEstimated    bool   `json:"dob_estimated"`
Sex             string `json:"sex"`
JumpHeight      int    `json:"jump_height_inches"`
SireName        string `json:"sire_name"`
DamName         string `json:"dam_name"`
BreederName     string `json:"breeder_name"`
OFAUrl          string `json:"ofa_url"`
SocialHandle    string `json:"social_handle"`
ActiveSport     string `json:"active_sport"`
TargetCode      string `json:"target_code"`
TargetName      string `json:"target_name"`
RequiredCount   int    `json:"required_count"`
}

type ShowLogRecord struct {
ID           string  `json:"id"`
DogID        string  `json:"dog_id"`
EventName    string  `json:"event_name"`
EventDate    string  `json:"event_date"`
Sport        string  `json:"sport"`
ClassName    string  `json:"class_name"`
Outcome      string  `json:"outcome"`
Score        float64 `json:"score"`
Placement    int     `json:"placement"`
PointsEarned int     `json:"points_earned"`
IsMajor      bool    `json:"is_major"`
JudgeName    string  `json:"judge_name"`
Notes        string  `json:"notes"`
}

type ShowLogInput struct {
DogID        string  `json:"dog_id"`
EventName    string  `json:"event_name"`
EventDate    string  `json:"event_date"`
Sport        string  `json:"sport"`
ClassName    string  `json:"class_name"`
Outcome      string  `json:"outcome"`
Score        float64 `json:"score"`
Placement    int     `json:"placement"`
PointsEarned int     `json:"points_earned"`
IsMajor      bool    `json:"is_major"`
JudgeName    string  `json:"judge_name"`
Notes        string  `json:"notes"`
}

func (r *Repository) EnsureDogColumns(ctx context.Context) error {
_, err := r.pool.Exec(ctx, `
ALTER TABLE dogs
ADD COLUMN IF NOT EXISTS date_of_birth DATE,
ADD COLUMN IF NOT EXISTS dob_estimated BOOLEAN NOT NULL DEFAULT FALSE,
ADD COLUMN IF NOT EXISTS active_sport TEXT NOT NULL DEFAULT 'conformation',
ADD COLUMN IF NOT EXISTS target_code TEXT NOT NULL DEFAULT 'CH',
ADD COLUMN IF NOT EXISTS target_name TEXT NOT NULL DEFAULT 'Champion',
ADD COLUMN IF NOT EXISTS required_count INT NOT NULL DEFAULT 15,
ADD COLUMN IF NOT EXISTS source_system TEXT NOT NULL DEFAULT 'manual',
ADD COLUMN IF NOT EXISTS source_reference TEXT NOT NULL DEFAULT '',
ADD COLUMN IF NOT EXISTS imported_at TIMESTAMPTZ
`)
return err
}

func normalizeDogInput(in *DogInput) {
in.CallName = strings.TrimSpace(in.CallName)
in.RegisteredName = strings.TrimSpace(in.RegisteredName)
if in.RegisteredName == "" {
in.RegisteredName = in.CallName
}
in.Breed = strings.TrimSpace(in.Breed)
if in.Breed == "" {
in.Breed = "All-American Dog"
}
in.DateOfBirth = strings.TrimSpace(in.DateOfBirth)
if len(in.DateOfBirth) >= 10 {
in.DateOfBirth = in.DateOfBirth[:10]
}
if in.DateOfBirth != "" {
if _, err := time.Parse("2006-01-02", in.DateOfBirth); err != nil {
in.DateOfBirth = ""
}
}
in.Sex = strings.ToUpper(strings.TrimSpace(in.Sex))
if in.Sex != "M" && in.Sex != "F" {
in.Sex = "F"
}
in.ActiveSport = strings.ToLower(strings.TrimSpace(in.ActiveSport))
if in.ActiveSport == "" {
in.ActiveSport = "conformation"
}
in.TargetCode = strings.ToUpper(strings.TrimSpace(in.TargetCode))
if in.TargetCode == "" {
in.TargetCode = "CH"
}
in.TargetName = strings.TrimSpace(in.TargetName)
if in.TargetName == "" {
in.TargetName = in.TargetCode
}
if in.RequiredCount <= 0 {
if in.ActiveSport == "conformation" {
in.RequiredCount = 15
} else {
in.RequiredCount = 3
}
}
}

func normalizeSportEnum(s string) string {
switch strings.ToLower(strings.TrimSpace(s)) {
case "conformation", "agility", "obedience", "rally", "scent_work", "fast_cat", "therapy", "other":
return strings.ToLower(strings.TrimSpace(s))
default:
return "other"
}
}

func normalizeOutcomeEnum(o string) string {
switch strings.ToLower(strings.TrimSpace(o)) {
case "q", "nq", "absent", "show_entry", "class_placement", "reserve", "winners", "bow", "bob", "select", "group_placement":
return strings.ToLower(strings.TrimSpace(o))
default:
return "show_entry"
}
}

func (r *Repository) ListDogsForUser(ctx context.Context, userID string) ([]DogRecord, error) {
rows, err := r.pool.Query(ctx, `
SELECT
d.id::text,
d.call_name,
d.registered_name,
COALESCE(d.akc_number, ''),
COALESCE(d.microchip_number, ''),
d.breed,
COALESCE(LEFT(d.date_of_birth::text, 10), ''),
COALESCE(d.dob_estimated, FALSE),
COALESCE(d.sex, 'F'),
COALESCE(d.jump_height_inches, 0),
COALESCE(d.sire_name, ''),
COALESCE(d.dam_name, ''),
COALESCE(d.breeder_name, ''),
COALESCE(d.ofa_url, ''),
COALESCE(d.socials->>'instagram', ''),
COALESCE(d.active_sport, 'conformation'),
COALESCE(d.target_code, 'CH'),
COALESCE(d.target_name, 'Champion'),
COALESCE(d.required_count, 15)
FROM dogs d
JOIN dog_access da ON da.dog_id = d.id
WHERE da.user_id = $1::uuid
ORDER BY d.created_at ASC
`, userID)
if err != nil {
return nil, err
}
defer rows.Close()

dogs := []DogRecord{}
for rows.Next() {
var d DogRecord
if err := rows.Scan(
&d.ID, &d.CallName, &d.RegisteredName, &d.AKCNumber, &d.MicrochipNumber,
&d.Breed, &d.DateOfBirth, &d.DOBEstimated, &d.Sex, &d.JumpHeight, &d.SireName, &d.DamName, &d.BreederName,
&d.OFAUrl, &d.SocialHandle, &d.ActiveSport, &d.TargetCode, &d.TargetName, &d.RequiredCount,
); err != nil {
return nil, err
}
d.Judges = []string{}
dogs = append(dogs, d)
}
return dogs, rows.Err()
}

func (r *Repository) CreateDogForUser(ctx context.Context, userID string, in DogInput) (*DogRecord, error) {
normalizeDogInput(&in)
if in.CallName == "" {
return nil, fmt.Errorf("call_name is required")
}

socialsJSON, _ := json.Marshal(map[string]string{"instagram": strings.TrimSpace(in.SocialHandle)})

tx, err := r.pool.Begin(ctx)
if err != nil {
return nil, err
}
defer tx.Rollback(ctx)

var dogID string
err = tx.QueryRow(ctx, `
INSERT INTO dogs (
call_name, registered_name, formatted_titled_name,
akc_number, microchip_number, breed, sex, jump_height_inches,
sire_name, dam_name, breeder_name, ofa_url, socials,
active_sport, target_code, target_name, required_count,
date_of_birth, dob_estimated
) VALUES (
$1, $2, $2,
$3, $4, $5, $6, NULLIF($7, 0),
$8, $9, $10, $11, $12::jsonb,
$13, $14, $15, $16,
NULLIF($17, '')::date, $18
)
RETURNING id::text
`,
in.CallName, in.RegisteredName,
in.AKCNumber, in.MicrochipNumber, in.Breed, in.Sex, in.JumpHeight,
in.SireName, in.DamName, in.BreederName, in.OFAUrl, string(socialsJSON),
in.ActiveSport, in.TargetCode, in.TargetName, in.RequiredCount,
in.DateOfBirth, in.DOBEstimated,
).Scan(&dogID)
if err != nil {
return nil, err
}

_, err = tx.Exec(ctx, `
INSERT INTO dog_access (dog_id, user_id, role)
VALUES ($1::uuid, $2::uuid, 'owner')
`, dogID, userID)
if err != nil {
return nil, err
}

if err := tx.Commit(ctx); err != nil {
return nil, err
}

return &DogRecord{
ID:              dogID,
CallName:        in.CallName,
RegisteredName:  in.RegisteredName,
AKCNumber:       in.AKCNumber,
MicrochipNumber: in.MicrochipNumber,
Breed:           in.Breed,
DateOfBirth:     in.DateOfBirth,
DOBEstimated:    in.DOBEstimated,
Sex:             in.Sex,
JumpHeight:      in.JumpHeight,
SireName:        in.SireName,
DamName:         in.DamName,
BreederName:     in.BreederName,
OFAUrl:          in.OFAUrl,
SocialHandle:    strings.TrimSpace(in.SocialHandle),
ActiveSport:     in.ActiveSport,
TargetCode:      in.TargetCode,
TargetName:      in.TargetName,
RequiredCount:   in.RequiredCount,
Judges:          []string{},
}, nil
}

func (r *Repository) UpdateDogForUser(ctx context.Context, userID, dogID string, in DogInput) (*DogRecord, error) {
normalizeDogInput(&in)
if in.CallName == "" {
return nil, fmt.Errorf("call_name is required")
}

socialsJSON, _ := json.Marshal(map[string]string{"instagram": strings.TrimSpace(in.SocialHandle)})

tag, err := r.pool.Exec(ctx, `
UPDATE dogs
SET
call_name = $1,
registered_name = $2,
formatted_titled_name = $2,
akc_number = $3,
microchip_number = $4,
breed = $5,
sex = $6,
jump_height_inches = NULLIF($7, 0),
sire_name = $8,
dam_name = $9,
breeder_name = $10,
ofa_url = $11,
socials = $12::jsonb,
active_sport = $13,
target_code = $14,
target_name = $15,
required_count = $16,
date_of_birth = NULLIF($17, '')::date,
dob_estimated = $18,
updated_at = NOW()
WHERE id = $19::uuid
  AND EXISTS (
SELECT 1 FROM dog_access
WHERE dog_id = $19::uuid AND user_id = $20::uuid AND role IN ('owner', 'co_owner')
  )
`,
in.CallName, in.RegisteredName,
in.AKCNumber, in.MicrochipNumber, in.Breed, in.Sex, in.JumpHeight,
in.SireName, in.DamName, in.BreederName, in.OFAUrl, string(socialsJSON),
in.ActiveSport, in.TargetCode, in.TargetName, in.RequiredCount,
in.DateOfBirth, in.DOBEstimated,
dogID, userID,
)
if err != nil {
return nil, err
}
if tag.RowsAffected() == 0 {
return nil, fmt.Errorf("dog not found or unauthorized")
}

return &DogRecord{
ID:              dogID,
CallName:        in.CallName,
RegisteredName:  in.RegisteredName,
AKCNumber:       in.AKCNumber,
MicrochipNumber: in.MicrochipNumber,
Breed:           in.Breed,
DateOfBirth:     in.DateOfBirth,
DOBEstimated:    in.DOBEstimated,
Sex:             in.Sex,
JumpHeight:      in.JumpHeight,
SireName:        in.SireName,
DamName:         in.DamName,
BreederName:     in.BreederName,
OFAUrl:          in.OFAUrl,
SocialHandle:    strings.TrimSpace(in.SocialHandle),
ActiveSport:     in.ActiveSport,
TargetCode:      in.TargetCode,
TargetName:      in.TargetName,
RequiredCount:   in.RequiredCount,
Judges:          []string{},
}, nil
}

func (r *Repository) DeleteDogForUser(ctx context.Context, userID, dogID string) error {
	if snap, ok := r.getDogSnapshotForUser(ctx, userID, dogID); ok {
		_ = r.RecordDogChange(ctx, DogChangeLogEntry{
			DogID:           dogID,
			ChangedByUserID: strings.TrimSpace(userID),
			ChangedByLabel:  "user",
			ActionType:      "deleted",
			Category:        "identification",
			FieldName:       "dog_profile",
			FieldLabel:      "Dog Profile",
			OldValue:        snap.CallName,
			NewValue:        "",
			SourceSystem:    "manual",
		})
	}
tag, err := r.pool.Exec(ctx, `
DELETE FROM dogs
WHERE id = $1::uuid
  AND EXISTS (
SELECT 1 FROM dog_access
WHERE dog_id = $1::uuid AND user_id = $2::uuid AND role = 'owner'
  )
`, dogID, userID)
if err != nil {
return err
}
if tag.RowsAffected() == 0 {
return fmt.Errorf("dog not found or unauthorized")
}
return nil
}

func (r *Repository) ListShowLogsForUser(ctx context.Context, userID string) (map[string][]ShowLogRecord, error) {
rows, err := r.pool.Query(ctx, `
SELECT
sl.id::text,
sl.dog_id::text,
sl.event_name,
TO_CHAR(sl.event_date, 'YYYY-MM-DD'),
sl.sport::text,
sl.class_name,
sl.outcome::text,
COALESCE(sl.score, 0)::float8,
COALESCE(sl.placement, 0),
COALESCE(sl.points_earned, 0),
COALESCE(sl.is_major, FALSE),
sl.judge_name,
COALESCE(sl.notes, '')
FROM show_logs sl
JOIN dog_access da ON da.dog_id = sl.dog_id
WHERE da.user_id = $1::uuid
ORDER BY sl.event_date DESC, sl.created_at DESC
`, userID)
if err != nil {
return nil, err
}
defer rows.Close()

result := map[string][]ShowLogRecord{}
for rows.Next() {
var l ShowLogRecord
if err := rows.Scan(
&l.ID, &l.DogID, &l.EventName, &l.EventDate, &l.Sport, &l.ClassName,
&l.Outcome, &l.Score, &l.Placement, &l.PointsEarned, &l.IsMajor, &l.JudgeName, &l.Notes,
); err != nil {
return nil, err
}
result[l.DogID] = append(result[l.DogID], l)
}
return result, rows.Err()
}

func (r *Repository) CreateShowLogForUser(ctx context.Context, userID string, in ShowLogInput) (*ShowLogRecord, error) {
var hasAccess bool
if err := r.pool.QueryRow(ctx,
`SELECT EXISTS (SELECT 1 FROM dog_access WHERE dog_id = $1::uuid AND user_id = $2::uuid)`,
in.DogID, userID,
).Scan(&hasAccess); err != nil || !hasAccess {
return nil, fmt.Errorf("dog not found or unauthorized")
}

sport := normalizeSportEnum(in.Sport)
outcome := normalizeOutcomeEnum(in.Outcome)
eventName := strings.TrimSpace(in.EventName)
if eventName == "" {
eventName = "AKC Trial / Show"
}
className := strings.TrimSpace(in.ClassName)
if className == "" {
className = strings.ToUpper(sport)
}
judgeName := strings.TrimSpace(in.JudgeName)
if judgeName == "" {
judgeName = "AKC Judge"
}
eventDate := strings.TrimSpace(in.EventDate)
if eventDate == "" {
eventDate = "CURRENT_DATE"
}

var id, savedDate string
var err error
if eventDate == "CURRENT_DATE" {
err = r.pool.QueryRow(ctx, `
INSERT INTO show_logs (
dog_id, event_name, event_date, sport, class_name, outcome,
score, placement, points_earned, is_major, judge_name, notes, created_by
) VALUES (
$1::uuid, $2, CURRENT_DATE, $3::sport_category, $4, $5::run_outcome,
NULLIF($6, 0), NULLIF($7, 0), $8, $9, $10, $11, $12::uuid
)
RETURNING id::text, TO_CHAR(event_date, 'YYYY-MM-DD')
`,
in.DogID, eventName, sport, className, outcome,
in.Score, in.Placement, in.PointsEarned, in.IsMajor, judgeName, in.Notes, userID,
).Scan(&id, &savedDate)
} else {
err = r.pool.QueryRow(ctx, `
INSERT INTO show_logs (
dog_id, event_name, event_date, sport, class_name, outcome,
score, placement, points_earned, is_major, judge_name, notes, created_by
) VALUES (
$1::uuid, $2, $3::date, $4::sport_category, $5, $6::run_outcome,
NULLIF($7, 0), NULLIF($8, 0), $9, $10, $11, $12, $13::uuid
)
RETURNING id::text, TO_CHAR(event_date, 'YYYY-MM-DD')
`,
in.DogID, eventName, eventDate, sport, className, outcome,
in.Score, in.Placement, in.PointsEarned, in.IsMajor, judgeName, in.Notes, userID,
).Scan(&id, &savedDate)
}
if err != nil {
return nil, err
}

return &ShowLogRecord{
ID:           id,
DogID:        in.DogID,
EventName:    eventName,
EventDate:    savedDate,
Sport:        sport,
ClassName:    className,
Outcome:      outcome,
Score:        in.Score,
Placement:    in.Placement,
PointsEarned: in.PointsEarned,
IsMajor:      in.IsMajor,
JudgeName:    judgeName,
Notes:        in.Notes,
}, nil
}

func (r *Repository) DeleteShowLogForUser(ctx context.Context, userID, logID string) error {
tag, err := r.pool.Exec(ctx, `
DELETE FROM show_logs
WHERE id = $1::uuid
  AND EXISTS (
SELECT 1 FROM dog_access
WHERE dog_id = show_logs.dog_id AND user_id = $2::uuid
  )
`, logID, userID)
if err != nil {
return err
}
if tag.RowsAffected() == 0 {
return fmt.Errorf("show log not found or unauthorized")
}
return nil
}