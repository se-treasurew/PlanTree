package httpapi_test

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/se-treasurew/PlanTree/server/internal/auth"
	"github.com/se-treasurew/PlanTree/server/internal/httpapi"
	"github.com/se-treasurew/PlanTree/server/internal/store"
	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

func TestAuthenticatedSyncRoundTripIsolatesAccountsAndSupportsReplay(t *testing.T) {
	server, storage := newServer(t, true)
	epoch, err := storage.Identity(t.Context())
	if err != nil {
		t.Fatal(err)
	}
	primaryDevice, observerDevice, separateDevice := newID(t), newID(t), newID(t)
	primary := signIn(t, server, "register", "planner", primaryDevice)
	observer := signIn(t, server, "login", "planner", observerDevice)
	separate := signIn(t, server, "register", "second_planner", separateDevice)

	eventCtx, cancel := context.WithTimeout(t.Context(), 10*time.Second)
	defer cancel()
	eventRequest, err := http.NewRequestWithContext(eventCtx, http.MethodGet, server.URL+"/api/v1/sync/events", nil)
	if err != nil {
		t.Fatal(err)
	}
	eventRequest.Header.Set("Authorization", "Bearer "+observer.AccessToken)
	eventStream, err := server.Client().Do(eventRequest)
	if err != nil {
		t.Fatal(err)
	}
	defer eventStream.Body.Close()
	if eventStream.StatusCode != http.StatusOK {
		t.Fatalf("event stream status: %d", eventStream.StatusCode)
	}

	taskID := newID(t)
	now := time.Now().UnixMilli()
	batch := sync.PushRequest{
		BatchID: newID(t), DeviceID: primaryDevice, Epoch: epoch,
		Tasks: []sync.TaskMutation{{Task: sync.Task{
			ID: taskID, Title: "Private task", Granularity: 1, PeriodKey: "2026-12-02",
			OriginalPeriodKey: "2026-12-02", CreatedAt: now, UpdatedAt: now,
		}}},
	}
	var first, replay sync.PushResponse
	call(t, server, http.MethodPost, "/api/v1/sync/push", observer.AccessToken, batch, http.StatusForbidden, nil)
	call(t, server, http.MethodPost, "/api/v1/sync/push", primary.AccessToken, batch, http.StatusOK, &first)
	call(t, server, http.MethodPost, "/api/v1/sync/push", primary.AccessToken, batch, http.StatusOK, &replay)
	if first.LatestSeq == 0 || replay.LatestSeq != first.LatestSeq {
		t.Fatalf("retry created a second transaction: %d -> %d", first.LatestSeq, replay.LatestSeq)
	}
	batch.Tasks[0].Title = "Request changed while retaining batch ID"
	call(t, server, http.MethodPost, "/api/v1/sync/push", primary.AccessToken, batch, http.StatusConflict, nil)

	scanner := bufio.NewScanner(eventStream.Body)
	var receivedHint bool
	for scanner.Scan() {
		if strings.Contains(scanner.Text(), "Private task") {
			t.Fatal("events must not expose task data")
		}
		if scanner.Text() == fmt.Sprintf(`data: {"latest_seq":%d}`, first.LatestSeq) {
			receivedHint = true
			break
		}
	}
	if !receivedHint {
		t.Fatalf("no sync hint received: %v", scanner.Err())
	}
	var visible, isolated sync.PullResponse
	call(t, server, http.MethodGet, "/api/v1/sync/pull?since_seq=0&limit=1", observer.AccessToken, nil, http.StatusOK, &visible)
	call(t, server, http.MethodGet, "/api/v1/sync/pull?since_seq=0&limit=1", separate.AccessToken, nil, http.StatusOK, &isolated)
	if !visible.TaskColors || visible.NextSeq != first.LatestSeq || len(visible.Commits) != 1 ||
		len(visible.Commits[0].Tasks) != 1 || visible.Commits[0].Tasks[0].ID != taskID {
		t.Fatalf("account pull missing task: %+v", visible)
	}
	if isolated.NextSeq != 0 || len(isolated.Commits) != 0 {
		t.Fatalf("second account received another user's changes: %+v", isolated)
	}
	if _, err := storage.RotateEpoch(t.Context()); err != nil {
		t.Fatal(err)
	}
	call(t, server, http.MethodGet, "/api/v1/sync/pull?since_seq=1&epoch="+epoch, observer.AccessToken, nil, http.StatusConflict, nil)
}

