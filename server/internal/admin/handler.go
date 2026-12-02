package admin

import (
	"database/sql"
	"embed"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/se-treasurew/PlanTree/server/internal/auth"
	"github.com/se-treasurew/PlanTree/server/internal/mail"
	"github.com/se-treasurew/PlanTree/server/internal/settings"
	"github.com/se-treasurew/PlanTree/server/internal/store"
)

//go:embed web/index.html web/style.css web/app.js
var webFiles embed.FS

const (
	sessionCookieName = "plantree_admin_session"
	adminCSRFHeader   = "X-PlanTree-Admin"
)

type Options struct {
	Auth           *auth.Service
	Store          *store.Store
	Settings       *settings.Store
	Mailer         mail.Sender
	DB             *sql.DB
	DBPath         string
	TrustedProxies []*net.IPNet
}

type Handler struct {
	auth           *auth.Service
	store          *store.Store
	settings       *settings.Store
	mailer         mail.Sender
	db             *sql.DB
	dbPath         string
	trustedProxies []*net.IPNet
	limits         *rateLimiter
	slots          chan struct{}
}

func New(opts Options) http.Handler {
	mailer := opts.Mailer
	if mailer == nil {
		mailer = mail.SMTPSender{}
	}
	h := &Handler{
		auth:           opts.Auth,
		store:          opts.Store,
		settings:       opts.Settings,
		mailer:         mailer,
		db:             opts.DB,
		dbPath:         opts.DBPath,
		trustedProxies: opts.TrustedProxies,
		limits:         &rateLimiter{windows: make(map[string]rateWindow)},
		slots:          make(chan struct{}, 2),
	}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /admin", h.serveIndex)
	mux.HandleFunc("GET /admin/", h.serveIndex)
	mux.HandleFunc("GET /admin/assets/{name}", h.serveAsset)
	mux.HandleFunc("GET /admin/api/status", h.status)
	mux.HandleFunc("POST /admin/api/login", h.withCSRF(h.login))
	mux.HandleFunc("POST /admin/api/logout", h.withCSRF(h.logout))
	mux.HandleFunc("GET /admin/api/dashboard", h.withAdmin(h.dashboard))
	mux.HandleFunc("POST /admin/api/prune", h.withCSRF(h.withAdmin(h.prune)))
	mux.HandleFunc("GET /admin/api/users", h.withAdmin(h.listUsers))
	mux.HandleFunc("POST /admin/api/users", h.withCSRF(h.withAdmin(h.createUser)))
	mux.HandleFunc("POST /admin/api/users/{id}/reset-password", h.withCSRF(h.withAdmin(h.resetUserPassword)))
	mux.HandleFunc("POST /admin/api/users/{id}/status", h.withCSRF(h.withAdmin(h.setUserStatus)))
	mux.HandleFunc("POST /admin/api/users/{id}/revoke-sessions", h.withCSRF(h.withAdmin(h.revokeUserSessions)))
	mux.HandleFunc("GET /admin/api/users/{id}/sessions", h.withAdmin(h.listUserSessions))
	mux.HandleFunc("DELETE /admin/api/sessions/{sessionId}", h.withCSRF(h.withAdmin(h.revokeSession)))
	mux.HandleFunc("GET /admin/api/settings", h.withAdmin(h.getSettings))
	mux.HandleFunc("PUT /admin/api/settings", h.withCSRF(h.withAdmin(h.updateSettings)))
	mux.HandleFunc("POST /admin/api/settings/test-email", h.withCSRF(h.withAdmin(h.sendTestEmail)))
	mux.HandleFunc("POST /admin/api/admin/password", h.withCSRF(h.withAdmin(h.changeAdminPassword)))
	mux.HandleFunc("POST /admin/api/backup", h.withCSRF(h.withAdmin(h.downloadBackup)))
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("X-Frame-Options", "DENY")
		w.Header().Set("Referrer-Policy", "same-origin")
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("Content-Security-Policy", "default-src 'self'; style-src 'self'; script-src 'self'; img-src 'self' data:; base-uri 'none'; frame-ancestors 'none'")
		mux.ServeHTTP(w, r)
	})
}

