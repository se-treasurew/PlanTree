package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"

	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

const taskColumns = `id, title, note, parent_id, granularity, period_key, original_period_key,
	defer_count, start_minute, end_minute, remind_offset_minutes, status, sort_order,
	created_at, updated_at, completed_at, deleted_at, server_version, server_seq,
	last_modified_by, clocks_json, color_key, goal_id, archived_at, plan_revision_id`

type rowScanner interface {
	Scan(dest ...any) error
}

func scanTask(row rowScanner) (sync.TaskState, error) {
	var task sync.TaskState
	var clocks []byte
	if err := row.Scan(
		&task.ID, &task.Title, &task.Note, &task.ParentID, &task.Granularity, &task.PeriodKey,
		&task.OriginalPeriodKey, &task.DeferCount, &task.StartMinute, &task.EndMinute,
		&task.RemindOffsetMinutes, &task.Status, &task.SortOrder, &task.CreatedAt, &task.UpdatedAt,
		&task.CompletedAt, &task.DeletedAt, &task.ServerVersion, &task.ServerSeq,
		&task.LastModifiedBy, &clocks, &task.ColorKey, &task.GoalID, &task.ArchivedAt, &task.PlanRevisionID,
	); err != nil {
		return task, err
	}
	if err := json.Unmarshal(clocks, &task.Clocks); err != nil {
		return task, err
	}
	return task, nil
}

func getTask(ctx context.Context, tx *sql.Tx, userID, id string) (*sync.TaskState, error) {
	task, err := scanTask(tx.QueryRowContext(ctx, `SELECT `+taskColumns+`
		FROM tasks WHERE user_id = ? AND id = ?`, userID, id))
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	return &task, nil
}

func writeTask(ctx context.Context, tx *sql.Tx, userID string, task sync.TaskState) error {
	clocks, err := json.Marshal(task.Clocks)
	if err != nil {
		return err
	}
	_, err = tx.ExecContext(ctx, `INSERT INTO tasks (user_id, `+taskColumns+`)
		VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(user_id, id) DO UPDATE SET title = excluded.title, note = excluded.note,
		parent_id = excluded.parent_id, period_key = excluded.period_key,
		defer_count = excluded.defer_count, start_minute = excluded.start_minute,
		end_minute = excluded.end_minute, remind_offset_minutes = excluded.remind_offset_minutes,
		status = excluded.status, sort_order = excluded.sort_order, updated_at = excluded.updated_at,
		completed_at = excluded.completed_at, deleted_at = excluded.deleted_at,
		server_version = excluded.server_version, server_seq = excluded.server_seq,
		last_modified_by = excluded.last_modified_by, clocks_json = excluded.clocks_json,
		color_key = excluded.color_key, goal_id=excluded.goal_id, archived_at=excluded.archived_at, plan_revision_id=excluded.plan_revision_id`,
		userID, task.ID, task.Title, task.Note, task.ParentID, task.Granularity, task.PeriodKey,
		task.OriginalPeriodKey, task.DeferCount, task.StartMinute, task.EndMinute,
		task.RemindOffsetMinutes, task.Status, task.SortOrder, task.CreatedAt, task.UpdatedAt,
		task.CompletedAt, task.DeletedAt, task.ServerVersion, task.ServerSeq,
		task.LastModifiedBy, string(clocks), task.ColorKey, task.GoalID, task.ArchivedAt, task.PlanRevisionID)
	return err
}

func liveChildren(ctx context.Context, tx *sql.Tx, userID, parentID string) ([]sync.TaskState, error) {
	rows, err := tx.QueryContext(ctx, `SELECT `+taskColumns+` FROM tasks
		WHERE user_id = ? AND parent_id = ? AND deleted_at IS NULL
		ORDER BY granularity DESC, id`, userID, parentID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var children []sync.TaskState
	for rows.Next() {
		child, err := scanTask(rows)
		if err != nil {
			return nil, err
		}
		children = append(children, child)
	}
	return children, rows.Err()
}

func getPreferences(ctx context.Context, tx *sql.Tx, userID string) (*sync.PreferenceState, error) {
	var prefs sync.PreferenceState
	var payload, clocks []byte
	err := tx.QueryRowContext(ctx, `SELECT prefs_json, updated_at, server_version, server_seq,
		last_modified_by, clocks_json FROM user_preferences WHERE user_id = ?`, userID).Scan(
		&payload, &prefs.UpdatedAt, &prefs.ServerVersion, &prefs.ServerSeq, &prefs.LastModifiedBy, &clocks)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	if err := json.Unmarshal(payload, &prefs.Prefs); err != nil {
		return nil, err
	}
	if err := json.Unmarshal(clocks, &prefs.Clocks); err != nil {
		return nil, err
	}
	return &prefs, nil
}

func writePreferences(ctx context.Context, tx *sql.Tx, userID string, prefs sync.PreferenceState) error {
	payload, err := json.Marshal(prefs.Prefs)
	if err != nil {
		return err
	}
	clocks, err := json.Marshal(prefs.Clocks)
	if err != nil {
		return err
	}
	_, err = tx.ExecContext(ctx, `INSERT INTO user_preferences
		(user_id, prefs_json, updated_at, server_version, server_seq, last_modified_by, clocks_json)
		VALUES (?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(user_id) DO UPDATE SET prefs_json = excluded.prefs_json,
		updated_at = excluded.updated_at, server_version = excluded.server_version,
		server_seq = excluded.server_seq, last_modified_by = excluded.last_modified_by,
		clocks_json = excluded.clocks_json`,
		userID, string(payload), prefs.UpdatedAt, prefs.ServerVersion, prefs.ServerSeq,
		prefs.LastModifiedBy, string(clocks))
	return err
}
