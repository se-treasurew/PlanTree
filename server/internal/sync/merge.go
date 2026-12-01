package sync

import (
	"maps"
	"math"
	"slices"
)

func selectedGroups(selected, groups []string, allowDefault bool) ([]string, error) {
	if len(selected) == 0 {
		if allowDefault {
			return groups, nil
		}
		return nil, invalid("at least one edited field group must be specified")
	}
	seen := make(map[string]bool, len(selected))
	for _, group := range selected {
		if !slices.Contains(groups, group) || seen[group] {
			return nil, invalid("unknown or duplicate field group")
		}
		seen[group] = true
	}
	// Normalize iteration for stable conflict IDs and response output.
	result := make([]string, 0, len(selected))
	for _, group := range groups {
		if seen[group] {
			result = append(result, group)
		}
	}
	return result, nil
}

func storedClock(clocks map[string]Clock, group string, version, updatedAt int64, deviceID string) Clock {
	if clock, present := clocks[group]; present {
		return clock
	}
	return Clock{version, updatedAt, deviceID}
}

func newClocks(groups []string, clock Clock) map[string]Clock {
	clocks := make(map[string]Clock, len(groups))
	for _, group := range groups {
		clocks[group] = clock
	}
	return clocks
}

func later(incoming, existing Clock) bool {
	return incoming.UpdatedAt > existing.UpdatedAt ||
		(incoming.UpdatedAt == existing.UpdatedAt && incoming.DeviceID > existing.DeviceID)
}

const (
	PrefViews     = "views"
	PrefTimeline  = "day_timeline_enabled"
	PrefThreshold = "timeline_drag_lock_threshold_percent"
)

var preferenceGroups = []string{PrefViews, PrefTimeline, PrefThreshold}

func MergePreferences(existing *PreferenceState, mutation PreferenceMutation, deviceID string) (PreferenceState, bool, error) {
	if err := ValidatePreferences(mutation.Prefs); err != nil {
		return PreferenceState{}, false, err
	}
	if deviceID == "" || mutation.BaseVersion < 0 {
		return PreferenceState{}, false, invalid("invalid preference device or base version")
	}
	groups, err := selectedGroups(mutation.Fields, preferenceGroups, true)
	if err != nil {
		return PreferenceState{}, false, err
	}
	if existing == nil {
		if mutation.BaseVersion != 0 || len(groups) != len(preferenceGroups) {
			return PreferenceState{}, false, invalid("preference creation requires base version zero and all groups")
		}
		return PreferenceState{
			Prefs: mutation.Prefs, UpdatedAt: mutation.UpdatedAt, ServerVersion: 1,
			LastModifiedBy: deviceID, Clocks: newClocks(preferenceGroups, Clock{1, mutation.UpdatedAt, deviceID}),
		}, true, nil
	}
	if mutation.BaseVersion > existing.ServerVersion || existing.ServerVersion == math.MaxInt64 {
		return PreferenceState{}, false, invalid("invalid preference version")
	}
	result := *existing
	result.Clocks = maps.Clone(existing.Clocks)
	if result.Clocks == nil {
		result.Clocks = make(map[string]Clock)
	}
	next := Clock{existing.ServerVersion + 1, mutation.UpdatedAt, deviceID}
	changed := false
	for _, group := range groups {
		old := storedClock(existing.Clocks, group, existing.ServerVersion, existing.UpdatedAt, existing.LastModifiedBy)
		if old.Version > mutation.BaseVersion && !later(next, old) {
			continue
		}
		previous := result.Prefs
		switch group {
		case PrefViews:
			result.Prefs.DayViewEnabled = mutation.Prefs.DayViewEnabled
			result.Prefs.WeekViewEnabled = mutation.Prefs.WeekViewEnabled
			result.Prefs.MonthViewEnabled = mutation.Prefs.MonthViewEnabled
			result.Prefs.YearViewEnabled = mutation.Prefs.YearViewEnabled
		case PrefTimeline:
			result.Prefs.DayTimelineEnabled = mutation.Prefs.DayTimelineEnabled
		case PrefThreshold:
			result.Prefs.TimelineDragLockThresholdPercent = mutation.Prefs.TimelineDragLockThresholdPercent
		}
		if result.Prefs != previous {
			result.Clocks[group] = next
			changed = true
		}
	}
	if changed {
		result.ServerVersion = next.Version
		result.LastModifiedBy = deviceID
		result.UpdatedAt = max(existing.UpdatedAt, mutation.UpdatedAt)
	}
	return result, changed, nil
}
