package auth

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"net/url"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
	_ "modernc.org/sqlite"
)

func TestRegisterAndLogin(t *testing.T) {
	service := newTestService(t)
	ctx := context.Background()
	credentials := testCredentials()

	session, err := service.Register(ctx, credentials)
	if err != nil {
		t.Fatal(err)
	}
	if session.User.Username != credentials.Username || session.User.Email != nil || session.ExpiresIn != 900 {
		t.Fatalf("unexpected session metadata: %v / %d", session.User, session.ExpiresIn)
	}
	identity, err := service.Authenticate(ctx, session.AccessToken)
	if err != nil {
		t.Fatal(err)
	}
	if identity.UserID != session.User.ID || identity.DeviceID != credentials.DeviceID {
		t.Fatalf("identity does not match the registered account and device: %v", identity)
	}
	if me, err := service.Me(ctx, identity); err != nil || me != session.User {
		t.Fatalf("me = %v, %v; want %v", me, err, session.User)
	}

	credentials.Username = strings.ToLower(credentials.Username)
	if _, err := service.Register(ctx, credentials); !errors.Is(err, ErrUsernameTaken) {
		t.Fatalf("case-insensitive username registration = %v", err)
	}
	bad := credentials
	bad.Password = "definitely incorrect"
	if _, err := service.Login(ctx, bad); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("wrong password = %v", err)
	}
	bad.Username = "not_a_registered_user"
	if _, err := service.Login(ctx, bad); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("unknown user = %v", err)
	}

	replacement, err := service.Login(ctx, credentials)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := service.Authenticate(ctx, replacement.AccessToken); err != nil {
		t.Fatal(err)
	}
	if _, err := service.Authenticate(ctx, session.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("replaced session access = %v", err)
	}
	if _, err := service.Refresh(ctx, session.RefreshToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("replaced session refresh = %v", err)
	}
}

func TestRefreshSecretStorageAndDeviceIsolation(t *testing.T) {
	service := newTestService(t)
	ctx := context.Background()
	credentials := testCredentials()
	first, err := service.Register(ctx, credentials)
	if err != nil {
		t.Fatal(err)
	}
	credentials.DeviceID = "another-device"
	second, err := service.Login(ctx, credentials)
	if err != nil {
		t.Fatal(err)
	}

	var storedHash string
	if err := service.db.QueryRow(`SELECT password_hash FROM users WHERE id = ?`, first.User.ID).Scan(&storedHash); err != nil {
		t.Fatal(err)
	}
	if strings.Contains(storedHash, credentials.Password) || !strings.HasPrefix(storedHash, passwordFormat) {
		t.Fatal("password is not persisted as an Argon2id record")
	}
	hash, valid := refreshHash(first.RefreshToken)
	if !valid {
		t.Fatal("refresh token is not canonical")
	}
	var storedCount int
	if err := service.db.QueryRow(`SELECT count(*) FROM refresh_tokens WHERE token_hash = ?`, hash[:]).Scan(&storedCount); err != nil || storedCount != 1 {
		t.Fatalf("refresh token hash was not persisted: %d, %v", storedCount, err)
	}

	rotated, err := service.Refresh(ctx, first.RefreshToken)
	if err != nil {
		t.Fatal(err)
	}
	if rotated.RefreshToken == first.RefreshToken || rotated.AccessToken == first.AccessToken {
		t.Fatal("refresh did not issue distinct tokens")
	}
	if _, err := service.Authenticate(ctx, rotated.AccessToken); err != nil {
		t.Fatal(err)
	}
	if _, err := service.Refresh(ctx, first.RefreshToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("refresh replay = %v", err)
	}
	if _, err := service.Refresh(ctx, rotated.RefreshToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("refresh after replay = %v", err)
	}
	if _, err := service.Authenticate(ctx, rotated.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("access after replay = %v", err)
	}

	other, err := service.Authenticate(ctx, second.AccessToken)
	if err != nil {
		t.Fatal("other device was logged out by replay:", err)
	}
	if err := service.Logout(ctx, other); err != nil {
		t.Fatal(err)
	}
	if _, err := service.Authenticate(ctx, second.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("access after logout = %v", err)
	}
	if _, err := service.Refresh(ctx, second.RefreshToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("refresh after logout = %v", err)
	}
}

func TestConcurrentRefreshConsumesOnce(t *testing.T) {
	service := newTestService(t)
	ctx := context.Background()
	session, err := service.Register(ctx, testCredentials())
	if err != nil {
		t.Fatal(err)
	}
	type result struct {
		session Session
		err     error
	}
	start := make(chan struct{})
	results := make(chan result, 2)
	var workers sync.WaitGroup
	for range 2 {
		workers.Go(func() {
			<-start
			rotated, err := service.Refresh(ctx, session.RefreshToken)
			results <- result{rotated, err}
		})
	}
	close(start)
	workers.Wait()
	close(results)
	var successes int
	var rotated Session
	for outcome := range results {
		if outcome.err == nil {
			successes++
			rotated = outcome.session
		} else if !errors.Is(outcome.err, ErrUnauthorized) {
			t.Fatalf("concurrent refresh failed with a database error: %v", outcome.err)
		}
	}
	if successes != 1 {
		t.Fatalf("got %d successful refreshes; want one", successes)
	}
	if _, err := service.Authenticate(ctx, rotated.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("concurrently replayed family was not revoked: %v", err)
	}
}

