package main

import (
	"context"
	"crypto/tls"
	"database/sql"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"github.com/google/uuid"
	"github.com/se-treasurew/PlanTree/server/internal/admin"
	"github.com/se-treasurew/PlanTree/server/internal/auth"
	"github.com/se-treasurew/PlanTree/server/internal/config"
	"github.com/se-treasurew/PlanTree/server/internal/httpapi"
	"github.com/se-treasurew/PlanTree/server/internal/mail"
	"github.com/se-treasurew/PlanTree/server/internal/settings"
	"github.com/se-treasurew/PlanTree/server/internal/store"
)

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	if err := run(ctx, os.Args[1:]); err != nil {
		slog.Error("PlanTree server stopped", "error", err)
		os.Exit(1)
	}
}

func run(ctx context.Context, args []string) error {
	cfg, err := config.Load()
	if err != nil {
		return err
	}
	key, err := cfg.LoadSecret()
	if err != nil {
		return err
	}
	if err := os.MkdirAll(cfg.DataDir, 0700); err != nil {
		return err
	}
	dbPath := filepath.Join(cfg.DataDir, "plantree.sqlite")
	db, err := store.Open(ctx, dbPath)
	if err != nil {
		return err
	}
	defer db.Close()
	authentication, err := auth.New(ctx, db, key)
	if err != nil {
		return err
	}
	storage, err := store.New(ctx, db)
	if err != nil {
		return err
	}
	runtimeSettings, err := settings.New(ctx, db, key, settings.Runtime{
		AllowRegistration:        cfg.AllowRegistration,
		RequireEmailVerification: cfg.RequireEmailVerification,
		SiteName:                 cfg.SiteName,
		SMTP:                     cfg.SMTP,
	})
	if err != nil {
		return err
	}
	if len(args) > 0 {
		return maintenance(ctx, args, db, authentication)
	}
	if err := authentication.EnsureBootstrapAdmin(ctx, cfg.AdminUsername, cfg.AdminPassword); err != nil {
		return fmt.Errorf("initialize admin account: %w", err)
	}

	mailer := mail.SMTPSender{}
	apiHandler := httpapi.NewWithOptions(httpapi.Options{
		Auth:              authentication,
		Store:             storage,
		Settings:          runtimeSettings,
		Mailer:            mailer,
		AllowRegistration: cfg.AllowRegistration,
		TrustedProxies:    cfg.TrustedProxyCIDRs,
	})
	adminHandler := admin.New(admin.Options{
		Auth:           authentication,
		Store:          storage,
		Settings:       runtimeSettings,
		Mailer:         mailer,
		DB:             db,
		DBPath:         dbPath,
		TrustedProxies: cfg.TrustedProxyCIDRs,
	})
	root := http.NewServeMux()
	root.Handle("/api/", apiHandler)
	root.Handle("/admin", adminHandler)
	root.Handle("/admin/", adminHandler)

	go pruneLoop(ctx, authentication, storage)
	return serve(ctx, cfg, root)
}

func pruneLoop(ctx context.Context, authentication *auth.Service, storage *store.Store) {
	runOnce := func() {
		pruneCtx, cancel := context.WithTimeout(ctx, 30*time.Second)
		defer cancel()
		authCount, err := authentication.PruneExpired(pruneCtx)
		if err != nil {
			slog.Warn("auth prune failed", "error", err)
		}
		batchCount, err := storage.PruneExpired(pruneCtx, time.Now())
		if err != nil {
			slog.Warn("store prune failed", "error", err)
		}
		if authCount > 0 || batchCount > 0 {
			slog.Info("pruned expired server records", "auth", authCount, "batches", batchCount)
		}
	}
	runOnce()
	ticker := time.NewTicker(6 * time.Hour)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			runOnce()
		}
	}
}

