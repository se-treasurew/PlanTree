package store

import (
	"time"

	"github.com/google/uuid"
	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

// A parent may have gained direct children since the deleting device went
// offline. Detach only those still attached, and journal the server action in
// this same commit, leaving deeper descendants and their times untouched.
func (w *planWriter) detachMissing() error {
	for _, g := range w.commit.Goals {
		if g.DeletedAt != nil {
			if err := w.detach("goal_id", g.ID, *g.DeletedAt); err != nil {
				return err
			}
		}
	}
	for _, p := range w.commit.Tasks {
		if p.DeletedAt != nil {
			if err := w.detach("parent_id", p.ID, *p.DeletedAt); err != nil {
				return err
			}
		}
	}
	return nil
}
func (w *planWriter) detach(column, id string, at int64) error {
	rows, err := w.tx.QueryContext(w.ctx, `SELECT `+taskColumns+` FROM tasks
        WHERE user_id=? AND `+column+`=? AND deleted_at IS NULL ORDER BY id`, w.user, id)
	if err != nil {
		return err
	}
	defer rows.Close()
	var children []sync.TaskState
	for rows.Next() {
		child, err := scanTask(rows)
		if err != nil {
			return err
		}
		children = append(children, child)
	}
	if err := rows.Err(); err != nil {
		return err
	}
	if len(children) == 0 {
		return nil
	}
	operation, err := uuid.NewV7()
	if err != nil {
		return err
	}
	for _, child := range children {
		path, err := w.path(child.Task, false, true)
		if err != nil {
			return err
		}
		revision, err := uuid.NewV7()
		if err != nil {
			return err
		}
		t := child.Task
		s := sync.Schedule{Start: t.StartMinute, End: t.EndMinute, Remind: t.RemindOffsetMinutes}
		e := sync.PlanEvent{ID: revision.String(), TaskID: t.ID, PreviousID: t.PlanRevisionID,
			OperationID: operation.String(), Action: "reparent", OccurredAt: at, LocalDay: time.UnixMilli(at).UTC().Format(time.DateOnly),
			Title: t.Title, ParentPath: path, AfterParentPath: &[]string{}, FromPeriod: t.PeriodKey, ToPeriod: t.PeriodKey,
			BeforeSchedule: s, AfterSchedule: s, BeforeStatus: t.Status, AfterStatus: t.Status, BeforeArchivedAt: t.ArchivedAt, AfterArchivedAt: t.ArchivedAt}
		t.ParentID, t.GoalID, t.PlanRevisionID = nil, nil, &e.ID
		t.UpdatedAt = max(at, t.UpdatedAt)
		if _, err = w.writeRevision(sync.TaskMutation{Task: t, BaseVersion: child.ServerVersion, Event: &e}); err != nil {
			return err
		}
	}
	return nil
}
