CREATE TABLE IF NOT EXISTS event_agent_sources (
    id TEXT PRIMARY KEY,
    domain TEXT UNIQUE NOT NULL,
    start_url TEXT NOT NULL,
    label TEXT NOT NULL,
    sports_hint JSONB NOT NULL DEFAULT '[]'::jsonb,
    state_hint TEXT NOT NULL DEFAULT '',
    regions_hint JSONB NOT NULL DEFAULT '[]'::jsonb,
    added_by_user BOOLEAN NOT NULL DEFAULT FALSE,
    events_found INT NOT NULL DEFAULT 0,
    unique_wins INT NOT NULL DEFAULT 0,
    dup_hits INT NOT NULL DEFAULT 0,
    user_picks INT NOT NULL DEFAULT 0,
    trust_score DOUBLE PRECISION NOT NULL DEFAULT 1.25,
    last_status TEXT NOT NULL DEFAULT 'ready',
    last_searched TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_event_agent_sources_trust
    ON event_agent_sources (trust_score DESC);