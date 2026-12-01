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

	"github.com/golang-jwt/jwt/v5"
	"github.com/google/uuid"
)

const tokenIssuer = "plantree-server"
const tokenAudience = "plantree-api"

type accessClaims struct {
	jwt.RegisteredClaims
	SessionID string `json:"sid"`
	DeviceID  string `json:"device_id"`
}

func (service *Service) Authenticate(ctx context.Context, token string) (Identity, error) {
	if len(token) == 0 || len(token) > 2048 {
		return Identity{}, ErrUnauthorized
	}
	claims := &accessClaims{}
	parsed, err := jwt.ParseWithClaims(
		token, claims, func(_ *jwt.Token) (any, error) { return service.secret, nil },
		jwt.WithValidMethods([]string{jwt.SigningMethodHS256.Alg()}),
		jwt.WithExpirationRequired(),
		jwt.WithIssuedAt(),
		jwt.WithIssuer(tokenIssuer),
		jwt.WithAudience(tokenAudience),
		jwt.WithTimeFunc(service.now),
		jwt.WithStrictDecoding(),
	)
	if err != nil || !parsed.Valid || claims.Subject == "" || claims.SessionID == "" ||
		claims.DeviceID == "" || claims.IssuedAt == nil ||
		claims.ExpiresAt.Sub(claims.IssuedAt.Time) != accessLifetime {
		return Identity{}, ErrUnauthorized
	}
	identity := Identity{
		UserID:    claims.Subject,
		DeviceID:  claims.DeviceID,
		SessionID: claims.SessionID,
		ExpiresAt: claims.ExpiresAt.Time,
	}
	if _, err := service.Me(ctx, identity); err != nil {
		return Identity{}, err
	}
	return identity, nil
}

func (service *Service) Refresh(ctx context.Context, token string) (Session, error) {
	hash, valid := refreshHash(token)
	if !valid {
		return Session{}, ErrUnauthorized
	}
	now := service.now().UTC()
	stamp := now.UnixMilli()
	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return Session{}, err
	}
	defer tx.Rollback()

	// Begin with a write, so checking and consuming the token share the same
	// SQLite write lock even if another connection tries to refresh it.
	var sessionID string
	err = tx.QueryRowContext(ctx, `
UPDATE refresh_tokens SET consumed_at = ?
WHERE token_hash = ? AND expires_at > ? AND consumed_at IS NULL
  AND EXISTS (
    SELECT 1 FROM device_sessions
    JOIN users ON users.id = device_sessions.user_id
    WHERE device_sessions.id = refresh_tokens.session_id
      AND device_sessions.revoked_at IS NULL AND device_sessions.expires_at > ?
      AND users.disabled_at IS NULL
  )
RETURNING session_id
`, stamp, hash[:], stamp, stamp).Scan(&sessionID)
	if errors.Is(err, sql.ErrNoRows) {
		if err := revokeReplayedToken(ctx, tx, hash, stamp); err != nil {
			return Session{}, err
		}
		return Session{}, ErrUnauthorized
	}
	if err != nil {
		return Session{}, err
	}

	var user User
	var deviceID string
	var expiresAt int64
	if err := tx.QueryRowContext(ctx, `
SELECT users.id, users.username, users.email, device_sessions.device_id, device_sessions.expires_at
FROM device_sessions JOIN users ON users.id = device_sessions.user_id
WHERE device_sessions.id = ?
`, sessionID).Scan(&user.ID, &user.Username, &user.Email, &deviceID, &expiresAt); err != nil {
		return Session{}, err
	}
	if _, err := tx.ExecContext(ctx, `
UPDATE device_sessions SET last_used_at = ? WHERE id = ?
`, stamp, sessionID); err != nil {
		return Session{}, err
	}
	session, err := service.issueTokens(ctx, tx, user, deviceID, sessionID, now, expiresAt)
	if err != nil {
		return Session{}, err
	}
	if err := tx.Commit(); err != nil {
		return Session{}, err
	}
	return session, nil
}

