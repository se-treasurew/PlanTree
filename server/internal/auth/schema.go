package auth

import (
	"context"
	"database/sql"
	"fmt"
)

const schema = `
CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY NOT NULL,
  username TEXT NOT NULL,
  username_lower TEXT NOT NULL UNIQUE CHECK (username_lower = lower(username)),
  password_hash TEXT NOT NULL,
  email TEXT UNIQUE,
  email_verified_at INTEGER,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  disabled_at INTEGER
);
CREATE UNIQUE INDEX IF NOT EXISTS unique_users_email_lower
ON users (lower(email)) WHERE email IS NOT NULL;
CREATE TABLE IF NOT EXISTS device_sessions (
  id TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL REFERENCES users(id),
  device_id TEXT NOT NULL,
  device_name TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  last_used_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  revoked_at INTEGER
);
CREATE UNIQUE INDEX IF NOT EXISTS unique_active_device_session
ON device_sessions (user_id, device_id) WHERE revoked_at IS NULL;
CREATE TABLE IF NOT EXISTS refresh_tokens (
  token_hash BLOB PRIMARY KEY NOT NULL CHECK (length(token_hash) = 32),
  session_id TEXT NOT NULL REFERENCES device_sessions(id),
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  consumed_at INTEGER
);
CREATE TABLE IF NOT EXISTS email_verification_codes (
  id TEXT PRIMARY KEY NOT NULL,
  email_lower TEXT NOT NULL,
  purpose TEXT NOT NULL CHECK (purpose IN ('register', 'bind_email', 'reset_password')),
  user_id TEXT REFERENCES users(id),
  code_hash BLOB NOT NULL CHECK (length(code_hash) = 32),
  attempts INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  consumed_at INTEGER
);
CREATE INDEX IF NOT EXISTS idx_email_codes_lookup
ON email_verification_codes (email_lower, purpose, expires_at);
CREATE TABLE IF NOT EXISTS admin_users (
  id TEXT PRIMARY KEY NOT NULL,
  username TEXT NOT NULL,
  username_lower TEXT NOT NULL UNIQUE CHECK (username_lower = lower(username)),
  password_hash TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS admin_sessions (
  token_hash BLOB PRIMARY KEY NOT NULL CHECK (length(token_hash) = 32),
  admin_id TEXT NOT NULL REFERENCES admin_users(id),
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  revoked_at INTEGER
);
`

func migrate(ctx context.Context, db *sql.DB) error {
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if _, err := tx.ExecContext(ctx, schema); err != nil {
		return fmt.Errorf("create auth tables: %w", err)
	}
	return tx.Commit()
}
