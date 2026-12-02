package auth

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"errors"
	"strings"
	"time"

	"github.com/google/uuid"
)

const adminSessionLifetime = 12 * time.Hour

type AdminAccount struct {
	ID       string `json:"id"`
	Username string `json:"username"`
}

type AdminUserRecord struct {
	ID              string  `json:"id"`
	Username        string  `json:"username"`
	Email           *string `json:"email"`
	EmailVerifiedAt *int64  `json:"email_verified_at"`
	CreatedAt       int64   `json:"created_at"`
	UpdatedAt       int64   `json:"updated_at"`
	DisabledAt      *int64  `json:"disabled_at"`
	ActiveSessions  int     `json:"active_sessions"`
	LiveTasks       int     `json:"live_tasks"`
}

type DeviceSessionInfo struct {
	ID         string `json:"id"`
	DeviceID   string `json:"device_id"`
	DeviceName string `json:"device_name"`
	CreatedAt  int64  `json:"created_at"`
	LastUsedAt int64  `json:"last_used_at"`
	ExpiresAt  int64  `json:"expires_at"`
}

type AuthStats struct {
	TotalUsers      int `json:"total_users"`
	ActiveUsers     int `json:"active_users"`
	EmailBoundUsers int `json:"email_bound_users"`
	ActiveSessions  int `json:"active_sessions"`
}

func (service *Service) HasAdmin(ctx context.Context) (bool, error) {
	var count int
	if err := service.db.QueryRowContext(ctx, `SELECT count(*) FROM admin_users`).Scan(&count); err != nil {
		return false, err
	}
	return count > 0, nil
}

// EnsureBootstrapAdmin creates an initial admin account from environment
// configuration only when no admin user exists yet.
func (service *Service) EnsureBootstrapAdmin(ctx context.Context, username, password string) error {
	if strings.TrimSpace(password) == "" {
		return nil
	}
	exists, err := service.HasAdmin(ctx)
	if err != nil || exists {
		return err
	}
	return service.SetAdminPassword(ctx, username, password)
}

func (service *Service) SetAdminPassword(ctx context.Context, username, password string) error {
	username = strings.TrimSpace(username)
	if !usernamePattern.MatchString(username) || !validRegistrationPassword(password) {
		return ErrInvalid
	}
	hash, err := hashPassword(password)
	if err != nil {
		return err
	}
	nowMs := service.now().UTC().UnixMilli()
	id, err := uuid.NewV7()
	if err != nil {
		return err
	}
	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.ExecContext(ctx, `
INSERT INTO admin_users (id, username, username_lower, password_hash, created_at, updated_at)
VALUES (?, ?, lower(?), ?, ?, ?)
ON CONFLICT(username_lower) DO UPDATE SET password_hash = excluded.password_hash, updated_at = excluded.updated_at
`, id.String(), username, username, hash, nowMs, nowMs); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `
UPDATE admin_sessions SET revoked_at = ? WHERE revoked_at IS NULL
`, nowMs); err != nil {
		return err
	}
	return tx.Commit()
}

func (service *Service) AdminLogin(ctx context.Context, username, password string) (string, AdminAccount, error) {
	username = strings.TrimSpace(username)
	if !usernamePattern.MatchString(username) || !validLoginPassword(password) {
		return "", AdminAccount{}, ErrUnauthorized
	}
	var admin AdminAccount
	hash := dummyPassword
	err := service.db.QueryRowContext(ctx, `
SELECT id, username, password_hash FROM admin_users WHERE username_lower = lower(?)
`, username).Scan(&admin.ID, &admin.Username, &hash)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return "", AdminAccount{}, err
	}
	matched, err := checkPassword(password, hash)
	if err != nil {
		return "", AdminAccount{}, err
	}
	if !matched || admin.ID == "" {
		return "", AdminAccount{}, ErrUnauthorized
	}

	raw := make([]byte, 32)
	if _, err := rand.Read(raw); err != nil {
		return "", AdminAccount{}, err
	}
	tokenHash := sha256.Sum256(raw)
	now := service.now().UTC()
	nowMs := now.UnixMilli()
	expiresAt := now.Add(adminSessionLifetime).UnixMilli()
	if _, err := service.db.ExecContext(ctx, `
INSERT INTO admin_sessions (token_hash, admin_id, created_at, expires_at)
VALUES (?, ?, ?, ?)
`, tokenHash[:], admin.ID, nowMs, expiresAt); err != nil {
		return "", AdminAccount{}, err
	}
	return base64.RawURLEncoding.EncodeToString(raw), admin, nil
}