func (h *Handler) serveIndex(w http.ResponseWriter, r *http.Request) {
	if r.URL.Path != "/admin" && r.URL.Path != "/admin/" {
		http.NotFound(w, r)
		return
	}
	content, err := webFiles.ReadFile("web/index.html")
	if err != nil {
		http.Error(w, "admin UI missing", http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	_, _ = w.Write(content)
}

func (h *Handler) serveAsset(w http.ResponseWriter, r *http.Request) {
	name := r.PathValue("name")
	var contentType string
	switch name {
	case "style.css":
		contentType = "text/css; charset=utf-8"
	case "app.js":
		contentType = "application/javascript; charset=utf-8"
	default:
		http.NotFound(w, r)
		return
	}
	content, err := webFiles.ReadFile("web/" + name)
	if err != nil {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Content-Type", contentType)
	_, _ = w.Write(content)
}

func (h *Handler) status(w http.ResponseWriter, r *http.Request) {
	configured, err := h.auth.HasAdmin(r.Context())
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "无法读取管理员状态")
		return
	}
	if !configured {
		writeJSON(w, http.StatusOK, map[string]any{
			"configured":    false,
			"authenticated": false,
		})
		return
	}
	admin, err := h.authenticateCookie(r)
	if err != nil {
		writeJSON(w, http.StatusOK, map[string]any{
			"configured":    true,
			"authenticated": false,
		})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"configured":    true,
		"authenticated": true,
		"admin":         admin,
	})
}

func (h *Handler) login(w http.ResponseWriter, r *http.Request) {
	configured, err := h.auth.HasAdmin(r.Context())
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "无法读取管理员配置")
		return
	}
	if !configured {
		writeErr(w, http.StatusServiceUnavailable, "admin_not_configured", "尚未配置管理员账号，请设置 ADMIN_PASSWORD 或运行 set-admin 命令。")
		return
	}
	if !h.limits.allow("admin_login:"+h.clientIP(r), 15) {
		writeErr(w, http.StatusTooManyRequests, "rate_limited", "尝试次数过多，请稍后重试。")
		return
	}
	var body struct {
		Username string `json:"username"`
		Password string `json:"password"`
	}
	if !decodeJSON(w, r, 4096, &body) {
		return
	}
	select {
	case h.slots <- struct{}{}:
		defer func() { <-h.slots }()
	default:
		writeErr(w, http.StatusTooManyRequests, "rate_limited", "服务繁忙，请稍后重试。")
		return
	}
	token, admin, err := h.auth.AdminLogin(r.Context(), body.Username, body.Password)
	if err != nil {
		if errors.Is(err, auth.ErrUnauthorized) {
			writeErr(w, http.StatusUnauthorized, "unauthorized", "管理员用户名或密码错误。")
			return
		}
		slog.Error("admin login failed", "error", err)
		writeErr(w, http.StatusInternalServerError, "internal_error", "登录失败")
		return
	}
	h.setCookie(w, r, token, int((12 * time.Hour).Seconds()))
	writeJSON(w, http.StatusOK, map[string]any{"admin": admin})
}

func (h *Handler) logout(w http.ResponseWriter, r *http.Request) {
	if cookie, err := r.Cookie(sessionCookieName); err == nil && cookie.Value != "" {
		_ = h.auth.AdminLogout(r.Context(), cookie.Value)
	}
	h.setCookie(w, r, "", -1)
	w.WriteHeader(http.StatusNoContent)
}

func (h *Handler) dashboard(w http.ResponseWriter, r *http.Request, admin auth.AdminAccount) {
	authStats, err := h.auth.Stats(r.Context())
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "无法读取用户统计")
		return
	}
	storeStats, err := h.store.Stats(r.Context())
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "无法读取同步统计")
		return
	}
	epoch, err := h.store.Identity(r.Context())
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "无法读取同步世代")
		return
	}
	rt, err := h.settings.Get(r.Context())
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "无法读取运行时设置")
		return
	}
	var dbSize int64
	if h.dbPath != "" {
		if info, err := os.Stat(h.dbPath); err == nil {
			dbSize = info.Size()
		}
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"admin":                      admin,
		"server_version":             "2.0.0",
		"sync_epoch":                 epoch,
		"db_size_bytes":              dbSize,
		"trusted_proxies_count":      len(h.trustedProxies),
		"allow_registration":         rt.AllowRegistration,
		"require_email_verification": rt.RequireEmailVerification,
		"smtp_configured":            rt.SMTP.Configured(),
		"site_name":                  rt.SiteName,
		"auth":                       authStats,
		"store":                      storeStats,
	})
}

