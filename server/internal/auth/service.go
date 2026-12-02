package auth

import (
	"context"
	"database/sql"
	"errors"
	"regexp"
	"strings"
	"time"
	"unicode"
	"unicode/utf8"

	"github.com/google/uuid"
)

var (
	ErrInvalid                = errors.New("invalid credentials or device")
	ErrUnauthorized           = errors.New("unauthorized")
	ErrUsernameTaken          = errors.New("username already in use")
	ErrEmailTaken             = errors.New("email already in use")
	ErrEmailAlreadyBound      = errors.New("account already has a bound email")
	ErrEmailRequired          = errors.New("verified email is required for registration")
	ErrInvalidCode            = errors.New("invalid or expired verification code")
	ErrCodeCooldown           = errors.New("verification code requested too recently")
	ErrInvalidCurrentPassword = errors.New("current password is incorrect")
	ErrSamePassword           = errors.New("new password must differ from current password")
	ErrUserNotFound           = errors.New("user not found")
)

const (
	accessLifetime  = 15 * time.Minute
	sessionLifetime = 30 * 24 * time.Hour
)

var (
	usernamePattern = regexp.MustCompile(`^[a-zA-Z0-9_]{3,32}$`)
	deviceIDPattern = regexp.MustCompile(`^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,127}$`)
)

type Credentials struct {
	Username   string `json:"username"`
	Identifier string `json:"identifier,omitempty"`
	Email      string `json:"email,omitempty"`
	EmailCode  string `json:"email_code,omitempty"`
	Password   string `json:"password"`
	DeviceID   string `json:"device_id"`
	DeviceName string `json:"device_name"`
}

type Identity struct {
	UserID    string
	DeviceID  string
	SessionID string
	ExpiresAt time.Time
}

type User struct {
	ID       string  `json:"id"`
	Username string  `json:"username"`
	Email    *string `json:"email"`
}

type Session struct {
	User         User   `json:"user"`
	AccessToken  string `json:"access_token"`
	ExpiresIn    int    `json:"expires_in"`
	RefreshToken string `json:"refresh_token"`
}

type Service struct {
	db     *sql.DB
	secret []byte
	now    func() time.Time
}

func New(ctx context.Context, db *sql.DB, secret []byte) (*Service, error) {
	if len(secret) < 32 {
		return nil, errors.New("JWT secret must contain at least 32 bytes")
	}
	if err := migrate(ctx, db); err != nil {
		return nil, err
	}
	return &Service{db: db, secret: append([]byte(nil), secret...), now: time.Now}, nil
}

func (service *Service) Register(ctx context.Context, credentials Credentials) (Session, error) {
	return service.RegisterWithPolicy(ctx, credentials, false)
}

