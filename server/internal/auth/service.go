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
	ErrInvalid       = errors.New("invalid credentials or device")
	ErrUnauthorized  = errors.New("unauthorized")
	ErrUsernameTaken = errors.New("username already in use")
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
	if !validRegisterInput(credentials) || !validDevice(credentials) {
		return Session{}, ErrInvalid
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
	now := service.now().UTC()
	tx, err := service.db.BeginTx(ctx, nil)
	if err != nil {
		return Session{}, err
	}
	defer tx.Rollback()
	result, err := tx.ExecContext(ctx, `
INSERT INTO users (id, username, username_lower, password_hash, created_at, updated_at)
VALUES (?, ?, lower(?), ?, ?, ?)
ON CONFLICT (username_lower) DO NOTHING
`, user.ID, user.Username, user.Username, hash, now.UnixMilli(), now.UnixMilli())
	if err != nil {
		return Session{}, err
	}
	count, err := result.RowsAffected()
	if err != nil {
		return Session{}, err
	}
	if count == 0 {
		return Session{}, ErrUsernameTaken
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
	if !validLoginInput(credentials) {
		return Session{}, ErrUnauthorized
	}
	var user User
	hash := dummyPassword
	err := service.db.QueryRowContext(ctx, `
SELECT id, username, email, password_hash
FROM users WHERE username_lower = lower(?) AND disabled_at IS NULL
`, credentials.Username).Scan(&user.ID, &user.Username, &user.Email, &hash)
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

func validLoginInput(credentials Credentials) bool {
	return usernamePattern.MatchString(credentials.Username) &&
		len(credentials.Password) > 0 && len(credentials.Password) <= 256 &&
		utf8.ValidString(credentials.Password)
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
