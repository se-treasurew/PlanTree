package store

import (
	"bytes"
	"encoding/json"
	"errors"
	"path/filepath"
	gosync "sync"
	"testing"

	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

func upgrade(t *testing.T, s *Store, user string, seq int64) ProtocolStatus {
	t.Helper()
	value, err := s.Upgrade(t.Context(), user, UpgradeRequest{Epoch: epoch(t, s), ExpectedSeq: &seq, BackupConfirmed: true, DevicesSynced: true})
	if err != nil {
		t.Fatal(err)
	}
	return value
}

func planningTask(t *testing.T, old sync.Task, version int64, action string, change func(*sync.Task)) sync.TaskMutation {
	t.Helper()
	next := old
	if change != nil {
		change(&next)
	}
	e := sync.PlanEvent{ID: id(t), TaskID: old.ID, OperationID: id(t), Action: action, PreviousID: old.PlanRevisionID,
		OccurredAt: old.UpdatedAt, LocalDay: "2026-12-03", Title: old.Title, ParentPath: []string{}, FromPeriod: old.PeriodKey,
		ToPeriod: next.PeriodKey, BeforeStatus: old.Status, AfterStatus: next.Status, BeforeArchivedAt: old.ArchivedAt, AfterArchivedAt: next.ArchivedAt}
	if next.Title != old.Title {
		e.AfterTitle = &next.Title
	}
	next.PlanRevisionID = &e.ID
	return sync.TaskMutation{Task: next, BaseVersion: version, Event: &e}
}
func planRequest(t *testing.T, status ProtocolStatus, seq int64, mutations ...sync.TaskMutation) sync.PushRequest {
	r := pushRequest(t, first, status.Epoch, mutations...)
	r.BaseSeq = &seq
	return r
}
func planPush(t *testing.T, s *Store, r sync.PushRequest) sync.PushResponse {
	t.Helper()
	out, err := s.PushProtocol(t.Context(), firstUser, r.DeviceID, r, PlanningProtocol)
	if err != nil {
		t.Fatal(err)
	}
	return out
}
func TestPlanningOptInLeavesOtherAccountsAndLegacyHistoryUntouched(t *testing.T) {
	s, db := testStore(t)
	ctx := t.Context()
	before := epoch(t, s)
	original := task(t, 1)
	legacy := pushRequest(t, first, before, sync.TaskMutation{Task: original})
	push(t, s, firstUser, legacy)
	zero := int64(0)
	req := UpgradeRequest{Epoch: before, ExpectedSeq: &zero, DevicesSynced: true, BackupConfirmed: true}
	if _, err := s.Upgrade(ctx, firstUser, req); !errors.Is(err, ErrCursorChanged) {
		t.Fatal(err)
	}
	if _, err := s.PullProtocol(ctx, firstUser, before, 0, 1, 2); !errors.Is(err, ErrProtocol) {
		t.Fatal(err)
	}
	current := upgrade(t, s, firstUser, 1)
	if current != upgrade(t, s, firstUser, 1) || current.Epoch != before || current.Protocol != 2 {
		t.Fatal(current)
	}
	if _, err := s.Push(ctx, firstUser, first, legacy); !errors.Is(err, ErrProtocol) {
		t.Fatal(err)
	}
	if _, err := s.Pull(ctx, firstUser, before, 0, 1); !errors.Is(err, ErrProtocol) {
		t.Fatal(err)
	}
	push(t, s, secondUser, legacy)
	if pull(t, s, secondUser, before, 0, 10).NextSeq != 1 {
		t.Fatal("other account changed")
	}
	edit := planningTask(t, original, 1, "edit", func(task *sync.Task) { task.Title = "renamed" })
	planPush(t, s, planRequest(t, current, 1, edit))
	page, err := s.PullProtocol(ctx, firstUser, before, 0, 1, 2)
	if err != nil || !page.HasMore || len(page.Commits[0].Events) != 0 || page.Commits[0].Tasks[0].PlanRevisionID != nil {
		t.Fatal(err, page)
	}
	page, err = s.PullProtocol(ctx, firstUser, before, 1, 1, 2)
	if err != nil || page.HasMore || len(page.Commits[0].Events) != 1 || page.Commits[0].Events[0].PreviousID != nil {
		t.Fatal(err, page)
	}
	if _, err = New(ctx, db); err != nil {
		t.Fatal(err)
	}
}
func TestPlanningConflictReplayDeletionAndAtomicRecovery(t *testing.T) {
	s, db := testStore(t)
	ctx := t.Context()
	status := upgrade(t, s, firstUser, 0)
	goal := sync.Goal{ID: id(t), Title: "goal", CreatedAt: 123, UpdatedAt: 123}
	parent := task(t, 2)
	parent.GoalID = &goal.ID
	child := task(t, 1)
	child.ParentID = &parent.ID
	a := planningTask(t, parent, 0, "create", nil)
	b := planningTask(t, child, 0, "create", nil)
	create := planRequest(t, status, 0, b, a)
	create.Goals = []sync.GoalMutation{{Goal: goal}}
	created := planPush(t, s, create)
	if len(created.Goals) != 1 || created.LatestSeq != 1 {
		t.Fatal(created)
	}
	moved := planningTask(t, b.Task, 1, "defer", func(task *sync.Task) { task.PeriodKey = "2026-12-05"; task.DeferCount = 1 })
	request := planRequest(t, status, 1, moved)
	result := planPush(t, s, request)
	firstReceipt, err := json.Marshal(result)
	if err != nil {
		t.Fatal(err)
	}
	replayReceipt, err := json.Marshal(planPush(t, s, request))
	if err != nil {
		t.Fatal(err)
	}
	if result.LatestSeq != 2 || !bytes.Equal(firstReceipt, replayReceipt) {
		t.Fatal("replay changed receipt")
	}
	stale := planRequest(t, status, 1, moved)
	if _, err := s.PushProtocol(ctx, firstUser, first, stale, 2); !errors.Is(err, ErrCursorChanged) {
		t.Fatal(err)
	}
	stale = planRequest(t, status, 2, moved)
	if _, err := s.PushProtocol(ctx, firstUser, first, stale, 2); !errors.Is(err, sync.ErrRevision) {
		t.Fatal(err)
	}
	forged := planningTask(t, moved.Task, 2, "defer", func(task *sync.Task) { task.PeriodKey = "2026-12-06"; task.DeferCount = 5 })
	if _, err := s.PushProtocol(ctx, firstUser, first, planRequest(t, status, 2, forged), 2); !errors.Is(err, sync.ErrInvalid) {
		t.Fatal(err)
	}
	if _, err := db.ExecContext(ctx, `CREATE TRIGGER fail_event BEFORE INSERT ON plan_events BEGIN SELECT RAISE(ABORT, 'test'); END`); err != nil {
		t.Fatal(err)
	}
	deleted := planningTask(t, a.Task, 1, "delete", func(task *sync.Task) { task.DeletedAt = &task.UpdatedAt })
	del := planRequest(t, status, 2, deleted)
	if _, err := s.PushProtocol(ctx, firstUser, first, del, 2); err == nil {
		t.Fatal("event error committed a task")
	}
	var n int
	if err := db.QueryRowContext(ctx, `SELECT count(*) FROM tasks WHERE deleted_at IS NOT NULL`).Scan(&n); err != nil || n != 0 {
		t.Fatal(err, n)
	}
	if _, err := db.ExecContext(ctx, "DROP TRIGGER fail_event"); err != nil {
		t.Fatal(err)
	}
	planPush(t, s, del)
	page, err := s.PullProtocol(ctx, firstUser, status.Epoch, 2, 1, 2)
	if err != nil || len(page.Commits) != 1 || len(page.Commits[0].Events) != 2 || len(page.Commits[0].Tasks) != 2 {
		t.Fatal(err, page)
	}
	if c := page.Commits[0].Tasks[1]; c.ParentID != nil || c.DeferCount != 1 || c.PeriodKey != "2026-12-05" {
		t.Fatal(c)
	}
	if err = db.QueryRowContext(ctx, `SELECT count(*) FROM plan_events`).Scan(&n); err != nil || n != 5 {
		t.Fatal(err, n)
	}
	if _, err = s.RotateEpoch(ctx); err != nil {
		t.Fatal(err)
	}
	if _, err = s.PushProtocol(ctx, firstUser, first, del, 2); !errors.Is(err, ErrEpochMismatch) {
		t.Fatal(err)
	}
	if fresh, err := s.Status(ctx, firstUser); err != nil || fresh.Protocol != 2 || fresh.LatestSeq != 3 {
		t.Fatal(err, fresh)
	}
}

func TestPlanningMigrationRollsBackAndPreservesColorAndParent(t *testing.T) {
	ctx := t.Context()
	db, err := Open(ctx, filepath.Join(t.TempDir(), "v2.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	// Start at the last published schema. A collision late in the script
	// must roll back preceding ALTER TABLEs and the migration marker.
	if _, err = db.ExecContext(ctx, `CREATE TABLE users (id TEXT PRIMARY KEY);
		INSERT INTO users VALUES ('account-a');`+schema+`
		ALTER TABLE tasks ADD COLUMN color_key TEXT;
		CREATE TABLE sync_schema_migrations (version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL);
		INSERT INTO sync_schema_migrations VALUES (1, 10),(2, 20);
		INSERT INTO sync_identity VALUES (1, 'old-epoch');
		INSERT INTO user_sync_cursors VALUES ('account-a', 1);
		INSERT INTO tasks (user_id,id,title,parent_id,granularity,period_key,original_period_key,
		    defer_count,status,sort_order,created_at,updated_at,server_version,server_seq,last_modified_by,clocks_json,color_key)
		VALUES ('account-a','parent','parent',NULL,4,'2026','2026',0,0,0,10,10,1,1,'device-a','{}',NULL),
		       ('account-a','child','child','parent',1,'2026-12-15','2026-12-12',1,0,0,10,20,1,1,'device-a','{}','blue');
		CREATE TABLE plan_events (blocker INTEGER);
	`); err != nil {
		t.Fatal(err)
	}
	if _, err = New(ctx, db); err == nil {
		t.Fatal("partial migration should fail")
	}
	var version, added int
	if err = db.QueryRowContext(ctx, `SELECT max(version), (SELECT count(*) FROM pragma_table_info('tasks') WHERE name IN ('goal_id','archived_at','plan_revision_id')) FROM sync_schema_migrations`).Scan(&version, &added); err != nil || version != 2 || added != 0 {
		t.Fatal(err, version, added)
	}
	if _, err = db.ExecContext(ctx, "DROP TABLE plan_events"); err != nil {
		t.Fatal(err)
	}
	if _, err = New(ctx, db); err != nil {
		t.Fatal(err)
	}
	s, err := New(ctx, db)
	if err != nil {
		t.Fatal(err)
	}
	status, err := s.Status(ctx, firstUser)
	if err != nil || status.Epoch != "old-epoch" || status.Protocol != LegacyProtocol || status.LatestSeq != 1 {
		t.Fatal(err, status)
	}
	child, err := scanTask(db.QueryRowContext(ctx, `SELECT `+taskColumns+` FROM tasks WHERE user_id='account-a' AND id='child'`))
	if err != nil || child.ColorKey == nil || *child.ColorKey != "blue" || child.ParentID == nil || *child.ParentID != "parent" ||
		child.PlanRevisionID != nil || child.GoalID != nil || child.ArchivedAt != nil || child.DeferCount != 1 || child.OriginalPeriodKey != "2026-12-12" {
		t.Fatal(err, child)
	}
	var n int
	if err = db.QueryRowContext(ctx, "SELECT count(*) FROM plan_events").Scan(&n); err != nil || n != 0 {
		t.Fatal(err, n)
	}
}

func TestUpgradeCannotRaceLastLegacyWrite(t *testing.T) {
	s, _ := testStore(t)
	ctx := t.Context()
	epoch := epoch(t, s)
	seq := int64(0)
	req := UpgradeRequest{Epoch: epoch, ExpectedSeq: &seq, DevicesSynced: true, BackupConfirmed: true}
	legacy := pushRequest(t, first, epoch, sync.TaskMutation{Task: task(t, 2)})
	var up, write error
	var wg gosync.WaitGroup
	wg.Go(func() { _, up = s.Upgrade(ctx, firstUser, req) })
	wg.Go(func() { _, write = s.Push(ctx, firstUser, first, legacy) })
	wg.Wait()
	if !(up == nil && errors.Is(write, ErrProtocol) || write == nil && errors.Is(up, ErrCursorChanged)) {
		t.Fatalf("upgrade=%v write=%v", up, write)
	}
}
