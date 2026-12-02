package config

import (
	"bytes"
	"os"
	"path/filepath"
	"sync"
	"testing"
)

func TestSigningKeyIsPersistedAndSharedByConcurrentStarts(t *testing.T) {
	keyEnv(t, "")
	settings := Config{DataDir: t.TempDir()}
	const count = 6
	var keys [count][]byte
	var failures [count]error
	var workers sync.WaitGroup
	for i := range keys {
		workers.Go(func() { keys[i], failures[i] = settings.LoadSecret() })
	}
	workers.Wait()
	for i := range keys {
		if failures[i] != nil || len(keys[i]) != 32 || !bytes.Equal(keys[0], keys[i]) {
			t.Fatalf("worker %d did not obtain the persistent signing key: %v", i, failures[i])
		}
	}
	if err := os.WriteFile(filepath.Join(settings.DataDir, "jwt-secret"), []byte("invalid"), 0600); err != nil {
		t.Fatal(err)
	}
	if _, err := settings.LoadSecret(); err == nil {
		t.Error("bad existing key should fail startup")
	}
}

func TestConfigurationRejectsUnsafeValues(t *testing.T) {
	t.Setenv("PORT", "65536")
	if _, err := Load(); err == nil {
		t.Error("out-of-range port accepted")
	}
	t.Setenv("PORT", "8080")
	t.Setenv("ALLOW_REGISTRATION", "invalid")
	if _, err := Load(); err == nil {
		t.Error("invalid registration setting accepted")
	}
	t.Setenv("ALLOW_REGISTRATION", "false")
	t.Setenv("TLS_CERT_FILE", "example-cert.pem")
	t.Setenv("TLS_KEY_FILE", "")
	if _, err := Load(); err == nil {
		t.Error("incomplete TLS setup accepted")
	}
	keyEnv(t, "too-short")
	if _, err := (Config{DataDir: t.TempDir()}).LoadSecret(); err == nil {
		t.Error("short environment signing key accepted")
	}
	t.Setenv("TLS_CERT_FILE", "")
	t.Setenv("TRUSTED_PROXY_CIDRS", "127.0.0.1/32,172.16.0.0/12")
	cfg, err := Load()
	if err != nil || len(cfg.TrustedProxyCIDRs) != 2 {
		t.Fatalf("expected 2 trusted proxy CIDRs, got %v, err=%v", cfg.TrustedProxyCIDRs, err)
	}
	t.Setenv("TRUSTED_PROXY_CIDRS", "not-an-ip")
	if _, err := Load(); err == nil {
		t.Error("invalid TRUSTED_PROXY_CIDRS accepted")
	}
}

func keyEnv(t *testing.T, value string) {
	t.Helper()
	t.Setenv("JWT_SECRET", value)
	if value == "" {
		if err := os.Unsetenv("JWT_SECRET"); err != nil {
			t.Fatal(err)
		}
	}
}
