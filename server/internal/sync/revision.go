package sync

import (
	"math"
	"reflect"
	"strings"
)

// V2 of the wire protocol accepts the entire, already rebased task. The
// account cursor, task version and event predecessor are checked separately.
// This rules out LWW on time fields and prevents invented history on upgrade.
func ApplyRevision(previous *TaskState, m TaskMutation, prior *PlanEvent, device string, seq int64) (TaskState, error) {
	t, e := m.Task, m.Event
	if err := ValidateTask(t); err != nil {
		return TaskState{}, err
	}
	if strings.TrimSpace(t.Title) != t.Title {
		return TaskState{}, invalid("untrimmed title")
	}
	version := int64(1)
	old := t
	if previous != nil {
		old = previous.Task
		if previous.ServerVersion != m.BaseVersion || previous.ServerVersion == math.MaxInt64 || previous.DeletedAt != nil {
			return TaskState{}, ErrRevision
		}
		if old.ID != t.ID || old.CreatedAt != t.CreatedAt || old.Granularity != t.Granularity || old.OriginalPeriodKey != t.OriginalPeriodKey {
			return TaskState{}, invalid("task identity changed")
		}
		version = previous.ServerVersion + 1
	} else if m.BaseVersion != 0 {
		return TaskState{}, ErrRevision
	}
	if e == nil {
		// Reordering never creates a history entry.
		old.SortOrder, old.UpdatedAt = t.SortOrder, t.UpdatedAt
		if previous == nil || !reflect.DeepEqual(old, t) {
			return TaskState{}, invalid("task change requires an event")
		}
	} else {
		if previous != nil && !sameValue(old.PlanRevisionID, e.PreviousID) {
			return TaskState{}, ErrRevision
		}
		if previous == nil && e.PreviousID != nil {
			return TaskState{}, ErrRevision
		}
		if !validID(e.ID) || !validID(e.OperationID) || e.TaskID != t.ID || t.PlanRevisionID == nil || *t.PlanRevisionID != e.ID ||
			!validPeriod(1, e.LocalDay) || e.Title != old.Title || e.FromPeriod != old.PeriodKey || e.ToPeriod != t.PeriodKey ||
			e.BeforeStatus != old.Status || e.AfterStatus != t.Status || !e.BeforeSchedule.matches(old) || !e.AfterSchedule.matches(t) ||
			!sameValue(e.BeforeArchivedAt, old.ArchivedAt) || !sameValue(e.AfterArchivedAt, t.ArchivedAt) ||
			!validPath(e.ParentPath) || (e.AfterParentPath != nil && !validPath(*e.AfterParentPath)) {
			return TaskState{}, invalid("event does not describe the task transition")
		}
		title := e.Title
		if e.AfterTitle != nil {
			title = *e.AfterTitle
		}
		if title != t.Title || !e.actionMatches(old, t, previous == nil, prior) {
			return TaskState{}, invalid("invalid plan action")
		}
	}
	return TaskState{Task: t, ServerVersion: version, ServerSeq: seq, LastModifiedBy: device,
		Clocks: newClocks(taskGroups, Clock{version, t.UpdatedAt, device})}, nil
}

func validPath(path []string) bool {
	if path == nil || len(path) > 4 {
		return false
	}
	for _, name := range path {
		if strings.TrimSpace(name) == "" {
			return false
		}
	}
	return true
}

func (e PlanEvent) actionMatches(old, t Task, creating bool, prior *PlanEvent) bool {
	if creating {
		return (e.Action == "create" || e.Action == "copy") && t.DeletedAt == nil && t.ArchivedAt == nil &&
			t.Status == 0 && t.DeferCount == 0 && t.PeriodKey == t.OriginalPeriodKey
	}
	moved := old.PeriodKey != t.PeriodKey
	status := old.Status != t.Status
	archive := !sameValue(old.ArchivedAt, t.ArchivedAt)
	schedule := !e.BeforeSchedule.matches(t)
	count := old.DeferCount
	if e.Action == "defer" {
		count++
	}
	if e.Action == "undo" && prior != nil && prior.Action == "defer" {
		count--
	}
	if t.DeferCount != count || (t.DeletedAt != nil) != (e.Action == "delete") {
		return false
	}
	switch e.Action {
	case "defer":
		return !status && !archive && old.Status == 0 && old.PeriodKey < t.PeriodKey
	case "reschedule":
		return moved && !status && !archive
	case "schedule":
		return !moved && !status && !archive && schedule
	case "catch_up", "complete":
		return !moved && status && !archive && t.Status == 1
	case "cancel":
		return !moved && status && !archive && t.Status == 2
	case "reopen":
		return !moved && status && !archive && t.Status == 0
	case "archive", "unarchive":
		return !moved && !status && archive && (e.Action == "archive") == (t.ArchivedAt != nil)
	case "reparent", "delete", "edit":
		return !moved && !status && !archive && !schedule
	case "undo":
		return prior != nil && prior.ID == *e.PreviousID && prior.TaskID == t.ID && prior.Action != "undo" &&
			prior.FromPeriod == t.PeriodKey && prior.BeforeStatus == t.Status && prior.BeforeSchedule.matches(t) && sameValue(prior.BeforeArchivedAt, t.ArchivedAt)
	}
	return false
}
