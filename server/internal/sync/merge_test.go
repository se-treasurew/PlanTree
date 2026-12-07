package sync

import (
	"errors"
	"math"
	"testing"
)

func TestValidateTaskPeriodScheduleAndStatus(t *testing.T) {
	for _, tc := range []struct {
		name string
		edit func(*Task)
	}{
		{"year zero", func(task *Task) { task.PeriodKey = "0000-01-01" }},
		{"nonexistent day", func(task *Task) { task.PeriodKey = "2026-02-29" }},
		{"ambiguous width", func(task *Task) { task.PeriodKey = "2026-2-03" }},
		{"invalid ISO week", func(task *Task) {
			task.Granularity, task.PeriodKey, task.OriginalPeriodKey = 2, "2025-W53", "2025-W01"
		}},
		{"invalid original period", func(task *Task) { task.OriginalPeriodKey = "2026-99-02" }},
		{"incomplete schedule", func(task *Task) { task.StartMinute = ptr(60) }},
		{"nonpositive schedule", func(task *Task) { task.StartMinute, task.EndMinute = ptr(60), ptr(60) }},
		{"too late", func(task *Task) { task.StartMinute, task.EndMinute = ptr(1439), ptr(1441) }},
		{"reminder without schedule", func(task *Task) { task.RemindOffsetMinutes = ptr(10) }},
		{"negative reminder offset", func(task *Task) {
			task.StartMinute, task.EndMinute, task.RemindOffsetMinutes = ptr(60), ptr(90), ptr(-5)
		}},
		{"scheduled week", func(task *Task) {
			task.Granularity, task.PeriodKey, task.OriginalPeriodKey = 2, "2026-W53", "2026-W53"
			task.StartMinute, task.EndMinute = ptr(60), ptr(90)
		}},
		{"done without timestamp", func(task *Task) { task.Status = 1 }},
		{"todo with timestamp", func(task *Task) { task.CompletedAt = ptr[int64](1000) }},
		{"negative defer counter", func(task *Task) { task.DeferCount = -1 }},
		{"parent is self", func(task *Task) { task.ParentID = &task.ID }},
		{"empty title", func(task *Task) { task.Title = "　 " }},
		{"unknown color", func(task *Task) { task.ColorKey = ptr("cyan") }},
		{"nonfinite weight", func(task *Task) { task.SortOrder = math.Inf(1) }},
	} {
		t.Run(tc.name, func(t *testing.T) {
			task := sampleTask()
			tc.edit(&task)
			if err := ValidateTask(task); !errors.Is(err, ErrInvalid) {
				t.Fatalf("invalid task should fail: %v", err)
			}
		})
	}
	for _, task := range []Task{
		sampleTask(),
		{ID: "2020-last", Title: "ISO crossover", Granularity: 2, PeriodKey: "2020-W53", OriginalPeriodKey: "2019-W01"},
		{ID: "day", Title: "midnight", Granularity: 1, PeriodKey: "2024-02-29", OriginalPeriodKey: "2024-02-29",
			StartMinute: ptr(1439), EndMinute: ptr(1440), RemindOffsetMinutes: ptr(0)},
		{ID: "month", Title: "month", Granularity: 3, PeriodKey: "2026-01", OriginalPeriodKey: "2025-12"},
		{ID: "year", Title: "year", Granularity: 4, PeriodKey: "2026", OriginalPeriodKey: "2025"},
	} {
		if err := ValidateTask(task); err != nil {
			t.Errorf("valid task %q rejected: %v", task.ID, err)
		}
	}
}

func TestMergeTaskDisjointGroupsKeepBothEditsAndOldRequestDoesNotTouchOthers(t *testing.T) {
	base := created(t, sampleTask())
	laterTitle := base.Task
	laterTitle.Title, laterTitle.UpdatedAt = "New title", 300
	titleResult := apply(t, &base, laterTitle, 1, "device-b", FieldTitle)
	earlierNote := base.Task
	earlierNote.Note, earlierNote.UpdatedAt = ptr("new note"), 200
	combined := apply(t, &titleResult.TaskState, earlierNote, 1, "device-a", FieldNote)
	if combined.Title != "New title" || !sameValue(combined.Note, ptr("new note")) ||
		len(combined.Conflicts) != 0 || combined.ServerVersion != 3 ||
		combined.Clocks[FieldTitle].Version != 2 || combined.Clocks[FieldNote].Version != 3 {
		t.Fatalf("did not merge independent edits: %+v", combined)
	}
}

