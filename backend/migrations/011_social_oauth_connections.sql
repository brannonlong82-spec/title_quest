CREATE TABLE IF NOT EXISTS social_oauth_connections (
    profile_key    TEXT NOT NULL,
    platform       TEXT NOT NULL,
    account_handle TEXT NOT NULL DEFAULT '',
    external_id    TEXT NOT NULL DEFAULT '',
    access_token   TEXT NOT NULL,
    refresh_token  TEXT NOT NULL DEFAULT '',
    expires_at     TIMESTAMPTZ,
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (profile_key, platform)
);

ALTER TABLE social_oauth_connections ENABLE ROW LEVEL SECURITY;