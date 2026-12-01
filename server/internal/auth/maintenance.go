package auth

import "context"

// RevokeAllSessions is used before exposing a restored server. A backup may
// contain sessions revoked after the snapshot was taken.
func (service *Service) RevokeAllSessions(ctx context.Context) error {
	_, err := service.db.ExecContext(ctx, `UPDATE device_sessions SET revoked_at = ?
		WHERE revoked_at IS NULL`, service.now().UnixMilli())
	return err
}
