package mail

import (
	"encoding/base64"
	"strings"
	"testing"
)

func TestConfigValidation(t *testing.T) {
	if err := (Config{}).Validate(); err != nil {
		t.Fatalf("empty config should validate: %v", err)
	}
	valid := Config{
		Host:        "smtp.qq.com",
		Port:        465,
		Username:    "bot@qq.com",
		Password:    "auth-code",
		FromAddress: "bot@qq.com",
		FromName:    "PlanTree",
		TLSMode:     TLSImplicit,
	}
	if err := valid.Validate(); err != nil {
		t.Fatalf("valid config rejected: %v", err)
	}
	if !valid.Configured() {
		t.Fatal("expected valid config to report Configured")
	}
	bad := valid
	bad.FromAddress = "bad\r\nBcc:evil@example.com"
	if err := bad.Validate(); err == nil {
		t.Fatal("expected CRLF injection in from_address to fail")
	}
	bad = valid
	bad.TLSMode = "bogus"
	if err := bad.Validate(); err == nil {
		t.Fatal("expected unknown TLS mode to fail")
	}
}

func TestBuildMessageEncodesUTF8Cleanly(t *testing.T) {
	subject, body := VerificationEmail("PlanTree", "register", "123456")
	raw := BuildMessage("PlanTree 通知", "no-reply@example.com", "user@example.com", subject, body)
	if !strings.Contains(raw, "Content-Type: text/plain; charset=UTF-8\r\n") {
		t.Fatalf("missing UTF-8 content type: %s", raw)
	}
	parts := strings.SplitN(raw, "\r\n\r\n", 2)
	if len(parts) != 2 {
		t.Fatalf("missing header/body separator")
	}
	decoded, err := base64.StdEncoding.DecodeString(strings.ReplaceAll(parts[1], "\r\n", ""))
	if err != nil {
		t.Fatalf("invalid base64 body: %v", err)
	}
	if !strings.Contains(string(decoded), "123456") || !strings.Contains(string(decoded), "注册新账号") {
		t.Fatalf("unexpected decoded body: %s", decoded)
	}
}