func serve(ctx context.Context, cfg config.Config, handler http.Handler) error {
	var localOrExplicitHTTP bool
	if host, _, err := net.SplitHostPort(cfg.ListenAddress); err == nil {
		localOrExplicitHTTP = host == "localhost" || net.ParseIP(host).IsLoopback() || cfg.InsecureHTTP
	}
	if cfg.TLSCertFile == "" && !localOrExplicitHTTP {
		return errors.New("a TLS certificate is required outside loopback; set PLANTREE_INSECURE_HTTP only behind a trusted TLS proxy")
	}
	server := &http.Server{
		Addr:              cfg.ListenAddress,
		Handler:           handler,
		ReadHeaderTimeout: 5 * time.Second,
		ReadTimeout:       25 * time.Second,
		WriteTimeout:      60 * time.Second,
		IdleTimeout:       75 * time.Second,
		MaxHeaderBytes:    16 << 10,
		BaseContext:       func(net.Listener) context.Context { return ctx },
		TLSConfig:         &tls.Config{MinVersion: tls.VersionTLS12},
	}
	active := make(chan error, 1)
	go func() {
		slog.Info("PlanTree sync server listening", "address", cfg.ListenAddress, "tls", cfg.TLSCertFile != "")
		if cfg.TLSCertFile != "" {
			active <- server.ListenAndServeTLS(cfg.TLSCertFile, cfg.TLSKeyFile)
		} else {
			active <- server.ListenAndServe()
		}
	}()
	select {
	case err := <-active:
		if !errors.Is(err, http.ErrServerClosed) {
			return err
		}
	case <-ctx.Done():
		shutdownContext, stop := context.WithTimeout(context.Background(), 8*time.Second)
		defer stop()
		return server.Shutdown(shutdownContext)
	}
	return nil
}

func maintenance(
	ctx context.Context, args []string, db *sql.DB, authentication *auth.Service,
) error {
	switch args[0] {
	case "add-user":
		if len(args) != 2 {
			return errors.New("usage: plantree-server add-user USERNAME < password-input")
		}
		password, err := readStdinPassword()
		if err != nil {
			return err
		}
		device, err := uuid.NewV7()
		if err != nil {
			return err
		}
		session, err := authentication.Register(ctx, auth.Credentials{
			Username: args[1], Password: password, DeviceID: device.String(), DeviceName: "server maintenance",
		})
		if err != nil {
			return err
		}
		identity, err := authentication.Authenticate(ctx, session.AccessToken)
		if err != nil {
			return err
		}
		if err = authentication.Logout(ctx, identity); err != nil {
			return err
		}
		fmt.Println("Account created.")
		return nil
	case "set-admin":
		if len(args) != 2 {
			return errors.New("usage: plantree-server set-admin USERNAME < password-input")
		}
		password, err := readStdinPassword()
		if err != nil {
			return err
		}
		if err := authentication.SetAdminPassword(ctx, args[1], password); err != nil {
			return err
		}
		fmt.Println("Admin account updated.")
		return nil
	case "backup":
		if len(args) != 2 {
			return errors.New("usage: plantree-server backup PATH")
		}
		absolute, err := filepath.Abs(args[1])
		if err != nil {
			return err
		}
		if _, err = os.Lstat(absolute); err == nil || !errors.Is(err, os.ErrNotExist) {
			return errors.New("backup target must not exist")
		}
		if _, err := db.ExecContext(ctx, `VACUUM INTO ?`, absolute); err != nil {
			return err
		}
		return os.Chmod(absolute, 0600)
	case "rotate-sync-epoch":
		if len(args) != 1 {
			return errors.New("usage: plantree-server rotate-sync-epoch")
		}
		epoch, err := finalizeRestore(ctx, db, authentication)
		if err != nil {
			return err
		}
		fmt.Println(epoch)
		return nil
	default:
		return errors.New("unknown command; use add-user, set-admin, backup, or rotate-sync-epoch")
	}
}

func finalizeRestore(ctx context.Context, db *sql.DB, authentication *auth.Service) (string, error) {
	tx, err := db.BeginTx(ctx, nil)
	if err != nil {
		return "", err
	}
	defer tx.Rollback()
	if err := authentication.InvalidateRestoredCredentials(ctx, tx); err != nil {
		return "", fmt.Errorf("invalidate restored credentials: %w", err)
	}
	epoch, err := store.RotateEpochTx(ctx, tx)
	if err != nil {
		return "", fmt.Errorf("rotate sync epoch: %w", err)
	}
	if err := tx.Commit(); err != nil {
		return "", err
	}
	return epoch, nil
}

func readStdinPassword() (string, error) {
	secret, err := io.ReadAll(io.LimitReader(os.Stdin, 1024))
	if err != nil {
		return "", err
	}
	return strings.TrimSuffix(strings.TrimSuffix(string(secret), "\n"), "\r"), nil
}
