// Package sync defines the PlanTree wire protocol and deterministic merge rules.
package sync

import "errors"

var ErrInvalid = errors.New("invalid synchronization data")

type PushRequest struct {
	BaseSeq     *int64              `json:"base_seq,omitempty"`
	Goals       []GoalMutation      `json:"goals,omitempty"`
	BatchID     string              `json:"batch_id"`
	DeviceID    string              `json:"device_id"`
	Epoch       string              `json:"epoch"`
	Tasks       []TaskMutation      `json:"tasks"`
	Preferences *PreferenceMutation `json:"preferences,omitempty"`
}

type Task struct {
	ID                  string  `json:"id"`
	Title               string  `json:"title"`
	Note                *string `json:"note"`
	ParentID            *string `json:"parent_id"`
	Granularity         int     `json:"granularity"`
	PeriodKey           string  `json:"period_key"`
	OriginalPeriodKey   string  `json:"original_period_key"`
	DeferCount          int     `json:"defer_count"`
	StartMinute         *int    `json:"start_minute"`
	EndMinute           *int    `json:"end_minute"`
	RemindOffsetMinutes *int    `json:"remind_offset_minutes"`
	Status              int     `json:"status"`
	SortOrder           float64 `json:"sort_order"`
	CreatedAt           int64   `json:"created_at"`
	UpdatedAt           int64   `json:"updated_at"`
	CompletedAt         *int64  `json:"completed_at"`
	DeletedAt           *int64  `json:"deleted_at"`
	// Omitting an unset color preserves the digest of pre-color push requests.
	ColorKey       *string `json:"color_key,omitempty"`
	GoalID         *string `json:"goal_id,omitempty"`
	ArchivedAt     *int64  `json:"archived_at,omitempty"`
	PlanRevisionID *string `json:"plan_revision_id,omitempty"`
}

// TaskMutation includes a complete local snapshot. Fields specifies which
// groups the user edited since BaseVersion. Creations send all groups.
type TaskMutation struct {
	Task
	Event       *PlanEvent `json:"event,omitempty"`
	BaseVersion int64      `json:"base_version"`
	Fields      []string   `json:"fields,omitempty"`
}

type Clock struct {
	Version   int64  `json:"version"`
	UpdatedAt int64  `json:"updated_at"`
	DeviceID  string `json:"device_id"`
}

type TaskState struct {
	Task
	ServerVersion  int64            `json:"server_version"`
	ServerSeq      int64            `json:"server_seq"`
	LastModifiedBy string           `json:"last_modified_by"`
	Clocks         map[string]Clock `json:"-"`
}

type TaskResult struct {
	TaskState
	Resolution string     `json:"resolution"`
	Conflicts  []Conflict `json:"conflicts,omitempty"`
}

type Conflict struct {
	ID              string  `json:"id"`
	TaskID          string  `json:"task_id"`
	Field           string  `json:"field_name"`
	WinningDeviceID string  `json:"winning_device_id"`
	LosingDeviceID  string  `json:"losing_device_id"`
	WinningValue    *string `json:"winning_value"`
	LosingValue     *string `json:"losing_value"`
	CreatedAt       int64   `json:"created_at"`
}

type Preferences struct {
	DayViewEnabled                   bool `json:"day_view_enabled"`
	WeekViewEnabled                  bool `json:"week_view_enabled"`
	MonthViewEnabled                 bool `json:"month_view_enabled"`
	YearViewEnabled                  bool `json:"year_view_enabled"`
	DayTimelineEnabled               bool `json:"day_timeline_enabled"`
	TimelineDragLockThresholdPercent int  `json:"timeline_drag_lock_threshold_percent"`
}

type PreferenceMutation struct {
	BaseVersion int64       `json:"base_version"`
	UpdatedAt   int64       `json:"updated_at"`
	Prefs       Preferences `json:"prefs"`
	Fields      []string    `json:"fields,omitempty"`
}

type PreferenceState struct {
	Prefs          Preferences      `json:"prefs"`
	UpdatedAt      int64            `json:"updated_at"`
	ServerVersion  int64            `json:"server_version"`
	ServerSeq      int64            `json:"server_seq"`
	LastModifiedBy string           `json:"last_modified_by"`
	Clocks         map[string]Clock `json:"-"`
}

type PushResponse struct {
	Goals       []GoalState      `json:"goals,omitempty"`
	Protocol    int              `json:"protocol_version,omitempty"`
	Tasks       []TaskResult     `json:"tasks"`
	Preferences *PreferenceState `json:"preferences,omitempty"`
	LatestSeq   int64            `json:"latest_seq"`
	Epoch       string           `json:"epoch"`
}

// Commit is an indivisible set of changes assigned a sequence per account.
type Commit struct {
	Goals       []GoalState      `json:"goals,omitempty"`
	Events      []PlanEvent      `json:"plan_events,omitempty"`
	Seq         int64            `json:"seq"`
	Tasks       []TaskState      `json:"tasks"`
	Preferences *PreferenceState `json:"preferences,omitempty"`
	Conflicts   []Conflict       `json:"conflicts,omitempty"`
}

type PullResponse struct {
	Protocol      int      `json:"protocol_version,omitempty"`
	LongTermGoals bool     `json:"long_term_goals,omitempty"`
	PlanHistory   bool     `json:"plan_history,omitempty"`
	Commits       []Commit `json:"commits"`
	NextSeq       int64    `json:"next_seq"`
	HasMore       bool     `json:"has_more"`
	Epoch         string   `json:"epoch"`
	TaskColors    bool     `json:"task_colors"`
}