func (service *Service) AuthenticateAdmin(ctx context.Context, token string) (AdminAccount, error) {
	raw, err := base64.RawURLEncoding.DecodeString(strings.TrimSpace(token))
	if err != nil || len(raw) != 32 {
		return AdminAccount{}, ErrUnauthorized
	}
	tokenHash := sha256.Sum256(raw)
	var admin AdminAccount
	err = service.db.QueryRowContext(ctx, `
SELECT admin_users.id, admin_users.username
FROM admin_sessions JOIN admin_users ON admin_users.id = admin_sessions.admin_id
WHERE admin_sessions.token_hash = ? AND admin_sessions.revoked_at IS NULL AND admin_sessions.expires_at > ?
`, tokenHash[:], service.now().UTC().UnixMilli()).Scan(&admin.ID, &admin.Username)
	if errors.Is(err, sql.ErrNoRows) {
		return AdminAccount{}, ErrUnauthorized
	}
	if err != nil {
		return AdminAccount{}, err
	}
	return admin, nil
}

func (service *Service) AdminLogout(ctx context.Context, token string) error {
	raw, err := base64.RawURLEncoding.DecodeString(strings.TrimSpace(token))
	if err != nil || len(raw) != 32 {
		return nil
	}
	tokenHash := sha256.Sum256(raw)
	_, err = service.db.ExecContext(ctx, `
UPDATE admin_sessions SET revoked_at = ? WHERE token_hash = ? AND revoked_at IS NULL
`, service.now().UTC().UnixMilli(), tokenHash[:])
	return err
}

func (service *Service) ChangeAdminPassword(ctx context.Context, adminID, currentPassword, newPassword string) error {
	if !validRegistrationPassword(newPassword) {
		return ErrInvalid
	}
	if !validLoginPassword(currentPassword) {
		return ErrInvalidCurrentPassword
	}
	if currentPassword == newPassword {
		return ErrSamePassword
	}
	var storedHash string
	err := service.db.QueryRowContext(ctx, `SELECT password_hash FROM admin_users WHERE id = ?`, adminID).Scan(&storedHash)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrUnauthorized
	}
	if err != nil {
		return err
	}
	matched, err := checkPassword(currentPassword, storedHash)
	if err != nil {
		return err
	}
	if !matched {
		return ErrInvalidCurrentPassword
	}
	nextHash, err := hashPassword(newPassword)
	if err != nil {
		return err
	}
	nowMs := service.now().UTC().UnixMilli()
	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.ExecContext(ctx, `
UPDATE admin_users SET password_hash = ?, updated_at = ? WHERE id = ?
`, nextHash, nowMs, adminID); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `
UPDATE admin_sessions SET revoked_at = ? WHERE admin_id = ? AND revoked_at IS NULL
`, nowMs, adminID); err != nil {
		return err
	}
	return tx.Commit()
}

