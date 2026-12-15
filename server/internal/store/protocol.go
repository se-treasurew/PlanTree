package store

import (
	"context"
	"database/sql"
	_ "embed"
	"errors"
	"time"

	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

//go:embed planning.sql
var planningSchema string

const (
	LegacyProtocol   = 1
	PlanningProtocol = 2
)

var (
	ErrProtocol      = errors.New("account protocol mismatch")
	ErrCursorChanged = errors.New("account changed since last pull")
)

type ProtocolStatus struct {
	UserID        string `json:"user_id"`
	Protocol      int    `json:"protocol_version"`
	Epoch         string `json:"epoch"`
	LatestSeq     int64  `json:"latest_seq"`
	LongTermGoals bool   `json:"long_term_goals"`
	PlanHistory   bool   `json:"plan_history"`
}

type UpgradeRequest struct {
	Epoch           string `json:"epoch"`
	ExpectedSeq     *int64 `json:"expected_seq"`
	BackupConfirmed bool   `json:"backup_confirmed"`
	DevicesSynced   bool   `json:"devices_synced"`
}

func readStatus(ctx context.Context, tx *sql.Tx, user string) (ProtocolStatus, error) {
	status := ProtocolStatus{UserID: user, LongTermGoals: true, PlanHistory: true}
	err := tx.QueryRowContext(ctx, `SELECT coalesce(p.protocol_version, 1),
        i.epoch, coalesce(c.last_seq, 0)
        FROM users u CROSS JOIN sync_identity i
        LEFT JOIN planning_accounts p ON p.user_id = u.id
        LEFT JOIN user_sync_cursors c ON c.user_id = u.id
        WHERE u.id = ? AND i.singleton = 1`, user).
		Scan(&status.Protocol, &status.Epoch, &status.LatestSeq)
	return status, err
}

func (store *Store) Status(ctx context.Context, user string) (ProtocolStatus, error) {
	tx, err := store.db.BeginTx(ctx, &sql.TxOptions{ReadOnly: true})
	if err != nil {
		return ProtocolStatus{}, err
	}
	defer tx.Rollback()
	return readStatus(ctx, tx, user)
}

// The immediate write transaction serializes upgrade with legacy pushes.
// Changing one account never rewrites another account's epoch or history.
func (store *Store) Upgrade(ctx context.Context, user string, req UpgradeRequest) (ProtocolStatus, error) {
	if !req.BackupConfirmed || !req.DevicesSynced || req.ExpectedSeq == nil || *req.ExpectedSeq < 0 {
		return ProtocolStatus{}, sync.ErrInvalid
	}
	tx, err := store.db.BeginTx(ctx, nil)
	if err != nil {
		return ProtocolStatus{}, err
	}
	defer tx.Rollback()
	s, err := readStatus(ctx, tx, user)
	if err != nil {
		return ProtocolStatus{}, err
	}
	if req.Epoch != s.Epoch {
		return ProtocolStatus{}, ErrEpochMismatch
	}
	if s.Protocol == PlanningProtocol {
		return s, nil
	}
	if *req.ExpectedSeq != s.LatestSeq {
		return ProtocolStatus{}, ErrCursorChanged
	}
	if _, err = tx.ExecContext(ctx, `INSERT INTO planning_accounts (user_id, protocol_version, upgraded_at) VALUES (?, 2, ?)`, user, time.Now().UnixMilli()); err != nil {
		return ProtocolStatus{}, err
	}
	s.Protocol = PlanningProtocol
	return s, tx.Commit()
}
