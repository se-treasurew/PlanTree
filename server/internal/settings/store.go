package settings

import (
	"context"
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"errors"
	"fmt"
	"io"
	"strconv"
	"strings"
	"time"

	"github.com/se-treasurew/PlanTree/server/internal/mail"
)

const (
	keyAllowRegistration = "allow_registration"
	keyRequireEmail      = "require_email_verification"
	keySiteName          = "site_name"
	keySMTPHost          = "smtp_host"
	keySMTPPort          = "smtp_port"
	keySMTPUsername      = "smtp_username"
	keySMTPPasswordEnc   = "smtp_password_enc"
	keySMTPFromAddress   = "smtp_from_address"
	keySMTPFromName      = "smtp_from_name"
	keySMTPTLSMode       = "smtp_tls_mode"
)

const schema = `
CREATE TABLE IF NOT EXISTS server_settings (
  key TEXT PRIMARY KEY NOT NULL,
  value TEXT NOT NULL,
  updated_at INTEGER NOT NULL
);
`

type Runtime struct {
	AllowRegistration        bool
	RequireEmailVerification bool
	SiteName                 string
	SMTP                     mail.Config
}

type UpdatePatch struct {
	AllowRegistration        *bool
	RequireEmailVerification *bool
	SiteName                 *string
	SMTP                     *SMTPPatch
}

type SMTPPatch struct {
	Host          string `json:"host"`
	Port          int    `json:"port"`
	Username      string `json:"username"`
	Password      string `json:"password"`
	ClearPassword bool   `json:"clear_password"`
	FromAddress   string `json:"from_address"`
	FromName      string `json:"from_name"`
	TLSMode       string `json:"tls_mode"`
}

type Store struct {
	db       *sql.DB
	defaults Runtime
	key      [32]byte
	now      func() time.Time
}

func New(ctx context.Context, db *sql.DB, masterSecret []byte, defaults Runtime) (*Store, error) {
	if len(masterSecret) < 32 {
		return nil, errors.New("master secret must be at least 32 bytes")
	}
	if _, err := db.ExecContext(ctx, schema); err != nil {
		return nil, fmt.Errorf("create server_settings table: %w", err)
	}
	if strings.TrimSpace(defaults.SiteName) == "" {
		defaults.SiteName = "PlanTree"
	}
	defaults.SMTP = defaults.SMTP.Normalized()
	h := sha256.New()
	h.Write([]byte("plantree-server-settings-aes256gcm-v1:"))
	h.Write(masterSecret)
	var key [32]byte
	copy(key[:], h.Sum(nil))
	return &Store{db: db, defaults: defaults, key: key, now: time.Now}, nil
}

func (s *Store) Get(ctx context.Context) (Runtime, error) {
	return s.load(ctx, s.db)
}

type settingsQueryer interface {
	QueryContext(context.Context, string, ...any) (*sql.Rows, error)
}

func (s *Store) load(ctx context.Context, source settingsQueryer) (Runtime, error) {
	rows, err := source.QueryContext(ctx, `SELECT key, value FROM server_settings`)
	if err != nil {
		return Runtime{}, err
	}
	defer rows.Close()
	values := make(map[string]string)
	for rows.Next() {
		var k, v string
		if err := rows.Scan(&k, &v); err != nil {
			return Runtime{}, err
		}
		values[k] = v
	}
	if err := rows.Err(); err != nil {
		return Runtime{}, err
	}

	out := s.defaults
	if v, ok := values[keyAllowRegistration]; ok {
		if b, err := strconv.ParseBool(v); err == nil {
			out.AllowRegistration = b
		}
	}
	if v, ok := values[keyRequireEmail]; ok {
		if b, err := strconv.ParseBool(v); err == nil {
			out.RequireEmailVerification = b
		}
	}
	if v, ok := values[keySiteName]; ok && strings.TrimSpace(v) != "" {
		out.SiteName = strings.TrimSpace(v)
	}
	if v, ok := values[keySMTPHost]; ok {
		out.SMTP.Host = v
	}
	if v, ok := values[keySMTPPort]; ok {
		if p, err := strconv.Atoi(v); err == nil {
			out.SMTP.Port = p
		}
	}
	if v, ok := values[keySMTPUsername]; ok {
		out.SMTP.Username = v
	}
	if v, ok := values[keySMTPPasswordEnc]; ok {
		if v == "" {
			out.SMTP.Password = ""
		} else {
			plain, err := s.decrypt(v)
			if err != nil {
				return Runtime{}, fmt.Errorf("decrypt stored SMTP password: %w", err)
			}
			out.SMTP.Password = plain
		}
	}
	if v, ok := values[keySMTPFromAddress]; ok {
		out.SMTP.FromAddress = v
	}
	if v, ok := values[keySMTPFromName]; ok {
		out.SMTP.FromName = v
	}
	if v, ok := values[keySMTPTLSMode]; ok {
		out.SMTP.TLSMode = v
	}
	out.SMTP = out.SMTP.Normalized()
	return out, nil
}

