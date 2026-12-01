package auth

import (
	"crypto/rand"
	"crypto/subtle"
	"encoding/base64"
	"errors"
	"fmt"
	"strings"

	"golang.org/x/crypto/argon2"
)

const (
	passwordMemory = 32 * 1024
	passwordTime   = 3
	passwordLanes  = 2
	passwordFormat = "$argon2id$v=19$m=32768,t=3,p=2$"

	// Login does identical password work for users that do not exist.
	dummyPassword = passwordFormat + "AAAAAAAAAAAAAAAAAAAAAA$AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
)

func hashPassword(password string) (string, error) {
	salt := make([]byte, 16)
	if _, err := rand.Read(salt); err != nil {
		return "", fmt.Errorf("generate password salt: %w", err)
	}
	hash := argon2.IDKey([]byte(password), salt, passwordTime, passwordMemory, passwordLanes, 32)
	return passwordFormat + base64.RawStdEncoding.EncodeToString(salt) + "$" +
		base64.RawStdEncoding.EncodeToString(hash), nil
}

func checkPassword(password, stored string) (bool, error) {
	value, ok := strings.CutPrefix(stored, passwordFormat)
	if !ok {
		return false, errors.New("unsupported stored password parameters")
	}
	saltValue, hashValue, ok := strings.Cut(value, "$")
	if !ok || len(saltValue) != 22 || len(hashValue) != 43 {
		return false, errors.New("invalid stored password")
	}
	salt, err := base64.RawStdEncoding.Strict().DecodeString(saltValue)
	if err != nil {
		return false, errors.New("invalid stored password salt")
	}
	want, err := base64.RawStdEncoding.Strict().DecodeString(hashValue)
	if err != nil {
		return false, errors.New("invalid stored password hash")
	}
	have := argon2.IDKey([]byte(password), salt, passwordTime, passwordMemory, passwordLanes, 32)
	return subtle.ConstantTimeCompare(have, want) == 1, nil
}