func (service *Service) RegisterWithPolicy(ctx context.Context, credentials Credentials, requireEmail bool) (Session, error) {
	if !validRegisterInput(credentials) || !validDevice(credentials) {
		return Session{}, ErrInvalid
	}
	now := service.now().UTC()
	nowMs := now.UnixMilli()

	var emailLower string
	var emailCodeID string
	rawEmail := strings.TrimSpace(credentials.Email)
	if requireEmail || rawEmail != "" {
		if rawEmail == "" {
			return Session{}, ErrEmailRequired
		}
		var ok bool
		emailLower, ok = ValidEmail(rawEmail)
		if !ok {
			return Session{}, ErrInvalid
		}
		var err error
		emailCodeID, err = service.verifyEmailCodeCandidate(
			ctx, emailLower, PurposeRegister, "", credentials.EmailCode, nowMs,
		)
		if err != nil {
			return Session{}, err
		}
	}

	hash, err := hashPassword(credentials.Password)
	if err != nil {
		return Session{}, err
	}
	userID, err := uuid.NewV7()
	if err != nil {
		return Session{}, err
	}
	user := User{ID: userID.String(), Username: credentials.Username}
	var emailVal any
	var verifiedVal any
	if emailLower != "" {
		e := emailLower
		user.Email = &e
		emailVal = e
		verifiedVal = nowMs
	}

	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return Session{}, err
	}
	defer tx.Rollback()

	if emailCodeID != "" {
		if err := consumeEmailCodeTx(ctx, tx, emailCodeID, nowMs); err != nil {
			return Session{}, err
		}
	}
	var existingUsername int
	if err := tx.QueryRowContext(ctx, `SELECT count(*) FROM users WHERE username_lower = lower(?)`, user.Username).Scan(&existingUsername); err != nil {
		return Session{}, err
	}
	if existingUsername > 0 {
		return Session{}, ErrUsernameTaken
	}
	if emailLower != "" {
		var existingEmail int
		if err := tx.QueryRowContext(ctx, `SELECT count(*) FROM users WHERE lower(email) = ?`, emailLower).Scan(&existingEmail); err != nil {
			return Session{}, err
		}
		if existingEmail > 0 {
			return Session{}, ErrEmailTaken
		}
	}

	if _, err := tx.ExecContext(ctx, `
INSERT INTO users (id, username, username_lower, password_hash, email, email_verified_at, created_at, updated_at)
VALUES (?, ?, lower(?), ?, ?, ?, ?, ?)
`, user.ID, user.Username, user.Username, hash, emailVal, verifiedVal, nowMs, nowMs); err != nil {
		if strings.Contains(strings.ToLower(err.Error()), "email") {
			return Session{}, ErrEmailTaken
		}
		if strings.Contains(strings.ToLower(err.Error()), "username") {
			return Session{}, ErrUsernameTaken
		}
		return Session{}, err
	}

	session, err := service.openSession(ctx, tx, user, credentials, now)
	if err != nil {
		return Session{}, err
	}
	if err := tx.Commit(); err != nil {
		return Session{}, err
	}
	return session, nil
}

func (service *Service) Login(ctx context.Context, credentials Credentials) (Session, error) {
	if !validDevice(credentials) {
		return Session{}, ErrInvalid
	}
	identifier := strings.TrimSpace(credentials.Identifier)
	if identifier == "" {
		identifier = strings.TrimSpace(credentials.Username)
	}
	if !validLoginPassword(credentials.Password) || identifier == "" {
		return Session{}, ErrUnauthorized
	}

	var user User
	hash := dummyPassword
	var err error
	if strings.Contains(identifier, "@") {
		emailLower, ok := ValidEmail(identifier)
		if !ok {
			return Session{}, ErrUnauthorized
		}
		err = service.db.QueryRowContext(ctx, `
SELECT id, username, email, password_hash
FROM users WHERE lower(email) = ? AND email_verified_at IS NOT NULL AND disabled_at IS NULL
`, emailLower).Scan(&user.ID, &user.Username, &user.Email, &hash)
	} else {
		if !usernamePattern.MatchString(identifier) {
			return Session{}, ErrUnauthorized
		}
		err = service.db.QueryRowContext(ctx, `
SELECT id, username, email, password_hash
FROM users WHERE username_lower = lower(?) AND disabled_at IS NULL
`, identifier).Scan(&user.ID, &user.Username, &user.Email, &hash)
	}
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return Session{}, err
	}
	valid, err := checkPassword(credentials.Password, hash)
	if err != nil {
		return Session{}, err
	}
	if !valid || user.ID == "" {
		return Session{}, ErrUnauthorized
	}

	now := service.now().UTC()
	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return Session{}, err
	}
	defer tx.Rollback()
	session, err := service.openSession(ctx, tx, user, credentials, now)
	if err != nil {
		return Session{}, err
	}
	if err := tx.Commit(); err != nil {
		return Session{}, err
	}
	return session, nil
}

