package sync

import (
	"fmt"
	"math"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"
)

func invalid(message string) error {
	return fmt.Errorf("%w: %s", ErrInvalid, message)
}

func ValidateTask(task Task) error {
	if !validID(task.ID) || (task.ParentID != nil && (!validID(*task.ParentID) || *task.ParentID == task.ID)) {
		return invalid("invalid task or parent ID")
	}
	if strings.TrimSpace(task.Title) == "" || !utf8.ValidString(task.Title) || strings.ContainsRune(task.Title, 0) {
		return invalid("task title must contain text")
	}
	if task.Note != nil && (!utf8.ValidString(*task.Note) || strings.ContainsRune(*task.Note, 0)) {
		return invalid("task note is invalid")
	}
	if !validColor(task.ColorKey) {
		return invalid("invalid task color_key")
	}
	if task.GoalID != nil && (!validID(*task.GoalID) || task.ParentID != nil) {
		return invalid("task may have at most one parent")
	}
	if !validPeriod(task.Granularity, task.PeriodKey) || !validPeriod(task.Granularity, task.OriginalPeriodKey) {
		return invalid("period does not match task granularity")
	}
	if task.DeferCount < 0 {
		return invalid("defer_count must be nonnegative")
	}
	if (task.StartMinute == nil) != (task.EndMinute == nil) {
		return invalid("schedule must specify both start_minute and end_minute")
	}
	if task.StartMinute != nil {
		if task.Granularity != 1 || *task.StartMinute < 0 || *task.EndMinute > 1440 || *task.EndMinute <= *task.StartMinute {
			return invalid("invalid day schedule")
		}
	}
	if task.RemindOffsetMinutes != nil && (task.StartMinute == nil || *task.RemindOffsetMinutes < 0) {
		return invalid("reminder requires a valid schedule and nonnegative offset")
	}
	if task.Status < 0 || task.Status > 2 || (task.Status == 1) != (task.CompletedAt != nil) {
		return invalid("invalid status or completion timestamp")
	}
	if math.IsNaN(task.SortOrder) || math.IsInf(task.SortOrder, 0) {
		return invalid("sort_order must be finite")
	}
	return nil
}

func ValidatePreferences(prefs Preferences) error {
	if !(prefs.DayViewEnabled || prefs.WeekViewEnabled || prefs.MonthViewEnabled || prefs.YearViewEnabled) {
		return invalid("at least one time-scale view must be enabled")
	}
	if prefs.TimelineDragLockThresholdPercent < 0 || prefs.TimelineDragLockThresholdPercent > 100 {
		return invalid("timeline_drag_lock_threshold_percent must be between 0 and 100")
	}
	return nil
}

func validID(value string) bool {
	// V1 allowed restored IDs outside UUIDv7. Preserve them on first upload.
	return len(value) <= 256 && strings.TrimSpace(value) != "" && utf8.ValidString(value) && !strings.ContainsRune(value, 0)
}

func validPeriod(granularity int, value string) bool {
	if len(value) < 4 || !digits(value[:4]) || value[:4] == "0000" {
		return false
	}
	switch granularity {
	case 1:
		return validCalendarKey(value, time.DateOnly)
	case 2:
		if len(value) != len("0000-W00") || value[4:6] != "-W" || !digits(value[6:]) {
			return false
		}
		year, _ := strconv.Atoi(value[:4])
		week, _ := strconv.Atoi(value[6:])
		_, lastWeek := time.Date(year, time.December, 28, 0, 0, 0, 0, time.UTC).ISOWeek()
		return week >= 1 && week <= lastWeek
	case 3:
		return validCalendarKey(value, "2006-01")
	case 4:
		return len(value) == 4
	default:
		return false
	}
}

func digits(value string) bool {
	for _, character := range value {
		if character < '0' || character > '9' {
			return false
		}
	}
	return true
}

func validCalendarKey(value, layout string) bool {
	date, err := time.Parse(layout, value)
	return err == nil && date.Format(layout) == value
}
