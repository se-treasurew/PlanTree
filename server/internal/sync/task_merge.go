package sync

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"maps"
	"math"
	"slices"
	"strings"
)

const (
	FieldTitle    = "title"
	FieldNote     = "note"
	FieldParent   = "parent_id"
	FieldPeriod   = "period"
	FieldSchedule = "schedule"
	FieldStatus   = "status"
	FieldSort     = "sort_order"
	FieldDeleted  = "deleted_at"
	FieldColor    = "color_key"
)

var taskGroups = []string{
	FieldTitle, FieldNote, FieldParent, FieldPeriod,
	FieldSchedule, FieldStatus, FieldSort, FieldDeleted, FieldColor,
}

func MergeTask(existing *TaskState, mutation TaskMutation, deviceID string) (TaskResult, bool, error) {
	incoming := mutation.Task
	incoming.Title = strings.TrimSpace(incoming.Title)
	if err := ValidateTask(incoming); err != nil {
		return TaskResult{}, false, err
	}
	if deviceID == "" || mutation.BaseVersion < 0 {
		return TaskResult{}, false, invalid("invalid task device or base version")
	}
	groups, err := selectedGroups(mutation.Fields, taskGroups, mutation.BaseVersion == 0)
	if err != nil {
		return TaskResult{}, false, err
	}
	if existing == nil {
		legacyCreation := len(groups) == len(taskGroups)-1 && !slices.Contains(groups, FieldColor)
		if mutation.BaseVersion != 0 || (len(groups) != len(taskGroups) && !legacyCreation) {
			return TaskResult{}, false, invalid("task creation requires base version zero and a complete snapshot")
		}
		result := TaskState{
			Task: incoming, ServerVersion: 1, LastModifiedBy: deviceID,
			Clocks: newClocks(taskGroups, Clock{1, incoming.UpdatedAt, deviceID}),
		}
		return TaskResult{TaskState: result, Resolution: "accepted"}, true, nil
	}
	if mutation.BaseVersion > existing.ServerVersion {
		return TaskResult{}, false, invalid("task base version is ahead of the server")
	}
	if existing.ID != incoming.ID || existing.Granularity != incoming.Granularity ||
		existing.OriginalPeriodKey != incoming.OriginalPeriodKey || existing.CreatedAt != incoming.CreatedAt {
		return TaskResult{}, false, invalid("cannot change task identity, granularity, created_at, or original_period_key")
	}
	if existing.ServerVersion == math.MaxInt64 {
		return TaskResult{}, false, invalid("task version limit reached")
	}

	result := TaskResult{TaskState: *existing, Resolution: "accepted"}
	if mutation.BaseVersion < existing.ServerVersion {
		result.Resolution = "merged"
	}
	result.Clocks = maps.Clone(existing.Clocks)
	if result.Clocks == nil {
		result.Clocks = make(map[string]Clock)
	}
	nextClock := Clock{existing.ServerVersion + 1, incoming.UpdatedAt, deviceID}
	changed := false
	for _, group := range groups {
		if group == FieldColor && len(mutation.Fields) == 0 && incoming.ColorKey == nil {
			// A legacy base-version-zero retry never carried a color edit.
			continue
		}
		if group == FieldSort && incoming.PeriodKey != result.PeriodKey {
			// The sender reordered the task among a different set of neighbors.
			continue
		}
		if sameTaskGroup(result.Task, incoming, group) ||
			(group == FieldPeriod && existing.PeriodKey == incoming.PeriodKey && existing.DeferCount > incoming.DeferCount) {
			continue
		}
		previous := storedClock(existing.Clocks, group, existing.ServerVersion, existing.UpdatedAt, existing.LastModifiedBy)
		if _, recorded := existing.Clocks[group]; group == FieldColor && !recorded {
			// Existing tasks from the previous schema have never edited this field.
			previous = Clock{}
		}
		concurrent := previous.Version > mutation.BaseVersion
		if group == FieldPeriod && !concurrent && existing.DeletedAt == nil &&
			incoming.DeferCount > existing.DeferCount && incoming.PeriodKey <= existing.PeriodKey {
			// Validated keys are fixed-width and sort chronologically within
			// their granularity. Ordinary period edits keep the counter.
			return TaskResult{}, false, invalid("defer target must be later than the current period")
		}
		wins := !concurrent || later(nextClock, previous)
		switch {
		case existing.DeletedAt != nil:
			// A tombstone is final, regardless of when a stale edit was made.
			wins = false
		case group == FieldDeleted:
			wins = incoming.DeletedAt != nil
		}
		if (concurrent || existing.DeletedAt != nil) && group != FieldDeleted {
			result.Resolution = "conflict_lww"
			if group == FieldTitle || group == FieldNote {
				result.Conflicts = append(result.Conflicts, textConflict(
					existing.Task, incoming, group, previous, nextClock, wins,
				))
			}
		}
		if wins {
			moved := group == FieldPeriod && result.PeriodKey != incoming.PeriodKey
			applyTaskGroup(&result.Task, incoming, group)
			result.Clocks[group] = nextClock
			if moved {
				result.SortOrder = incoming.SortOrder
				result.Clocks[FieldSort] = nextClock
			}
			changed = true
		} else if group == FieldPeriod && existing.DeletedAt == nil && incoming.DeferCount > result.DeferCount {
			// The winning period remains atomic with the maximum recorded count.
			result.DeferCount = incoming.DeferCount
			previous.Version = nextClock.Version
			result.Clocks[group] = previous
			changed = true
		}
	}
	if changed {
		result.ServerVersion = nextClock.Version
		result.LastModifiedBy = deviceID
		result.UpdatedAt = max(existing.UpdatedAt, incoming.UpdatedAt)
	}
	if err := ValidateTask(result.Task); err != nil {
		return TaskResult{}, false, err
	}
	return result, changed || len(result.Conflicts) > 0, nil
}

