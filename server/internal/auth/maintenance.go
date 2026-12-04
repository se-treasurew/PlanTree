package auth

import (
	"context"
	"database/sql"
)

// InvalidateRestoredCredentials invalidates credentials that might have been
// revoked or used after the snapshot. Retaining code rows preserves the cooldown.
func (service *Service) InvalidateRestoredCredentials(ctx context.Context, tx *sql.Tx) error {
	now := service.now().UnixMilli()
	for _, query := range []string{
		`UPDATE device_sessions SET revoked_at = ? WHERE revoked_at IS NULL`,
		`UPDATE admin_sessions SET revoked_at = ? WHERE revoked_at IS NULL`,
		`UPDATE email_verification_codes SET consumed_at = ? WHERE consumed_at IS NULL`,
	} {
		if _, err := tx.ExecContext(ctx, query, now); err != nil {
			return err
		}
	}
	return nil
}
