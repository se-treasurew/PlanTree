package config

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"net"
	"os"
	"path/filepath"
	"strconv"
	"strings"

	"github.com/se-treasurew/PlanTree/server/internal/mail"
)

type Config struct {
	ListenAddress            string
	DataDir                  string
	AllowRegistration        bool
	RequireEmailVerification bool
	InsecureHTTP             bool
	TLSCertFile              string
	TLSKeyFile               string
	TrustedProxyCIDRs        []*net.IPNet
	AdminUsername            string
	AdminPassword            string
	SiteName                 string
	SMTP                     mail.Config
}

func Load() (Config, error) {
	port := valueOr("PORT", "8080")
	n, err := strconv.Atoi(port)
	if err != nil || n < 1 || n > 65535 {
		return Config{}, errors.New("PORT must be between 1 and 65535")
	}
	allowRegistration, err := boolean("ALLOW_REGISTRATION")
	if err != nil {
		return Config{}, err
	}
	requireEmail, err := boolean("REQUIRE_EMAIL_VERIFICATION")
	if err != nil {
		return Config{}, err
	}
	insecureHTTP, err := boolean("PLANTREE_INSECURE_HTTP")
	if err != nil {
		return Config{}, err
	}
	cert, key := os.Getenv("TLS_CERT_FILE"), os.Getenv("TLS_KEY_FILE")
	if (cert == "") != (key == "") {
		return Config{}, errors.New("TLS_CERT_FILE and TLS_KEY_FILE must be set together")
	}
	trustedProxies, err := parseCIDRs(os.Getenv("TRUSTED_PROXY_CIDRS"))
	if err != nil {
		return Config{}, err
	}
	smtpCfg, err := loadSMTP()
	if err != nil {
		return Config{}, err
	}
	return Config{
		ListenAddress:            net.JoinHostPort(valueOr("BIND_HOST", "127.0.0.1"), port),
		DataDir:                  valueOr("DATA_DIR", "data"),
		AllowRegistration:        allowRegistration,
		RequireEmailVerification: requireEmail,
		InsecureHTTP:             insecureHTTP,
		TLSCertFile:              cert,
		TLSKeyFile:               key,
		TrustedProxyCIDRs:        trustedProxies,
		AdminUsername:            valueOr("ADMIN_USERNAME", "admin"),
		AdminPassword:            os.Getenv("ADMIN_PASSWORD"),
		SiteName:                 valueOr("SITE_NAME", "PlanTree"),
		SMTP:                     smtpCfg,
	}, nil
}

func loadSMTP() (mail.Config, error) {
	rawPort := strings.TrimSpace(os.Getenv("SMTP_PORT"))
	port := 0
	if rawPort != "" {
		parsed, err := strconv.Atoi(rawPort)
		if err != nil || parsed < 1 || parsed > 65535 {
			return mail.Config{}, errors.New("SMTP_PORT must be between 1 and 65535")
		}
		port = parsed
	}
	cfg := mail.Config{
		Host:        strings.TrimSpace(os.Getenv("SMTP_HOST")),
		Port:        port,
		Username:    strings.TrimSpace(os.Getenv("SMTP_USERNAME")),
		Password:    os.Getenv("SMTP_PASSWORD"),
		FromAddress: strings.TrimSpace(os.Getenv("SMTP_FROM")),
		FromName:    strings.TrimSpace(os.Getenv("SMTP_FROM_NAME")),
		TLSMode:     strings.TrimSpace(os.Getenv("SMTP_TLS_MODE")),
	}
	if err := cfg.Validate(); err != nil {
		return mail.Config{}, err
	}
	return cfg.Normalized(), nil
}

func parseCIDRs(raw string) ([]*net.IPNet, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil, nil
	}
	var out []*net.IPNet
	for _, entry := range strings.Split(trimmed, ",") {
		token := strings.TrimSpace(entry)
		if token == "" {
			continue
		}
		if !strings.Contains(token, "/") {
			ip := net.ParseIP(token)
			if ip == nil {
				return nil, fmt.Errorf("invalid TRUSTED_PROXY_CIDRS entry %q", token)
			}
			bits := 128
			if ip.To4() != nil {
				ip = ip.To4()
				bits = 32
			}
			out = append(out, &net.IPNet{IP: ip, Mask: net.CIDRMask(bits, bits)})
			continue
		}
		_, network, err := net.ParseCIDR(token)
		if err != nil {
			return nil, fmt.Errorf("invalid TRUSTED_PROXY_CIDRS entry %q: %w", token, err)
		}
		out = append(out, network)
	}
	return out, nil
}

func (config Config) LoadSecret() ([]byte, error) {
	if provided, ok := os.LookupEnv("JWT_SECRET"); ok {
		if len(provided) < 32 {
			return nil, errors.New("JWT_SECRET must contain at least 32 bytes of strong randomness")
		}
		return []byte(provided), nil
	}
	if err := os.MkdirAll(config.DataDir, 0700); err != nil {
		return nil, err
	}
	path := filepath.Join(config.DataDir, "jwt-secret")
	secret, err := readSecret(path)
	if err == nil || !errors.Is(err, os.ErrNotExist) {
		return secret, err
	}

	secret = make([]byte, 32)
	if _, err := rand.Read(secret); err != nil {
		return nil, err
	}
	temporary, err := os.CreateTemp(config.DataDir, ".secret-*")
	if err != nil {
		return nil, err
	}
	defer os.Remove(temporary.Name())
	if _, err := fmt.Fprintln(temporary, hex.EncodeToString(secret)); err != nil {
		_ = temporary.Close()
		return nil, err
	}
	if err := temporary.Sync(); err != nil {
		_ = temporary.Close()
		return nil, err
	}
	if err := temporary.Close(); err != nil {
		return nil, err
	}
	if err := os.Link(temporary.Name(), path); err != nil {
		if errors.Is(err, os.ErrExist) {
			return readSecret(path)
		}
		return nil, err
	}
	return secret, nil
}

func readSecret(path string) ([]byte, error) {
	content, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	secret, err := hex.DecodeString(strings.TrimSpace(string(content)))
	if err != nil || len(secret) != 32 {
		return nil, errors.New("invalid JWT signing key in data directory")
	}
	return secret, nil
}

func valueOr(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
}

func boolean(key string) (bool, error) {
	value := strings.TrimSpace(os.Getenv(key))
	if value == "" {
		return false, nil
	}
	result, err := strconv.ParseBool(value)
	if err != nil {
		return false, fmt.Errorf("%s must be true or false", key)
	}
	return result, nil
}
