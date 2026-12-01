CREATE TABLE IF NOT EXISTS sync_identity (
    singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
    epoch TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS user_sync_cursors (
    user_id TEXT PRIMARY KEY REFERENCES users(id),
    last_seq INTEGER NOT NULL DEFAULT 0 CHECK (last_seq >= 0)
);

CREATE TABLE IF NOT EXISTS tasks (
    user_id TEXT NOT NULL REFERENCES users(id),
    id TEXT NOT NULL,
    title TEXT NOT NULL CHECK (length(trim(title)) > 0),
    note TEXT,
    parent_id TEXT CHECK (parent_id IS NULL OR parent_id != id),
    granularity INTEGER NOT NULL CHECK (granularity IN (1, 2, 3, 4)),
    period_key TEXT NOT NULL CHECK (length(trim(period_key)) > 0),
    original_period_key TEXT NOT NULL CHECK (length(trim(original_period_key)) > 0),
    defer_count INTEGER NOT NULL CHECK (defer_count >= 0),
    start_minute INTEGER,
    end_minute INTEGER,
    remind_offset_minutes INTEGER,
    status INTEGER NOT NULL CHECK (status IN (0, 1, 2)),
    sort_order REAL NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    completed_at INTEGER,
    deleted_at INTEGER,
    server_version INTEGER NOT NULL CHECK (server_version >= 1),
    server_seq INTEGER NOT NULL CHECK (server_seq >= 1),
    last_modified_by TEXT NOT NULL,
    clocks_json TEXT NOT NULL CHECK (json_valid(clocks_json)),
    PRIMARY KEY (user_id, id),
    FOREIGN KEY (user_id, parent_id) REFERENCES tasks(user_id, id),
    CHECK (
        (start_minute IS NULL AND end_minute IS NULL) OR
        (granularity = 1 AND start_minute IS NOT NULL AND end_minute IS NOT NULL AND
         start_minute BETWEEN 0 AND 1439 AND end_minute BETWEEN 1 AND 1440 AND
         end_minute > start_minute)
    ),
    CHECK (
        remind_offset_minutes IS NULL OR
        (granularity = 1 AND start_minute IS NOT NULL AND end_minute IS NOT NULL AND
         remind_offset_minutes >= 0)
    ),
    CHECK ((status = 1 AND completed_at IS NOT NULL) OR (status != 1 AND completed_at IS NULL))
);

CREATE INDEX IF NOT EXISTS idx_server_tasks_parent ON tasks(user_id, parent_id);
CREATE INDEX IF NOT EXISTS idx_server_tasks_seq ON tasks(user_id, server_seq);

CREATE TABLE IF NOT EXISTS user_preferences (
    user_id TEXT PRIMARY KEY REFERENCES users(id),
    prefs_json TEXT NOT NULL CHECK (json_valid(prefs_json)) CHECK (
        coalesce(json_extract(prefs_json, '$.day_view_enabled'), 0) = 1 OR
        coalesce(json_extract(prefs_json, '$.week_view_enabled'), 0) = 1 OR
        coalesce(json_extract(prefs_json, '$.month_view_enabled'), 0) = 1 OR
        coalesce(json_extract(prefs_json, '$.year_view_enabled'), 0) = 1
    ),
    updated_at INTEGER NOT NULL,
    server_version INTEGER NOT NULL CHECK (server_version >= 1),
    server_seq INTEGER NOT NULL CHECK (server_seq >= 1),
    last_modified_by TEXT NOT NULL,
    clocks_json TEXT NOT NULL CHECK (json_valid(clocks_json))
);

CREATE TABLE IF NOT EXISTS sync_commits (
    user_id TEXT NOT NULL REFERENCES users(id),
    seq INTEGER NOT NULL CHECK (seq >= 1),
    commit_json TEXT NOT NULL CHECK (json_valid(commit_json)),
    PRIMARY KEY (user_id, seq)
);

CREATE TABLE IF NOT EXISTS processed_sync_batches (
    user_id TEXT NOT NULL REFERENCES users(id),
    batch_id TEXT NOT NULL,
    device_id TEXT NOT NULL,
    request_digest BLOB NOT NULL CHECK (length(request_digest) = 32),
    response_json TEXT NOT NULL CHECK (json_valid(response_json)),
    created_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, batch_id)
);
