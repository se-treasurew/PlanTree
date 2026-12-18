package httpapi

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"log/slog"
	"net"
	"net/http"
	"strconv"
	"strings"

	"github.com/se-treasurew/PlanTree/server/internal/auth"
	"github.com/se-treasurew/PlanTree/server/internal/mail"
	"github.com/se-treasurew/PlanTree/server/internal/settings"
	"github.com/se-treasurew/PlanTree/server/internal/store"
	"github.com/se-treasurew/PlanTree/server/internal/sync"
)

type Options struct {
	Auth              *auth.Service
	Store             *store.Store
	Settings          *settings.Store
	Mailer            mail.Sender
	AllowRegistration bool
	TrustedProxies    []*net.IPNet
}

type API struct {
	auth              *auth.Service
	store             *store.Store
	settings          *settings.Store
	mailer            mail.Sender
	allowRegistration bool
	trustedProxies    []*net.IPNet
	hub               *eventHub
	limits            *limiter
	passwordSlots     chan struct{}
}

func New(authentication *auth.Service, storage *store.Store, allowRegistration bool) http.Handler {
	return NewWithOptions(Options{
		Auth:              authentication,
		Store:             storage,
		AllowRegistration: allowRegistration,
	})
}

func NewWithOptions(opts Options) http.Handler {
	mailer := opts.Mailer
	if mailer == nil {
		mailer = mail.SMTPSender{}
	}
	api := &API{
		auth:              opts.Auth,
		store:             opts.Store,
		settings:          opts.Settings,
		mailer:            mailer,
		allowRegistration: opts.AllowRegistration,
		trustedProxies:    opts.TrustedProxies,
		hub:               &eventHub{listeners: make(map[string]map[*subscription]struct{})},
		limits:            &limiter{clients: make(map[string]countWindow)},
		passwordSlots:     make(chan struct{}, 2),
	}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /api/v1/health", api.health)
	mux.HandleFunc("POST /api/v1/auth/email-code", api.sendPublicEmailCode)
	mux.HandleFunc("POST /api/v1/auth/register", api.password(true))
	mux.HandleFunc("POST /api/v1/auth/login", api.password(false))
	mux.HandleFunc("POST /api/v1/auth/reset-password", api.resetPassword)
	mux.HandleFunc("POST /api/v1/auth/refresh", api.refresh)
	mux.HandleFunc("POST /api/v1/auth/logout", api.withIdentity(api.logout))
	mux.HandleFunc("GET /api/v1/auth/me", api.withIdentity(api.me))
	mux.HandleFunc("POST /api/v1/auth/change-password", api.withIdentity(api.changePassword))
	mux.HandleFunc("POST /api/v1/auth/bind-email/code", api.withIdentity(api.sendBindEmailCode))
	mux.HandleFunc("POST /api/v1/auth/bind-email", api.withIdentity(api.bindEmail))
	mux.HandleFunc("POST /api/v1/sync/push", api.withIdentity(api.push))
	mux.HandleFunc("GET /api/v1/sync/pull", api.withIdentity(api.pull))
	mux.HandleFunc("GET /api/v1/sync/events", api.withIdentity(api.events))
	mux.HandleFunc("GET /api/v2/sync/status", api.withIdentity(api.syncStatus))
	mux.HandleFunc("POST /api/v2/sync/upgrade", api.withIdentity(api.upgrade))
	mux.HandleFunc("POST /api/v2/sync/push", api.withIdentity(api.push))
	mux.HandleFunc("GET /api/v2/sync/pull", api.withIdentity(api.pull))
	mux.HandleFunc("GET /api/v2/sync/events", api.withIdentity(api.events))
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		// Native clients do not need CORS. Avoid cross-origin browser sign-ins.
		if r.Header.Get("Origin") != "" {
			writeError(w, http.StatusForbidden, "browser_origin_not_supported")
			return
		}
		if !api.limits.allow("ip:"+api.remoteIP(r), 360) {
			rateError(w)
			return
		}
		mux.ServeHTTP(w, r)
	})
}

func (api *API) runtimeSettings(ctx context.Context) (settings.Runtime, error) {
	if api.settings != nil {
		return api.settings.Get(ctx)
	}
	return settings.Runtime{
		AllowRegistration: api.allowRegistration,
		SiteName:          "PlanTree",
	}, nil
}

func (api *API) health(w http.ResponseWriter, r *http.Request) {
	epoch, err := api.store.Identity(r.Context())
	if err != nil {
		serviceError(w, r, err)
		return
	}
	rt, err := api.runtimeSettings(r.Context())
	if err != nil {
		serviceError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"status":         "ok",
		"server_version": "3.0.0",
		"sync_epoch":     epoch,
		"capabilities": map[string]bool{
			"allow_registration":         rt.AllowRegistration,
			"require_email_verification": rt.RequireEmailVerification,
			"email_enabled":              rt.SMTP.Configured(),
			"task_colors":                true,
			"long_term_goals":            true,
			"plan_history":               true,
		},
	})
}

