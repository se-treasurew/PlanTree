package auth

import (
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"errors"
	"fmt"
	"math/big"
	netmail "net/mail"
	"strings"
	"time"
	"unicode"

	"github.com/google/uuid"
)

const (
	PurposeRegister      = "register"
	PurposeBindEmail     = "bind_email"
	PurposeResetPassword = "reset_password"

	emailCodeTTL    = 10 * time.Minute
	emailCodeCool   = 60 * time.Second
	maxCodeAttempts = 5
)

func ValidEmail(raw string) (string, bool) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" || len(trimmed) > 254 {
		return "", false
	}
	for _, r := range trimmed {
		if unicode.IsControl(r) || unicode.IsSpace(r) {
			return "", false
		}
	}
	parsed, err := netmail.ParseAddress(trimmed)
	if err != nil || parsed.Address != trimmed {
		return "", false
	}
	lower := strings.ToLower(trimmed)
	at := strings.LastIndex(lower, "@")
	if at <= 0 || at >= len(lower)-1 {
		return "", false
	}
	domain := lower[at+1:]
	if !strings.Contains(domain, ".") || strings.HasPrefix(domain, ".") || strings.HasSuffix(domain, ".") || strings.Contains(domain, "..") {
		return "", false
	}
	return lower, true
}

func validPurpose(purpose string) bool {
	switch purpose {
	case PurposeRegister, PurposeBindEmail, PurposeResetPassword:
		return true
	default:
		return false
	}
}

func (service *Service) hashCode(id, emailLower, purpose, code string) []byte {
	mac := hmac.New(sha256.New, service.secret)
	mac.Write([]byte("plantree-email-code-v1:"))
	mac.Write([]byte(id))
	mac.Write([]byte{0})
	mac.Write([]byte(emailLower))
	mac.Write([]byte{0})
	mac.Write([]byte(purpose))
	mac.Write([]byte{0})
	mac.Write([]byte(code))
	return mac.Sum(nil)
}

func generateSixDigitCode() (string, error) {
	n, err := rand.Int(rand.Reader, big.NewInt(1_000_000))
	if err != nil {
		return "", err
	}
	return fmt.Sprintf("%06d", n.Int64()), nil
}

// IssueEmailCode generates and stores a single-use 6-digit verification code.
// Caller is responsible for delivering the returned code via SMTP.
func (service *Service) IssueEmailCode(ctx context.Context, rawEmail, purpose, userID string) (string, error) {
	emailLower, ok := ValidEmail(rawEmail)
	if !ok || !validPurpose(purpose) {
		return "", ErrInvalid
	}
	if purpose == PurposeBindEmail && userID == "" {
		return "", ErrUnauthorized
	}

	now := service.now().UTC()
	nowMs := now.UnixMilli()
	coolCutoff := now.Add(-emailCodeCool).UnixMilli()

	var recent int
	if err := service.db.QueryRowContext(ctx, `
SELECT count(*) FROM email_verification_codes
WHERE email_lower = ? AND purpose = ? AND created_at > ?
`, emailLower, purpose, coolCutoff).Scan(&recent); err != nil {
		return "", err
	}
	if recent > 0 {
		return "", ErrCodeCooldown
	}

	switch purpose {
	case PurposeRegister:
		var exists int
		if err := service.db.QueryRowContext(ctx, `
SELECT count(*) FROM users WHERE lower(email) = ?
`, emailLower).Scan(&exists); err != nil {
			return "", err
		}
		if exists > 0 {
			return "", ErrEmailTaken
		}
	case PurposeBindEmail:
		var currentEmail sql.NullString
		var disabledAt sql.NullInt64
		err := service.db.QueryRowContext(ctx, `
SELECT email, disabled_at FROM users WHERE id = ?
`, userID).Scan(&currentEmail, &disabledAt)
		if errors.Is(err, sql.ErrNoRows) || disabledAt.Valid {
			return "", ErrUnauthorized
		}
		if err != nil {
			return "", err
		}
		if currentEmail.Valid && currentEmail.String != "" {
			return "", ErrEmailAlreadyBound
		}
		var exists int
		if err := service.db.QueryRowContext(ctx, `
SELECT count(*) FROM users WHERE lower(email) = ?
`, emailLower).Scan(&exists); err != nil {
			return "", err
		}
		if exists > 0 {
			return "", ErrEmailTaken
		}
	case PurposeResetPassword:
		var targetID string
		err := service.db.QueryRowContext(ctx, `
SELECT id FROM users
WHERE lower(email) = ? AND email_verified_at IS NOT NULL AND disabled_at IS NULL
`, emailLower).Scan(&targetID)
		if errors.Is(err, sql.ErrNoRows) {
			return "", ErrUserNotFound
		}
		if err != nil {
			return "", err
		}
		userID = targetID
	}

	code, err := generateSixDigitCode()
	if err != nil {
		return "", err
	}
	id, err := uuid.NewV7()
	if err != nil {
		return "", err
	}
	hash := service.hashCode(id.String(), emailLower, purpose, code)
	expiresAt := now.Add(emailCodeTTL).UnixMilli()

	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return "", err
	}
	defer tx.Rollback()
	if _, err := tx.ExecContext(ctx, `
UPDATE email_verification_codes SET consumed_at = ?
WHERE email_lower = ? AND purpose = ? AND consumed_at IS NULL
`, nowMs, emailLower, purpose); err != nil {
		return "", err
	}
	var nullableUser any
	if userID != "" {
		nullableUser = userID
	}
	if _, err := tx.ExecContext(ctx, `
INSERT INTO email_verification_codes
  (id, email_lower, purpose, user_id, code_hash, attempts, created_at, expires_at)
VALUES (?, ?, ?, ?, ?, 0, ?, ?)
`, id.String(), emailLower, purpose, nullableUser, hash, nowMs, expiresAt); err != nil {
		return "", err
	}
	if err := tx.Commit(); err != nil {
		return "", err
	}
	return code, nil
}

