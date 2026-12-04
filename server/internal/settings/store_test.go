package settings

import (
	"bytes"
	"context"
	"path/filepath"
	"strings"
	"testing"

	"github.com/se-treasurew/PlanTree/server/internal/mail"
	"github.com/se-treasurew/PlanTree/server/internal/store"
)

func TestSettingsPersistAndEncryptSMTPPassword(t *testing.T) {
	ctx := context.Background()
	db, err := store.Open(ctx, filepath.Join(t.TempDir(), "settings.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })

	secret := bytes.Repeat([]byte{42}, 32)
	s, err := New(ctx, db, secret, Runtime{
		AllowRegistration:        false,
		RequireEmailVerification: false,
		SiteName:                 "PlanTree",
	})
	if err != nil {
		t.Fatal(err)
	}

	allow := true
	requireEmail := true
	updated, err := s.Update(ctx, UpdatePatch{
		AllowRegistration:        &allow,
		RequireEmailVerification: &requireEmail,
		SMTP: &SMTPPatch{
			Host:        "smtp.qq.com",
			Port:        465,
			Username:    "sender@qq.com",
			Password:    "super-secret-smtp-code",
			FromAddress: "sender@qq.com",
			FromName:    "PlanTree",
			TLSMode:     mail.TLSImplicit,
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	if !updated.AllowRegistration || !updated.RequireEmailVerification || !updated.SMTP.Configured() {
		t.Fatalf("unexpected updated settings: %+v", updated)
	}

	var storedCipher string
	if err := db.QueryRow(`SELECT value FROM server_settings WHERE key = ?`, keySMTPPasswordEnc).Scan(&storedCipher); err != nil {
		t.Fatal(err)
	}
	if strings.Contains(storedCipher, "super-secret-smtp-code") {
		t.Fatal("SMTP password stored in plaintext")
	}

	// Updating other SMTP fields with empty password retains the stored password.
	retained, err := s.Update(ctx, UpdatePatch{
		SMTP: &SMTPPatch{
			Host:        "smtp.qq.com",
			Port:        465,
			Username:    "sender@qq.com",
			FromAddress: "sender@qq.com",
			FromName:    "PlanTree Sync",
			TLSMode:     mail.TLSImplicit,
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	if retained.SMTP.Password != "super-secret-smtp-code" {
		t.Fatalf("stored password was lost: %q", retained.SMTP.Password)
	}

	loaded, err := s.Get(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if loaded.SMTP.Password != "super-secret-smtp-code" || loaded.SMTP.FromName != "PlanTree Sync" {
		t.Fatalf("unexpected reloaded settings: %+v", loaded)
	}
}

func TestConcurrentDisjointSettingsPatches(t *testing.T) {
	ctx := context.Background()
	db, err := store.Open(ctx, filepath.Join(t.TempDir(), "settings.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	s, err := New(ctx, db, bytes.Repeat([]byte{42}, 32), Runtime{})
	if err != nil {
		t.Fatal(err)
	}

	for _, value := range []bool{true, false, true, false} {
		start := make(chan struct{})
		results := make(chan error, 2)
		for _, patch := range []UpdatePatch{
			{AllowRegistration: &value},
			{RequireEmailVerification: &value},
		} {
			go func() {
				<-start
				_, err := s.Update(ctx, patch)
				results <- err
			}()
		}
		close(start)
		for range 2 {
			if err := <-results; err != nil {
				t.Fatal(err)
			}
		}
		current, err := s.Get(ctx)
		if err != nil {
			t.Fatal(err)
		}
		if current.AllowRegistration != value || current.RequireEmailVerification != value {
			t.Fatalf("want both settings set to %t, got registration=%t, verification=%t", value, current.AllowRegistration, current.RequireEmailVerification)
		}
	}
}