func TestMergeTaskColorSupportsLegacyFieldsAndExplicitClear(t *testing.T) {
	legacyGroups := []string{FieldTitle, FieldNote, FieldParent, FieldPeriod,
		FieldSchedule, FieldStatus, FieldSort, FieldDeleted}
	base := apply(t, nil, sampleTask(), 0, "device-a", legacyGroups...).TaskState
	// A migrated task does not have a color clock yet.
	delete(base.Clocks, FieldColor)
	legacyEdit := base.Task
	legacyEdit.Title, legacyEdit.UpdatedAt = "Legacy title", 400
	renamed := apply(t, &base, legacyEdit, 1, "device-a", FieldTitle)

	colored := base.Task
	colored.ColorKey, colored.UpdatedAt = ptr("purple"), 200
	result := apply(t, &renamed.TaskState, colored, 1, "device-b", FieldColor)
	if result.Title != legacyEdit.Title || !sameValue(result.ColorKey, colored.ColorKey) || result.Resolution != "merged" {
		t.Fatalf("first color and concurrent legacy title did not merge: %+v", result)
	}

	legacyRetry := sampleTask()
	replayed, _, err := MergeTask(&result.TaskState, TaskMutation{Task: legacyRetry}, "device-a")
	if err != nil || !sameValue(replayed.ColorKey, colored.ColorKey) {
		t.Fatalf("implicit fields from a legacy creation cleared the color: %+v, %v", replayed, err)
	}
	cleared := result.Task
	cleared.ColorKey, cleared.UpdatedAt = nil, 500
	final := apply(t, &result.TaskState, cleared, result.ServerVersion, "device-b", FieldColor)
	if final.ColorKey != nil || final.Title != legacyEdit.Title || final.Clocks[FieldColor].Version != final.ServerVersion {
		t.Fatalf("explicit color clear was not applied: %+v", final)
	}
}

func TestMergeConcurrentTextRetainsLosingNoteForBothArrivalOrders(t *testing.T) {
	var conflictID string
	for _, first := range []string{"device-a", "device-b"} {
		t.Run(first, func(t *testing.T) {
			base := created(t, sampleTask())
			a, b := base.Task, base.Task
			a.Note, a.UpdatedAt = ptr("losing note"), 200
			b.Note, b.UpdatedAt = ptr("winning note"), 200
			firstEdit, secondEdit := a, b
			second := "device-b"
			if first == second {
				firstEdit, secondEdit = b, a
				second = "device-a"
			}
			newer := apply(t, &base, firstEdit, 1, first, FieldNote)
			result := apply(t, &newer.TaskState, secondEdit, 1, second, FieldNote)
			if result.Note == nil || *result.Note != "winning note" || result.Resolution != "conflict_lww" ||
				len(result.Conflicts) != 1 || !sameValue(result.Conflicts[0].LosingValue, a.Note) ||
				result.Conflicts[0].WinningDeviceID != "device-b" || result.Conflicts[0].ID == "" {
				t.Fatalf("wrong concurrent winner or conflict copy: %+v", result)
			}
			if conflictID != "" && conflictID != result.Conflicts[0].ID {
				t.Fatal("arrival order changed the conflict ID")
			}
			conflictID = result.Conflicts[0].ID
		})
	}
}

