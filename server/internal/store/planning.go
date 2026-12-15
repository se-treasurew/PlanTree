package store

import (
	"cmp"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"slices"

	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

type planWriter struct {
	ctx          context.Context
	tx           *sql.Tx
	user, device string
	commit       sync.Commit
}

func applyPlanningBatch(ctx context.Context, tx *sql.Tx, user, device string, r sync.PushRequest, latest int64) (sync.PushResponse, error) {
	w := planWriter{ctx, tx, user, device, sync.Commit{Seq: latest + 1, Tasks: []sync.TaskState{}}}
	out := sync.PushResponse{Protocol: PlanningProtocol, Tasks: []sync.TaskResult{}, LatestSeq: latest}
	seen := map[string]bool{}
	for _, m := range r.Goals {
		if seen[m.ID] {
			return out, sync.ErrInvalid
		}
		seen[m.ID] = true
		if err := w.writeGoal(m); err != nil {
			return out, err
		}
	}
	out.Goals = w.commit.Goals
	mutations := slices.Clone(r.Tasks)
	slices.SortFunc(mutations, func(a, b sync.TaskMutation) int { return cmp.Compare(b.Granularity, a.Granularity) })
	for _, m := range mutations {
		t, err := w.writeRevision(m)
		if err != nil {
			return out, err
		}
		out.Tasks = append(out.Tasks, sync.TaskResult{TaskState: t, Resolution: "accepted"})
	}
	if err := w.detachMissing(); err != nil {
		return out, err
	}
	if r.Preferences != nil {
		prefs, changed, err := applyPreferences(ctx, tx, user, device, *r.Preferences, w.commit.Seq)
		if err != nil {
			return out, err
		}
		out.Preferences = &prefs
		if changed {
			w.commit.Preferences = &prefs
		}
	}
	if len(w.commit.Goals) > 0 || len(w.commit.Tasks) > 0 || w.commit.Preferences != nil {
		if err := writeCommit(ctx, tx, user, w.commit); err != nil {
			return out, err
		}
		out.LatestSeq = w.commit.Seq
	}
	return out, nil
}

func (w *planWriter) goal(id string) (*sync.GoalState, error) {
	var data []byte
	err := w.tx.QueryRowContext(w.ctx, `SELECT goal_json FROM long_term_goals WHERE user_id=? AND id=?`, w.user, id).Scan(&data)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	var state sync.GoalState
	if err := json.Unmarshal(data, &state); err != nil {
		return nil, err
	}
	return &state, nil
}

func (w *planWriter) writeGoal(m sync.GoalMutation) error {
	current, err := w.goal(m.ID)
	if err != nil {
		return err
	}
	if err = m.Validate(current); err != nil {
		return err
	}
	next := sync.GoalState{Goal: m.Goal, ServerVersion: m.BaseVersion + 1, ServerSeq: w.commit.Seq, LastModifiedBy: w.device}
	data, err := json.Marshal(next)
	if err != nil {
		return err
	}
	if _, err = w.tx.ExecContext(w.ctx, `INSERT INTO long_term_goals(user_id,id,goal_json) VALUES(?,?,?)
        ON CONFLICT(user_id,id) DO UPDATE SET goal_json=excluded.goal_json`, w.user, m.ID, string(data)); err != nil {
		return err
	}
	w.commit.Goals = append(w.commit.Goals, next)
	return nil
}

func (w *planWriter) writeRevision(m sync.TaskMutation) (sync.TaskState, error) {
	prev, err := getTask(w.ctx, w.tx, w.user, m.ID)
	if err != nil {
		return sync.TaskState{}, err
	}
	var prior *sync.PlanEvent
	if m.Event != nil && m.Event.Action == "undo" && m.Event.PreviousID != nil {
		var data []byte
		err = w.tx.QueryRowContext(w.ctx, `SELECT event_json FROM plan_events WHERE user_id=? AND id=? AND task_id=?`, w.user, *m.Event.PreviousID, m.ID).Scan(&data)
		if errors.Is(err, sql.ErrNoRows) {
			return sync.TaskState{}, sync.ErrRevision
		}
		if err != nil {
			return sync.TaskState{}, err
		}
		if err = json.Unmarshal(data, &prior); err != nil {
			return sync.TaskState{}, err
		}
	}
	next, err := sync.ApplyRevision(prev, m, prior, w.device, w.commit.Seq)
	if err != nil {
		return next, err
	}
	moving := prev == nil || !sameLink(next.ParentID, prev.ParentID) || !sameLink(next.GoalID, prev.GoalID)
	if _, err = w.path(next.Task, moving, next.DeletedAt != nil); err != nil {
		return next, err
	}
	if err = writeTask(w.ctx, w.tx, w.user, next); err != nil {
		return next, err
	}
	if e := m.Event; e != nil {
		data, err := json.Marshal(e)
		if err != nil {
			return next, err
		}
		result, err := w.tx.ExecContext(w.ctx, `INSERT INTO plan_events(user_id,id,task_id,previous_id,operation_id,event_json)
            VALUES(?,?,?,?,?,?) ON CONFLICT DO NOTHING`, w.user, e.ID, e.TaskID, e.PreviousID, e.OperationID, string(data))
		if err != nil {
			return next, err
		}
		n, err := result.RowsAffected()
		if err != nil {
			return next, err
		}
		if n != 1 {
			return next, sync.ErrRevision
		}
		w.commit.Events = append(w.commit.Events, *e)
	}
	w.commit.Tasks = append(w.commit.Tasks, next)
	return next, nil
}

func sameLink(a, b *string) bool { return a == b || (a != nil && b != nil && *a == *b) }

func (w *planWriter) path(t sync.Task, moving, historical bool) ([]string, error) {
	path := []string{}
	for t.ParentID != nil {
		p, err := getTask(w.ctx, w.tx, w.user, *t.ParentID)
		if err != nil {
			return nil, err
		}
		if p == nil || p.Granularity <= t.Granularity {
			return nil, sync.ErrInvalid
		}
		if !historical && (p.DeletedAt != nil || (moving && p.ArchivedAt != nil)) {
			return nil, sync.ErrRevision
		}
		t = p.Task
		path = append(path, p.Title)
	}
	if t.GoalID != nil {
		g, err := w.goal(*t.GoalID)
		if err != nil {
			return nil, err
		}
		if g == nil {
			return nil, sync.ErrInvalid
		}
		if !historical && (g.DeletedAt != nil || (moving && g.ArchivedAt != nil)) {
			return nil, sync.ErrRevision
		}
		path = append(path, g.Title)
	}
	slices.Reverse(path)
	return path, nil
}
