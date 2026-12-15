package store

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"

	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

const (
	MaxCommitsPerPage = 200
	pageBytesTarget   = 2 << 20
)

func (store *Store) Pull(ctx context.Context, userID, requestedEpoch string, since int64, limit int) (sync.PullResponse, error) {
	return store.PullProtocol(ctx, userID, requestedEpoch, since, limit, LegacyProtocol)
}
func (store *Store) PullProtocol(ctx context.Context, userID, requestedEpoch string, since int64, limit, protocol int) (sync.PullResponse, error) {
	if userID == "" || since < 0 || limit < 1 || limit > MaxCommitsPerPage {
		return sync.PullResponse{}, fmt.Errorf("%w: invalid user, cursor or page limit", sync.ErrInvalid)
	}
	tx, err := store.db.BeginTx(ctx, &sql.TxOptions{ReadOnly: true})
	if err != nil {
		return sync.PullResponse{}, err
	}
	defer tx.Rollback()

	status, err := readStatus(ctx, tx, userID)
	if err != nil {
		return sync.PullResponse{}, err
	}
	if status.Protocol != protocol {
		return sync.PullResponse{}, ErrProtocol
	}
	epoch := status.Epoch
	if requestedEpoch != epoch && (requestedEpoch != "" || since != 0) {
		return sync.PullResponse{}, ErrEpochMismatch
	}
	latest := status.LatestSeq
	if since > latest {
		return sync.PullResponse{}, ErrEpochMismatch
	}
	response := sync.PullResponse{Epoch: epoch, NextSeq: since, Commits: make([]sync.Commit, 0), TaskColors: true}
	if protocol == PlanningProtocol {
		response.Protocol = protocol
		response.PlanHistory = true
		response.LongTermGoals = true
	}
	if since < latest {
		if err := readPage(ctx, tx, userID, limit, &response); err != nil {
			return sync.PullResponse{}, err
		}
		if response.NextSeq == since {
			return sync.PullResponse{}, fmt.Errorf("missing sync commit after sequence %d", since)
		}
	}
	response.HasMore = response.NextSeq < latest
	if err := tx.Commit(); err != nil {
		return sync.PullResponse{}, err
	}
	return response, nil
}

func readPage(ctx context.Context, tx *sql.Tx, userID string, limit int, response *sync.PullResponse) error {
	rows, err := tx.QueryContext(ctx, `SELECT seq, commit_json FROM sync_commits
		WHERE user_id = ? AND seq > ? ORDER BY seq LIMIT ?`, userID, response.NextSeq, limit)
	if err != nil {
		return err
	}
	defer rows.Close()
	var bytesUsed int
	for rows.Next() {
		var seq int64
		var payload []byte
		if err := rows.Scan(&seq, &payload); err != nil {
			return err
		}
		// A large parent deletion is sent whole, even if that commit alone
		// exceeds the normal page size.
		if len(response.Commits) > 0 && bytesUsed+len(payload) > pageBytesTarget {
			break
		}
		if seq != response.NextSeq+1 {
			return fmt.Errorf("non-contiguous sync commit at sequence %d", seq)
		}
		var commit sync.Commit
		if err := json.Unmarshal(payload, &commit); err != nil {
			return err
		}
		if commit.Seq != seq {
			return fmt.Errorf("stored commit does not match sequence %d", seq)
		}
		response.Commits = append(response.Commits, commit)
		response.NextSeq = seq
		bytesUsed += len(payload)
	}
	return rows.Err()
}
