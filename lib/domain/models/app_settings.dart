import 'granularity.dart';

/// Action to take when the user requests that the main window close.
enum WindowCloseBehavior { ask, hideToTray, exit }

/// Immutable representation of `app_settings`.
///
/// Invariant: at least one of [dayViewEnabled], [weekViewEnabled],
/// [monthViewEnabled], and [yearViewEnabled] must remain `true`.
class AppSettings {
  const AppSettings({
    this.dayViewEnabled = true,
    this.weekViewEnabled = true,
    this.monthViewEnabled = true,
    this.yearViewEnabled = true,
    this.dayTimelineEnabled = true,
    this.mobileOverdueExpanded = false,
    this.timelineZoomPanEnabled = true,
    this.timelineDragLockThresholdPercent =
        defaultTimelineDragLockThresholdPercent,
    this.launchAtStartupEnabled = false,
    this.windowCloseBehavior = WindowCloseBehavior.ask,
    this.desktopNoteEnabled = false,
    this.desktopNoteAlwaysOnTop = false,
    this.desktopNoteLocked = false,
  });

  static const AppSettings defaults = AppSettings();

  static const int defaultTimelineDragLockThresholdPercent = 40;
  static const int minTimelineDragLockThresholdPercent = 0;
  static const int maxTimelineDragLockThresholdPercent = 100;

  static const String keyDayViewEnabled = 'day_view_enabled';
  static const String keyWeekViewEnabled = 'week_view_enabled';
  static const String keyMonthViewEnabled = 'month_view_enabled';
  static const String keyYearViewEnabled = 'year_view_enabled';
  static const String keyDayTimelineEnabled = 'day_timeline_enabled';
  static const String keyMobileOverdueExpanded = 'mobile_overdue_expanded';
  static const String keyTimelineZoomPanEnabled = 'timeline_zoom_pan_enabled';
  static const String keyTimelineDragLockThresholdPercent =
      'timeline_drag_lock_threshold_percent';
  static const String keyLaunchAtStartupEnabled = 'launch_at_startup_enabled';
  static const String keyAskBeforeClose = 'ask_before_close';
  static const String keyCloseToTray = 'close_to_tray';
  static const String keyDesktopNoteEnabled = 'desktop_note_enabled';
  static const String keyDesktopNoteAlwaysOnTop = 'desktop_note_always_on_top';
  static const String keyDesktopNoteLocked = 'desktop_note_locked';

  final bool dayViewEnabled;
  final bool weekViewEnabled;
  final bool monthViewEnabled;
  final bool yearViewEnabled;
  final bool dayTimelineEnabled;
  final bool mobileOverdueExpanded;
  final bool timelineZoomPanEnabled;
  final int timelineDragLockThresholdPercent;
  final bool launchAtStartupEnabled;
  final WindowCloseBehavior windowCloseBehavior;
  final bool desktopNoteEnabled;
  final bool desktopNoteAlwaysOnTop;
  final bool desktopNoteLocked;

  int get enabledViewCount =>
      (dayViewEnabled ? 1 : 0) +
      (weekViewEnabled ? 1 : 0) +
      (monthViewEnabled ? 1 : 0) +
      (yearViewEnabled ? 1 : 0);

  bool isGranularityVisible(Granularity granularity) {
    return switch (granularity) {
      Granularity.day => dayViewEnabled,
      Granularity.week => weekViewEnabled,
      Granularity.month => monthViewEnabled,
      Granularity.year => yearViewEnabled,
    };
  }

  /// Returns true if turning off [granularity] is permitted without breaking
  /// the "keep at least one time-scale view enabled" invariant.
  bool canDisableView(Granularity granularity) {
    if (!isGranularityVisible(granularity)) {
      return true;
    }
    return enabledViewCount > 1;
  }

  /// Finest currently enabled time-scale view (`DAY -> WEEK -> MONTH -> YEAR`).
  Granularity get defaultStartupGranularity {
    if (dayViewEnabled) {
      return Granularity.day;
    }
    if (weekViewEnabled) {
      return Granularity.week;
    }
    if (monthViewEnabled) {
      return Granularity.month;
    }
    return Granularity.year;
  }