func TestTombstoneWinsAndDetachIsVersioned(t *testing.T) {
	task := sampleTask()
	task.ParentID = ptr("parent")
	attached := created(t, task)
	detached := DetachTask(attached, "device-b", 200)
	if detached.ParentID != nil || detached.ServerVersion != 2 || detached.UpdatedAt != 200 ||
		detached.Clocks[FieldParent].Version != 2 || attached.Clocks[FieldParent].Version != 1 {
		t.Fatalf("incorrect server detach: %+v", detached)
	}

	deletion := detached.Task
	deletion.DeletedAt, deletion.UpdatedAt = ptr[int64](250), 250
	tombstone := apply(t, &detached, deletion, 1, "device-b", FieldDeleted)
	stale := attached.Task
	stale.Title, stale.UpdatedAt = "unsent title", 1000
	result, changed, err := MergeTask(&tombstone.TaskState, TaskMutation{
		Task: stale, BaseVersion: 1, Fields: []string{FieldTitle, FieldParent, FieldDeleted},
	}, "device-a")
	if err != nil || !changed || result.ServerVersion != tombstone.ServerVersion || result.DeletedAt == nil ||
		result.ParentID != nil || result.Title != task.Title || len(result.Conflicts) != 1 ||
		!sameValue(result.Conflicts[0].LosingValue, &stale.Title) {
		t.Fatalf("stale edit resurrected the row: %+v, changed=%t, error=%v", result, changed, err)
	}
}

func TestMergeScheduleStatusAndDeferGroups(t *testing.T) {
	base := created(t, sampleTask())
	scheduled := base.Task
	scheduled.StartMinute, scheduled.EndMinute = ptr(60), ptr(100)
	scheduled.RemindOffsetMinutes, scheduled.UpdatedAt = ptr(10), 400
	stageOne := apply(t, &base, scheduled, 1, "device-a", FieldSchedule)
	completed := base.Task
	completed.CompletedAt, completed.UpdatedAt, completed.Status = ptr[int64](200), 200, 1
	stageTwo := apply(t, &stageOne.TaskState, completed, 1, "device-b", FieldStatus)
	if stageTwo.StartMinute == nil || stageTwo.EndMinute == nil || stageTwo.RemindOffsetMinutes == nil ||
		stageTwo.CompletedAt == nil || stageTwo.Status != 1 {
		t.Fatalf("atomic groups were lost: %+v", stageTwo)
	}

	firstDefer := stageTwo.Task
	firstDefer.PeriodKey, firstDefer.DeferCount, firstDefer.UpdatedAt = "2026-12-05", 3, 500
	stageThree := apply(t, &stageTwo.TaskState, firstDefer, 3, "device-a", FieldPeriod)
	secondDefer := stageTwo.Task
	secondDefer.PeriodKey, secondDefer.DeferCount, secondDefer.UpdatedAt = "2026-12-08", 1, 600
	stageFour := apply(t, &stageThree.TaskState, secondDefer, 3, "device-b", FieldPeriod)
	if stageFour.PeriodKey != secondDefer.PeriodKey || stageFour.OriginalPeriodKey != base.OriginalPeriodKey ||
		stageFour.DeferCount != firstDefer.DeferCount {
		t.Fatalf("unexpected defer winner or counter: %+v", stageFour)
	}
}

func TestRejectUnknownAndImmutableTaskChanges(t *testing.T) {
	base := created(t, sampleTask())
	for _, mutation := range []TaskMutation{
		{Task: base.Task, BaseVersion: 1, Fields: []string{"unexpected"}},
		{Task: base.Task, BaseVersion: 1, Fields: []string{FieldTitle, FieldTitle}},
		{Task: base.Task, BaseVersion: 1},
		{Task: base.Task, BaseVersion: 2, Fields: []string{FieldTitle}},
		{Task: base.Task, BaseVersion: -1, Fields: []string{FieldTitle}},
	} {
		if _, _, err := MergeTask(&base, mutation, "device-a"); !errors.Is(err, ErrInvalid) {
			t.Fatalf("invalid mutation accepted: %+v, %v", mutation, err)
		}
	}
	modified := base.Task
	modified.OriginalPeriodKey = "2026-11-30"
	if _, _, err := MergeTask(&base, TaskMutation{
		Task: modified, BaseVersion: 1, Fields: []string{FieldPeriod},
	}, "device-a"); !errors.Is(err, ErrInvalid) {
		t.Fatalf("assigned a new original period: %v", err)
	}
}

