package mail

import (
	"context"
	"crypto/rand"
	"crypto/tls"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"mime"
	"net"
	"net/mail"
	"net/smtp"
	"strings"
	"time"
)

const (
	TLSImplicit = "implicit_tls"
	TLSStartTLS = "starttls"
	TLSNone     = "none"
)

var (
	ErrNotConfigured = errors.New("SMTP email service is not configured")
	ErrInvalidConfig = errors.New("invalid SMTP configuration")
)

type Config struct {
	Host        string `json:"host"`
	Port        int    `json:"port"`
	Username    string `json:"username"`
	Password    string `json:"password,omitempty"`
	FromAddress string `json:"from_address"`
	FromName    string `json:"from_name"`
	TLSMode     string `json:"tls_mode"`
}

func (c Config) Configured() bool {
	return strings.TrimSpace(c.Host) != "" &&
		c.Port >= 1 && c.Port <= 65535 &&
		strings.TrimSpace(c.FromAddress) != ""
}

func (c Config) Normalized() Config {
	out := Config{
		Host:        strings.TrimSpace(c.Host),
		Port:        c.Port,
		Username:    strings.TrimSpace(c.Username),
		Password:    c.Password,
		FromAddress: strings.TrimSpace(c.FromAddress),
		FromName:    strings.TrimSpace(c.FromName),
		TLSMode:     strings.ToLower(strings.TrimSpace(c.TLSMode)),
	}
	if out.TLSMode == "" {
		if out.Port == 465 {
			out.TLSMode = TLSImplicit
		} else {
			out.TLSMode = TLSStartTLS
		}
	}
	if out.FromName == "" {
		out.FromName = "PlanTree"
	}
	return out
}

func (c Config) Validate() error {
	n := c.Normalized()
	if n.Host == "" && n.Port == 0 && n.FromAddress == "" && n.Username == "" && n.Password == "" {
		return nil
	}
	if n.Host == "" || strings.ContainsAny(n.Host, "\r\n\t ") {
		return fmt.Errorf("%w: SMTP host is required", ErrInvalidConfig)
	}
	if n.Port < 1 || n.Port > 65535 {
		return fmt.Errorf("%w: SMTP port must be between 1 and 65535", ErrInvalidConfig)
	}
	if strings.ContainsAny(n.FromAddress, "\r\n") || strings.ContainsAny(n.FromName, "\r\n") {
		return fmt.Errorf("%w: invalid sender header", ErrInvalidConfig)
	}
	parsed, err := mail.ParseAddress(n.FromAddress)
	if err != nil || parsed.Address != n.FromAddress {
		return fmt.Errorf("%w: from_address must be a plain email address", ErrInvalidConfig)
	}
	switch n.TLSMode {
	case TLSImplicit, TLSStartTLS, TLSNone:
	default:
		return fmt.Errorf("%w: tls_mode must be implicit_tls, starttls, or none", ErrInvalidConfig)
	}
	return nil
}

type Sender interface {
	Send(ctx context.Context, cfg Config, to, subject, body string) error
}

type SMTPSender struct{}

func (SMTPSender) Send(ctx context.Context, raw Config, to, subject, body string) error {
	cfg := raw.Normalized()
	if !cfg.Configured() {
		return ErrNotConfigured
	}
	if err := cfg.Validate(); err != nil {
		return err
	}
	to = strings.TrimSpace(to)
	if to == "" || strings.ContainsAny(to, "\r\n") || strings.ContainsAny(subject, "\r\n") {
		return errors.New("invalid email recipient or subject")
	}
	parsedTo, err := mail.ParseAddress(to)
	if err != nil || parsedTo.Address != to {
		return errors.New("invalid recipient email address")
	}

	addr := net.JoinHostPort(cfg.Host, fmt.Sprintf("%d", cfg.Port))
	dialer := &net.Dialer{Timeout: 15 * time.Second}
	tlsCfg := &tls.Config{ServerName: cfg.Host, MinVersion: tls.VersionTLS12}

	var conn net.Conn
	if cfg.TLSMode == TLSImplicit {
		conn, err = (&tls.Dialer{NetDialer: dialer, Config: tlsCfg}).DialContext(ctx, "tcp", addr)
	} else {
		conn, err = dialer.DialContext(ctx, "tcp", addr)
	}
	if err != nil {
		return fmt.Errorf("connect SMTP %s: %w", addr, err)
	}
	if deadline, ok := ctx.Deadline(); ok {
		_ = conn.SetDeadline(deadline)
	} else {
		_ = conn.SetDeadline(time.Now().Add(20 * time.Second))
	}

	client, err := smtp.NewClient(conn, cfg.Host)
	if err != nil {
		_ = conn.Close()
		return fmt.Errorf("initialize SMTP client: %w", err)
	}
	defer func() { _ = client.Close() }()

	if cfg.TLSMode == TLSStartTLS {
		if ok, _ := client.Extension("STARTTLS"); !ok {
			return errors.New("SMTP server does not support STARTTLS")
		}
		if err := client.StartTLS(tlsCfg); err != nil {
			return fmt.Errorf("SMTP STARTTLS failed: %w", err)
		}
	}

	if cfg.Username != "" {
		if err := authenticate(client, cfg); err != nil {
			return fmt.Errorf("SMTP authentication failed: %w", err)
		}
	}
	if err := client.Mail(cfg.FromAddress); err != nil {
		return fmt.Errorf("SMTP MAIL FROM failed: %w", err)
	}
	if err := client.Rcpt(to); err != nil {
		return fmt.Errorf("SMTP RCPT TO failed: %w", err)
	}
	writer, err := client.Data()
	if err != nil {
		return fmt.Errorf("SMTP DATA failed: %w", err)
	}
	msg := BuildMessage(cfg.FromName, cfg.FromAddress, to, subject, body)
	if _, err := writer.Write([]byte(msg)); err != nil {
		_ = writer.Close()
		return fmt.Errorf("write SMTP body: %w", err)
	}
	if err := writer.Close(); err != nil {
		return fmt.Errorf("commit SMTP message: %w", err)
	}
	_ = client.Quit()
	return nil
}

