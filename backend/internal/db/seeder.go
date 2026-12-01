package db

import (
	"context"
	"encoding/json"
	"fmt"

	"github.com/brannonlong82-spec/title_quest/backend/internal/rules"
)

func (r *Repository) SeedAKCRules(ctx context.Context, cat *rules.Catalog) error {
	// Pass 1: Upsert all title definitions
	for _, t := range cat.Titles {
		reqJSON, err := json.Marshal(t.Requirements)
		if err != nil {
			return fmt.Errorf("marshal requirements for %s: %w", t.Code, err)
		}

		_, err = r.pool.Exec(ctx, `
			INSERT INTO title_definitions (organization, sport, code, name, is_prefix, requirements)
			VALUES ($1, $2::sport_category, $3, $4, $5, $6::jsonb)
			ON CONFLICT (organization, code) DO UPDATE SET
				sport = EXCLUDED.sport,
				name = EXCLUDED.name,
				is_prefix = EXCLUDED.is_prefix,
				requirements = EXCLUDED.requirements
		`, t.Organization, t.Sport, t.Code, t.Name, t.IsPrefix, string(reqJSON))
		if err != nil {
			return fmt.Errorf("upsert title %s: %w", t.Code, err)
		}
	}

	// Pass 2: Link prerequisite_title_id foreign keys
	for _, t := range cat.Titles {
		if t.PrerequisiteCode == nil || *t.PrerequisiteCode == "" {
			continue
		}
		_, err := r.pool.Exec(ctx, `
			UPDATE title_definitions child
			SET prerequisite_title_id = parent.id
			FROM title_definitions parent
			WHERE child.organization = $1
			  AND child.code = $2
			  AND parent.organization = $1
			  AND parent.code = $3
		`, t.Organization, t.Code, *t.PrerequisiteCode)
		if err != nil {
			return fmt.Errorf("link prerequisite %s -> %s: %w", *t.PrerequisiteCode, t.Code, err)
		}
	}

	// Pass 3: Upsert Conformation point schedules
	for _, s := range cat.PointSchedules {
		_, err := r.pool.Exec(ctx, `
			INSERT INTO conformation_point_schedules (
				division, breed, sex, pts_1_min, pts_2_min, pts_3_min, pts_4_min, pts_5_min, effective_year
			) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
			ON CONFLICT (division, breed, sex, effective_year) DO UPDATE SET
				pts_1_min = EXCLUDED.pts_1_min,
				pts_2_min = EXCLUDED.pts_2_min,
				pts_3_min = EXCLUDED.pts_3_min,
				pts_4_min = EXCLUDED.pts_4_min,
				pts_5_min = EXCLUDED.pts_5_min
		`, s.Division, s.Breed, s.Sex, s.Pts1, s.Pts2, s.Pts3, s.Pts4, s.Pts5, s.Year)
		if err != nil {
			return fmt.Errorf("upsert point schedule %s %s: %w", s.Division, s.Breed, err)
		}
	}

	return nil
}
