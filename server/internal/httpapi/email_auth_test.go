package httpapi_test

import (
	"bytes"
	"context"
	"net"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"regexp"
	"testing"

	"github.com/se-treasurew/PlanTree/server/internal/auth"
	"github.com/se-treasurew/PlanTree/server/internal/httpapi"
	"github.com/se-treasurew/PlanTree/server/internal/mail"
	"github.com/se-treasurew/PlanTree/server/internal/settings"
	"github.com/se-treasurew/PlanTree/server/internal/store"
)

type captureMailer struct {
	codes []string
}

var sixDigits = regexp.MustCompile(`\b(\d{6})\b`)

func (c *captureMailer) Send(_ context.Context, _ mail.Config, _, _, body string) error {
	if match := sixDigits.FindStringSubmatch(body); len(match) == 2 {
		c.codes = append(c.codes, match[1])
	}
	return nil
}

func TestEmailRegistrationLegacyBindEmailChangeAndResetPassword(t *testing.T) {
	ctx := t.Context()
	db, err := store.Open(ctx, filepath.Join(t.TempDir(), "plantree.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	secret := bytes.Repeat([]byte{99}, 32)
	authentication, err := auth.New(ctx, db, secret)
	if err != nil {
		t.Fatal(err)
	}
	storage, err := store.New(ctx, db)
	if err != nil {
		t.Fatal(err)
	}
	rtSettings, err := settings.New(ctx, db, secret, settings.Runtime{
		AllowRegistration:        true,
		RequireEmailVerification: false,
		SiteName:                 "PlanTree",
		SMTP: mail.Config{
			Host: "smtp.example.com", Port: 465, FromAddress: "no-reply@example.com", TLSMode: mail.TLSImplicit,
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	mailer := &captureMailer{}
	_, trusted, _ := net.ParseCIDR("127.0.0.1/32")
	srv := httptest.NewServer(httpapi.NewWithOptions(httpapi.Options{
		Auth:           authentication,
		Store:          storage,
		Settings:       rtSettings,
		Mailer:         mailer,
		TrustedProxies: []*net.IPNet{trusted},
	}))
	t.Cleanup(srv.Close)

	// 1. Legacy account created without email continues logging in via username.
	legacyDev1, legacyDev2 := newID(t), newID(t)
	legacy := signIn(t, srv, "register", "legacy_user", legacyDev1)
	legacy2 := signIn(t, srv, "login", "legacy_user", legacyDev2)

	// Wrong current password on change-password returns 403 (NOT 401) and keeps session alive.
	var errResp map[string]string
	call(t, srv, http.MethodPost, "/api/v1/auth/change-password", legacy.AccessToken, map[string]string{
		"current_password": "wrong-password-1",
		"new_password":     "NewPass123",
	}, http.StatusForbidden, &errResp)
	if errResp["error"] != "invalid_current_password" {
		t.Fatalf("unexpected error code: %v", errResp)
	}
	call(t, srv, http.MethodGet, "/api/v1/auth/me", legacy.AccessToken, nil, http.StatusOK, nil)

	// Legacy account binds email.
	call(t, srv, http.MethodPost, "/api/v1/auth/bind-email/code", legacy.AccessToken, map[string]string{
		"email": "Legacy@Example.com",
	}, http.StatusOK, nil)
	if len(mailer.codes) != 1 {
		t.Fatalf("expected 1 bind code, got %d", len(mailer.codes))
	}
	var boundUser auth.User
	call(t, srv, http.MethodPost, "/api/v1/auth/bind-email", legacy.AccessToken, map[string]string{
		"email":            "legacy@example.com",
		"code":             mailer.codes[0],
		"current_password": "test-only long ASCII password",
	}, http.StatusOK, &boundUser)
	if boundUser.Email == nil || *boundUser.Email != "legacy@example.com" {
		t.Fatalf("expected bound email, got %+v", boundUser)
	}

	// Change password revokes ALL online devices including calling device.
	call(t, srv, http.MethodPost, "/api/v1/auth/change-password", legacy.AccessToken, map[string]string{
		"current_password": "test-only long ASCII password",
		"new_password":     "ChangedPass99",
	}, http.StatusNoContent, nil)
	call(t, srv, http.MethodGet, "/api/v1/auth/me", legacy.AccessToken, nil, http.StatusUnauthorized, nil)
	call(t, srv, http.MethodGet, "/api/v1/auth/me", legacy2.AccessToken, nil, http.StatusUnauthorized, nil)
	call(t, srv, http.MethodPost, "/api/v1/auth/refresh", "", map[string]string{"refresh_token": legacy.RefreshToken}, http.StatusUnauthorized, nil)

	// Re-login using EMAIL + new password succeeds!
	var emailSession auth.Session
	call(t, srv, http.MethodPost, "/api/v1/auth/login", "", map[string]string{
		"identifier":  "LEGACY@example.com",
		"password":    "ChangedPass99",
		"device_id":   legacyDev1,
		"device_name": "Windows",
	}, http.StatusOK, &emailSession)
	if emailSession.User.Username != "legacy_user" {
		t.Fatalf("unexpected email login user: %+v", emailSession.User)
	}

	// 2. Enable mandatory email verification for registration.
	reqEmail := true
	if _, err := rtSettings.Update(ctx, settings.UpdatePatch{RequireEmailVerification: &reqEmail}); err != nil {
		t.Fatal(err)
	}
	// Register without email fails.
	call(t, srv, http.MethodPost, "/api/v1/auth/register", "", auth.Credentials{
		Username: "no_email", Password: "ValidPass123", DeviceID: newID(t), DeviceName: "Win",
	}, http.StatusBadRequest, nil)

	// Request code and register with email verification.
	call(t, srv, http.MethodPost, "/api/v1/auth/email-code", "", map[string]string{
		"email": "newuser@example.com", "purpose": "register",
	}, http.StatusOK, nil)
	regCode := mailer.codes[len(mailer.codes)-1]
	var regSession auth.Session
	call(t, srv, http.MethodPost, "/api/v1/auth/register", "", auth.Credentials{
		Username:   "newuser",
		Email:      "newuser@example.com",
		EmailCode:  regCode,
		Password:   "ValidPass123",
		DeviceID:   newID(t),
		DeviceName: "Android",
	}, http.StatusCreated, &regSession)
	if regSession.User.Email == nil || *regSession.User.Email != "newuser@example.com" {
		t.Fatalf("missing registered email: %+v", regSession.User)
	}

	// 3. Reset password by email revokes existing session.
	call(t, srv, http.MethodPost, "/api/v1/auth/email-code", "", map[string]string{
		"email": "newuser@example.com", "purpose": "reset_password",
	}, http.StatusOK, nil)
	resetCode := mailer.codes[len(mailer.codes)-1]
	call(t, srv, http.MethodPost, "/api/v1/auth/reset-password", "", map[string]string{
		"email": "newuser@example.com", "code": resetCode, "new_password": "ResetPass456",
	}, http.StatusNoContent, nil)
	call(t, srv, http.MethodGet, "/api/v1/auth/me", regSession.AccessToken, nil, http.StatusUnauthorized, nil)
	call(t, srv, http.MethodPost, "/api/v1/auth/login", "", map[string]string{
		"identifier": "newuser@example.com", "password": "ResetPass456", "device_id": newID(t), "device_name": "Android",
	}, http.StatusOK, nil)
}