func (h *Handler) prune(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	authPruned, err := h.auth.PruneExpired(r.Context())
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "清理过期凭据失败")
		return
	}
	batchPruned, err := h.store.PruneExpired(r.Context(), time.Now())
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "清理过期同步批次失败")
		return
	}
	writeJSON(w, http.StatusOK, map[string]int64{
		"auth_pruned":  authPruned,
		"batch_pruned": batchPruned,
	})
}

func (h *Handler) listUsers(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	users, err := h.auth.ListUsers(r.Context(), r.URL.Query().Get("q"))
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "无法获取用户列表")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"users": users})
}

func (h *Handler) createUser(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	var body struct {
		Username string `json:"username"`
		Email    string `json:"email"`
		Password string `json:"password"`
	}
	if !decodeJSON(w, r, 4096, &body) {
		return
	}
	user, err := h.auth.AdminCreateUser(r.Context(), body.Username, body.Email, body.Password)
	if err != nil {
		writeAuthErr(w, err)
		return
	}
	writeJSON(w, http.StatusCreated, map[string]any{"user": user})
}

func (h *Handler) resetUserPassword(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	var body struct {
		NewPassword string `json:"new_password"`
	}
	if !decodeJSON(w, r, 4096, &body) {
		return
	}
	if err := h.auth.AdminResetUserPassword(r.Context(), r.PathValue("id"), body.NewPassword); err != nil {
		writeAuthErr(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (h *Handler) setUserStatus(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	var body struct {
		Disabled bool `json:"disabled"`
	}
	if !decodeJSON(w, r, 1024, &body) {
		return
	}
	if err := h.auth.AdminSetUserDisabled(r.Context(), r.PathValue("id"), body.Disabled); err != nil {
		writeAuthErr(w, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (h *Handler) revokeUserSessions(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	count, err := h.auth.AdminRevokeUserSessions(r.Context(), r.PathValue("id"))
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "吊销设备会话失败")
		return
	}
	writeJSON(w, http.StatusOK, map[string]int64{"revoked": count})
}

func (h *Handler) listUserSessions(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	sessions, err := h.auth.AdminListUserSessions(r.Context(), r.PathValue("id"))
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "读取设备列表失败")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"sessions": sessions})
}

func (h *Handler) revokeSession(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	if err := h.auth.AdminRevokeSession(r.Context(), r.PathValue("sessionId")); err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "吊销会话失败")
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (h *Handler) getSettings(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	rt, err := h.settings.Get(r.Context())
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "无法读取设置")
		return
	}
	writeJSON(w, http.StatusOK, publicSettingsView(rt))
}

func (h *Handler) updateSettings(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	var body struct {
		AllowRegistration        *bool               `json:"allow_registration"`
		RequireEmailVerification *bool               `json:"require_email_verification"`
		SiteName                 *string             `json:"site_name"`
		SMTP                     *settings.SMTPPatch `json:"smtp"`
	}
	if !decodeJSON(w, r, 16384, &body) {
		return
	}
	updated, err := h.settings.Update(r.Context(), settings.UpdatePatch{
		AllowRegistration:        body.AllowRegistration,
		RequireEmailVerification: body.RequireEmailVerification,
		SiteName:                 body.SiteName,
		SMTP:                     body.SMTP,
	})
	if err != nil {
		writeErr(w, http.StatusBadRequest, "invalid_settings", err.Error())
		return
	}
	writeJSON(w, http.StatusOK, publicSettingsView(updated))
}

func (h *Handler) sendTestEmail(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	var body struct {
		To   string              `json:"to"`
		SMTP *settings.SMTPPatch `json:"smtp"`
	}
	if !decodeJSON(w, r, 8192, &body) {
		return
	}
	to, ok := auth.ValidEmail(body.To)
	if !ok {
		writeErr(w, http.StatusBadRequest, "invalid_email", "请输入有效的收件人邮箱地址。")
		return
	}
	rt, err := h.settings.Get(r.Context())
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "internal_error", "无法读取邮件设置")
		return
	}
	cfg := rt.SMTP
	if body.SMTP != nil {
		password := rt.SMTP.Password
		if body.SMTP.ClearPassword {
			password = ""
		} else if body.SMTP.Password != "" {
			password = body.SMTP.Password
		}
		cfg = mail.Config{
			Host:        body.SMTP.Host,
			Port:        body.SMTP.Port,
			Username:    body.SMTP.Username,
			Password:    password,
			FromAddress: body.SMTP.FromAddress,
			FromName:    body.SMTP.FromName,
			TLSMode:     body.SMTP.TLSMode,
		}.Normalized()
	}
	if !cfg.Configured() {
		writeErr(w, http.StatusBadRequest, "email_not_configured", "请先填写完整的 SMTP 服务器地址、端口与发件人邮箱。")
		return
	}
	subject := fmt.Sprintf("[%s] SMTP 测试邮件", rt.SiteName)
	text := fmt.Sprintf("您好：\n\n这是一封来自 %s 管理后台的 SMTP 连通性测试邮件。\n收到此邮件说明邮件服务配置正常。\n", rt.SiteName)
	if err := h.mailer.Send(r.Context(), cfg, to, subject, text); err != nil {
		writeErr(w, http.StatusBadGateway, "email_send_failed", fmt.Sprintf("发送失败：%v", err))
		return
	}
	writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
}

