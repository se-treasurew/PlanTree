package admin_test

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/cookiejar"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"

	"github.com/se-treasurew/PlanTree/server/internal/admin"
	"github.com/se-treasurew/PlanTree/server/internal/auth"
	"github.com/se-treasurew/PlanTree/server/internal/mail"
	"github.com/se-treasurew/PlanTree/server/internal/settings"
	"github.com/se-treasurew/PlanTree/server/internal/store"
)

type fakeMailer struct {
	sent []struct {
		to, subject, body string
		cfg               mail.Config
	}
}

func (f *fakeMailer) Send(_ context.Context, cfg mail.Config, to, subject, body string) error {
	f.sent = append(f.sent, struct {
		to, subject, body string
		cfg               mail.Config
	}{to: to, subject: subject, body: body, cfg: cfg})
	return nil
}

func TestAdminPanelEndToEndSecurityAndOperations(t *testing.T) {
	ctx := t.Context()
	dbPath := filepath.Join(t.TempDir(), "plantree.sqlite")
	db, err := store.Open(ctx, dbPath)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	secret := bytes.Repeat([]byte{7}, 32)
	authentication, err := auth.New(ctx, db, secret)
	if err != nil {
		t.Fatal(err)
	}
	storage, err := store.New(ctx, db)
	if err != nil {
		t.Fatal(err)
	}
	rtSettings, err := settings.New(ctx, db, secret, settings.Runtime{SiteName: "PlanTree"})
	if err != nil {
		t.Fatal(err)
	}
	mailer := &fakeMailer{}
	srv := httptest.NewServer(admin.New(admin.Options{
		Auth:     authentication,
		Store:    storage,
		Settings: rtSettings,
		Mailer:   mailer,
		DB:       db,
		DBPath:   dbPath,
	}))
	t.Cleanup(srv.Close)

	jar, _ := cookiejar.New(nil)
	client := &http.Client{Jar: jar}

	// Unconfigured before admin bootstrap.
	st := adminJSON(t, client, http.MethodGet, srv.URL+"/admin/api/status", nil, true, http.StatusOK)
	if st["configured"] != false {
		t.Fatalf("expected unconfigured status: %v", st)
	}

	if err := authentication.EnsureBootstrapAdmin(ctx, "admin", "AdminPass123!"); err != nil {
		t.Fatal(err)
	}

	// CSRF header required on login.
	adminJSON(t, client, http.MethodPost, srv.URL+"/admin/api/login", map[string]string{
		"username": "admin", "password": "AdminPass123!",
	}, false, http.StatusForbidden)

	// Login succeeds and sets session cookie.
	adminJSON(t, client, http.MethodPost, srv.URL+"/admin/api/login", map[string]string{
		"username": "admin", "password": "AdminPass123!",
	}, true, http.StatusOK)

	// Configure SMTP and verify test email works.
	adminJSON(t, client, http.MethodPut, srv.URL+"/admin/api/settings", map[string]any{
		"allow_registration":         true,
		"require_email_verification": true,
		"site_name":                  "MyPlanTree",
		"smtp": map[string]any{
			"host":         "smtp.example.com",
			"port":         465,
			"username":     "bot@example.com",
			"password":     "smtp-secret",
			"from_address": "bot@example.com",
			"from_name":    "MyPlanTree",
			"tls_mode":     "implicit_tls",
		},
	}, true, http.StatusOK)

	gotSettings := adminJSON(t, client, http.MethodGet, srv.URL+"/admin/api/settings", nil, true, http.StatusOK)
	smtpView := gotSettings["smtp"].(map[string]any)
	if smtpView["has_password"] != true || smtpView["password"] != nil {
		t.Fatalf("SMTP password must not leak in GET settings: %v", smtpView)
	}

	adminJSON(t, client, http.MethodPost, srv.URL+"/admin/api/settings/test-email", map[string]any{
		"to": "check@example.com",
	}, true, http.StatusOK)
	if len(mailer.sent) != 1 || mailer.sent[0].to != "check@example.com" || mailer.sent[0].cfg.Password != "smtp-secret" {
		t.Fatalf("unexpected sent test emails: %+v", mailer.sent)
	}

	// Create user, reset password, disable user, download backup.
	created := adminJSON(t, client, http.MethodPost, srv.URL+"/admin/api/users", map[string]string{
		"username": "alice", "email": "alice@example.com", "password": "AlicePass123",
	}, true, http.StatusCreated)
	userID := created["user"].(map[string]any)["id"].(string)

	adminJSON(t, client, http.MethodPost, srv.URL+"/admin/api/users/"+userID+"/reset-password", map[string]string{
		"new_password": "NewAlice456",
	}, true, http.StatusNoContent)

	adminJSON(t, client, http.MethodPost, srv.URL+"/admin/api/users/"+userID+"/status", map[string]bool{
		"disabled": true,
	}, true, http.StatusNoContent)

	dash := adminJSON(t, client, http.MethodGet, srv.URL+"/admin/api/dashboard", nil, true, http.StatusOK)
	authStats := dash["auth"].(map[string]any)
	if authStats["total_users"].(float64) != 1 || authStats["active_users"].(float64) != 0 {
		t.Fatalf("unexpected dashboard stats: %v", authStats)
	}

	req, _ := http.NewRequest(http.MethodPost, srv.URL+"/admin/api/backup", nil)
	req.Header.Set("X-PlanTree-Admin", "1")
	res, err := client.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	if res.StatusCode != http.StatusOK || !strings.Contains(res.Header.Get("Content-Disposition"), ".sqlite") {
		t.Fatalf("unexpected backup response: %d %s", res.StatusCode, res.Header.Get("Content-Disposition"))
	}

	// Change admin password revokes admin session.
	adminJSON(t, client, http.MethodPost, srv.URL+"/admin/api/admin/password", map[string]string{
		"current_password": "AdminPass123!", "new_password": "AdminNew456!",
	}, true, http.StatusNoContent)
	adminJSON(t, client, http.MethodGet, srv.URL+"/admin/api/dashboard", nil, true, http.StatusUnauthorized)
}

func adminJSON(t *testing.T, client *http.Client, method, endpoint string, payload any, csrf bool, want int) map[string]any {
	t.Helper()
	var body bytes.Buffer
	if payload != nil {
		if err := json.NewEncoder(&body).Encode(payload); err != nil {
			t.Fatal(err)
		}
	}
	req, err := http.NewRequest(method, endpoint, &body)
	if err != nil {
		t.Fatal(err)
	}
	if payload != nil {
		req.Header.Set("Content-Type", "application/json")
	}
	if csrf {
		req.Header.Set("X-PlanTree-Admin", "1")
	}
	res, err := client.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer res.Body.Close()
	if res.StatusCode != want {
		t.Fatalf("%s %s = %d, want %d", method, endpoint, res.StatusCode, want)
	}
	if res.StatusCode == http.StatusNoContent {
		return nil
	}
	var out map[string]any
	if err := json.NewDecoder(res.Body).Decode(&out); err != nil {
		t.Fatal(err)
	}
	return out
}
