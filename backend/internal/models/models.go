package models

import (
"time"

"github.com/google/uuid"
)

type User struct {
ID           uuid.UUID `json:"id"`
Email        string    `json:"email"`
PasswordHash string    `json:"-"`
FullName     string    `json:"full_name"`
KennelName   string    `json:"kennel_name"`
AKCDivision  string    `json:"akc_division"`
Tier         string    `json:"tier"` // "free", "silver", "gold"
CreatedAt    time.Time `json:"created_at"`
}

type AuthRequest struct {
Email       string `json:"email"`
Password    string `json:"password"`
FullName    string `json:"full_name,omitempty"`
KennelName  string `json:"kennel_name,omitempty"`
AKCDivision string `json:"akc_division,omitempty"`
}

type AuthResponse struct {
Token string `json:"token"`
User  User   `json:"user"`
}

type Dog struct {
ID                  uuid.UUID `json:"id"`
CallName            string    `json:"call_name"`
RegisteredName      string    `json:"registered_name"`
FormattedTitledName string    `json:"formatted_titled_name"`
Breed               string    `json:"breed"`
DateOfBirth         string    `json:"date_of_birth"`
DOBEstimated        bool      `json:"dob_estimated"`
Sex                 string    `json:"sex"`
AKCNumber           string    `json:"akc_number"`
}

type ShowLog struct {
ID                uuid.UUID `json:"id"`
DogID             uuid.UUID `json:"dog_id"`
EventName         string    `json:"event_name"`
EventDate         time.Time `json:"event_date"`
Sport             string    `json:"sport"`
ClassName         string    `json:"class_name"`
Outcome           string    `json:"outcome"`
Score             float64   `json:"score"`
PointsEarned      int       `json:"points_earned"`
IsMajor           bool      `json:"is_major"`
DogsDefeated      int       `json:"dogs_defeated"`
ChampionsDefeated int       `json:"champions_defeated"`
JudgeName         string    `json:"judge_name"`
Notes             string    `json:"notes"`
}

type TitleProgress struct {
TitleCode        string   `json:"title_code"`
TitleName        string   `json:"title_name"`
PointsEarned     int      `json:"points_earned"`
PointsRequired   int      `json:"points_required"`
MajorsEarned     int      `json:"majors_earned"`
MajorsRequired   int      `json:"majors_required"`
UniqueJudges     []string `json:"unique_judges"`
JudgesRequired   int      `json:"judges_required"`
TotalShows       int      `json:"total_shows"`
IsTitleCompleted bool     `json:"is_title_completed"`
}