  /// Resolves the next enabled finer time-scale view when drilling down from
  /// [from] (`YEAR -> MONTH -> WEEK -> DAY`). Returns `null` when no finer
  /// view is enabled so callers open the fallback period detail dialog.
  Granularity? resolveDrillDownGranularity(Granularity from) {
    const List<Granularity> descending = <Granularity>[
      Granularity.year,
      Granularity.month,
      Granularity.week,
      Granularity.day,
    ];
    final int startIndex = descending.indexOf(from) + 1;
    for (int i = startIndex; i < descending.length; i++) {
      final Granularity candidate = descending[i];
      if (isGranularityVisible(candidate)) {
        return candidate;
      }
    }
    return null;
  }

  static String settingKeyForGranularity(Granularity granularity) {
    return switch (granularity) {
      Granularity.day => keyDayViewEnabled,
      Granularity.week => keyWeekViewEnabled,
      Granularity.month => keyMonthViewEnabled,
      Granularity.year => keyYearViewEnabled,
    };
  }

  AppSettings copyWith({
    bool? dayViewEnabled,
    bool? weekViewEnabled,
    bool? monthViewEnabled,
    bool? yearViewEnabled,
    bool? dayTimelineEnabled,
    bool? mobileOverdueExpanded,
    bool? timelineZoomPanEnabled,
    int? timelineDragLockThresholdPercent,
    bool? launchAtStartupEnabled,
    WindowCloseBehavior? windowCloseBehavior,
    bool? desktopNoteEnabled,
    bool? desktopNoteAlwaysOnTop,
    bool? desktopNoteLocked,
  }) {
    return AppSettings(
      dayViewEnabled: dayViewEnabled ?? this.dayViewEnabled,
      weekViewEnabled: weekViewEnabled ?? this.weekViewEnabled,
      monthViewEnabled: monthViewEnabled ?? this.monthViewEnabled,
      yearViewEnabled: yearViewEnabled ?? this.yearViewEnabled,
      dayTimelineEnabled: dayTimelineEnabled ?? this.dayTimelineEnabled,
      mobileOverdueExpanded: mobileOverdueExpanded ?? this.mobileOverdueExpanded,
      timelineZoomPanEnabled:
          timelineZoomPanEnabled ?? this.timelineZoomPanEnabled,
      timelineDragLockThresholdPercent: timelineDragLockThresholdPercent ??
          this.timelineDragLockThresholdPercent,
      launchAtStartupEnabled:
          launchAtStartupEnabled ?? this.launchAtStartupEnabled,
      windowCloseBehavior: windowCloseBehavior ?? this.windowCloseBehavior,
      desktopNoteEnabled: desktopNoteEnabled ?? this.desktopNoteEnabled,
      desktopNoteAlwaysOnTop:
          desktopNoteAlwaysOnTop ?? this.desktopNoteAlwaysOnTop,
      desktopNoteLocked: desktopNoteLocked ?? this.desktopNoteLocked,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AppSettings &&
            dayViewEnabled == other.dayViewEnabled &&
            weekViewEnabled == other.weekViewEnabled &&
            monthViewEnabled == other.monthViewEnabled &&
            yearViewEnabled == other.yearViewEnabled &&
            dayTimelineEnabled == other.dayTimelineEnabled &&
            mobileOverdueExpanded == other.mobileOverdueExpanded &&
            timelineZoomPanEnabled == other.timelineZoomPanEnabled &&
            timelineDragLockThresholdPercent ==
                other.timelineDragLockThresholdPercent &&
            launchAtStartupEnabled == other.launchAtStartupEnabled &&
            windowCloseBehavior == other.windowCloseBehavior &&
            desktopNoteEnabled == other.desktopNoteEnabled &&
            desktopNoteAlwaysOnTop == other.desktopNoteAlwaysOnTop &&
            desktopNoteLocked == other.desktopNoteLocked);
  }

  @override
  int get hashCode => Object.hash(
        dayViewEnabled,
        weekViewEnabled,
        monthViewEnabled,
        yearViewEnabled,
        dayTimelineEnabled,
        mobileOverdueExpanded,
        timelineZoomPanEnabled,
        timelineDragLockThresholdPercent,
        launchAtStartupEnabled,
        windowCloseBehavior,
        desktopNoteEnabled,
        desktopNoteAlwaysOnTop,
        desktopNoteLocked,
      );
}
