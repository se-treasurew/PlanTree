package httpapi_test

import (
	"bufio"
	"context"
	"io"
	"net/http"
	"testing"
	"time"

	"github.com/se-treasurew/PlanTree/server/internal/store"
	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

func TestPlanningAccountGatesStreamsAndRequiresBothConfirmations(t *testing.T) {
	server, _ := newServer(t, true)
	device := newID(t)
	token := signIn(t, server, "register", "planning", device).AccessToken
	var status store.ProtocolStatus
	call(t, server, "GET", "/api/v2/sync/status", "", nil, 401, nil)
	call(t, server, "GET", "/api/v2/sync/status", token, nil, 200, &status)
	if status.Protocol != 1 || !status.PlanHistory || !status.LongTermGoals {
		t.Fatal(status)
	}
	call(t, server, "GET", "/api/v2/sync/pull", token, nil, 409, nil)
	call(t, server, "GET", "/api/v2/sync/events", token, nil, 409, nil)
	stream, err := http.NewRequestWithContext(t.Context(), "GET", server.URL+"/api/v1/sync/events", nil)
	if err != nil {
		t.Fatal(err)
	}
	stream.Header.Set("Authorization", "Bearer "+token)
	response, err := server.Client().Do(stream)
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()
	ready := store.UpgradeRequest{ExpectedSeq: &status.LatestSeq, Epoch: status.Epoch}
	call(t, server, "POST", "/api/v2/sync/upgrade", token, ready, 400, nil)
	ready.BackupConfirmed = true
	call(t, server, "POST", "/api/v2/sync/upgrade", token, ready, 400, nil)
	ready.DevicesSynced = true
	call(t, server, "POST", "/api/v2/sync/upgrade", token, ready, 200, &status)
	if status.Protocol != 2 {
		t.Fatal(status)
	}
	done := make(chan error, 1)
	go func() { _, err := io.Copy(io.Discard, response.Body); done <- err }()
	select {
	case err := <-done:
		if err != nil {
			t.Fatal(err)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("legacy stream survived upgrade")
	}
	call(t, server, "GET", "/api/v1/sync/events", token, nil, 409, nil)
	call(t, server, "GET", "/api/v1/sync/pull", token, nil, 409, nil)
	call(t, server, "GET", "/api/v2/sync/pull", token, nil, 200, nil)

	// A newly joined device receives just a cursor hint over the new stream.
	// Content only travels through a separate authenticated pull.
	observer := signIn(t, server, "login", "planning", newID(t))
	ctx, cancel := context.WithTimeout(t.Context(), 8*time.Second)
	defer cancel()
	subscribe, err := http.NewRequestWithContext(ctx, "GET", server.URL+"/api/v2/sync/events", nil)
	if err != nil {
		t.Fatal(err)
	}
	subscribe.Header.Set("Authorization", "Bearer "+observer.AccessToken)
	stream2, err := server.Client().Do(subscribe)
	if err != nil {
		t.Fatal(err)
	}
	defer stream2.Body.Close()
	if stream2.StatusCode != 200 {
		t.Fatal(stream2.StatusCode)
	}
	id := newID(t)
	batch := sync.PushRequest{
		DeviceID: device, BatchID: newID(t), BaseSeq: &status.LatestSeq, Epoch: status.Epoch,
		Goals: []sync.GoalMutation{{Goal: sync.Goal{ID: id, Title: "Private planning goal", CreatedAt: 1234, UpdatedAt: 1234}}},
	}
	call(t, server, "POST", "/api/v2/sync/push", token, batch, 200, nil)
	scanner := bufio.NewScanner(stream2.Body)
	for _, want := range []string{"retry: 5000", ": connected", "", "event: sync_hint", `data: {"latest_seq":1}`, ""} {
		if !scanner.Scan() || scanner.Text() != want {
			t.Fatalf("unexpected event payload or early end: %v", scanner.Err())
		}
	}
	var page sync.PullResponse
	call(t, server, "GET", "/api/v2/sync/pull", observer.AccessToken, nil, 200, &page)
	if page.NextSeq != 1 || len(page.Commits) != 1 || len(page.Commits[0].Goals) != 1 || page.Commits[0].Goals[0].ID != id {
		t.Fatal("missing goal after hint")
	}
}
