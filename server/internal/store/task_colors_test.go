package store

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"path/filepath"
	"testing"

	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

func TestTaskColorsMigrationPreservesLegacyHistoryAndReceipts(t *testing.T) {
	ctx := t.Context()
	db, err := Open(ctx, filepath.Join(t.TempDir(), "v1.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	if _, err := db.ExecContext(ctx, `CREATE TABLE users (id TEXT PRIMARY KEY);
		INSERT INTO users (id) VALUES ('account-a');`+schema); err != nil {
		t.Fatal(err)
	}
	if _, err := db.ExecContext(ctx, `
		CREATE TABLE sync_schema_migrations (version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL);
		INSERT INTO sync_schema_migrations VALUES (1, 100);
		INSERT INTO sync_identity VALUES (1, 'legacy-epoch');
		INSERT INTO user_sync_cursors VALUES ('account-a', 1);
		INSERT INTO tasks (user_id, id, title, granularity, period_key, original_period_key,
			defer_count, status, sort_order, created_at, updated_at, server_version, server_seq, last_modified_by, clocks_json)
		VALUES ('account-a', 'legacy-task', 'Before color', 1, '2026-12-02', '2026-12-02', 0, 0, 0, 100, 100, 1, 1, 'device-a', '{}');`); err != nil {
		t.Fatal(err)
	}
	// Match the v1 server's canonical Marshal output, including null legacy
	// fields and ordering, without depending on the new model's serialization.
	const legacyTask = `{"id":"legacy-task","title":"Before color","note":null,"parent_id":null,"granularity":1,"period_key":"2026-12-02","original_period_key":"2026-12-02","defer_count":0,"start_minute":null,"end_minute":null,"remind_offset_minutes":null,"status":0,"sort_order":0,"created_at":100,"updated_at":100,"completed_at":null,"deleted_at":null`
	batchID := id(t)
	requestJSON := fmt.Sprintf(`{"batch_id":%q,"device_id":"device-a","epoch":"legacy-epoch","tasks":[%s,"base_version":0}]}`, batchID, legacyTask)
	state := legacyTask + `,"server_version":1,"server_seq":1,"last_modified_by":"device-a"`
	commit := `{"seq":1,"tasks":[` + state + `}]}`
	receipt := `{"tasks":[` + state + `,"resolution":"accepted"}],"latest_seq":1,"epoch":"legacy-epoch"}`
	digest := sha256.Sum256([]byte(requestJSON))
	if _, err := db.ExecContext(ctx, `INSERT INTO sync_commits VALUES ('account-a', 1, ?)`, commit); err != nil {
		t.Fatal(err)
	}
	if _, err := db.ExecContext(ctx, `INSERT INTO processed_sync_batches VALUES ('account-a', ?, 'device-a', ?, ?, 100)`, batchID, digest[:], receipt); err != nil {
		t.Fatal(err)
	}

	storage, err := New(ctx, db)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := New(ctx, db); err != nil {
		t.Fatalf("second migration failed: %v", err)
	}
	if got := epoch(t, storage); got != "legacy-epoch" {
		t.Fatalf("migration rotated the epoch: %q", got)
	}
	var request sync.PushRequest
	if err := json.Unmarshal([]byte(requestJSON), &request); err != nil {
		t.Fatal(err)
	}
	replay := push(t, storage, firstUser, request)
	if replay.LatestSeq != 1 || len(replay.Tasks) != 1 || replay.Tasks[0].ColorKey != nil {
		t.Fatalf("unexpected pre-migration receipt: %+v", replay)
	}
	page := pull(t, storage, firstUser, request.Epoch, 0, 10)
	if !page.TaskColors || page.NextSeq != 1 || len(page.Commits) != 1 || page.Commits[0].Tasks[0].ColorKey != nil {
		t.Fatalf("unexpected pre-migration history: %+v", page)
	}

	colored := request.Tasks[0].Task
	blue := "blue"
	colored.ColorKey, colored.UpdatedAt = &blue, 200
	updated := push(t, storage, firstUser, pushRequest(t, second, request.Epoch,
		sync.TaskMutation{Task: colored, BaseVersion: 1, Fields: []string{sync.FieldColor}}))
	if got := updated.Tasks[0].ColorKey; got == nil || *got != blue {
		t.Fatalf("failed to set a color: %+v", updated)
	}
	legacyTitle := request.Tasks[0].Task
	legacyTitle.Title, legacyTitle.UpdatedAt = "Old client", 300
	renamed := push(t, storage, firstUser, pushRequest(t, first, request.Epoch,
		sync.TaskMutation{Task: legacyTitle, BaseVersion: 1, Fields: []string{sync.FieldTitle}}))
	if got := renamed.Tasks[0]; got.ColorKey == nil || *got.ColorKey != blue || got.Title != legacyTitle.Title {
		t.Fatalf("legacy edit lost the stored color: %+v", got)
	}
	cleared := renamed.Tasks[0].Task
	cleared.ColorKey, cleared.UpdatedAt = nil, 400
	push(t, storage, firstUser, pushRequest(t, second, request.Epoch,
		sync.TaskMutation{Task: cleared, BaseVersion: renamed.Tasks[0].ServerVersion, Fields: []string{sync.FieldColor}}))
	page = pull(t, storage, firstUser, request.Epoch, 1, 10)
	if page.NextSeq != 4 || len(page.Commits) != 3 || page.Commits[2].Tasks[0].ColorKey != nil {
		t.Fatalf("clear did not reach the Pull history: %+v", page)
	}
}
