package httpapi

import (
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net"
	"net/http"
	"strconv"
	"strings"

	"github.com/se-treasurew/PlanTree/server/internal/auth"
	"github.com/se-treasurew/PlanTree/server/internal/store"
	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

type API struct {
	auth              *auth.Service
	store             *store.Store
	allowRegistration bool
	hub               eventHub
	limits            limiter
	passwordSlots     chan struct{}
}

func New(authentication *auth.Service, storage *store.Store, allowRegistration bool) http.Handler {
	api := &API{
		auth: authentication, store: storage, allowRegistration: allowRegistration,
		hub:           eventHub{listeners: make(map[string]map[*subscription]struct{})},
		limits:        limiter{clients: make(map[string]countWindow)},
		passwordSlots: make(chan struct{}, 2),
	}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /api/v1/health", api.health)
	mux.HandleFunc("POST /api/v1/auth/register", api.password(true))
	mux.HandleFunc("POST /api/v1/auth/login", api.password(false))
	mux.HandleFunc("POST /api/v1/auth/refresh", api.refresh)
	mux.HandleFunc("POST /api/v1/auth/logout", api.withIdentity(api.logout))
	mux.HandleFunc("GET /api/v1/auth/me", api.withIdentity(api.me))
	mux.HandleFunc("POST /api/v1/sync/push", api.withIdentity(api.push))
	mux.HandleFunc("GET /api/v1/sync/pull", api.withIdentity(api.pull))
	mux.HandleFunc("GET /api/v1/sync/events", api.withIdentity(api.events))
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		// Native clients do not need CORS. Avoid cross-origin browser sign-ins.
		if r.Header.Get("Origin") != "" {
			writeError(w, http.StatusForbidden, "browser_origin_not_supported")
			return
		}
		if !api.limits.allow("ip:"+remoteIP(r), 360) {
			rateError(w)
			return
		}
		mux.ServeHTTP(w, r)
	})
}

func (api *API) health(w http.ResponseWriter, r *http.Request) {
	epoch, err := api.store.Identity(r.Context())
	if err != nil {
		serviceError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"status":         "ok",
		"server_version": "2.0.0",
		"sync_epoch":     epoch,
		"capabilities": map[string]bool{
			"allow_registration":         api.allowRegistration,
			"require_email_verification": false,
		},
	})
}

func (api *API) password(register bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if register && !api.allowRegistration {
			writeError(w, http.StatusForbidden, "registration_disabled")
			return
		}
		if !api.limits.allow("password:"+remoteIP(r), 40) {
			rateError(w)
			return
		}
		var credentials auth.Credentials
		if !decode(w, r, 4096, &credentials) {
			return
		}
		if !api.limits.allow("login:"+strings.ToLower(credentials.Username), 12) {
			rateError(w)
			return
		}
		select {
		case api.passwordSlots <- struct{}{}:
			defer func() { <-api.passwordSlots }()
		default:
			rateError(w)
			return
		}
		var session auth.Session
		var err error
		status := http.StatusOK
		if register {
			session, err = api.auth.Register(r.Context(), credentials)
			status = http.StatusCreated
		} else {
			session, err = api.auth.Login(r.Context(), credentials)
		}
		if err != nil {
			serviceError(w, r, err)
			return
		}
		writeJSON(w, status, session)
	}
}

func (api *API) refresh(w http.ResponseWriter, r *http.Request) {
	var body struct {
		RefreshToken string `json:"refresh_token"`
	}
	if !decode(w, r, 4096, &body) {
		return
	}
	session, err := api.auth.Refresh(r.Context(), body.RefreshToken)
	if err != nil {
		serviceError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, session)
}