func TestDeferRequiresLaterPeriodButRegularMoveCanGoBackward(t *testing.T) {
	base := created(t, sampleTask())
	moved := base.Task
	moved.PeriodKey, moved.UpdatedAt = "2026-12-01", 200
	if _, _, err := MergeTask(&base, TaskMutation{
		Task: moved, BaseVersion: 1, Fields: []string{FieldPeriod},
	}, "device-a"); err != nil {
		t.Fatalf("regular move was rejected: %v", err)
	}
	moved.DeferCount++
	if _, _, err := MergeTask(&base, TaskMutation{
		Task: moved, BaseVersion: 1, Fields: []string{FieldPeriod},
	}, "device-a"); !errors.Is(err, ErrInvalid) {
		t.Fatalf("backward defer accepted: %v", err)
	}
}

func TestSortFromOldPeriodCannotReplaceDestinationSort(t *testing.T) {
	base := created(t, sampleTask())
	moved := base.Task
	moved.PeriodKey, moved.DeferCount, moved.SortOrder, moved.UpdatedAt = "2026-12-03", 1, 20, 200
	reordered := base.Task
	reordered.SortOrder, reordered.UpdatedAt = 900, 300
	move := TaskMutation{Task: moved, BaseVersion: 1, Fields: []string{FieldPeriod, FieldSort}}
	reorder := TaskMutation{Task: reordered, BaseVersion: 1, Fields: []string{FieldSort}}
	for _, order := range [][]TaskMutation{{move, reorder}, {reorder, move}} {
		state := base
		for _, edit := range order {
			outcome, _, err := MergeTask(&state, edit, "device-a")
			if err != nil {
				t.Fatal(err)
			}
			state = outcome.TaskState
		}
		if state.PeriodKey != moved.PeriodKey || state.SortOrder != moved.SortOrder {
			t.Fatalf("reorder in old period affected destination: %+v", state)
		}
	}
}

func TestMergePreferencesGroupsMaintainAnEnabledView(t *testing.T) {
	initial := Preferences{DayViewEnabled: true, DayTimelineEnabled: true, TimelineDragLockThresholdPercent: 40}
	first, changed, err := MergePreferences(nil, PreferenceMutation{
		Prefs: initial, UpdatedAt: 100,
	}, "device-a")
	if err != nil || !changed {
		t.Fatalf("could not create preferences: %v", err)
	}
	views := initial
	views.DayViewEnabled, views.WeekViewEnabled = false, true
	second, changed, err := MergePreferences(&first, PreferenceMutation{
		Prefs: views, Fields: []string{PrefViews}, BaseVersion: 1, UpdatedAt: 300,
	}, "device-a")
	if err != nil || !changed {
		t.Fatalf("could not switch views: %v", err)
	}
	timeline := initial
	timeline.DayTimelineEnabled = false
	third, changed, err := MergePreferences(&second, PreferenceMutation{
		Prefs: timeline, Fields: []string{PrefTimeline}, BaseVersion: 1, UpdatedAt: 200,
	}, "device-b")
	if err != nil || !changed || third.Prefs.DayViewEnabled || !third.Prefs.WeekViewEnabled || third.Prefs.DayTimelineEnabled {
		t.Fatalf("did not merge disjoint preferences: %+v, %v", third.Prefs, err)
	}
	invalidPrefs := Preferences{DayTimelineEnabled: true}
	if _, _, err := MergePreferences(&third, PreferenceMutation{Prefs: invalidPrefs}, "device-b"); !errors.Is(err, ErrInvalid) {
		t.Fatalf("zero enabled views accepted: %v", err)
	}
}

func ptr[T any](value T) *T { return &value }

func sampleTask() Task {
	return Task{
		ID: "task", Title: "Base title", Note: ptr("original note"), Granularity: 1, CreatedAt: 100,
		UpdatedAt: 100, PeriodKey: "2026-12-02", OriginalPeriodKey: "2026-12-02",
	}
}

func created(t *testing.T, task Task) TaskState {
	t.Helper()
	return apply(t, nil, task, 0, "device-a").TaskState
}

func apply(t *testing.T, before *TaskState, task Task, version int64, device string, groups ...string) TaskResult {
	t.Helper()
	result, changed, err := MergeTask(before, TaskMutation{Task: task, BaseVersion: version, Fields: groups}, device)
	if err != nil || !changed {
		t.Fatalf("unexpected merge outcome changed=%t error=%v result=%+v", changed, err, result)
	}
	return result
}
