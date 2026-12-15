package store

import (
	"bytes"
	"cmp"
	"context"
	"crypto/sha256"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"slices"
	"time"

	"github.com/google/uuid"
	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

const MaxTasksPerBatch = 200

// Leave headroom under the 32 MiB client response limit for the Pull envelope.
const maxSyncPayloadBytes = 24 << 20

func (store *Store) Push(ctx context.Context, userID, deviceID string, request sync.PushRequest) (sync.PushResponse, error) {
	return store.PushProtocol(ctx, userID, deviceID, request, LegacyProtocol)
}
func (store *Store) PushProtocol(ctx context.Context, userID, deviceID string, request sync.PushRequest, protocol int) (sync.PushResponse, error) {
	if err := validatePushIdentity(userID, deviceID, request); err != nil {
		return sync.PushResponse{}, err
	}
	body, err := json.Marshal(request)
	if err != nil {
		return sync.PushResponse{}, fmt.Errorf("%w: unsupported request payload", sync.ErrInvalid)
	}
	digest := sha256.Sum256(body)
	tx, err := store.db.BeginTx(ctx, nil)
	if err != nil {
		return sync.PushResponse{}, err
	}
	defer tx.Rollback()
	status, err := readStatus(ctx, tx, userID)
	if err != nil {
		return sync.PushResponse{}, err
	}
	if status.Protocol != protocol {
		return sync.PushResponse{}, ErrProtocol
	}
	if protocol == LegacyProtocol {
		if request.BaseSeq != nil || len(request.Goals) > 0 || slices.ContainsFunc(request.Tasks, sync.TaskMutation.UsesPlanning) {
			return sync.PushResponse{}, ErrProtocol
		}
	} else if request.BaseSeq == nil {
		return sync.PushResponse{}, sync.ErrInvalid
	}
	epoch := status.Epoch
	if request.Epoch != epoch {
		return sync.PushResponse{}, ErrEpochMismatch
	}
	if alreadyProcessed, err := findBatch(ctx, tx, userID, request.BatchID, deviceID, digest[:]); err != nil {
		return sync.PushResponse{}, err
	} else if alreadyProcessed != nil {
		return *alreadyProcessed, nil
	}
	if err := validatePushChanges(request); err != nil {
		return sync.PushResponse{}, err
	}

	var response sync.PushResponse
	if protocol == PlanningProtocol {
		// Check deduplication before comparing a cursor advanced by this very batch.
		if *request.BaseSeq != status.LatestSeq {
			return sync.PushResponse{}, ErrCursorChanged
		}
		response, err = applyPlanningBatch(ctx, tx, userID, deviceID, request, status.LatestSeq)
	} else {
		response, err = applyBatch(ctx, tx, userID, deviceID, request, status.LatestSeq)
	}
	if err != nil {
		return sync.PushResponse{}, err
	}
	response.Epoch = epoch
	encoded, err := json.Marshal(response)
	if err != nil {
		return sync.PushResponse{}, err
	}
	if len(encoded) > maxSyncPayloadBytes {
		return sync.PushResponse{}, fmt.Errorf("%w: push receipt exceeds 24 MiB; retry with fewer changes", sync.ErrInvalid)
	}
	if _, err := tx.ExecContext(ctx, `INSERT INTO processed_sync_batches
		(user_id, batch_id, device_id, request_digest, response_json, created_at) VALUES (?, ?, ?, ?, ?, ?)`,
		userID, request.BatchID, deviceID, digest[:], string(encoded), time.Now().UnixMilli()); err != nil {
		return sync.PushResponse{}, err
	}
	if err := tx.Commit(); err != nil {
		return sync.PushResponse{}, err
	}
	return response, nil
}

func validatePushIdentity(userID, deviceID string, request sync.PushRequest) error {
	parsed, err := uuid.Parse(request.BatchID)
	if err != nil || parsed.Version() != 7 || parsed.String() != request.BatchID {
		return fmt.Errorf("%w: batch_id must be a canonical UUIDv7", sync.ErrInvalid)
	}
	if userID == "" || deviceID == "" || request.DeviceID != deviceID {
		return fmt.Errorf("%w: invalid user or device identity", sync.ErrInvalid)
	}
	return nil
}

func validatePushChanges(request sync.PushRequest) error {
	if request.BaseSeq != nil && len(request.Tasks)+len(request.Goals) > 0 {
		if len(request.Tasks)+len(request.Goals) > 4096 {
			return sync.ErrInvalid
		}
	} else if len(request.Tasks) > MaxTasksPerBatch || (len(request.Tasks) == 0 && request.Preferences == nil) {
		return fmt.Errorf("%w: push must contain changes and at most %d tasks", sync.ErrInvalid, MaxTasksPerBatch)
	}
	seen := make(map[string]struct{}, len(request.Tasks))
	for _, mutation := range request.Tasks {
		if _, duplicate := seen[mutation.ID]; duplicate {
			return fmt.Errorf("%w: duplicate task ID in one batch", sync.ErrInvalid)
		}
		seen[mutation.ID] = struct{}{}
	}
	return nil
}

func findBatch(ctx context.Context, tx *sql.Tx, userID, batchID, deviceID string, digest []byte) (*sync.PushResponse, error) {
	var device string
	var hash, payload []byte
	err := tx.QueryRowContext(ctx, `SELECT device_id, request_digest, response_json
		FROM processed_sync_batches WHERE user_id = ? AND batch_id = ?`, userID, batchID).
		Scan(&device, &hash, &payload)
	if errors.Is(err, sql.ErrNoRows) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	if deviceID != device || !bytes.Equal(digest, hash) {
		return nil, ErrBatchReuse
	}
	var response sync.PushResponse
	if err := json.Unmarshal(payload, &response); err != nil {
		return nil, err
	}
	return &response, nil
}

func applyBatch(ctx context.Context, tx *sql.Tx, userID, deviceID string, request sync.PushRequest, latest int64) (sync.PushResponse, error) {
	commit := sync.Commit{Seq: latest + 1, Tasks: make([]sync.TaskState, 0)}
	response := sync.PushResponse{LatestSeq: latest, Tasks: make([]sync.TaskResult, 0, len(request.Tasks))}
	mutations := slices.Clone(request.Tasks)
	slices.SortFunc(mutations, func(a, b sync.TaskMutation) int {
		if order := cmp.Compare(b.Granularity, a.Granularity); order != 0 {
			return order
		}
		return cmp.Compare(a.ID, b.ID)
	})
	deletedParents := make([]sync.TaskState, 0)
	for _, mutation := range mutations {
		result, changed, err := applyTask(ctx, tx, userID, deviceID, mutation, commit.Seq)
		if err != nil {
			return sync.PushResponse{}, err
		}
		response.Tasks = append(response.Tasks, result)
		commit.Conflicts = append(commit.Conflicts, result.Conflicts...)
		if changed {
			commit.Tasks = append(commit.Tasks, result.TaskState)
			if result.DeletedAt != nil {
				deletedParents = append(deletedParents, result.TaskState)
			}
		}
	}
	// A client may delete a parent while offline, unaware of live children
	// created by other clients. These extra updates belong to the same commit.
	for _, parent := range deletedParents {
		children, err := liveChildren(ctx, tx, userID, parent.ID)
		if err != nil {
			return sync.PushResponse{}, err
		}
		for _, child := range children {
			detached := sync.DetachTask(child, deviceID, parent.UpdatedAt)
			detached.ServerSeq = commit.Seq
			if err := writeTask(ctx, tx, userID, detached); err != nil {
				return sync.PushResponse{}, err
			}
			commit.Tasks = append(commit.Tasks, detached)
		}
	}
	if request.Preferences != nil {
		prefs, changed, err := applyPreferences(ctx, tx, userID, deviceID, *request.Preferences, commit.Seq)
		if err != nil {
			return sync.PushResponse{}, err
		}
		response.Preferences = &prefs
		if changed {
			commit.Preferences = &prefs
		}
	}
	if len(commit.Tasks) != 0 || len(commit.Conflicts) != 0 || commit.Preferences != nil {
		slices.SortFunc(commit.Tasks, func(a, b sync.TaskState) int {
			if order := cmp.Compare(b.Granularity, a.Granularity); order != 0 {
				return order
			}
			return cmp.Compare(a.ID, b.ID)
		})
		if err := writeCommit(ctx, tx, userID, commit); err != nil {
			return sync.PushResponse{}, err
		}
		response.LatestSeq = commit.Seq
	}
	return response, nil
}

func applyTask(ctx context.Context, tx *sql.Tx, userID, deviceID string, mutation sync.TaskMutation, seq int64) (sync.TaskResult, bool, error) {
	previous, err := getTask(ctx, tx, userID, mutation.ID)
	if err != nil {
		return sync.TaskResult{}, false, err
	}
	result, _, err := sync.MergeTask(previous, mutation, deviceID)
	if err != nil {
		return sync.TaskResult{}, false, err
	}
	if result.ParentID != nil {
		parent, err := getTask(ctx, tx, userID, *result.ParentID)
		if err != nil {
			return sync.TaskResult{}, false, err
		}
		if parent == nil || parent.Granularity <= result.Granularity {
			return sync.TaskResult{}, false, fmt.Errorf("%w: task %s must reference an existing coarser parent", sync.ErrInvalid, result.ID)
		}
		if result.DeletedAt == nil && parent.DeletedAt != nil {
			result.TaskState = sync.DetachTask(result.TaskState, deviceID, parent.UpdatedAt)
		}
	}
	changed := previous == nil || previous.ServerVersion != result.ServerVersion
	if changed {
		result.ServerSeq = seq
		if err := writeTask(ctx, tx, userID, result.TaskState); err != nil {
			return sync.TaskResult{}, false, err
		}
	}
	return result, changed, nil
}

func applyPreferences(ctx context.Context, tx *sql.Tx, userID, deviceID string, mutation sync.PreferenceMutation, seq int64) (sync.PreferenceState, bool, error) {
	previous, err := getPreferences(ctx, tx, userID)
	if err != nil {
		return sync.PreferenceState{}, false, err
	}
	prefs, changed, err := sync.MergePreferences(previous, mutation, deviceID)
	if err != nil {
		return prefs, false, err
	}
	if changed {
		prefs.ServerSeq = seq
		if err := writePreferences(ctx, tx, userID, prefs); err != nil {
			return sync.PreferenceState{}, false, err
		}
	}
	return prefs, changed, nil
}

func writeCommit(ctx context.Context, tx *sql.Tx, userID string, commit sync.Commit) error {
	payload, err := json.Marshal(commit)
	if err != nil {
		return err
	}
	if len(payload) > maxSyncPayloadBytes {
		return fmt.Errorf("%w: sync commit exceeds 24 MiB; reduce the batch or unlink children before deleting a parent task", sync.ErrInvalid)
	}
	if _, err := tx.ExecContext(ctx, `INSERT INTO user_sync_cursors (user_id, last_seq) VALUES (?, ?)
		ON CONFLICT(user_id) DO UPDATE SET last_seq = excluded.last_seq`, userID, commit.Seq); err != nil {
		return err
	}
	_, err = tx.ExecContext(ctx, `INSERT INTO sync_commits (user_id, seq, commit_json) VALUES (?, ?, ?)`,
		userID, commit.Seq, string(payload))
	return err
}
