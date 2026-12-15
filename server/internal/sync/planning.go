package sync

import (
	"errors"
	"math"
	"strings"
)

var ErrRevision = errors.New("planning revision is no longer current")

type Goal struct {
	ID          string  `json:"id"`
	Title       string  `json:"title"`
	Note        *string `json:"note"`
	ColorKey    *string `json:"color_key"`
	SortOrder   float64 `json:"sort_order"`
	Status      int     `json:"status"`
	CreatedAt   int64   `json:"created_at"`
	UpdatedAt   int64   `json:"updated_at"`
	CompletedAt *int64  `json:"completed_at"`
	ArchivedAt  *int64  `json:"archived_at"`
	DeletedAt   *int64  `json:"deleted_at"`
}
type GoalMutation struct {
	Goal
	BaseVersion int64 `json:"base_version"`
}
type GoalState struct {
	Goal
	ServerVersion  int64  `json:"server_version"`
	ServerSeq      int64  `json:"server_seq"`
	LastModifiedBy string `json:"last_modified_by"`
}
type Schedule struct {
	Start  *int `json:"start_minute"`
	End    *int `json:"end_minute"`
	Remind *int `json:"remind_offset_minutes"`
}
type PlanEvent struct {
	ID               string    `json:"id"`
	TaskID           string    `json:"task_id"`
	PreviousID       *string   `json:"previous_id"`
	OperationID      string    `json:"operation_id"`
	Action           string    `json:"action"`
	OccurredAt       int64     `json:"occurred_at"`
	LocalDay         string    `json:"local_day"`
	Title            string    `json:"title"`
	ParentPath       []string  `json:"parent_path"`
	AfterTitle       *string   `json:"after_title,omitempty"`
	AfterParentPath  *[]string `json:"after_parent_path,omitempty"`
	FromPeriod       string    `json:"from_period"`
	ToPeriod         string    `json:"to_period"`
	BeforeSchedule   Schedule  `json:"before_schedule"`
	AfterSchedule    Schedule  `json:"after_schedule"`
	BeforeStatus     int       `json:"before_status"`
	AfterStatus      int       `json:"after_status"`
	BeforeArchivedAt *int64    `json:"before_archived_at,omitempty"`
	AfterArchivedAt  *int64    `json:"after_archived_at,omitempty"`
}

func (m GoalMutation) Validate(previous *GoalState) error {
	g := m.Goal
	if !validID(g.ID) || strings.TrimSpace(g.Title) == "" || strings.ContainsRune(g.Title, 0) ||
		(g.Note != nil && strings.ContainsRune(*g.Note, 0)) || !validColor(g.ColorKey) ||
		math.IsNaN(g.SortOrder) || math.IsInf(g.SortOrder, 0) ||
		(g.Status != 0 && g.Status != 1) || (g.Status == 1) != (g.CompletedAt != nil) {
		return invalid("invalid long-term goal")
	}
	if previous == nil {
		if m.BaseVersion != 0 || g.DeletedAt != nil {
			return invalid("goal creation requires version zero")
		}
	} else if previous.ServerVersion != m.BaseVersion || previous.DeletedAt != nil || previous.CreatedAt != m.CreatedAt {
		return ErrRevision
	}
	return nil
}

func validColor(key *string) bool {
	if key == nil {
		return true
	}
	switch *key {
	case "red", "orange", "yellow", "green", "blue", "purple":
		return true
	default:
		return false
	}
}

func (s Schedule) matches(t Task) bool {
	return sameValue(s.Start, t.StartMinute) && sameValue(s.End, t.EndMinute) && sameValue(s.Remind, t.RemindOffsetMinutes)
}

func (m TaskMutation) UsesPlanning() bool {
	return m.Event != nil || m.GoalID != nil || m.ArchivedAt != nil || m.PlanRevisionID != nil
}