func (api *API) logout(w http.ResponseWriter, r *http.Request, identity auth.Identity) {
	if err := api.auth.Logout(r.Context(), identity); err != nil {
		serviceError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (api *API) me(w http.ResponseWriter, r *http.Request, identity auth.Identity) {
	user, err := api.auth.Me(r.Context(), identity)
	if err != nil {
		serviceError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, user)
}

func (api *API) push(w http.ResponseWriter, r *http.Request, identity auth.Identity) {
	var input sync.PushRequest
	if !decode(w, r, 4<<20, &input) {
		return
	}
	if input.DeviceID != identity.DeviceID {
		writeError(w, http.StatusForbidden, "device_mismatch")
		return
	}
	response, err := api.store.Push(r.Context(), identity.UserID, identity.DeviceID, input)
	if err != nil {
		serviceError(w, r, err)
		return
	}
	api.hub.publish(identity.UserID, identity.DeviceID, response.LatestSeq)
	writeJSON(w, http.StatusOK, response)
}

func (api *API) pull(w http.ResponseWriter, r *http.Request, identity auth.Identity) {
	query := r.URL.Query()
	var since int64
	if raw := query.Get("since_seq"); raw != "" {
		parsed, err := strconv.ParseInt(raw, 10, 64)
		if err != nil || parsed < 0 {
			writeError(w, http.StatusBadRequest, "invalid_cursor")
			return
		}
		since = parsed
	}
	limit := 100
	if raw := query.Get("limit"); raw != "" {
		parsed, err := strconv.Atoi(raw)
		if err != nil || parsed < 1 || parsed > 200 {
			writeError(w, http.StatusBadRequest, "invalid_page_limit")
			return
		}
		limit = parsed
	}
	response, err := api.store.Pull(r.Context(), identity.UserID, query.Get("epoch"), since, limit)
	if err != nil {
		serviceError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, response)
}

func (api *API) withIdentity(next func(http.ResponseWriter, *http.Request, auth.Identity)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		token := bearer(r)
		if token == "" {
			writeError(w, http.StatusUnauthorized, "unauthorized")
			return
		}
		identity, err := api.auth.Authenticate(r.Context(), token)
		if err != nil {
			serviceError(w, r, err)
			return
		}
		if !api.limits.allow("account:"+identity.UserID, 180) {
			rateError(w)
			return
		}
		next(w, r, identity)
	}
}

func bearer(r *http.Request) string {
	parts := strings.Fields(r.Header.Get("Authorization"))
	if len(parts) != 2 || !strings.EqualFold(parts[0], "Bearer") || len(parts[1]) > 2048 {
		return ""
	}
	return parts[1]
}

func remoteIP(r *http.Request) string {
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return host
}

func decode(w http.ResponseWriter, r *http.Request, limit int64, into any) bool {
	reader := json.NewDecoder(http.MaxBytesReader(w, r.Body, limit))
	reader.DisallowUnknownFields()
	err := reader.Decode(into)
	if err == nil {
		if err = reader.Decode(new(any)); errors.Is(err, io.EOF) {
			return true
		}
	}
	var sizeError *http.MaxBytesError
	if errors.As(err, &sizeError) {
		writeError(w, http.StatusRequestEntityTooLarge, "payload_too_large")
	} else {
		writeError(w, http.StatusBadRequest, "invalid_json")
	}
	return false
}

func serviceError(w http.ResponseWriter, r *http.Request, err error) {
	switch {
	case errors.Is(err, auth.ErrUnauthorized):
		writeError(w, http.StatusUnauthorized, "unauthorized")
	case errors.Is(err, auth.ErrUsernameTaken):
		writeError(w, http.StatusConflict, "username_taken")
	case errors.Is(err, auth.ErrInvalid):
		writeError(w, http.StatusBadRequest, "invalid_credentials")
	case errors.Is(err, store.ErrEpochMismatch):
		writeError(w, http.StatusConflict, "sync_reset_required")
	case errors.Is(err, store.ErrBatchReuse):
		writeError(w, http.StatusConflict, "batch_id_reused")
	case errors.Is(err, sync.ErrInvalid):
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid_sync", "message": err.Error()})
	default:
		slog.Error("request failed", "method", r.Method, "path", r.URL.Path, "error", err)
		writeError(w, http.StatusInternalServerError, "internal_error")
	}
}

func rateError(w http.ResponseWriter) {
	w.Header().Set("Retry-After", "60")
	writeError(w, http.StatusTooManyRequests, "rate_limited")
}

func writeError(w http.ResponseWriter, status int, code string) {
	writeJSON(w, status, map[string]string{"error": code})
}

func writeJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}