// DetachTask marks a server-generated detach after a parent deletion.
// The store persists this task in the same commit as the parent tombstone.
func DetachTask(existing TaskState, deviceID string, updatedAt int64) TaskState {
	if existing.ParentID == nil || existing.DeletedAt != nil {
		return existing
	}
	existing.ParentID = nil
	existing.UpdatedAt = max(existing.UpdatedAt, updatedAt)
	existing.ServerVersion++
	existing.LastModifiedBy = deviceID
	existing.Clocks = maps.Clone(existing.Clocks)
	if existing.Clocks == nil {
		existing.Clocks = make(map[string]Clock)
	}
	existing.Clocks[FieldParent] = Clock{existing.ServerVersion, existing.UpdatedAt, deviceID}
	return existing
}

func sameTaskGroup(left, right Task, group string) bool {
	switch group {
	case FieldTitle:
		return left.Title == right.Title
	case FieldNote:
		return sameValue(left.Note, right.Note)
	case FieldParent:
		return sameValue(left.ParentID, right.ParentID)
	case FieldPeriod:
		return left.PeriodKey == right.PeriodKey && left.DeferCount == right.DeferCount
	case FieldSchedule:
		return sameValue(left.StartMinute, right.StartMinute) &&
			sameValue(left.EndMinute, right.EndMinute) &&
			sameValue(left.RemindOffsetMinutes, right.RemindOffsetMinutes)
	case FieldStatus:
		return left.Status == right.Status && sameValue(left.CompletedAt, right.CompletedAt)
	case FieldSort:
		return left.SortOrder == right.SortOrder
	case FieldDeleted:
		return sameValue(left.DeletedAt, right.DeletedAt)
	case FieldColor:
		return sameValue(left.ColorKey, right.ColorKey)
	}
	panic("validated task field is not implemented")
}

func applyTaskGroup(task *Task, incoming Task, group string) {
	switch group {
	case FieldTitle:
		task.Title = incoming.Title
	case FieldNote:
		task.Note = incoming.Note
	case FieldParent:
		task.ParentID = incoming.ParentID
	case FieldPeriod:
		task.PeriodKey = incoming.PeriodKey
		task.DeferCount = max(task.DeferCount, incoming.DeferCount)
	case FieldSchedule:
		task.StartMinute = incoming.StartMinute
		task.EndMinute = incoming.EndMinute
		task.RemindOffsetMinutes = incoming.RemindOffsetMinutes
	case FieldStatus:
		task.Status = incoming.Status
		task.CompletedAt = incoming.CompletedAt
	case FieldSort:
		task.SortOrder = incoming.SortOrder
	case FieldDeleted:
		task.DeletedAt = incoming.DeletedAt
	case FieldColor:
		task.ColorKey = incoming.ColorKey
	}
}

func sameValue[T comparable](left, right *T) bool {
	return left == right || (left != nil && right != nil && *left == *right)
}

func textConflict(existing, incoming Task, group string, previous, next Clock, incomingWins bool) Conflict {
	conflict := Conflict{
		TaskID: existing.ID, Field: group, CreatedAt: max(previous.UpdatedAt, next.UpdatedAt),
		WinningDeviceID: previous.DeviceID, LosingDeviceID: next.DeviceID,
		WinningValue: existing.Note, LosingValue: incoming.Note,
	}
	if group == FieldTitle {
		conflict.WinningValue = &existing.Title
		conflict.LosingValue = &incoming.Title
	}
	winnerTime, loserTime := previous.UpdatedAt, next.UpdatedAt
	if incomingWins {
		conflict.WinningDeviceID, conflict.LosingDeviceID = conflict.LosingDeviceID, conflict.WinningDeviceID
		conflict.WinningValue, conflict.LosingValue = conflict.LosingValue, conflict.WinningValue
		winnerTime, loserTime = loserTime, winnerTime
	}
	key, _ := json.Marshal([]any{conflict, winnerTime, loserTime})
	sum := sha256.Sum256(key)
	conflict.ID = hex.EncodeToString(sum[:])
	return conflict
}