// verifyEmailCodeCandidate checks the latest active code outside the caller's
// write transaction so failed attempt counts persist even when verification fails.
func (service *Service) verifyEmailCodeCandidate(
	ctx context.Context, emailLower, purpose, expectedUserID, rawCode string, nowMs int64,
) (string, error) {
	code := strings.TrimSpace(rawCode)
	if len(code) != 6 {
		return "", ErrInvalidCode
	}
	var id string
	var storedHash []byte
	var storedUser sql.NullString
	var attempts int
	err := service.db.QueryRowContext(ctx, `
SELECT id, code_hash, user_id, attempts
FROM email_verification_codes
WHERE email_lower = ? AND purpose = ? AND consumed_at IS NULL AND expires_at > ?
ORDER BY created_at DESC LIMIT 1
`, emailLower, purpose, nowMs).Scan(&id, &storedHash, &storedUser, &attempts)
	if errors.Is(err, sql.ErrNoRows) {
		return "", ErrInvalidCode
	}
	if err != nil {
		return "", err
	}
	if expectedUserID != "" && (!storedUser.Valid || storedUser.String != expectedUserID) {
		return "", ErrInvalidCode
	}
	if attempts >= maxCodeAttempts {
		_, _ = service.db.ExecContext(ctx, `
UPDATE email_verification_codes SET consumed_at = ? WHERE id = ? AND consumed_at IS NULL
`, nowMs, id)
		return "", ErrInvalidCode
	}
	expected := service.hashCode(id, emailLower, purpose, code)
	if !hmac.Equal(storedHash, expected) {
		nextAttempts := attempts + 1
		if nextAttempts >= maxCodeAttempts {
			_, _ = service.db.ExecContext(ctx, `
UPDATE email_verification_codes SET attempts = ?, consumed_at = ? WHERE id = ? AND consumed_at IS NULL
`, nextAttempts, nowMs, id)
		} else {
			_, _ = service.db.ExecContext(ctx, `
UPDATE email_verification_codes SET attempts = ? WHERE id = ? AND consumed_at IS NULL
`, nextAttempts, id)
		}
		return "", ErrInvalidCode
	}
	return id, nil
}

func consumeEmailCodeTx(ctx context.Context, tx *sql.Tx, id string, nowMs int64) error {
	result, err := tx.ExecContext(ctx, `
UPDATE email_verification_codes SET consumed_at = ?
WHERE id = ? AND consumed_at IS NULL AND expires_at > ? AND attempts < ?
`, nowMs, id, nowMs, maxCodeAttempts)
	if err != nil {
		return err
	}
	rows, err := result.RowsAffected()
	if err != nil {
		return err
	}
	if rows != 1 {
		return ErrInvalidCode
	}
	return nil
}
