package db

import (
	"context"
	"strings"
	"time"
)

type DogChangeLogEntry struct {
	ID              string `json:"id"`
	DogID           string `json:"dog_id"`
	ChangedByUserID string `json:"changed_by_user_id,omitempty"`
	ChangedByLabel  string `json:"changed_by_label"`
	ActionType      string `json:"action_type"`
	Category        string `json:"category"`
	FieldName       string `json:"field_name"`
	FieldLabel      string `json:"field_label"`
	OldValue        string `json:"old_value"`
	NewValue        string `json:"new_value"`
	SourceSystem    string `json:"source_system"`
	SourceReference string `json:"source_reference"`
	ChangedAt       string `json:"changed_at"`
}

func (r *Repository) EnsureChangeLogTable(ctx context.Context) error {
	_, err := r.pool.Exec(ctx, `
		CREATE TABLE IF NOT EXISTS dog_change_logs (
			id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
			dog_id UUID NOT NULL REFERENCES dogs(id) ON DELETE CASCADE,
			changed_by_user_id UUID,
			changed_by_label TEXT NOT NULL DEFAULT 'user',
			action_type TEXT NOT NULL,
			category TEXT NOT NULL DEFAULT 'identification',
			field_name TEXT NOT NULL DEFAULT '',
			field_label TEXT NOT NULL DEFAULT '',
			old_value TEXT NOT NULL DEFAULT '',
			new_value TEXT NOT NULL DEFAULT '',
			source_system TEXT NOT NULL DEFAULT 'manual',
			source_reference TEXT NOT NULL DEFAULT '',
			changed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
		);
		CREATE INDEX IF NOT EXISTS idx_dog_change_logs_dog_time
			ON dog_change_logs (dog_id, changed_at DESC);
	`)
	return err
}

func (r *Repository) RecordDogChange(ctx context.Context, entry DogChangeLogEntry) error {
	if r == nil || r.pool == nil {
		return nil
	}
	label := strings.TrimSpace(entry.ChangedByLabel)
	if label == "" {
		label = "user"
	}
	action := strings.TrimSpace(entry.ActionType)
	if action == "" {
		action = "updated"
	}
	category := strings.TrimSpace(entry.Category)
	if category == "" {
		category = "identification"
	}
	sourceSys := strings.TrimSpace(entry.SourceSystem)
	if sourceSys == "" {
		sourceSys = "manual"
	}

	var userParam any
	if strings.TrimSpace(entry.ChangedByUserID) != "" {
		userParam = strings.TrimSpace(entry.ChangedByUserID)
	}

	_, err := r.pool.Exec(ctx, `
		INSERT INTO dog_change_logs (
			dog_id, changed_by_user_id, changed_by_label, action_type,
			category, field_name, field_label, old_value, new_value,
			source_system, source_reference, changed_at
		) VALUES (
			$1::uuid, $2::uuid, $3, $4,
			$5, $6, $7, $8, $9,
			$10, $11, COALESCE(NULLIF($12, '')::timestamptz, NOW())
		)
	`,
		entry.DogID, userParam, label, action,
		category, entry.FieldName, entry.FieldLabel, entry.OldValue, entry.NewValue,
		sourceSys, strings.TrimSpace(entry.SourceReference), strings.TrimSpace(entry.ChangedAt),
	)
	return err
}

func (r *Repository) ListDogChangeLogs(ctx context.Context, userID, dogID string, limit int) ([]DogChangeLogEntry, error) {
	if limit <= 0 || limit > 200 {
		limit = 50
	}
	rows, err := r.pool.Query(ctx, `
		SELECT
			cl.id::text,
			cl.dog_id::text,
			COALESCE(cl.changed_by_user_id::text, ''),
			cl.changed_by_label,
			cl.action_type,
			cl.category,
			cl.field_name,
			cl.field_label,
			cl.old_value,
			cl.new_value,
			cl.source_system,
			cl.source_reference,
			TO_CHAR(cl.changed_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
		FROM dog_change_logs cl
		JOIN dog_access da ON da.dog_id = cl.dog_id
		WHERE cl.dog_id = $1::uuid
		  AND da.user_id = $2::uuid
		ORDER BY cl.changed_at DESC
		LIMIT $3
	`, dogID, userID, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	out := []DogChangeLogEntry{}
	for rows.Next() {
		var e DogChangeLogEntry
		if err := rows.Scan(
			&e.ID, &e.DogID, &e.ChangedByUserID, &e.ChangedByLabel, &e.ActionType,
			&e.Category, &e.FieldName, &e.FieldLabel, &e.OldValue, &e.NewValue,
			&e.SourceSystem, &e.SourceReference, &e.ChangedAt,
		); err != nil {
			return nil, err
		}
		if e.ChangedAt == "" {
			e.ChangedAt = time.Now().UTC().Format(time.RFC3339)
		}
		out = append(out, e)
	}
	return out, rows.Err()
}