func (h *Handler) changeAdminPassword(w http.ResponseWriter, r *http.Request, admin auth.AdminAccount) {
	var body struct {
		CurrentPassword string `json:"current_password"`
		NewPassword     string `json:"new_password"`
	}
	if !decodeJSON(w, r, 4096, &body) {
		return
	}
	if err := h.auth.ChangeAdminPassword(r.Context(), admin.ID, body.CurrentPassword, body.NewPassword); err != nil {
		writeAuthErr(w, err)
		return
	}
	h.setCookie(w, r, "", -1)
	w.WriteHeader(http.StatusNoContent)
}

func (h *Handler) downloadBackup(w http.ResponseWriter, r *http.Request, _ auth.AdminAccount) {
	if h.db == nil {
		writeErr(w, http.StatusServiceUnavailable, "backup_unavailable", "当前环境不支持热备下载")
		return
	}
	tmpDir, err := os.MkdirTemp("", "plantree-backup-*")
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "backup_failed", "无法创建临时备份目录")
		return
	}
	defer os.RemoveAll(tmpDir)
	filename := fmt.Sprintf("plantree-backup-%s.sqlite", time.Now().UTC().Format("20060102-150405"))
	target := filepath.Join(tmpDir, filename)
	if _, err := h.db.ExecContext(r.Context(), `VACUUM INTO ?`, target); err != nil {
		slog.Error("admin backup failed", "error", err)
		writeErr(w, http.StatusInternalServerError, "backup_failed", "生成数据库快照失败")
		return
	}
	file, err := os.Open(target)
	if err != nil {
		writeErr(w, http.StatusInternalServerError, "backup_failed", "无法读取数据库快照")
		return
	}
	defer file.Close()
	w.Header().Set("Content-Type", "application/octet-stream")
	w.Header().Set("Content-Disposition", fmt.Sprintf(`attachment; filename="%s"`, filename))
	_, _ = io.Copy(w, file)
}

func (h *Handler) withAdmin(next func(http.ResponseWriter, *http.Request, auth.AdminAccount)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		admin, err := h.authenticateCookie(r)
		if err != nil {
			writeErr(w, http.StatusUnauthorized, "unauthorized", "请先登录管理后台。")
			return
		}
		next(w, r, admin)
	}
}

func (h *Handler) withCSRF(next http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if r.Header.Get(adminCSRFHeader) != "1" {
			writeErr(w, http.StatusForbidden, "csrf_failed", "缺少管理台安全请求头。")
			return
		}
		if origin := strings.TrimSpace(r.Header.Get("Origin")); origin != "" {
			parsed, err := url.Parse(origin)
			if err != nil || !strings.EqualFold(parsed.Host, r.Host) {
				writeErr(w, http.StatusForbidden, "csrf_failed", "禁止跨站请求。")
				return
			}
		}
		next(w, r)
	}
}

func (h *Handler) authenticateCookie(r *http.Request) (auth.AdminAccount, error) {
	cookie, err := r.Cookie(sessionCookieName)
	if err != nil || strings.TrimSpace(cookie.Value) == "" {
		return auth.AdminAccount{}, auth.ErrUnauthorized
	}
	return h.auth.AuthenticateAdmin(r.Context(), cookie.Value)
}