func authenticate(client *smtp.Client, cfg Config) error {
	_, ext := client.Extension("AUTH")
	upper := strings.ToUpper(ext)
	if strings.Contains(upper, "PLAIN") {
		return client.Auth(smtp.PlainAuth("", cfg.Username, cfg.Password, cfg.Host))
	}
	if strings.Contains(upper, "LOGIN") {
		return client.Auth(&loginAuth{username: cfg.Username, password: cfg.Password})
	}
	return client.Auth(smtp.PlainAuth("", cfg.Username, cfg.Password, cfg.Host))
}

type loginAuth struct {
	username string
	password string
}

func (a *loginAuth) Start(_ *smtp.ServerInfo) (string, []byte, error) {
	return "LOGIN", nil, nil
}

func (a *loginAuth) Next(fromServer []byte, more bool) ([]byte, error) {
	if !more {
		return nil, nil
	}
	prompt := strings.ToLower(string(fromServer))
	if strings.Contains(prompt, "user") {
		return []byte(a.username), nil
	}
	if strings.Contains(prompt, "pass") {
		return []byte(a.password), nil
	}
	return nil, fmt.Errorf("unexpected SMTP LOGIN challenge: %q", prompt)
}

func BuildMessage(fromName, fromAddress, to, subject, body string) string {
	var nonce [8]byte
	_, _ = rand.Read(nonce[:])
	domain := "localhost"
	if at := strings.LastIndex(fromAddress, "@"); at >= 0 && at+1 < len(fromAddress) {
		domain = fromAddress[at+1:]
	}
	fromHeader := fromAddress
	if fromName != "" {
		fromHeader = fmt.Sprintf("%s <%s>", mime.BEncoding.Encode("utf-8", fromName), fromAddress)
	}
	encodedBody := wrapBase64(base64.StdEncoding.EncodeToString([]byte(body)))
	var b strings.Builder
	fmt.Fprintf(&b, "From: %s\r\n", fromHeader)
	fmt.Fprintf(&b, "To: %s\r\n", to)
	fmt.Fprintf(&b, "Subject: %s\r\n", mime.BEncoding.Encode("utf-8", subject))
	fmt.Fprintf(&b, "Date: %s\r\n", time.Now().UTC().Format(time.RFC1123Z))
	fmt.Fprintf(&b, "Message-ID: <%s.%d@%s>\r\n", hex.EncodeToString(nonce[:]), time.Now().UnixNano(), domain)
	b.WriteString("MIME-Version: 1.0\r\n")
	b.WriteString("Content-Type: text/plain; charset=UTF-8\r\n")
	b.WriteString("Content-Transfer-Encoding: base64\r\n")
	b.WriteString("\r\n")
	b.WriteString(encodedBody)
	return b.String()
}

func wrapBase64(encoded string) string {
	const lineWidth = 76
	var b strings.Builder
	for i := 0; i < len(encoded); i += lineWidth {
		end := min(i+lineWidth, len(encoded))
		b.WriteString(encoded[i:end])
		b.WriteString("\r\n")
	}
	return b.String()
}

func VerificationEmail(siteName, purpose, code string) (string, string) {
	if strings.TrimSpace(siteName) == "" {
		siteName = "PlanTree"
	}
	action := "账号验证"
	switch purpose {
	case "register":
		action = "注册新账号"
	case "bind_email":
		action = "绑定邮箱"
	case "reset_password":
		action = "重置账号密码"
	}
	subject := fmt.Sprintf("[%s] %s验证码：%s", siteName, action, code)
	body := fmt.Sprintf(
		"您好：\n\n您正在 %s 进行「%s」操作，本次验证码为：\n\n    %s\n\n验证码 10 分钟内有效，请勿向他人泄露。如非本人操作，请忽略此邮件。\n",
		siteName, action, code,
	)
	return subject, body
}