func TestRegistrationGateAndRevocation(t *testing.T) {
	server, _ := newServer(t, false)
	var health struct {
		Status       string
		Capabilities map[string]bool
	}
	call(t, server, http.MethodGet, "/api/v1/health", "", nil, http.StatusOK, &health)
	if health.Status != "ok" || health.Capabilities["allow_registration"] || !health.Capabilities["task_colors"] {
		t.Fatalf("unexpected health response: %+v", health)
	}
	call(t, server, http.MethodPost, "/api/v1/auth/register", "", nil, http.StatusForbidden, nil)
	call(t, server, http.MethodGet, "/api/v1/sync/pull", "", nil, http.StatusUnauthorized, nil)

	enabled, _ := newServer(t, true)
	session := signIn(t, enabled, "register", "webtest", newID(t))
	call(t, enabled, http.MethodGet, "/api/v1/auth/me", session.AccessToken, nil, http.StatusOK, nil)
	call(t, enabled, http.MethodPost, "/api/v1/auth/logout", session.AccessToken, nil, http.StatusNoContent, nil)
	call(t, enabled, http.MethodGet, "/api/v1/auth/me", session.AccessToken, nil, http.StatusUnauthorized, nil)
	call(t, enabled, http.MethodPost, "/api/v1/auth/refresh", "", map[string]string{
		"refresh_token": session.RefreshToken,
	}, http.StatusUnauthorized, nil)
}

func newServer(t *testing.T, registration bool) (*httptest.Server, *store.Store) {
	t.Helper()
	db, err := store.Open(t.Context(), filepath.Join(t.TempDir(), "plantree.sqlite"))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	authentication, err := auth.New(t.Context(), db, bytes.Repeat([]byte{123}, 32))
	if err != nil {
		t.Fatal(err)
	}
	storage, err := store.New(t.Context(), db)
	if err != nil {
		t.Fatal(err)
	}
	server := httptest.NewServer(httpapi.New(authentication, storage, registration))
	t.Cleanup(server.Close)
	return server, storage
}

func signIn(t *testing.T, server *httptest.Server, action, username, device string) auth.Session {
	t.Helper()
	status := http.StatusOK
	if action == "register" {
		status = http.StatusCreated
	}
	var session auth.Session
	call(t, server, http.MethodPost, "/api/v1/auth/"+action, "", auth.Credentials{
		Username: username, Password: "test-only long ASCII password", DeviceID: device, DeviceName: "Integration test",
	}, status, &session)
	if session.User.ID == "" || session.AccessToken == "" || session.RefreshToken == "" {
		t.Fatal("incomplete session response")
	}
	return session
}

func call(t *testing.T, server *httptest.Server, method, path, bearer string, payload any, status int, output any) {
	t.Helper()
	var body io.Reader
	if payload != nil {
		data, err := json.Marshal(payload)
		if err != nil {
			t.Fatal(err)
		}
		body = bytes.NewReader(data)
	}
	ctx, cancel := context.WithTimeout(t.Context(), 10*time.Second)
	defer cancel()
	request, err := http.NewRequestWithContext(ctx, method, server.URL+path, body)
	if err != nil {
		t.Fatal(err)
	}
	if bearer != "" {
		request.Header.Set("Authorization", "Bearer "+bearer)
	}
	request.Header.Set("Content-Type", "application/json")
	response, err := server.Client().Do(request)
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()
	if response.StatusCode != status {
		reason, _ := io.ReadAll(io.LimitReader(response.Body, 256))
		t.Fatalf("%s %s returned %d, expected %d: %s", method, path, response.StatusCode, status, reason)
	}
	if output != nil {
		if err := json.NewDecoder(response.Body).Decode(output); err != nil {
			t.Fatal(err)
		}
	}
}

func newID(t *testing.T) string {
	t.Helper()
	id, err := uuid.NewV7()
	if err != nil {
		t.Fatal(err)
	}
	return id.String()
}