func (api *API) sendPublicEmailCode(w http.ResponseWriter, r *http.Request) {
	ip := api.remoteIP(r)
	if !api.limits.allow("email_ip:"+ip, 10) {
		rateError(w)
		return
	}
	var body struct {
		Email   string `json:"email"`
		Purpose string `json:"purpose"`
	}
	if !decode(w, r, 4096, &body) {
		return
	}
	if body.Purpose != auth.PurposeRegister && body.Purpose != auth.PurposeResetPassword {
		writeError(w, http.StatusBadRequest, "invalid_credentials")
		return
	}
	rt, err := api.runtimeSettings(r.Context())
	if err != nil {
		serviceError(w, r, err)
		return
	}
	if body.Purpose == auth.PurposeRegister && !rt.AllowRegistration {
		writeError(w, http.StatusForbidden, "registration_disabled")
		return
	}
	if !rt.SMTP.Configured() {
		writeError(w, http.StatusServiceUnavailable, "email_not_configured")
		return
	}
	emailLower, ok := auth.ValidEmail(body.Email)
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid_credentials")
		return
	}
	if !api.limits.allow("email_addr:"+emailLower, 3) {
		rateError(w)
		return
	}
	code, err := api.auth.IssueEmailCode(r.Context(), emailLower, body.Purpose, "")
	if errors.Is(err, auth.ErrUserNotFound) && body.Purpose == auth.PurposeResetPassword {
		// Prevent email enumeration on password reset.
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
		return
	}
	if err != nil {
		serviceError(w, r, err)
		return
	}
	subject, text := mail.VerificationEmail(rt.SiteName, body.Purpose, code)
	if err := api.mailer.Send(r.Context(), rt.SMTP, emailLower, subject, text); err != nil {
		slog.Error("failed to send verification email", "purpose", body.Purpose, "error", err)
		writeError(w, http.StatusBadGateway, "email_send_failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func (api *API) sendBindEmailCode(w http.ResponseWriter, r *http.Request, identity auth.Identity) {
	if !api.limits.allow("bind_email_user:"+identity.UserID, 5) {
		rateError(w)
		return
	}
	var body struct {
		Email string `json:"email"`
	}
	if !decode(w, r, 4096, &body) {
		return
	}
	rt, err := api.runtimeSettings(r.Context())
	if err != nil {
		serviceError(w, r, err)
		return
	}
	if !rt.SMTP.Configured() {
		writeError(w, http.StatusServiceUnavailable, "email_not_configured")
		return
	}
	emailLower, ok := auth.ValidEmail(body.Email)
	if !ok {
		writeError(w, http.StatusBadRequest, "invalid_credentials")
		return
	}
	code, err := api.auth.IssueEmailCode(r.Context(), emailLower, auth.PurposeBindEmail, identity.UserID)
	if err != nil {
		serviceError(w, r, err)
		return
	}
	subject, text := mail.VerificationEmail(rt.SiteName, auth.PurposeBindEmail, code)
	if err := api.mailer.Send(r.Context(), rt.SMTP, emailLower, subject, text); err != nil {
		slog.Error("failed to send bind email verification", "error", err)
		writeError(w, http.StatusBadGateway, "email_send_failed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func (api *API) bindEmail(w http.ResponseWriter, r *http.Request, identity auth.Identity) {
	if !api.limits.allow("password:"+api.remoteIP(r), 40) ||
		!api.limits.allow("bind_email_submit:"+identity.UserID, 12) {
		rateError(w)
		return
	}
	var body struct {
		Email           string `json:"email"`
		Code            string `json:"code"`
		CurrentPassword string `json:"current_password"`
	}
	if !decode(w, r, 4096, &body) {
		return
	}
	select {
	case api.passwordSlots <- struct{}{}:
		defer func() { <-api.passwordSlots }()
	default:
		rateError(w)
		return
	}
	user, err := api.auth.BindEmail(r.Context(), identity, body.Email, body.Code, body.CurrentPassword)
	if err != nil {
		serviceError(w, r, err)
		return
	}
	writeJSON(w, http.StatusOK, user)
}

func (api *API) changePassword(w http.ResponseWriter, r *http.Request, identity auth.Identity) {
	if !api.limits.allow("password:"+api.remoteIP(r), 40) ||
		!api.limits.allow("change_pw:"+identity.UserID, 10) {
		rateError(w)
		return
	}
	var body struct {
		CurrentPassword string `json:"current_password"`
		NewPassword     string `json:"new_password"`
	}
	if !decode(w, r, 4096, &body) {
		return
	}
	select {
	case api.passwordSlots <- struct{}{}:
		defer func() { <-api.passwordSlots }()
	default:
		rateError(w)
		return
	}
	if err := api.auth.ChangePassword(r.Context(), identity, body.CurrentPassword, body.NewPassword); err != nil {
		serviceError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (api *API) resetPassword(w http.ResponseWriter, r *http.Request) {
	if !api.limits.allow("password:"+api.remoteIP(r), 40) {
		rateError(w)
		return
	}
	var body struct {
		Email       string `json:"email"`
		Code        string `json:"code"`
		NewPassword string `json:"new_password"`
	}
	if !decode(w, r, 4096, &body) {
		return
	}
	if !api.limits.allow("reset_pw:"+strings.ToLower(strings.TrimSpace(body.Email)), 10) {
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
	if err := api.auth.ResetPasswordByEmail(r.Context(), body.Email, body.Code, body.NewPassword); err != nil {
		serviceError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (api *API) password(register bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		rt, err := api.runtimeSettings(r.Context())
		if err != nil {
			serviceError(w, r, err)
			return
		}
		if register && !rt.AllowRegistration {
			writeError(w, http.StatusForbidden, "registration_disabled")
			return
		}
		if register && rt.RequireEmailVerification && !rt.SMTP.Configured() {
			writeError(w, http.StatusServiceUnavailable, "email_not_configured")
			return
		}
		if !api.limits.allow("password:"+api.remoteIP(r), 40) {
			rateError(w)
			return
		}
		var credentials auth.Credentials
		if !decode(w, r, 4096, &credentials) {
			return
		}
		rateKey := strings.TrimSpace(credentials.Identifier)
		if rateKey == "" {
			rateKey = strings.TrimSpace(credentials.Username)
		}
		if !api.limits.allow("login:"+strings.ToLower(rateKey), 12) {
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
		status := http.StatusOK
		if register {
			session, err = api.auth.RegisterWithPolicy(r.Context(), credentials, rt.RequireEmailVerification)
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
	response, err := api.store.PushProtocol(r.Context(), identity.UserID, identity.DeviceID, input, syncProtocol(r))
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
	response, err := api.store.PullProtocol(r.Context(), identity.UserID, query.Get("epoch"), since, limit, syncProtocol(r))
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
		if !api.limits.allow("user:"+identity.UserID, 180) {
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

func (api *API) remoteIP(r *http.Request) string {
	peer := parseHost(r.RemoteAddr)
	if len(api.trustedProxies) == 0 {
		return peer
	}
	peerIP := net.ParseIP(peer)
	if peerIP == nil || !isTrusted(peerIP, api.trustedProxies) {
		return peer
	}
	if xff := r.Header.Get("X-Forwarded-For"); xff != "" {
		parts := strings.Split(xff, ",")
		for i := len(parts) - 1; i >= 0; i-- {
			candidate := strings.TrimSpace(parts[i])
			ip := net.ParseIP(candidate)
			if ip == nil {
				continue
			}
			if !isTrusted(ip, api.trustedProxies) {
				return ip.String()
			}
		}
	}
	if realIP := strings.TrimSpace(r.Header.Get("X-Real-IP")); realIP != "" {
		if ip := net.ParseIP(realIP); ip != nil && !isTrusted(ip, api.trustedProxies) {
			return ip.String()
		}
	}
	return peer
}

func parseHost(addr string) string {
	host, _, err := net.SplitHostPort(addr)
	if err != nil {
		return addr
	}
	return host
}

func isTrusted(ip net.IP, nets []*net.IPNet) bool {
	for _, network := range nets {
		if network.Contains(ip) {
			return true
		}
	}
	return false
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
	case errors.Is(err, auth.ErrInvalidCurrentPassword):
		// Use 403 rather than 401 so authenticated clients never confuse a wrong
		// current password with an expired Bearer access token.
		writeError(w, http.StatusForbidden, "invalid_current_password")
	case errors.Is(err, auth.ErrUsernameTaken):
		writeError(w, http.StatusConflict, "username_taken")
	case errors.Is(err, auth.ErrEmailTaken):
		writeError(w, http.StatusConflict, "email_taken")
	case errors.Is(err, auth.ErrEmailAlreadyBound):
		writeError(w, http.StatusConflict, "email_already_bound")
	case errors.Is(err, auth.ErrEmailRequired):
		writeError(w, http.StatusBadRequest, "email_required")
	case errors.Is(err, auth.ErrInvalidCode):
		writeError(w, http.StatusBadRequest, "invalid_code")
	case errors.Is(err, auth.ErrCodeCooldown):
		w.Header().Set("Retry-After", "60")
		writeError(w, http.StatusTooManyRequests, "code_cooldown")
	case errors.Is(err, auth.ErrSamePassword):
		writeError(w, http.StatusBadRequest, "same_password")
	case errors.Is(err, auth.ErrInvalid):
		writeError(w, http.StatusBadRequest, "invalid_credentials")
	case errors.Is(err, store.ErrProtocol):
		writeError(w, http.StatusConflict, "sync_protocol_mismatch")
	case errors.Is(err, store.ErrCursorChanged):
		writeError(w, http.StatusConflict, "sync_cursor_changed")
	case errors.Is(err, sync.ErrRevision):
		writeError(w, http.StatusConflict, "plan_revision_conflict")
	case errors.Is(err, store.ErrEpochMismatch):
		writeError(w, http.StatusConflict, "sync_reset_required")
	case errors.Is(err, store.ErrBatchReuse):
		writeError(w, http.StatusConflict, "batch_id_reused")
	case errors.Is(err, sync.ErrInvalid):
		writeJSON(w, http.StatusBadRequest, map[string]string{"error": "invalid_sync", "message": err.Error()})
	default:
		slog.Error("request failed", "category", "internal_error", "route", r.Pattern)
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