func TestSessionExpiryAndClaims(t *testing.T) {
	service := newTestService(t)
	ctx := context.Background()
	now := time.Date(2026, 12, 1, 12, 0, 0, 0, time.UTC)
	service.now = func() time.Time { return now }
	session, err := service.Register(ctx, testCredentials())
	if err != nil {
		t.Fatal(err)
	}
	identity, err := service.Authenticate(ctx, session.AccessToken)
	if err != nil {
		t.Fatal(err)
	}
	if want := now.Add(accessLifetime); !identity.ExpiresAt.Equal(want) {
		t.Fatalf("access expires at %v; want %v", identity.ExpiresAt, want)
	}
	claims := accessClaims{
		SessionID: identity.SessionID,
		DeviceID:  "different-device",
		RegisteredClaims: jwt.RegisteredClaims{
			Issuer:    tokenIssuer,
			Audience:  jwt.ClaimStrings{tokenAudience},
			Subject:   identity.UserID,
			IssuedAt:  jwt.NewNumericDate(now),
			ExpiresAt: jwt.NewNumericDate(now.Add(accessLifetime)),
		},
	}
	mismatched, err := jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString(service.secret)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := service.Authenticate(ctx, mismatched); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("mismatched device JWT = %v", err)
	}
	now = now.Add(accessLifetime)
	if _, err := service.Authenticate(ctx, session.AccessToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("expired access token = %v", err)
	}
	now = now.Add(sessionLifetime - accessLifetime)
	if _, err := service.Refresh(ctx, session.RefreshToken); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("expired refresh token = %v", err)
	}
}

func TestTwoAccountsMayUseTheSameDeviceID(t *testing.T) {
	service := newTestService(t)
	ctx := context.Background()
	credentials := testCredentials()
	first, err := service.Register(ctx, credentials)
	if err != nil {
		t.Fatal(err)
	}
	credentials.Username = "second_account"
	second, err := service.Register(ctx, credentials)
	if err != nil {
		t.Fatal(err)
	}
	if first.User.ID == second.User.ID {
		t.Fatal("accounts share an ID")
	}
	firstIdentity, err := service.Authenticate(ctx, first.AccessToken)
	if err != nil {
		t.Fatal(err)
	}
	secondIdentity, err := service.Authenticate(ctx, second.AccessToken)
	if err != nil {
		t.Fatal(err)
	}
	crossAccount := firstIdentity
	crossAccount.UserID = secondIdentity.UserID
	if _, err := service.Me(ctx, crossAccount); !errors.Is(err, ErrUnauthorized) {
		t.Fatalf("identity from another account = %v", err)
	}
	if err := service.Logout(ctx, crossAccount); err != nil {
		t.Fatal(err)
	}
	if _, err := service.Me(ctx, firstIdentity); err != nil {
		t.Fatal("cross-account logout ended the first session:", err)
	}
	if _, err := service.Me(ctx, secondIdentity); err != nil {
		t.Fatal("cross-account logout ended the second session:", err)
	}
}

func newTestService(t *testing.T) *Service {
	t.Helper()
	path := filepath.ToSlash(filepath.Join(t.TempDir(), "auth.sqlite"))
	dsn := fmt.Sprintf("file:%s?%s", path, url.Values{
		"_pragma": {`foreign_keys(1)`, `busy_timeout(5000)`, `journal_mode(WAL)`},
	}.Encode())
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	service, err := New(context.Background(), db, []byte(strings.Repeat("test-secret!", 3)))
	if err != nil {
		t.Fatal(err)
	}
	return service
}

func TestPasswordPolicy(t *testing.T) {
	valid := []string{
		"abc12345",
		"abcd!@#$",
		"1234!@#$",
		"PlanTree2026!",
	}
	for _, password := range valid {
		if !validRegistrationPassword(password) {
			t.Fatalf("expected password %q to be accepted", password)
		}
	}
	invalid := []string{
		"abc1234",
		"abcdefgh",
		"12345678",
		"!@#$%^&*",
		"abcd\x001234",
	}
	for _, password := range invalid {
		if validRegistrationPassword(password) {
			t.Fatalf("expected password %q to be rejected", password)
		}
	}
}

func testCredentials() Credentials {
	return Credentials{
		Username:   "PlanTree_Test",
		Password:   "test-pass123",
		DeviceID:   "test-device",
		DeviceName: "测试设备",
	}
}