func (h *Handler) setCookie(w http.ResponseWriter, r *http.Request, value string, maxAge int) {
	secure := r.TLS != nil
	if !secure && len(h.trustedProxies) > 0 {
		peer := parseHost(r.RemoteAddr)
		if ip := net.ParseIP(peer); ip != nil && isTrusted(ip, h.trustedProxies) {
			secure = strings.EqualFold(r.Header.Get("X-Forwarded-Proto"), "https")
		}
	}
	http.SetCookie(w, &http.Cookie{
		Name:     sessionCookieName,
		Value:    value,
		Path:     "/admin",
		HttpOnly: true,
		SameSite: http.SameSiteStrictMode,
		Secure:   secure,
		MaxAge:   maxAge,
	})
}

func (h *Handler) clientIP(r *http.Request) string {
	peer := parseHost(r.RemoteAddr)
	if len(h.trustedProxies) == 0 {
		return peer
	}
	peerIP := net.ParseIP(peer)
	if peerIP == nil || !isTrusted(peerIP, h.trustedProxies) {
		return peer
	}
	if xff := r.Header.Get("X-Forwarded-For"); xff != "" {
		parts := strings.Split(xff, ",")
		for i := len(parts) - 1; i >= 0; i-- {
			if ip := net.ParseIP(strings.TrimSpace(parts[i])); ip != nil && !isTrusted(ip, h.trustedProxies) {
				return ip.String()
			}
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
	for _, n := range nets {
		if n.Contains(ip) {
			return true
		}
	}
	return false
}

func publicSettingsView(rt settings.Runtime) map[string]any {
	return map[string]any{
		"allow_registration":         rt.AllowRegistration,
		"require_email_verification": rt.RequireEmailVerification,
		"site_name":                  rt.SiteName,
		"smtp": map[string]any{
			"configured":   rt.SMTP.Configured(),
			"host":         rt.SMTP.Host,
			"port":         rt.SMTP.Port,
			"username":     rt.SMTP.Username,
			"has_password": rt.SMTP.Password != "",
			"from_address": rt.SMTP.FromAddress,
			"from_name":    rt.SMTP.FromName,
			"tls_mode":     rt.SMTP.TLSMode,
		},
	}
}

func writeAuthErr(w http.ResponseWriter, err error) {
	switch {
	case errors.Is(err, auth.ErrInvalidCurrentPassword):
		writeErr(w, http.StatusForbidden, "invalid_current_password", "当前密码不正确。")
	case errors.Is(err, auth.ErrSamePassword):
		writeErr(w, http.StatusBadRequest, "same_password", "新密码不能与当前密码相同。")
	case errors.Is(err, auth.ErrUsernameTaken):
		writeErr(w, http.StatusConflict, "username_taken", "用户名已被使用。")
	case errors.Is(err, auth.ErrEmailTaken):
		writeErr(w, http.StatusConflict, "email_taken", "该邮箱已被使用。")
	case errors.Is(err, auth.ErrUserNotFound):
		writeErr(w, http.StatusNotFound, "user_not_found", "未找到对应用户。")
	case errors.Is(err, auth.ErrInvalid):
		writeErr(w, http.StatusBadRequest, "invalid_input", "输入格式有误（用户名 3–32 位字母/数字/下划线，密码至少 8 位且含字母/数字/符号中至少两种）。")
	default:
		writeErr(w, http.StatusInternalServerError, "internal_error", "操作失败，请检查服务端日志。")
	}
}

func decodeJSON(w http.ResponseWriter, r *http.Request, limit int64, into any) bool {
	reader := json.NewDecoder(http.MaxBytesReader(w, r.Body, limit))
	reader.DisallowUnknownFields()
	if err := reader.Decode(into); err != nil {
		writeErr(w, http.StatusBadRequest, "invalid_json", "请求体格式无效。")
		return false
	}
	if err := reader.Decode(new(any)); !errors.Is(err, io.EOF) {
		writeErr(w, http.StatusBadRequest, "invalid_json", "请求体格式无效。")
		return false
	}
	return true
}

func writeErr(w http.ResponseWriter, status int, code, message string) {
	writeJSON(w, status, map[string]string{"error": code, "message": message})
}

func writeJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}

type rateWindow struct {
	start time.Time
	count int
}

type rateLimiter struct {
	mu      sync.Mutex
	windows map[string]rateWindow
}

func (l *rateLimiter) allow(key string, limit int) bool {
	now := time.Now()
	l.mu.Lock()
	defer l.mu.Unlock()
	w, ok := l.windows[key]
	if !ok || now.Sub(w.start) >= time.Minute {
		w = rateWindow{start: now}
	}
	if w.count >= limit {
		return false
	}
	w.count++
	l.windows[key] = w
	return true
}
