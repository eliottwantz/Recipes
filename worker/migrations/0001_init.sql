CREATE TABLE users (
  id TEXT PRIMARY KEY NOT NULL,
  apple_sub TEXT NOT NULL UNIQUE,
  created_at INTEGER NOT NULL
) STRICT;

-- Tokens are only ever stored as SHA-256 hashes.
CREATE TABLE sessions (
  token_hash TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL
) STRICT;
CREATE INDEX sessions_user ON sessions(user_id);

-- One key per user: creating a new one replaces the old one.
CREATE TABLE mcp_keys (
  user_id TEXT PRIMARY KEY NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash TEXT NOT NULL UNIQUE,
  created_at INTEGER NOT NULL
) STRICT;

CREATE TABLE devices (
  token TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  environment TEXT NOT NULL CHECK (environment IN ('sandbox', 'production')),
  updated_at INTEGER NOT NULL
) STRICT;
CREATE INDEX devices_user ON devices(user_id);

-- Transit only: rows are deleted once the app has saved the recipe, or on expiry.
CREATE TABLE inbox (
  id TEXT PRIMARY KEY NOT NULL,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  payload TEXT NOT NULL,
  source_url_hash TEXT,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  UNIQUE (user_id, source_url_hash)
) STRICT;
CREATE INDEX inbox_expiry ON inbox(expires_at);
