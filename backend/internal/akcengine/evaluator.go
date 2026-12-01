package akcengine

import (
"strings"

"github.com/brannonlong82-spec/title_quest/backend/internal/models"
)

type PointThresholds struct {
Pts1 int
Pts2 int
Pts3 int
Pts4 int
Pts5 int
}

func CalculateConformationPoints(dogsDefeated int, t PointThresholds) (points int, isMajor bool) {
switch {
case dogsDefeated >= t.Pts5:
return 5, true
case dogsDefeated >= t.Pts4:
return 4, true
case dogsDefeated >= t.Pts3:
return 3, true
case dogsDefeated >= t.Pts2:
return 2, false
case dogsDefeated >= t.Pts1:
return 1, false
default:
return 0, false
}
}

func EvaluateChampionProgress(logs []models.ShowLog) models.TitleProgress {
progress := models.TitleProgress{
TitleCode:      "CH",
TitleName:      "AKC Champion",
PointsRequired: 15,
MajorsRequired: 2,
JudgesRequired: 3,
}

judgeSet := make(map[string]bool)
majorJudgeSet := make(map[string]bool)

for _, log := range logs {
if log.Sport != "conformation" {
continue
}
progress.TotalShows++

if log.PointsEarned > 0 {
progress.PointsEarned += log.PointsEarned
judgeKey := strings.ToLower(strings.TrimSpace(log.JudgeName))
if judgeKey != "" {
judgeSet[judgeKey] = true
}
if log.IsMajor {
progress.MajorsEarned++
if judgeKey != "" {
majorJudgeSet[judgeKey] = true
}
}
}
}

for j := range judgeSet {
progress.UniqueJudges = append(progress.UniqueJudges, j)
}

if progress.PointsEarned >= 15 &&
progress.MajorsEarned >= 2 &&
len(majorJudgeSet) >= 2 &&
len(judgeSet) >= 3 {
progress.IsTitleCompleted = true
}

return progress
}
