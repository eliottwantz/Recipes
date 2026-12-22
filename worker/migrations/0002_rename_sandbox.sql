-- Apple calls the test push environment "development" (in the entitlement, Xcode and the
-- Push Notifications Console), so the devices use that name too. SQLite can't change a CHECK
-- constraint, so the table is rebuilt.
PRAGMA defer_foreign_keys = true;

CREATE TABLE devices_new (
  token TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  environment TEXT NOT NULL CHECK (environment IN ('development', 'production')),
  updated_at INTEGER NOT NULL
) STRICT;

INSERT INTO devices_new (token, user_id, environment, updated_at)
SELECT token, user_id, CASE environment WHEN 'sandbox' THEN 'development' ELSE environment END, updated_at
FROM devices;

DROP TABLE devices;
ALTER TABLE devices_new RENAME TO devices;
CREATE INDEX devices_user ON devices(user_id);
