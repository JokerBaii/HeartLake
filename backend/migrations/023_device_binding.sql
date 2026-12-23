BEGIN;
ALTER TABLE users ADD COLUMN IF NOT EXISTS device_secret_hash varchar(64);
-- 旧客户端可能将多个账号绑定到同一安装。保留原登录排序的首项，其余仍能凭恢复密钥找回。
WITH ranked AS (
 SELECT user_id, row_number() OVER (
   PARTITION BY device_id ORDER BY (status = 'active') DESC,
   updated_at DESC NULLS LAST, created_at DESC, user_id
 ) AS n FROM users WHERE device_id IS NOT NULL
)
UPDATE users SET device_id = NULL, device_secret_hash = NULL
FROM ranked WHERE users.user_id = ranked.user_id AND ranked.n > 1;
CREATE UNIQUE INDEX IF NOT EXISTS users_unique_device ON users(device_id);
COMMIT;
