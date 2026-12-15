-- Only explicitly upgraded accounts use protocol 2. Absence means protocol 1.
CREATE TABLE planning_accounts (
    user_id TEXT PRIMARY KEY REFERENCES users(id),
    protocol_version INTEGER NOT NULL CHECK (protocol_version = 2),
    upgraded_at INTEGER NOT NULL
);
CREATE TABLE long_term_goals (
    user_id TEXT NOT NULL REFERENCES users(id),
    id TEXT NOT NULL,
    goal_json TEXT NOT NULL CHECK (json_valid(goal_json)),
    PRIMARY KEY (user_id, id)
);
ALTER TABLE tasks ADD COLUMN goal_id TEXT CHECK (goal_id IS NULL OR parent_id IS NULL);
ALTER TABLE tasks ADD COLUMN archived_at INTEGER;
ALTER TABLE tasks ADD COLUMN plan_revision_id TEXT;
CREATE INDEX idx_server_tasks_goal ON tasks(user_id, goal_id) WHERE goal_id IS NOT NULL;

CREATE TABLE plan_events (
    user_id TEXT NOT NULL,
    id TEXT NOT NULL,
    task_id TEXT NOT NULL,
    previous_id TEXT,
    operation_id TEXT NOT NULL,
    event_json TEXT NOT NULL CHECK (json_valid(event_json)),
    PRIMARY KEY (user_id, id),
    FOREIGN KEY (user_id, task_id) REFERENCES tasks(user_id, id),
    FOREIGN KEY (user_id, previous_id) REFERENCES plan_events(user_id, id),
    UNIQUE (user_id, task_id, operation_id)
);
CREATE UNIQUE INDEX idx_server_plan_successor ON plan_events(user_id, task_id, previous_id)
  WHERE previous_id IS NOT NULL;
CREATE UNIQUE INDEX idx_server_plan_origin ON plan_events(user_id, task_id)
  WHERE previous_id IS NULL;
