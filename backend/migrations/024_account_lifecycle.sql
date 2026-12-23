BEGIN;
ALTER TABLE users ADD COLUMN IF NOT EXISTS deactivated_at timestamptz,
                  ADD COLUMN IF NOT EXISTS recovery_lookup varchar(16);
-- 旧停用流程会同步更新 updated_at。仅在首次迁移时回填。
UPDATE users SET deactivated_at = COALESCE(updated_at, NOW())
 WHERE status = 'deactivated' AND deactivated_at IS NULL;
UPDATE user_sessions s SET is_active = false
 FROM users u WHERE u.user_id = s.user_id AND u.status = 'deactivated' AND s.is_active;
CREATE UNIQUE INDEX IF NOT EXISTS users_recovery_lookup ON users(recovery_lookup)
 WHERE recovery_lookup IS NOT NULL;
CREATE INDEX IF NOT EXISTS users_legacy_recovery ON users(user_id)
 WHERE recovery_lookup IS NULL AND recovery_key_hash IS NOT NULL;
COMMIT;
