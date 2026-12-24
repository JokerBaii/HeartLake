BEGIN;
CREATE TABLE IF NOT EXISTS media_uploads (
    media_id TEXT PRIMARY KEY,
    owner_id VARCHAR(64) NOT NULL REFERENCES users(user_id) ON DELETE CASCADE,
    media_type TEXT NOT NULL CHECK (media_type IN ('image','audio','video')),
    path TEXT NOT NULL,
    size_bytes BIGINT NOT NULL CHECK (size_bytes > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS media_uploads_owner_idx ON media_uploads(owner_id);
ALTER TABLE friend_messages ADD COLUMN IF NOT EXISTS client_message_id VARCHAR(80);
ALTER TABLE friend_messages ADD COLUMN IF NOT EXISTS media_id TEXT REFERENCES media_uploads(media_id);
CREATE UNIQUE INDEX IF NOT EXISTS friend_messages_delivery_idx
    ON friend_messages(sender_id, client_message_id);
CREATE INDEX IF NOT EXISTS friend_messages_dialog_idx
    ON friend_messages(LEAST(sender_id, receiver_id), GREATEST(sender_id, receiver_id), created_at DESC, id DESC);
COMMIT;
