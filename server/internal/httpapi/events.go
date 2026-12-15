package httpapi

import (
	"fmt"
	"net/http"
	"sync"
	"time"

	"github.com/se-treasurew/PlanTree/server/internal/auth"
)

type subscription struct {
	device string
	hints  chan int64
}

type eventHub struct {
	mu        sync.Mutex
	listeners map[string]map[*subscription]struct{}
}

func (hub *eventHub) subscribe(user, device string) (*subscription, func()) {
	hub.mu.Lock()
	defer hub.mu.Unlock()
	if len(hub.listeners[user]) >= 12 {
		return nil, nil
	}
	if hub.listeners[user] == nil {
		hub.listeners[user] = make(map[*subscription]struct{})
	}
	listener := &subscription{device: device, hints: make(chan int64, 1)}
	hub.listeners[user][listener] = struct{}{}
	return listener, func() {
		hub.mu.Lock()
		defer hub.mu.Unlock()
		delete(hub.listeners[user], listener)
		if len(hub.listeners[user]) == 0 {
			delete(hub.listeners, user)
		}
	}
}

func (hub *eventHub) publish(user, device string, latest int64) {
	hub.mu.Lock()
	defer hub.mu.Unlock()
	for listener := range hub.listeners[user] {
		if listener.device == device {
			continue
		}
		seq := latest
		select {
		case pending := <-listener.hints:
			seq = max(seq, pending)
		default:
		}
		listener.hints <- seq
	}
}

func (api *API) events(w http.ResponseWriter, r *http.Request, identity auth.Identity) {
	listener, remove := api.hub.subscribe(identity.UserID, identity.DeviceID)
	if listener == nil {
		writeError(w, http.StatusTooManyRequests, "too_many_connections")
		return
	}
	defer remove()
	compatible := func() bool {
		s, err := api.store.Status(r.Context(), identity.UserID)
		return err == nil && s.Protocol == syncProtocol(r)
	}
	if !compatible() {
		writeError(w, http.StatusConflict, "sync_protocol_mismatch")
		return
	}
	control := http.NewResponseController(w)
	send := func(message string) bool {
		if err := control.SetWriteDeadline(time.Now().Add(5 * time.Second)); err != nil {
			return false
		}
		if _, err := fmt.Fprint(w, message); err != nil {
			return false
		}
		return control.Flush() == nil
	}
	w.Header().Set("Content-Type", "text/event-stream")
	w.Header().Set("X-Accel-Buffering", "no")
	if !send("retry: 5000\n: connected\n\n") {
		return
	}

	expires := time.NewTimer(max(0, time.Until(identity.ExpiresAt)))
	defer expires.Stop()
	ping := time.NewTicker(25 * time.Second)
	defer ping.Stop()
	for {
		select {
		case <-r.Context().Done():
			return
		case <-expires.C:
			return
		case <-ping.C:
			if _, err := api.auth.Authenticate(r.Context(), bearer(r)); err != nil || !compatible() || !send(": ping\n\n") {
				return
			}
		case latest := <-listener.hints:
			if _, err := api.auth.Authenticate(r.Context(), bearer(r)); err != nil || !compatible() ||
				!send(fmt.Sprintf("event: sync_hint\ndata: {\"latest_seq\":%d}\n\n", latest)) {
				return
			}
		}
	}
}