func revokeReplayedToken(ctx context.Context, tx *sql.Tx, hash [32]byte, now int64) error {
	// A consumed token identifies the session family. A replay invalidates
	// that family's successor and active access tokens without ending sessions
	// for the user's other devices.
	if _, err := tx.ExecContext(ctx, `
UPDATE device_sessions SET revoked_at = ?
WHERE revoked_at IS NULL AND expires_at > ? AND id IN (
  SELECT session_id FROM refresh_tokens
  WHERE token_hash = ? AND expires_at > ? AND consumed_at IS NOT NULL
)
`, now, now, hash[:], now); err != nil {
		return err
	}
	return tx.Commit()
}

func (service *Service) openSession(
	ctx context.Context, tx *sql.Tx, user User, credentials Credentials, now time.Time,
) (Session, error) {
	id, err := uuid.NewV7()
	if err != nil {
		return Session{}, err
	}
	stamp := now.UnixMilli()
	expiresAt := now.Add(sessionLifetime).UnixMilli()
	if _, err := tx.ExecContext(ctx, `
UPDATE device_sessions SET revoked_at = ?
WHERE user_id = ? AND device_id = ? AND revoked_at IS NULL
`, stamp, user.ID, credentials.DeviceID); err != nil {
		return Session{}, err
	}
	result, err := tx.ExecContext(ctx, `
INSERT INTO device_sessions (id, user_id, device_id, device_name, created_at, last_used_at, expires_at)
SELECT ?, users.id, ?, ?, ?, ?, ?
FROM users WHERE users.id = ? AND users.disabled_at IS NULL
`, id.String(), credentials.DeviceID, strings.TrimSpace(credentials.DeviceName), stamp, stamp, expiresAt, user.ID)
	if err != nil {
		return Session{}, err
	}
	count, err := result.RowsAffected()
	if err != nil {
		return Session{}, err
	}
	if count == 0 {
		return Session{}, ErrUnauthorized
	}
	return service.issueTokens(ctx, tx, user, credentials.DeviceID, id.String(), now, expiresAt)
}

func (service *Service) issueTokens(
	ctx context.Context, tx *sql.Tx, user User, deviceID, sessionID string, now time.Time, expiresAt int64,
) (Session, error) {
	raw := make([]byte, 32)
	if _, err := rand.Read(raw); err != nil {
		return Session{}, err
	}
	tokenHash := sha256.Sum256(raw)
	if _, err := tx.ExecContext(ctx, `
INSERT INTO refresh_tokens (token_hash, session_id, created_at, expires_at)
VALUES (?, ?, ?, ?)
`, tokenHash[:], sessionID, now.UnixMilli(), expiresAt); err != nil {
		return Session{}, err
	}

	tokenID, err := uuid.NewRandom()
	if err != nil {
		return Session{}, err
	}
	claims := accessClaims{
		SessionID: sessionID,
		DeviceID:  deviceID,
		RegisteredClaims: jwt.RegisteredClaims{
			Issuer:    tokenIssuer,
			Audience:  jwt.ClaimStrings{tokenAudience},
			Subject:   user.ID,
			ID:        tokenID.String(),
			IssuedAt:  jwt.NewNumericDate(now),
			ExpiresAt: jwt.NewNumericDate(now.Add(accessLifetime)),
		},
	}
	access, err := jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString(service.secret)
	if err != nil {
		return Session{}, err
	}
	return Session{
		User:         user,
		AccessToken:  access,
		ExpiresIn:    int(accessLifetime / time.Second),
		RefreshToken: base64.RawURLEncoding.EncodeToString(raw),
	}, nil
}

func refreshHash(token string) ([32]byte, bool) {
	if len(token) != 43 {
		return [32]byte{}, false
	}
	value, err := base64.RawURLEncoding.Strict().DecodeString(token)
	if err != nil || len(value) != 32 {
		return [32]byte{}, false
	}
	return sha256.Sum256(value), true
}