func (s *Store) Update(ctx context.Context, patch UpdatePatch) (Runtime, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return Runtime{}, err
	}
	defer tx.Rollback()
	current, err := s.load(ctx, tx)
	if err != nil {
		return Runtime{}, err
	}
	next := current
	if patch.AllowRegistration != nil {
		next.AllowRegistration = *patch.AllowRegistration
	}
	if patch.RequireEmailVerification != nil {
		next.RequireEmailVerification = *patch.RequireEmailVerification
	}
	if patch.SiteName != nil {
		trimmed := strings.TrimSpace(*patch.SiteName)
		if trimmed == "" || len(trimmed) > 64 || strings.ContainsAny(trimmed, "\r\n") {
			return Runtime{}, errors.New("site_name must be 1..64 characters without newlines")
		}
		next.SiteName = trimmed
	}
	if patch.SMTP != nil {
		password := current.SMTP.Password
		if patch.SMTP.ClearPassword {
			password = ""
		} else if patch.SMTP.Password != "" {
			password = patch.SMTP.Password
		}
		candidate := mail.Config{
			Host:        patch.SMTP.Host,
			Port:        patch.SMTP.Port,
			Username:    patch.SMTP.Username,
			Password:    password,
			FromAddress: patch.SMTP.FromAddress,
			FromName:    patch.SMTP.FromName,
			TLSMode:     patch.SMTP.TLSMode,
		}
		if err := candidate.Validate(); err != nil {
			return Runtime{}, err
		}
		next.SMTP = candidate.Normalized()
	}

	encPassword := ""
	if next.SMTP.Password != "" {
		encPassword, err = s.encrypt(next.SMTP.Password)
		if err != nil {
			return Runtime{}, err
		}
	}

	now := s.now().UTC().UnixMilli()
	entries := map[string]string{
		keyAllowRegistration: strconv.FormatBool(next.AllowRegistration),
		keyRequireEmail:      strconv.FormatBool(next.RequireEmailVerification),
		keySiteName:          next.SiteName,
		keySMTPHost:          next.SMTP.Host,
		keySMTPPort:          strconv.Itoa(next.SMTP.Port),
		keySMTPUsername:      next.SMTP.Username,
		keySMTPPasswordEnc:   encPassword,
		keySMTPFromAddress:   next.SMTP.FromAddress,
		keySMTPFromName:      next.SMTP.FromName,
		keySMTPTLSMode:       next.SMTP.TLSMode,
	}

	for k, v := range entries {
		if _, err := tx.ExecContext(ctx, `
INSERT INTO server_settings (key, value, updated_at) VALUES (?, ?, ?)
ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at
`, k, v, now); err != nil {
			return Runtime{}, err
		}
	}
	if err := tx.Commit(); err != nil {
		return Runtime{}, err
	}
	return next, nil
}

func (s *Store) encrypt(plain string) (string, error) {
	block, err := aes.NewCipher(s.key[:])
	if err != nil {
		return "", err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return "", err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return "", err
	}
	sealed := gcm.Seal(nonce, nonce, []byte(plain), nil)
	return base64.StdEncoding.EncodeToString(sealed), nil
}

func (s *Store) decrypt(encoded string) (string, error) {
	raw, err := base64.StdEncoding.DecodeString(encoded)
	if err != nil {
		return "", err
	}
	block, err := aes.NewCipher(s.key[:])
	if err != nil {
		return "", err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return "", err
	}
	if len(raw) < gcm.NonceSize() {
		return "", errors.New("truncated ciphertext")
	}
	nonce, ciphertext := raw[:gcm.NonceSize()], raw[gcm.NonceSize():]
	plain, err := gcm.Open(nil, nonce, ciphertext, nil)
	if err != nil {
		return "", err
	}
	return string(plain), nil
}