// ChangePassword verifies currentPassword, updates the password hash, and
// revokes ALL active sessions for the user (including the calling device).
func (service *Service) ChangePassword(ctx context.Context, identity Identity, currentPassword, newPassword string) error {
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
	err := service.db.QueryRowContext(ctx, `
SELECT users.password_hash
FROM users JOIN device_sessions ON users.id = device_sessions.user_id
WHERE users.id = ? AND users.disabled_at IS NULL
  AND device_sessions.id = ? AND device_sessions.device_id = ?
  AND device_sessions.revoked_at IS NULL AND device_sessions.expires_at > ?
`, identity.UserID, identity.SessionID, identity.DeviceID, service.now().UTC().UnixMilli()).Scan(&storedHash)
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
	res, err := tx.ExecContext(ctx, `
UPDATE users SET password_hash = ?, updated_at = ?
WHERE id = ? AND password_hash = ? AND disabled_at IS NULL
`, nextHash, nowMs, identity.UserID, storedHash)
	if err != nil {
		return err
	}
	affected, err := res.RowsAffected()
	if err != nil {
		return err
	}
	if affected != 1 {
		return ErrUnauthorized
	}
	if _, err := tx.ExecContext(ctx, `
UPDATE device_sessions SET revoked_at = ?
WHERE user_id = ? AND revoked_at IS NULL
`, nowMs, identity.UserID); err != nil {
		return err
	}
	return tx.Commit()
}

// BindEmail verifies currentPassword and a single-use email code, then binds
// the verified email address to an existing legacy account without an email.
func (service *Service) BindEmail(ctx context.Context, identity Identity, rawEmail, code, currentPassword string) (User, error) {
	emailLower, ok := ValidEmail(rawEmail)
	if !ok {
		return User{}, ErrInvalid
	}
	if !validLoginPassword(currentPassword) {
		return User{}, ErrInvalidCurrentPassword
	}
	nowMs := service.now().UTC().UnixMilli()

	var user User
	var storedHash string
	err := service.db.QueryRowContext(ctx, `
SELECT users.id, users.username, users.email, users.password_hash
FROM users JOIN device_sessions ON users.id = device_sessions.user_id
WHERE users.id = ? AND users.disabled_at IS NULL
  AND device_sessions.id = ? AND device_sessions.device_id = ?
  AND device_sessions.revoked_at IS NULL AND device_sessions.expires_at > ?
`, identity.UserID, identity.SessionID, identity.DeviceID, nowMs).Scan(&user.ID, &user.Username, &user.Email, &storedHash)
	if errors.Is(err, sql.ErrNoRows) {
		return User{}, ErrUnauthorized
	}
	if err != nil {
		return User{}, err
	}
	if user.Email != nil && *user.Email != "" {
		return User{}, ErrEmailAlreadyBound
	}
	matched, err := checkPassword(currentPassword, storedHash)
	if err != nil {
		return User{}, err
	}
	if !matched {
		return User{}, ErrInvalidCurrentPassword
	}
	codeID, err := service.verifyEmailCodeCandidate(ctx, emailLower, PurposeBindEmail, identity.UserID, code, nowMs)
	if err != nil {
		return User{}, err
	}

	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return User{}, err
	}
	defer tx.Rollback()
	if err := consumeEmailCodeTx(ctx, tx, codeID, nowMs); err != nil {
		return User{}, err
	}
	var taken int
	if err := tx.QueryRowContext(ctx, `SELECT count(*) FROM users WHERE lower(email) = ?`, emailLower).Scan(&taken); err != nil {
		return User{}, err
	}
	if taken > 0 {
		return User{}, ErrEmailTaken
	}
	res, err := tx.ExecContext(ctx, `
UPDATE users SET email = ?, email_verified_at = ?, updated_at = ?
WHERE id = ? AND email IS NULL AND disabled_at IS NULL
`, emailLower, nowMs, nowMs, identity.UserID)
	if err != nil {
		if strings.Contains(strings.ToLower(err.Error()), "email") {
			return User{}, ErrEmailTaken
		}
		return User{}, err
	}
	affected, err := res.RowsAffected()
	if err != nil {
		return User{}, err
	}
	if affected != 1 {
		return User{}, ErrEmailAlreadyBound
	}
	if err := tx.Commit(); err != nil {
		return User{}, err
	}
	e := emailLower
	user.Email = &e
	return user, nil
}

