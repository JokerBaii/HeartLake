-- Preserve closed relationships, including ones the old timer had yet to process.
ALTER TABLE temp_friends ALTER COLUMN expires_at DROP NOT NULL;
UPDATE temp_friends SET status = 'expired' WHERE status = 'active' AND expires_at <= NOW();
UPDATE temp_friends SET expires_at = NULL WHERE status = 'active' AND expires_at IS NOT NULL;
UPDATE connections SET expires_at = NULL WHERE status = 'active' AND expires_at > NOW();
