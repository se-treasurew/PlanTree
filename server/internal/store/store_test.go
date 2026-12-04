package store

import (
	"context"
	"database/sql"
	"errors"
	"path/filepath"
	"reflect"
	"strings"
	gosync "sync"
	"testing"

	"github.com/google/uuid"
	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

const (
	firstUser  = "account-a"
	secondUser = "account-b"
	first      = "device-a"
	second     = "device-b"
)

func testStore(t *testing.T) (*Store, *sql.DB) {
	t.Helper()
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "含空格 # database.sqlite")
	db, err := Open(ctx, path)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	if _, err := db.ExecContext(ctx, `CREATE TABLE users (id TEXT PRIMARY KEY);
		INSERT INTO users (id) VALUES ('account-a'), ('account-b')`); err != nil {
		t.Fatal(err)
	}
	storage, err := New(ctx, db)
	if err != nil {
		t.Fatal(err)
	}
	return storage, db
}

func id(t *testing.T) string {
	t.Helper()
	return uuid.Must(uuid.NewV7()).String()
}

func epoch(t *testing.T, storage *Store) string {
	t.Helper()
	value, err := storage.Identity(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	return value
}

func task(t *testing.T, granularity int) sync.Task {
	t.Helper()
	period := map[int]string{1: "2026-12-02", 2: "2026-W49", 3: "2026-12", 4: "2026"}[granularity]
	return sync.Task{
		ID: id(t), Title: "task", Granularity: granularity,
		PeriodKey: period, OriginalPeriodKey: period,
		CreatedAt: 1796140000000, UpdatedAt: 1796140000000,
	}
}

func pushRequest(t *testing.T, device, syncEpoch string, mutations ...sync.TaskMutation) sync.PushRequest {
	t.Helper()
	return sync.PushRequest{BatchID: id(t), DeviceID: device, Epoch: syncEpoch, Tasks: mutations}
}

func push(t *testing.T, storage *Store, user string, request sync.PushRequest) sync.PushResponse {
	t.Helper()
	result, err := storage.Push(context.Background(), user, request.DeviceID, request)
	if err != nil {
		t.Fatal(err)
	}
	return result
}

func pull(t *testing.T, storage *Store, user, syncEpoch string, since int64, limit int) sync.PullResponse {
	t.Helper()
	result, err := storage.Pull(context.Background(), user, syncEpoch, since, limit)
	if err != nil {
		t.Fatal(err)
	}
	return result
}

func TestPooledConnectionsEnforceSQLitePragmas(t *testing.T) {
	_, db := testStore(t)
	ctx := context.Background()
	for range 4 {
		conn, err := db.Conn(ctx)
		if err != nil {
			t.Fatal(err)
		}
		defer conn.Close()
		for pragma, expected := range map[string]string{
			"foreign_keys": "1", "journal_mode": "wal", "synchronous": "2", "busy_timeout": "5000",
		} {
			var actual string
			if err := conn.QueryRowContext(ctx, "PRAGMA "+pragma).Scan(&actual); err != nil || actual != expected {
				t.Fatalf("%s = %q, want %q (err %v)", pragma, actual, expected, err)
			}
		}
	}
}

func TestPullReplaysImmutableCommitsAndPreservesParents(t *testing.T) {
	storage, _ := testStore(t)
	syncEpoch := epoch(t, storage)
	parent, child := task(t, 4), task(t, 1)
	child.ParentID = &parent.ID
	push(t, storage, firstUser, pushRequest(t, first, syncEpoch, sync.TaskMutation{Task: parent}))
	push(t, storage, firstUser, pushRequest(t, second, syncEpoch, sync.TaskMutation{Task: child}))
	renamed := parent
	renamed.Title = "renamed"
	renamed.UpdatedAt++
	push(t, storage, firstUser, pushRequest(t, first, syncEpoch,
		sync.TaskMutation{Task: renamed, BaseVersion: 1, Fields: []string{"title"}}))

	firstPage := pull(t, storage, firstUser, "", 0, 1)
	if firstPage.NextSeq != 1 || !firstPage.HasMore || firstPage.Epoch != syncEpoch ||
		len(firstPage.Commits) != 1 || firstPage.Commits[0].Tasks[0].Title != parent.Title {
		t.Fatalf("bad first page: %+v", firstPage)
	}
	nextPage := pull(t, storage, firstUser, syncEpoch, firstPage.NextSeq, 1)
	if nextPage.NextSeq != 2 || !nextPage.HasMore || *nextPage.Commits[0].Tasks[0].ParentID != parent.ID {
		t.Fatalf("bad second page: %+v", nextPage)
	}
	lastPage := pull(t, storage, firstUser, syncEpoch, nextPage.NextSeq, 1)
	if lastPage.NextSeq != 3 || lastPage.HasMore || lastPage.Commits[0].Tasks[0].Title != "renamed" {
		t.Fatalf("bad final page: %+v", lastPage)
	}
	empty := pull(t, storage, firstUser, syncEpoch, lastPage.NextSeq, 1)
	if len(empty.Commits) != 0 || empty.HasMore || empty.NextSeq != lastPage.NextSeq {
		t.Fatalf("bad empty page: %+v", empty)
	}
}

func TestParentDeletionDetachesAllUnseenLiveChildrenInOneCommit(t *testing.T) {
	storage, _ := testStore(t)
	syncEpoch := epoch(t, storage)
	parent, child, history := task(t, 4), task(t, 1), task(t, 1)
	child.ParentID = &parent.ID
	history.ParentID = &parent.ID
	deletedAt := history.UpdatedAt + 1
	history.UpdatedAt = deletedAt
	history.DeletedAt = &deletedAt

	// Enqueue the child first. The store must write its parent first.
	push(t, storage, firstUser, pushRequest(t, first, syncEpoch,
		sync.TaskMutation{Task: child}, sync.TaskMutation{Task: parent},
		sync.TaskMutation{Task: history}))

	newChild := task(t, 2)
	newChild.ParentID = &parent.ID
	push(t, storage, firstUser, pushRequest(t, second, syncEpoch, sync.TaskMutation{Task: newChild}))

	parent.UpdatedAt += 3
	parent.DeletedAt = &parent.UpdatedAt
	push(t, storage, firstUser, pushRequest(t, first, syncEpoch,
		sync.TaskMutation{Task: parent, BaseVersion: 1, Fields: []string{"deleted_at"}}))

	page := pull(t, storage, firstUser, syncEpoch, 2, 1)
	if len(page.Commits) != 1 || len(page.Commits[0].Tasks) != 3 || page.NextSeq != 3 || page.HasMore {
		t.Fatalf("parent deletion split or dropped children: %+v", page)
	}
	for _, state := range page.Commits[0].Tasks {
		if state.ServerVersion != 2 || state.ServerSeq != 3 {
			t.Fatalf("unexpected versions for %s: %+v", state.ID, state)
		}
		switch state.ID {
		case parent.ID:
			if state.DeletedAt == nil {
				t.Fatal("parent must be a tombstone")
			}
		case child.ID, newChild.ID:
			if state.ParentID != nil || state.DeletedAt != nil {
				t.Fatalf("live direct child was not detached: %+v", state)
			}
		default:
			t.Fatalf("historical child was changed: %+v", state)
		}
	}

	lateChild := task(t, 3)
	lateChild.ParentID = &parent.ID
	result := push(t, storage, firstUser, pushRequest(t, second, syncEpoch, sync.TaskMutation{Task: lateChild}))
	if result.Tasks[0].ParentID != nil || result.Tasks[0].DeletedAt != nil {
		t.Fatalf("late child attached to a deleted parent: %+v", result)
	}
}

func TestOversizedParentDeletionRollsBackAndCanBeRetriedAfterDetach(t *testing.T) {
	storage, db := testStore(t)
	ctx := context.Background()
	syncEpoch := epoch(t, storage)
	parent := task(t, 4)
	push(t, storage, firstUser, pushRequest(t, first, syncEpoch, sync.TaskMutation{Task: parent}))
	note := strings.Repeat("a", 3<<20)
	children := make([]sync.Task, 0, 8)
	for range 8 {
		child := task(t, 1)
		child.ParentID = &parent.ID
		child.Note = &note
		push(t, storage, firstUser, pushRequest(t, second, syncEpoch, sync.TaskMutation{Task: child}))
		children = append(children, child)
	}
	parent.UpdatedAt += 2
	parent.DeletedAt = &parent.UpdatedAt
	request := pushRequest(t, first, syncEpoch, sync.TaskMutation{
		Task: parent, BaseVersion: 1, Fields: []string{"deleted_at"},
	})
	if _, err := storage.Push(ctx, firstUser, first, request); !errors.Is(err, sync.ErrInvalid) || !strings.Contains(err.Error(), "24 MiB") {
		t.Fatalf("oversized commit should return invalid_sync, got %v", err)
	}
	page := pull(t, storage, firstUser, syncEpoch, 9, 1)
	if page.NextSeq != 9 || len(page.Commits) != 0 {
		t.Fatal("oversized commit was added to Pull history")
	}
	var receipts, linked int
	if err := db.QueryRow(`SELECT COUNT(*) FROM processed_sync_batches WHERE batch_id = ?`, request.BatchID).Scan(&receipts); err != nil || receipts != 0 {
		t.Fatalf("oversized commit retained a receipt: count %d, err %v", receipts, err)
	}
	if err := db.QueryRow(`SELECT COUNT(*) FROM tasks WHERE user_id = ? AND parent_id = ? AND deleted_at IS NULL`, firstUser, parent.ID).Scan(&linked); err != nil || linked != 8 {
		t.Fatalf("oversized commit modified children: linked %d, err %v", linked, err)
	}
	child := children[0]
	child.ParentID = nil
	child.UpdatedAt++
	push(t, storage, firstUser, pushRequest(t, second, syncEpoch, sync.TaskMutation{
		Task: child, BaseVersion: 1, Fields: []string{"parent_id"},
	}))
	push(t, storage, firstUser, request)
	page = pull(t, storage, firstUser, syncEpoch, 10, 1)
	if page.NextSeq != 11 || len(page.Commits) != 1 || len(page.Commits[0].Tasks) != 8 {
		t.Fatal("smaller parent deletion did not replay as a single commit")
	}
}

func TestConcurrentRetriesAndAccountIsolation(t *testing.T) {
	storage, _ := testStore(t)
	syncEpoch := epoch(t, storage)
	original := task(t, 4)
	req := pushRequest(t, first, syncEpoch, sync.TaskMutation{Task: original})
	var group gosync.WaitGroup
	type response struct {
		result sync.PushResponse
		err    error
	}
	outcomes := make(chan response, 8)
	for range cap(outcomes) {
		group.Go(func() {
			result, err := storage.Push(context.Background(), firstUser, first, req)
			outcomes <- response{result, err}
		})
	}
	group.Wait()
	close(outcomes)
	var initial sync.PushResponse
	for outcome := range outcomes {
		if outcome.err != nil {
			t.Fatal(outcome.err)
		}
		if initial.LatestSeq == 0 {
			initial = outcome.result
		} else if !reflect.DeepEqual(initial.Tasks[0].Task, outcome.result.Tasks[0].Task) || outcome.result.LatestSeq != initial.LatestSeq {
			t.Fatalf("retry changed the acknowledged response: %+v vs %+v", outcome.result, initial)
		}
	}
	if initial.LatestSeq != 1 || initial.Tasks[0].ServerVersion != 1 {
		t.Fatalf("concurrent requests duplicated the commit: %+v", initial)
	}
	if empty := pull(t, storage, secondUser, syncEpoch, 0, 1); empty.NextSeq != 0 || len(empty.Commits) != 0 {
		t.Fatalf("second account received first account data: %+v", empty)
	}

	different := req
	different.Tasks = []sync.TaskMutation{{Task: task(t, 4)}}
	if _, err := storage.Push(context.Background(), firstUser, first, different); !errors.Is(err, ErrBatchReuse) {
		t.Fatalf("same account accepted different request for original batch: %v", err)
	}
	wrongParent := task(t, 1)
	wrongParent.ParentID = &original.ID
	invalid := pushRequest(t, second, syncEpoch, sync.TaskMutation{Task: wrongParent})
	if _, err := storage.Push(context.Background(), secondUser, second, invalid); !errors.Is(err, sync.ErrInvalid) {
		t.Fatalf("referenced a different account's parent: %v", err)
	}
	// The same client-generated task and batch IDs are scoped by account.
	if other := push(t, storage, secondUser, req); other.LatestSeq != 1 {
		t.Fatalf("account sequences are not isolated: %+v", other)
	}
}

func TestInvalidBatchRollsBackTasksAndSequence(t *testing.T) {
	storage, _ := testStore(t)
	syncEpoch := epoch(t, storage)
	good := task(t, 4)
	bad := task(t, 1)
	unknownParent := id(t)
	bad.ParentID = &unknownParent
	req := pushRequest(t, first, syncEpoch, sync.TaskMutation{Task: good}, sync.TaskMutation{Task: bad})
	if _, err := storage.Push(context.Background(), firstUser, first, req); !errors.Is(err, sync.ErrInvalid) {
		t.Fatalf("bad parent not rejected: %v", err)
	}
	if got := pull(t, storage, firstUser, syncEpoch, 0, 1); got.NextSeq != 0 {
		t.Fatalf("invalid batch advanced user sequence: %+v", got)
	}
	req.Tasks = []sync.TaskMutation{{Task: good}}
	if got := push(t, storage, firstUser, req); got.LatestSeq != 1 || got.Tasks[0].ServerVersion != 1 {
		t.Fatalf("partial row from failed batch: %+v", got)
	}
}

func TestConflictOnlyCommitKeepsTaskVersionAndPreferencesStayAtomic(t *testing.T) {
	storage, _ := testStore(t)
	syncEpoch := epoch(t, storage)
	original := task(t, 1)
	created := pushRequest(t, first, syncEpoch, sync.TaskMutation{Task: original})
	created.Preferences = &sync.PreferenceMutation{
		Prefs: sync.Preferences{DayViewEnabled: true, DayTimelineEnabled: true}, UpdatedAt: original.UpdatedAt,
	}
	push(t, storage, firstUser, created)

	winner := original
	winner.Title = "later edit"
	winner.UpdatedAt += 30
	push(t, storage, firstUser, pushRequest(t, first, syncEpoch,
		sync.TaskMutation{Task: winner, BaseVersion: 1, Fields: []string{"title"}}))

	loser := original
	loser.Title = "earlier offline edit"
	loser.UpdatedAt += 5
	losingRequest := pushRequest(t, second, syncEpoch,
		sync.TaskMutation{Task: loser, BaseVersion: 1, Fields: []string{"title"}})
	result := push(t, storage, firstUser, losingRequest)
	if result.LatestSeq != 3 || result.Tasks[0].ServerVersion != 2 || result.Tasks[0].ServerSeq != 2 {
		t.Fatalf("conflict tracking changed authoritative task: %+v", result)
	}
	if all := pull(t, storage, firstUser, syncEpoch, 0, 100); len(all.Commits) != 3 ||
		len(all.Commits[0].Tasks) != 1 || all.Commits[0].Preferences == nil ||
		len(all.Commits[2].Tasks) != 0 || len(all.Commits[2].Conflicts) != 1 ||
		*all.Commits[2].Conflicts[0].LosingValue != loser.Title {
		t.Fatalf("commits lost a conflict or separated preferences and task: %+v", all)
	}
	if acknowledged := push(t, storage, firstUser, losingRequest); acknowledged.LatestSeq != 3 ||
		acknowledged.Tasks[0].Conflicts[0].ID != result.Tasks[0].Conflicts[0].ID {
		t.Fatalf("retried conflict gets a different acknowledgement: %+v", acknowledged)
	}
}

func TestNewEpochRequiresBaselineAfterRestoring(t *testing.T) {
	storage, db := testStore(t)
	ctx := context.Background()
	previous := epoch(t, storage)
	req := pushRequest(t, first, previous, sync.TaskMutation{Task: task(t, 1)})
	push(t, storage, firstUser, req)

	snapshot := filepath.Join(t.TempDir(), "snapshot.sqlite")
	if _, err := db.ExecContext(ctx, `VACUUM INTO ?`, snapshot); err != nil {
		t.Fatal(err)
	}
	push(t, storage, firstUser, pushRequest(t, second, previous, sync.TaskMutation{Task: task(t, 1)}))
	if live := pull(t, storage, firstUser, previous, 0, 2); live.NextSeq != 2 {
		t.Fatalf("live state should advance after snapshot: %+v", live)
	}

	restoredDB, err := Open(ctx, snapshot)
	if err != nil {
		t.Fatal(err)
	}
	defer restoredDB.Close()
	reopened, err := New(ctx, restoredDB)
	if err != nil || epoch(t, reopened) != previous {
		t.Fatalf("stored epoch changed on restart: %v", err)
	}
	next, err := reopened.RotateEpoch(ctx)
	if err != nil || previous == next {
		t.Fatalf("failed to update epoch: %q, %v", next, err)
	}
	if _, err := reopened.Pull(ctx, firstUser, previous, 1, 1); !errors.Is(err, ErrEpochMismatch) {
		t.Fatalf("old pull still works: %v", err)
	}
	if _, err := reopened.Push(ctx, firstUser, first, req); !errors.Is(err, ErrEpochMismatch) {
		t.Fatalf("old push was accepted: %v", err)
	}
	if _, err := reopened.Pull(ctx, firstUser, next, 2, 1); !errors.Is(err, ErrEpochMismatch) {
		t.Fatalf("impossible cursor was accepted: %v", err)
	}
	if page := pull(t, reopened, firstUser, "", 0, 1); page.Epoch != next || page.NextSeq != 1 || len(page.Commits) != 1 {
		t.Fatalf("stored commits cannot rebuild baseline: %+v", page)
	}
}
