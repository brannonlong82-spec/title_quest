package rules

import (
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/brannonlong82-spec/title_quest/backend/internal/akcengine"
)

type TitleDefinition struct {
	Organization     string         `json:"organization"`
	Sport            string         `json:"sport"`
	Code             string         `json:"code"`
	Name             string         `json:"name"`
	IsPrefix         bool           `json:"is_prefix"`
	PrerequisiteCode *string        `json:"prerequisite_code"`
	Requirements     map[string]any `json:"requirements"`
}

type PointScheduleEntry struct {
	Division string `json:"division"`
	Breed    string `json:"breed"`
	Sex      string `json:"sex"`
	Pts1     int    `json:"pts_1"`
	Pts2     int    `json:"pts_2"`
	Pts3     int    `json:"pts_3"`
	Pts4     int    `json:"pts_4"`
	Pts5     int    `json:"pts_5"`
	Year     int    `json:"year"`
}

type Catalog struct {
	Titles         []TitleDefinition
	TitlesByCode   map[string]TitleDefinition
	PointSchedules []PointScheduleEntry
}

func LoadCatalog(rulesDir string) (*Catalog, error) {
	titlesBytes, err := os.ReadFile(filepath.Join(rulesDir, "akc_titles.json"))
	if err != nil {
		return nil, fmt.Errorf("read akc_titles.json: %w", err)
	}
	var titles []TitleDefinition
	if err := json.Unmarshal(titlesBytes, &titles); err != nil {
		return nil, fmt.Errorf("parse akc_titles.json: %w", err)
	}

	ptsBytes, err := os.ReadFile(filepath.Join(rulesDir, "conformation_points_2026.json"))
	if err != nil {
		return nil, fmt.Errorf("read conformation_points_2026.json: %w", err)
	}
	var schedules []PointScheduleEntry
	if err := json.Unmarshal(ptsBytes, &schedules); err != nil {
		return nil, fmt.Errorf("parse conformation_points_2026.json: %w", err)
	}

	byCode := make(map[string]TitleDefinition, len(titles))
	for _, t := range titles {
		byCode[strings.ToUpper(t.Code)] = t
	}

	return &Catalog{
		Titles:         titles,
		TitlesByCode:   byCode,
		PointSchedules: schedules,
	}, nil
}

// BuildGoalRoadmap resolves the full ordered prerequisite chain for any target title code
// Example: target "UD" -> [CD, CDX, UD]
func (c *Catalog) BuildGoalRoadmap(targetCode string) ([]TitleDefinition, error) {
	curr, ok := c.TitlesByCode[strings.ToUpper(strings.TrimSpace(targetCode))]
	if !ok {
		return nil, fmt.Errorf("unknown AKC title code: %s", targetCode)
	}

	var chain []TitleDefinition
	visited := make(map[string]bool)

	for {
		if visited[curr.Code] {
			break
		}
		visited[curr.Code] = true
		chain = append([]TitleDefinition{curr}, chain...) // prepend

		if curr.PrerequisiteCode == nil || *curr.PrerequisiteCode == "" {
			break
		}
		parent, exists := c.TitlesByCode[strings.ToUpper(*curr.PrerequisiteCode)]
		if !exists {
			break
		}
		curr = parent
	}

	return chain, nil
}

// LookupThresholds finds exact division/breed/sex point cutoffs, falling back to DEFAULT
func (c *Catalog) LookupThresholds(division, breed, sex string) akcengine.PointThresholds {
	divNorm := strings.ToLower(strings.TrimSpace(division))
	breedNorm := strings.ToLower(strings.TrimSpace(breed))
	sexNorm := strings.ToUpper(strings.TrimSpace(sex))

	for _, s := range c.PointSchedules {
		if strings.ToLower(s.Division) == divNorm &&
			strings.ToLower(s.Breed) == breedNorm &&
			strings.ToUpper(s.Sex) == sexNorm {
			return akcengine.PointThresholds{
				Pts1: s.Pts1, Pts2: s.Pts2, Pts3: s.Pts3, Pts4: s.Pts4, Pts5: s.Pts5,
			}
		}
	}

	// Fallback to DEFAULT for sex
	for _, s := range c.PointSchedules {
		if s.Division == "ALL" && s.Breed == "DEFAULT" && strings.ToUpper(s.Sex) == sexNorm {
			return akcengine.PointThresholds{
				Pts1: s.Pts1, Pts2: s.Pts2, Pts3: s.Pts3, Pts4: s.Pts4, Pts5: s.Pts5,
			}
		}
	}

	return akcengine.PointThresholds{Pts1: 2, Pts2: 5, Pts3: 9, Pts4: 13, Pts5: 18}
}
