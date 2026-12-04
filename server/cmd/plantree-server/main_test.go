package main

import (
	"database/sql"
	"errors"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/se-treasurew/PlanTree/server/internal/auth"
	"github.com/se-treasurew/PlanTree/server/internal/store"
	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

func TestRotateSyncEpochRestoresAtomically(t *testing.T) {
	ctx := t.Context()
	db, err := store.Open(ctx, filepath.Join(t.TempDir(), "plantree.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	authentication, err := auth.New(ctx, db, []byte(strings.Repeat("t", 32)))
	if err != nil {
		t.Fatal(err)
	}
	storage, err := store.New(ctx, db)
	if err != nil {
		t.Fatal(err)
	}

	const password = "Test-password-2026!"
	const email = "restore@example.test"
	const deviceID = "restore-device"
	registrationCode, err := authentication.IssueEmailCode(ctx, email, auth.PurposeRegister, "")
	if err != nil {
		t.Fatal(err)
	}
	session, err := authentication.Register(ctx, auth.Credentials{
		Username: "restore_user", Password: password, Email: email, EmailCode: registrationCode,
		DeviceID: deviceID, DeviceName: "Restore test device",
	})
	if err != nil {
		t.Fatal(err)
	}
	resetCode, err := authentication.IssueEmailCode(ctx, email, auth.PurposeResetPassword, "")
	if err != nil {
		t.Fatal(err)
	}
	if err := authentication.SetAdminPassword(ctx, "restore_admin", password); err != nil {
		t.Fatal(err)
	}
	adminCookie, _, err := authentication.AdminLogin(ctx, "restore_admin", password)
	if err != nil {
		t.Fatal(err)
	}
	epoch, err := storage.Identity(ctx)
	if err != nil {
		t.Fatal(err)
	}
	now := time.Now().UnixMilli()
	task := sync.Task{
		ID: "restore-task", Title: "Restored task", Granularity: 4,
		PeriodKey: "2026", OriginalPeriodKey: "2026", CreatedAt: now, UpdatedAt: now,
	}
	if _, err := storage.Push(ctx, session.User.ID, deviceID, sync.PushRequest{
		BatchID: uuid.Must(uuid.NewV7()).String(), DeviceID: deviceID, Epoch: epoch,
		Tasks: []sync.TaskMutation{{Task: task}},
	}); err != nil {
		t.Fatal(err)
	}

	// The receipt is deleted last, after auth rows and the epoch have changed.
	if _, err := db.ExecContext(ctx, `CREATE TRIGGER fail_restore BEFORE DELETE ON processed_sync_batches
		BEGIN SELECT RAISE(ABORT, 'test restore failure'); END`); err != nil {
		t.Fatal(err)
	}
	if err := maintenance(ctx, []string{"rotate-sync-epoch"}, db, authentication); err == nil || !strings.Contains(err.Error(), "test restore failure") {
		t.Fatalf("expected injected restore failure, got %v", err)
	}
	if actual, err := storage.Identity(ctx); err != nil || actual != epoch {
		t.Fatalf("failed restore changed epoch to %q: %v", actual, err)
	}
	if _, err := authentication.Authenticate(ctx, session.AccessToken); err != nil {
		t.Fatalf("failed restore revoked device: %v", err)
	}
	if _, err := authentication.AuthenticateAdmin(ctx, adminCookie); err != nil {
		t.Fatalf("failed restore revoked admin: %v", err)
	}
	var consumed sql.NullInt64
	if err := db.QueryRowContext(ctx, `SELECT consumed_at FROM email_verification_codes WHERE email_lower = ? AND purpose = ?`, email, auth.PurposeResetPassword).Scan(&consumed); err != nil || consumed.Valid {
		t.Fatalf("failed restore consumed reset code: %v, %v", consumed, err)
	}
	if stats, err := storage.Stats(ctx); err != nil || stats.ProcessedBatches != 1 {
		t.Fatalf("failed restore changed receipts: %+v, %v", stats, err)
	}

	if _, err := db.ExecContext(ctx, `DROP TRIGGER fail_restore`); err != nil {
		t.Fatal(err)
	}
	if err := maintenance(ctx, []string{"rotate-sync-epoch"}, db, authentication); err != nil {
		t.Fatal(err)
	}
	next, err := storage.Identity(ctx)
	if err != nil || next == epoch {
		t.Fatalf("expected a new epoch, got %q: %v", next, err)
	}
	if _, err := authentication.Authenticate(ctx, session.AccessToken); !errors.Is(err, auth.ErrUnauthorized) {
		t.Fatalf("expected restored access token rejection, got %v", err)
	}
	if _, err := authentication.Refresh(ctx, session.RefreshToken); !errors.Is(err, auth.ErrUnauthorized) {
		t.Fatalf("expected restored refresh token rejection, got %v", err)
	}
	if _, err := authentication.AuthenticateAdmin(ctx, adminCookie); !errors.Is(err, auth.ErrUnauthorized) {
		t.Fatalf("expected restored admin cookie rejection, got %v", err)
	}
	if err := authentication.ResetPasswordByEmail(ctx, email, resetCode, "Replacement-test-password-2026!"); !errors.Is(err, auth.ErrInvalidCode) {
		t.Fatalf("expected restored password reset code rejection, got %v", err)
	}
	if _, err := authentication.IssueEmailCode(ctx, email, auth.PurposeResetPassword, ""); !errors.Is(err, auth.ErrCodeCooldown) {
		t.Fatalf("expected preserved email cooldown, got %v", err)
	}
	if stats, err := storage.Stats(ctx); err != nil || stats.ProcessedBatches != 0 {
		t.Fatalf("expected cleared receipts: %+v, %v", stats, err)
	}
	if _, err := storage.Pull(ctx, session.User.ID, epoch, 0, 100); !errors.Is(err, store.ErrEpochMismatch) {
		t.Fatalf("expected old epoch rejection, got %v", err)
	}
	page, err := storage.Pull(ctx, session.User.ID, next, 0, 100)
	if err != nil || page.NextSeq != 1 || len(page.Commits) != 1 || len(page.Commits[0].Tasks) != 1 || page.Commits[0].Tasks[0].ID != task.ID {
		t.Fatalf("expected task history to replay under new epoch: %+v, %v", page, err)
	}
}