func (service *Service) ListUsers(ctx context.Context, query string) ([]AdminUserRecord, error) {
	nowMs := service.now().UTC().UnixMilli()
	filter := "%" + strings.ToLower(strings.TrimSpace(query)) + "%"
	rows, err := service.db.QueryContext(ctx, `
SELECT
  u.id, u.username, u.email, u.email_verified_at, u.created_at, u.updated_at, u.disabled_at,
  (SELECT count(*) FROM device_sessions ds
   WHERE ds.user_id = u.id AND ds.revoked_at IS NULL AND ds.expires_at > ?) AS active_sessions,
  coalesce((SELECT count(*) FROM tasks t WHERE t.user_id = u.id AND t.deleted_at IS NULL), 0) AS live_tasks
FROM users u
WHERE (? = '%%' OR u.username_lower LIKE ? OR lower(coalesce(u.email, '')) LIKE ?)
ORDER BY u.created_at DESC
`, nowMs, filter, filter, filter)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	users := make([]AdminUserRecord, 0)
	for rows.Next() {
		var u AdminUserRecord
		if err := rows.Scan(
			&u.ID, &u.Username, &u.Email, &u.EmailVerifiedAt, &u.CreatedAt, &u.UpdatedAt, &u.DisabledAt,
			&u.ActiveSessions, &u.LiveTasks,
		); err != nil {
			return nil, err
		}
		users = append(users, u)
	}
	return users, rows.Err()
}

func (service *Service) AdminCreateUser(ctx context.Context, username, rawEmail, password string) (User, error) {
	username = strings.TrimSpace(username)
	if !usernamePattern.MatchString(username) || !validRegistrationPassword(password) {
		return User{}, ErrInvalid
	}
	var emailLower string
	if strings.TrimSpace(rawEmail) != "" {
		var ok bool
		emailLower, ok = ValidEmail(rawEmail)
		if !ok {
			return User{}, ErrInvalid
		}
	}
	hash, err := hashPassword(password)
	if err != nil {
		return User{}, err
	}
	userID, err := uuid.NewV7()
	if err != nil {
		return User{}, err
	}
	nowMs := service.now().UTC().UnixMilli()
	var emailVal, verifiedVal any
	user := User{ID: userID.String(), Username: username}
	if emailLower != "" {
		e := emailLower
		user.Email = &e
		emailVal = e
		verifiedVal = nowMs
	}
	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return User{}, err
	}
	defer tx.Rollback()
	var existingUsername int
	if err := tx.QueryRowContext(ctx, `SELECT count(*) FROM users WHERE username_lower = lower(?)`, username).Scan(&existingUsername); err != nil {
		return User{}, err
	}
	if existingUsername > 0 {
		return User{}, ErrUsernameTaken
	}
	if emailLower != "" {
		var existingEmail int
		if err := tx.QueryRowContext(ctx, `SELECT count(*) FROM users WHERE lower(email) = ?`, emailLower).Scan(&existingEmail); err != nil {
			return User{}, err
		}
		if existingEmail > 0 {
			return User{}, ErrEmailTaken
		}
	}
	if _, err := tx.ExecContext(ctx, `
INSERT INTO users (id, username, username_lower, password_hash, email, email_verified_at, created_at, updated_at)
VALUES (?, ?, lower(?), ?, ?, ?, ?, ?)
`, user.ID, user.Username, user.Username, hash, emailVal, verifiedVal, nowMs, nowMs); err != nil {
		return User{}, err
	}
	if err := tx.Commit(); err != nil {
		return User{}, err
	}
	return user, nil
}

func (service *Service) AdminResetUserPassword(ctx context.Context, userID, newPassword string) error {
	if !validRegistrationPassword(newPassword) {
		return ErrInvalid
	}
	nextHash, err := hashPassword(newPassword)
	if err != nil {
		return err
	}
	nowMs := service.now().UTC().UnixMilli()
	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	res, err := tx.ExecContext(ctx, `
UPDATE users SET password_hash = ?, updated_at = ? WHERE id = ?
`, nextHash, nowMs, userID)
	if err != nil {
		return err
	}
	rows, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if rows != 1 {
		return ErrUserNotFound
	}
	if _, err := tx.ExecContext(ctx, `
UPDATE device_sessions SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL
`, nowMs, userID); err != nil {
		return err
	}
	return tx.Commit()
}