// ResetPasswordByEmail verifies a reset_password code, replaces the user's
// password hash, and revokes all active device sessions.
func (service *Service) ResetPasswordByEmail(ctx context.Context, rawEmail, code, newPassword string) error {
	emailLower, ok := ValidEmail(rawEmail)
	if !ok || !validRegistrationPassword(newPassword) {
		return ErrInvalid
	}
	nowMs := service.now().UTC().UnixMilli()
	codeID, err := service.verifyEmailCodeCandidate(ctx, emailLower, PurposeResetPassword, "", code, nowMs)
	if err != nil {
		return err
	}
	nextHash, err := hashPassword(newPassword)
	if err != nil {
		return err
	}

	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return err
	}
	defer tx.Rollback()
	if err := consumeEmailCodeTx(ctx, tx, codeID, nowMs); err != nil {
		return err
	}
	var userID string
	err = tx.QueryRowContext(ctx, `
SELECT id FROM users
WHERE lower(email) = ? AND email_verified_at IS NOT NULL AND disabled_at IS NULL
`, emailLower).Scan(&userID)
	if errors.Is(err, sql.ErrNoRows) {
		return ErrInvalidCode
	}
	if err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `
UPDATE users SET password_hash = ?, updated_at = ? WHERE id = ?
`, nextHash, nowMs, userID); err != nil {
		return err
	}
	if _, err := tx.ExecContext(ctx, `
UPDATE device_sessions SET revoked_at = ?
WHERE user_id = ? AND revoked_at IS NULL
`, nowMs, userID); err != nil {
		return err
	}
	return tx.Commit()
}

func (service *Service) Logout(ctx context.Context, identity Identity) error {
	_, err := service.db.ExecContext(ctx, `
UPDATE device_sessions SET revoked_at = ?
WHERE id = ? AND user_id = ? AND device_id = ? AND revoked_at IS NULL
`, service.now().UTC().UnixMilli(), identity.SessionID, identity.UserID, identity.DeviceID)
	return err
}

func (service *Service) Me(ctx context.Context, identity Identity) (User, error) {
	if !identity.ExpiresAt.After(service.now().UTC()) {
		return User{}, ErrUnauthorized
	}
	var user User
	err := service.db.QueryRowContext(ctx, `
SELECT users.id, users.username, users.email
FROM users JOIN device_sessions ON users.id = device_sessions.user_id
WHERE device_sessions.id = ? AND device_sessions.device_id = ? AND users.id = ?
  AND device_sessions.revoked_at IS NULL AND device_sessions.expires_at > ?
  AND users.disabled_at IS NULL
`, identity.SessionID, identity.DeviceID, identity.UserID, service.now().UTC().UnixMilli()).
		Scan(&user.ID, &user.Username, &user.Email)
	if errors.Is(err, sql.ErrNoRows) {
		return User{}, ErrUnauthorized
	}
	if err != nil {
		return User{}, err
	}
	return user, nil
}

func validRegisterInput(credentials Credentials) bool {
	return usernamePattern.MatchString(credentials.Username) &&
		validRegistrationPassword(credentials.Password)
}

func validLoginPassword(password string) bool {
	return len(password) > 0 && len(password) <= 256 && utf8.ValidString(password)
}

func validRegistrationPassword(password string) bool {
	if len(password) > 256 || !utf8.ValidString(password) || utf8.RuneCountInString(password) < 8 {
		return false
	}
	var hasLetter, hasDigit, hasSymbol bool
	for _, r := range password {
		if unicode.IsControl(r) {
			return false
		}
		switch {
		case unicode.IsLetter(r):
			hasLetter = true
		case unicode.IsDigit(r):
			hasDigit = true
		case unicode.IsPunct(r) || unicode.IsSymbol(r):
			hasSymbol = true
		}
	}
	categories := 0
	if hasLetter {
		categories++
	}
	if hasDigit {
		categories++
	}
	if hasSymbol {
		categories++
	}
	return categories >= 2
}

func validDevice(credentials Credentials) bool {
	name := strings.TrimSpace(credentials.DeviceName)
	return deviceIDPattern.MatchString(credentials.DeviceID) &&
		name != "" && len(name) <= 128 && utf8.ValidString(name) &&
		strings.IndexFunc(name, unicode.IsControl) == -1
}
