package store

import (
	"context"
	"database/sql"
	_ "embed"
	"errors"
	"fmt"
	"net/url"
	"path/filepath"
	"runtime"
	"time"

	"github.com/google/uuid"
	_ "modernc.org/sqlite"
)

const schemaVersion = 3

//go:embed schema.sql
var schema string

var (
	ErrEpochMismatch = errors.New("sync epoch or cursor does not match this server")
	ErrBatchReuse    = errors.New("batch ID was previously used by a different request")
)

type Store struct {
	db *sql.DB
}

// Open configures SQLite through its DSN so every pooled connection enforces
// the same pragmas. Immediate writes avoid a busy snapshot on read-then-write
// transactions; database/sql read-only transactions still use deferred BEGIN.
func Open(ctx context.Context, path string) (*sql.DB, error) {
	absolute, err := filepath.Abs(path)
	if err != nil {
		return nil, err
	}
	uriPath := filepath.ToSlash(absolute)
	if runtime.GOOS == "windows" && len(filepath.VolumeName(absolute)) == 2 {
		uriPath = "/" + uriPath
	}
	dsn := url.URL{Scheme: "file", Path: uriPath}
	query := url.Values{
		"_busy_timeout": {"5000"},
		"_foreign_keys": {"on"},
		"_journal_mode": {"WAL"},
		"_synchronous":  {"FULL"},
		"_txlock":       {"immediate"},
	}
	dsn.RawQuery = query.Encode()
	db, err := sql.Open("sqlite", dsn.String())
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(8)
	db.SetMaxIdleConns(8)
	if err := db.PingContext(ctx); err != nil {
		_ = db.Close()
		return nil, fmt.Errorf("open SQLite sync store: %w", err)
	}
	return db, nil
}

// New migrates the store after authentication has created the users table.
func New(ctx context.Context, db *sql.DB) (*Store, error) {
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback()
	if _, err := tx.ExecContext(ctx, `CREATE TABLE IF NOT EXISTS sync_schema_migrations (
		version INTEGER PRIMARY KEY, applied_at INTEGER NOT NULL)`); err != nil {
		return nil, err
	}
	var version int
	if err := tx.QueryRowContext(ctx, `SELECT coalesce(max(version), 0) FROM sync_schema_migrations`).Scan(&version); err != nil {
		return nil, err
	}
	if version > schemaVersion {
		return nil, fmt.Errorf("sync database schema %d is newer than supported schema %d", version, schemaVersion)
	}
	if version < 1 {
		if _, err := tx.ExecContext(ctx, schema); err != nil {
			return nil, fmt.Errorf("initialize sync schema: %w", err)
		}
		epoch, err := uuid.NewV7()
		if err != nil {
			return nil, err
		}
		if _, err := tx.ExecContext(ctx, `INSERT INTO sync_identity (singleton, epoch) VALUES (1, ?)`, epoch.String()); err != nil {
			return nil, err
		}
		if _, err := tx.ExecContext(ctx, `INSERT INTO sync_schema_migrations VALUES (1, ?)`, time.Now().UnixMilli()); err != nil {
			return nil, err
		}
	}
	if version < 2 {
		if _, err := tx.ExecContext(ctx, `ALTER TABLE tasks ADD COLUMN color_key TEXT
			CHECK (color_key IN ('red', 'orange', 'yellow', 'green', 'blue', 'purple'))`); err != nil {
			return nil, fmt.Errorf("add task colors: %w", err)
		}
		if _, err := tx.ExecContext(ctx, `INSERT INTO sync_schema_migrations VALUES (2, ?)`, time.Now().UnixMilli()); err != nil {
			return nil, err
		}
	}
	if version < 3 {
		if _, err := tx.ExecContext(ctx, planningSchema); err != nil {
			return nil, fmt.Errorf("initialize planning protocol: %w", err)
		}
		if _, err := tx.ExecContext(ctx, `INSERT INTO sync_schema_migrations VALUES (3, ?)`, time.Now().UnixMilli()); err != nil {
			return nil, err
		}
	}
	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return &Store{db: db}, nil
}

func (store *Store) Identity(ctx context.Context) (string, error) {
	return readEpoch(store.db.QueryRowContext(ctx, `SELECT epoch FROM sync_identity WHERE singleton = 1`))
}

// RotateEpoch marks restored data as a new sync baseline. The existing commit
// history remains replayable from zero, but previous acknowledgements do not.
func (store *Store) RotateEpoch(ctx context.Context) (string, error) {
	tx, err := store.db.BeginTx(ctx, nil)
	if err != nil {
		return "", err
	}
	defer tx.Rollback()
	epoch, err := RotateEpochTx(ctx, tx)
	if err != nil {
		return "", err
	}
	if err := tx.Commit(); err != nil {
		return "", err
	}
	return epoch, nil
}

// RotateEpochTx updates the sync identity and clears previous acknowledgements
// within the caller's transaction.
func RotateEpochTx(ctx context.Context, tx *sql.Tx) (string, error) {
	epoch, err := uuid.NewV7()
	if err != nil {
		return "", err
	}
	if _, err := tx.ExecContext(ctx, `UPDATE sync_identity SET epoch = ? WHERE singleton = 1`, epoch.String()); err != nil {
		return "", err
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM processed_sync_batches`); err != nil {
		return "", err
	}
	return epoch.String(), nil
}

type Stats struct {
	TotalTasks       int64 `json:"total_tasks"`
	LiveTasks        int64 `json:"live_tasks"`
	TotalCommits     int64 `json:"total_commits"`
	ProcessedBatches int64 `json:"processed_batches"`
}

func (store *Store) Stats(ctx context.Context) (Stats, error) {
	var s Stats
	err := store.db.QueryRowContext(ctx, `
SELECT
  (SELECT count(*) FROM tasks),
  (SELECT count(*) FROM tasks WHERE deleted_at IS NULL),
  (SELECT count(*) FROM sync_commits),
  (SELECT count(*) FROM processed_sync_batches)
`).Scan(&s.TotalTasks, &s.LiveTasks, &s.TotalCommits, &s.ProcessedBatches)
	return s, err
}

func (store *Store) PruneExpired(ctx context.Context, now time.Time) (int64, error) {
	cutoff := now.UTC().Add(-30 * 24 * time.Hour).UnixMilli()
	res, err := store.db.ExecContext(ctx, `
DELETE FROM processed_sync_batches WHERE created_at < ?
`, cutoff)
	if err != nil {
		return 0, err
	}
	return res.RowsAffected()
}

func readEpoch(row *sql.Row) (string, error) {
	var epoch string
	err := row.Scan(&epoch)
	return epoch, err
}