func (service *Service) AdminSetUserDisabled(ctx context.Context, userID string, disabled bool) error {
	nowMs := service.now().UTC().UnixMilli()
	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	var disabledVal any
	if disabled {
		disabledVal = nowMs
	}
	res, err := tx.ExecContext(ctx, `
UPDATE users SET disabled_at = ?, updated_at = ? WHERE id = ?
`, disabledVal, nowMs, userID)
	if err != nil {
		return err
	}
	rows, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if rows != 1 {
		return ErrUserNotFound
	}
	if disabled {
		if _, err := tx.ExecContext(ctx, `
UPDATE device_sessions SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL
`, nowMs, userID); err != nil {
			return err
		}
	}
	return tx.Commit()
}

func (service *Service) AdminRevokeUserSessions(ctx context.Context, userID string) (int64, error) {
	nowMs := service.now().UTC().UnixMilli()
	res, err := service.db.ExecContext(ctx, `
UPDATE device_sessions SET revoked_at = ? WHERE user_id = ? AND revoked_at IS NULL
`, nowMs, userID)
	if err != nil {
		return 0, err
	}
	return res.RowsAffected()
}

func (service *Service) AdminListUserSessions(ctx context.Context, userID string) ([]DeviceSessionInfo, error) {
	nowMs := service.now().UTC().UnixMilli()
	rows, err := service.db.QueryContext(ctx, `
SELECT id, device_id, device_name, created_at, last_used_at, expires_at
FROM device_sessions
WHERE user_id = ? AND revoked_at IS NULL AND expires_at > ?
ORDER BY last_used_at DESC
`, userID, nowMs)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	sessions := make([]DeviceSessionInfo, 0)
	for rows.Next() {
		var s DeviceSessionInfo
		if err := rows.Scan(&s.ID, &s.DeviceID, &s.DeviceName, &s.CreatedAt, &s.LastUsedAt, &s.ExpiresAt); err != nil {
			return nil, err
		}
		sessions = append(sessions, s)
	}
	return sessions, rows.Err()
}

func (service *Service) AdminRevokeSession(ctx context.Context, sessionID string) error {
	nowMs := service.now().UTC().UnixMilli()
	_, err := service.db.ExecContext(ctx, `
UPDATE device_sessions SET revoked_at = ? WHERE id = ? AND revoked_at IS NULL
`, nowMs, sessionID)
	return err
}

func (service *Service) Stats(ctx context.Context) (AuthStats, error) {
	nowMs := service.now().UTC().UnixMilli()
	var s AuthStats
	err := service.db.QueryRowContext(ctx, `
SELECT
  (SELECT count(*) FROM users),
  (SELECT count(*) FROM users WHERE disabled_at IS NULL),
  (SELECT count(*) FROM users WHERE email IS NOT NULL AND email_verified_at IS NOT NULL),
  (SELECT count(*) FROM device_sessions WHERE revoked_at IS NULL AND expires_at > ?)
`, nowMs).Scan(&s.TotalUsers, &s.ActiveUsers, &s.EmailBoundUsers, &s.ActiveSessions)
	return s, err
}

func (service *Service) PruneExpired(ctx context.Context) (int64, error) {
	now := service.now().UTC()
	nowMs := now.UnixMilli()
	tokenCutoff := now.Add(-7 * 24 * time.Hour).UnixMilli()
	codeCutoff := now.Add(-24 * time.Hour).UnixMilli()
	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback()
	var total int64
	queries := []struct {
		sql  string
		args []any
	}{
		{`DELETE FROM refresh_tokens WHERE expires_at < ? OR (consumed_at IS NOT NULL AND consumed_at < ?)`, []any{tokenCutoff, tokenCutoff}},
		{`DELETE FROM email_verification_codes WHERE expires_at < ? OR (consumed_at IS NOT NULL AND consumed_at < ?)`, []any{codeCutoff, codeCutoff}},
		{`DELETE FROM admin_sessions WHERE expires_at < ? OR (revoked_at IS NOT NULL AND revoked_at < ?)`, []any{nowMs, tokenCutoff}},
	}
	for _, q := range queries {
		res, err := tx.ExecContext(ctx, q.sql, q.args...)
		if err != nil {
			return 0, err
		}
		n, _ := res.RowsAffected()
		total += n
	}
	if err := tx.Commit(); err != nil {
		return 0, err
	}
	return total, nil
}
