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
	"github.com/se-treasurew/PlanTree/server/internal/auth"
	"github.com/se-treasurew/PlanTree/server/internal/config"
	"github.com/se-treasurew/PlanTree/server/internal/httpapi"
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
	settings, err := config.Load()
	if err != nil {
		return err
	}
	key, err := settings.LoadSecret()
	if err != nil {
		return err
	}
	if err := os.MkdirAll(settings.DataDir, 0700); err != nil {
		return err
	}
	db, err := store.Open(ctx, filepath.Join(settings.DataDir, "plantree.sqlite"))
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
	if len(args) > 0 {
		return maintenance(ctx, args, db, authentication, storage)
	}
	return serve(ctx, settings, httpapi.New(authentication, storage, settings.AllowRegistration))
}

func serve(ctx context.Context, settings config.Config, handler http.Handler) error {
	var localOrExplicitHTTP bool
	if host, _, err := net.SplitHostPort(settings.ListenAddress); err == nil {
		localOrExplicitHTTP = host == "localhost" || net.ParseIP(host).IsLoopback() || settings.InsecureHTTP
	}
	if settings.TLSCertFile == "" && !localOrExplicitHTTP {
		return errors.New("a TLS certificate is required outside loopback; set PLANTREE_INSECURE_HTTP only behind a trusted TLS proxy")
	}
	server := &http.Server{
		Addr:              settings.ListenAddress,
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
		slog.Info("PlanTree sync server listening", "address", settings.ListenAddress, "tls", settings.TLSCertFile != "")
		if settings.TLSCertFile != "" {
			active <- server.ListenAndServeTLS(settings.TLSCertFile, settings.TLSKeyFile)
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
	ctx context.Context, args []string, db *sql.DB, authentication *auth.Service, storage *store.Store,
) error {
	switch args[0] {
	case "add-user":
		if len(args) != 2 {
			return errors.New("usage: plantree-server add-user USERNAME < password-input")
		}
		secret, err := io.ReadAll(io.LimitReader(os.Stdin, 1024))
		if err != nil {
			return err
		}
		password := strings.TrimSuffix(strings.TrimSuffix(string(secret), "\n"), "\r")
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
		if err := authentication.RevokeAllSessions(ctx); err != nil {
			return err
		}
		epoch, err := storage.RotateEpoch(ctx)
		if err != nil {
			return err
		}
		fmt.Println(epoch)
		return nil
	default:
		return errors.New("unknown command; use add-user, backup, or rotate-sync-epoch")
	}
}
