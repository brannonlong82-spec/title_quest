package db

import (
"context"
	"encoding/json"
"strings"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/models"
"github.com/google/uuid"
"github.com/jackc/pgx/v5/pgxpool"
)

type Repository struct {
pool *pgxpool.Pool
}

func NewRepository(ctx context.Context, connString string) (*Repository, error) {
pool, err := pgxpool.New(ctx, connString)
if err != nil {
return nil, err
}
if err := pool.Ping(ctx); err != nil {
return nil, err
}
return &Repository{pool: pool}, nil
}

func (r *Repository) Close() {
if r.pool != nil {
r.pool.Close()
}
}

func (r *Repository) CreateUser(ctx context.Context, u models.User) (models.User, error) {
if u.ID == uuid.Nil {
u.ID = uuid.New()
}
if u.Tier == "" {
u.Tier = "free"
}
u.Email = strings.ToLower(strings.TrimSpace(u.Email))

query := `
INSERT INTO users (id, email, password_hash, full_name, kennel_name, akc_division, tier)
VALUES ($1, $2, $3, $4, $5, $6, $7::subscription_tier)
RETURNING id, created_at
`
err := r.pool.QueryRow(ctx, query,
u.ID, u.Email, u.PasswordHash, u.FullName, u.KennelName, u.AKCDivision, u.Tier,
).Scan(&u.ID, &u.CreatedAt)
return u, err
}

func (r *Repository) GetUserByEmail(ctx context.Context, email string) (models.User, error) {
var u models.User
query := `
SELECT id, email, password_hash, full_name, COALESCE(kennel_name, ''),
       COALESCE(akc_division, ''), tier::text, created_at
FROM users
WHERE LOWER(email) = LOWER($1)
`
err := r.pool.QueryRow(ctx, query, strings.TrimSpace(email)).Scan(
&u.ID, &u.Email, &u.PasswordHash, &u.FullName, &u.KennelName, &u.AKCDivision, &u.Tier, &u.CreatedAt,
)
return u, err
}

func (r *Repository) GetUserByID(ctx context.Context, id uuid.UUID) (models.User, error) {
var u models.User
query := `
SELECT id, email, password_hash, full_name, COALESCE(kennel_name, ''),
       COALESCE(akc_division, ''), tier::text, created_at
FROM users
WHERE id = $1
`
err := r.pool.QueryRow(ctx, query, id).Scan(
&u.ID, &u.Email, &u.PasswordHash, &u.FullName, &u.KennelName, &u.AKCDivision, &u.Tier, &u.CreatedAt,
)
return u, err
}

func (r *Repository) InsertShowLog(ctx context.Context, log models.ShowLog) (models.ShowLog, error) {
if log.ID == uuid.Nil {
log.ID = uuid.New()
}
if log.EventDate.IsZero() {
log.EventDate = time.Now()
}

query := `
INSERT INTO show_logs (
id, dog_id, event_name, event_date, sport, class_name,
outcome, score, points_earned, is_major, dogs_defeated,
champions_defeated, judge_name, notes
) VALUES (
$1, $2, $3, $4, $5::sport_category, $6,
$7::run_outcome, $8, $9, $10, $11,
$12, $13, $14
)
RETURNING id, event_date
`
err := r.pool.QueryRow(ctx, query,
log.ID, log.DogID, log.EventName, log.EventDate, log.Sport, log.ClassName,
log.Outcome, log.Score, log.PointsEarned, log.IsMajor, log.DogsDefeated,
log.ChampionsDefeated, log.JudgeName, log.Notes,
).Scan(&log.ID, &log.EventDate)

return log, err
}

func (r *Repository) ListShowLogsByDog(ctx context.Context, dogID uuid.UUID) ([]models.ShowLog, error) {
query := `
SELECT id, dog_id, event_name, event_date, sport::text, class_name,
       outcome::text, COALESCE(score, 0), points_earned, is_major,
       dogs_defeated, champions_defeated, judge_name, COALESCE(notes, '')
FROM show_logs
WHERE dog_id = $1
ORDER BY event_date DESC, created_at DESC
`
rows, err := r.pool.Query(ctx, query, dogID)
if err != nil {
return nil, err
}
defer rows.Close()

var result []models.ShowLog
for rows.Next() {
var l models.ShowLog
if err := rows.Scan(
&l.ID, &l.DogID, &l.EventName, &l.EventDate, &l.Sport, &l.ClassName,
&l.Outcome, &l.Score, &l.PointsEarned, &l.IsMajor,
&l.DogsDefeated, &l.ChampionsDefeated, &l.JudgeName, &l.Notes,
); err != nil {
return nil, err
}
result = append(result, l)
}
return result, rows.Err()
}
func (r *Repository) UpdateUserPassword(ctx context.Context, email, passwordHash string) error {
_, err := r.pool.Exec(ctx,
`UPDATE users SET password_hash = $1, updated_at = NOW() WHERE LOWER(email) = LOWER($2)`,
passwordHash, strings.TrimSpace(email),
)
return err
}
func (r *Repository) UpdateUserTier(ctx context.Context, userID uuid.UUID, tier string) (models.User, error) {
var u models.User
query := `
UPDATE users
SET tier = $1::subscription_tier, updated_at = NOW()
WHERE id = $2
RETURNING id, email, password_hash, full_name, COALESCE(kennel_name, ''),
          COALESCE(akc_division, ''), tier::text, created_at
`
err := r.pool.QueryRow(ctx, query, strings.ToLower(strings.TrimSpace(tier)), userID).Scan(
&u.ID, &u.Email, &u.PasswordHash, &u.FullName, &u.KennelName, &u.AKCDivision, &u.Tier, &u.CreatedAt,
)
return u, err
}
type UpcomingEventRow struct {
ID                string
Title             string
HostClub          string
City              string
State             string
StartDate         string
EndDate           string
ClosesAt          string
RegistrationURL   string
SportsOffered     []string
Judges            []string
IsFeaturedSponsor bool
}

func (r *Repository) ListUpcomingEvents(ctx context.Context, stateFilter string) ([]UpcomingEventRow, error) {
if r == nil || r.pool == nil {
return nil, nil
}
query := `
SELECT id::text, title, host_club, city, state,
       to_char(start_date, 'Mon DD, YYYY'),
       to_char(end_date, 'Mon DD, YYYY'),
       COALESCE(to_char(entries_close_at, 'Mon DD, YYYY'), 'Check Premium'),
       COALESCE(registration_url, 'https://webapps.akc.org/event-search/'),
       sports_offered::text[],
       judge_panel,
       is_featured_sponsor
FROM events
WHERE end_date >= CURRENT_DATE
  AND ($1 = '' OR state = $1)
ORDER BY is_featured_sponsor DESC, start_date ASC
LIMIT 25
`
rows, err := r.pool.Query(ctx, query, stateFilter)
if err != nil {
return nil, err
}
defer rows.Close()

var out []UpcomingEventRow
for rows.Next() {
var ev UpcomingEventRow
var judgeJSON []byte
if err := rows.Scan(
&ev.ID, &ev.Title, &ev.HostClub, &ev.City, &ev.State,
&ev.StartDate, &ev.EndDate, &ev.ClosesAt, &ev.RegistrationURL,
&ev.SportsOffered, &judgeJSON, &ev.IsFeaturedSponsor,
); err != nil {
continue
}
_ = json.Unmarshal(judgeJSON, &ev.Judges)
out = append(out, ev)
}
return out, rows.Err()
}
func (r *Repository) Pool() *pgxpool.Pool { return r.pool }
