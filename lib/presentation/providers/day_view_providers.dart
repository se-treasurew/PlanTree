import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/day_pane_layout_store.dart';
import '../../core/utils/period_key_utils.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/overdue_day_page.dart';
import '../../domain/models/schedule_overlap.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_parent.dart';
import '../../domain/models/task_status.dart';
import '../../domain/repositories/task_repository.dart';
import '../../domain/services/day_pane_layout_service.dart';
import 'repository_providers.dart';

/// Grouped upper-level reference tasks displayed in Day View's left sidebar.
class UpperReferenceSection {
  const UpperReferenceSection({
    required this.granularity,
    required this.periodKey,
    required this.tasks,
  });

  final Granularity granularity;
  final String periodKey;
  final List<TaskItem> tasks;
}

class SelectedDateNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final DateTime now = ref.read(localClockProvider)();
    return PeriodKeyUtils.dateOnly(now);
  }

  void selectDate(DateTime date) {
    final DateTime normalized = PeriodKeyUtils.dateOnly(date);
    if (state == normalized) {
      return;
    }
    state = normalized;
  }

  void goToToday() {
    selectDate(ref.read(localClockProvider)());
  }

  void shiftDays(int deltaDays) {
    final String nextKey = PeriodKeyUtils.shiftDayKey(
      PeriodKeyUtils.formatDayKey(state),
      deltaDays,
    );
    final DateTime? parsed = PeriodKeyUtils.tryParseDayKey(nextKey);
    if (parsed != null) {
      state = parsed;
    }
  }

  void shiftWeeks(int deltaWeeks) => shiftDays(deltaWeeks * 7);

  void shiftMonths(int deltaMonths) {
    final String nextMonthKey = PeriodKeyUtils.shiftMonthKey(
      PeriodKeyUtils.formatMonthKey(state),
      deltaMonths,
    );
    final LocalDateRange? range =
        PeriodKeyUtils.tryParseMonthRange(nextMonthKey);
    if (range != null) {
      final int clampedDay = state.day.clamp(1, range.end.day);
      state = DateTime(range.start.year, range.start.month, clampedDay);
    }
  }

  void shiftYears(int deltaYears) {
    final String nextYearKey = PeriodKeyUtils.shiftYearKey(
      PeriodKeyUtils.formatYearKey(state),
      deltaYears,
    );
    final LocalDateRange? range = PeriodKeyUtils.tryParseYearRange(nextYearKey);
    if (range != null) {
      final LocalDateRange? targetMonthRange = PeriodKeyUtils.tryParseMonthRange(
        PeriodKeyUtils.formatMonthKey(DateTime(range.start.year, state.month)),
      );
      final int maxDay = targetMonthRange?.end.day ?? 28;
      state = DateTime(
        range.start.year,
        state.month,
        state.day.clamp(1, maxDay),
      );
    }
  }
}

final selectedDateProvider = NotifierProvider<SelectedDateNotifier, DateTime>(
  SelectedDateNotifier.new,
);

class DayReferenceCollapsedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

final dayReferenceCollapsedProvider =
    NotifierProvider<DayReferenceCollapsedNotifier, bool>(
  DayReferenceCollapsedNotifier.new,
);

/// Tracks which upper reference sections (Week / Month / Year) are individually
/// collapsed inside Day View's left reference sidebar.
class DayReferenceCollapsedSectionsNotifier extends Notifier<Set<Granularity>> {
  @override
  Set<Granularity> build() => const <Granularity>{};

  void toggle(Granularity granularity) {
    final Set<Granularity> next = Set<Granularity>.of(state);
    if (!next.remove(granularity)) {
      next.add(granularity);
    }
    state = Set<Granularity>.unmodifiable(next);
  }

  void expand(Granularity granularity) {
    if (!state.contains(granularity)) {
      return;
    }
    final Set<Granularity> next = Set<Granularity>.of(state)
      ..remove(granularity);
    state = Set<Granularity>.unmodifiable(next);
  }
}

final dayReferenceCollapsedSectionsProvider =
    NotifierProvider<DayReferenceCollapsedSectionsNotifier, Set<Granularity>>(
  DayReferenceCollapsedSectionsNotifier.new,
);

class OverdueExpandedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;

  void collapse() => state = false;
}

final overdueExpandedProvider = NotifierProvider<OverdueExpandedNotifier, bool>(
  OverdueExpandedNotifier.new,
);

class OverdueExpansionStepsNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void loadMore() => state = state + 1;

  void reset() => state = 0;
}

final overdueExpansionStepsProvider =
    NotifierProvider<OverdueExpansionStepsNotifier, int>(
  OverdueExpansionStepsNotifier.new,
);

class QuickAddFocusSignalNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void requestFocus() => state = state + 1;
}

final quickAddFocusSignalProvider =
    NotifierProvider<QuickAddFocusSignalNotifier, int>(
  QuickAddFocusSignalNotifier.new,
);

final allLiveTasksProvider = StreamProvider<List<TaskItem>>((Ref ref) {
  return ref.watch(taskRepositoryProvider).watchAllLive();
});

final selectedDayTasksProvider = StreamProvider<List<TaskItem>>((Ref ref) {
  final DateTime selectedDate = ref.watch(selectedDateProvider);
  final String dayKey = PeriodKeyUtils.formatDayKey(selectedDate);
  return ref.watch(taskRepositoryProvider).watchByPeriod(
        Granularity.day,
        dayKey,
      );
});

final dayTimelineEnabledProvider = Provider<bool>((Ref ref) {
  final AppSettings settings =
      ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
  return settings.dayTimelineEnabled;
});

final dayTimelineZoomPanEnabledProvider = Provider<bool>((Ref ref) {
  final AppSettings settings =
      ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
  return settings.timelineZoomPanEnabled;
});

final dayTimelineDragLockThresholdProvider = Provider<int>((Ref ref) {
  final AppSettings settings =
      ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
  return settings.timelineDragLockThresholdPercent;
});

final selectedDayUnscheduledTasksProvider = Provider<List<TaskItem>>((Ref ref) {
  final List<TaskItem> all =
      ref.watch(selectedDayTasksProvider).value ?? const <TaskItem>[];
  return all.where((TaskItem t) => !t.isScheduled).toList();
});

final selectedDayScheduledTasksProvider = Provider<List<TaskItem>>((Ref ref) {
  final List<TaskItem> all =
      ref.watch(selectedDayTasksProvider).value ?? const <TaskItem>[];
  return all.where((TaskItem t) => t.isScheduled).toList();
});

final liveTasksByIdProvider = Provider<Map<String, TaskItem>>((Ref ref) {
  final List<TaskItem> tasks =
      ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[];
  return <String, TaskItem>{
    for (final TaskItem task in tasks) task.id: task,
  };
});

final dayUpperReferenceSectionsProvider = Provider<List<UpperReferenceSection>>(
  (Ref ref) {
    final DateTime selectedDate = ref.watch(selectedDateProvider);
    final AppSettings settings =
        ref.watch(appSettingsStreamProvider).value ?? AppSettings.defaults;
    final List<TaskItem> allTasks =
        ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[];

    const List<Granularity> upperOrder = <Granularity>[
      Granularity.week,
      Granularity.month,
      Granularity.year,
    ];

    final List<UpperReferenceSection> sections = <UpperReferenceSection>[];
    for (final Granularity granularity in upperOrder) {
      if (!settings.isGranularityVisible(granularity)) {
        continue;
      }
      final String periodKey = granularity.periodKeyForDate(selectedDate);
      final List<TaskItem> matches = allTasks
          .where(
            (TaskItem t) =>
                t.granularity == granularity && t.periodKey == periodKey,
          )
          .toList()
        ..sort((TaskItem a, TaskItem b) {
          final int sortCmp = a.sortOrder.compareTo(b.sortOrder);
          if (sortCmp != 0) {
            return sortCmp;
          }
          return a.createdAtUtcMs.compareTo(b.createdAtUtcMs);
        });
      sections.add(
        UpperReferenceSection(
          granularity: granularity,
          periodKey: periodKey,
          tasks: List<TaskItem>.unmodifiable(matches),
        ),
      );
    }
    return List<UpperReferenceSection>.unmodifiable(sections);
  },
);

/// The calendar day changes independently of the period being browsed.
final localCalendarDayProvider = Provider<DateTime>((Ref ref) {
  final now = ref.watch(localClockProvider)();
  final midnight = DateTime(now.year, now.month, now.day + 1);
  final timer = Timer(midnight.difference(now), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return PeriodKeyUtils.dateOnly(now);
});

final overdueGoalsProvider = Provider.autoDispose.family<List<TaskItem>, Granularity>(
  (ref, granularity) => ref.watch(taskLifecycleServiceProvider).overdueForPeriod(
    ref.watch(allLiveTasksProvider).value ?? const <TaskItem>[],
    granularity: granularity,
    localToday: ref.watch(localCalendarDayProvider),
  ),
);

final overdueDayTasksStreamProvider = StreamProvider<List<TaskItem>>((Ref ref) {
  final DateTime today = ref.watch(localCalendarDayProvider);
  return ref.watch(taskRepositoryProvider).watchOverdueDayTasks(today);
});

final overdueDayPageProvider = Provider<OverdueDayPage>((Ref ref) {
  final DateTime today = ref.watch(localCalendarDayProvider);
  final int steps = ref.watch(overdueExpansionStepsProvider);
  final List<TaskItem> overdueTasks =
      ref.watch(overdueDayTasksStreamProvider).value ?? const <TaskItem>[];
  return ref.watch(taskLifecycleServiceProvider).buildOverdueDayPage(
        overdueTasks,
        localToday: today,
        expansionSteps: steps,
      );
});

/// Thin action coordinator wrapping [TaskRepository] mutations for UI widgets.
class TaskActionsController {
  const TaskActionsController(this._ref);

  final Ref _ref;

  TaskRepository get _repo => _ref.read(taskRepositoryProvider);

  Future<TaskItem> quickCreateDayTask(String title, DateTime date) {
    return _repo.createTask(
      CreateTaskInput(
        title: title,
        granularity: Granularity.day,
        periodKey: PeriodKeyUtils.formatDayKey(date),
      ),
    );
  }

  Future<TaskItem> createTask(
    CreateTaskInput input, {
    ScheduleOverlapApproval? overlapApproval,
  }) => _repo.createTask(
    input,
    checkScheduleOverlap: true,
    overlapApproval: overlapApproval,
  );

  Future<TaskItem> updateTask(
    UpdateTaskInput input, {
    ScheduleOverlapApproval? overlapApproval,
  }) => _repo.updateTask(
    input,
    checkScheduleOverlap: true,
    overlapApproval: overlapApproval,
  );

  Future<TaskItem> setStatus(
    String taskId,
    TaskStatus status, {
    ScheduleOverlapApproval? overlapApproval,
  }) => _repo.setTaskStatus(
    taskId: taskId,
    status: status,
    checkScheduleOverlap: true,
    overlapApproval: overlapApproval,
  );

  Future<TaskItem> deferTask(
    String taskId,
    String targetPeriodKey, {
    ScheduleOverlapApproval? overlapApproval,
  }) => _repo.deferTask(
    taskId: taskId,
    targetPeriodKey: targetPeriodKey,
    checkScheduleOverlap: true,
    overlapApproval: overlapApproval,
  );

  /// The original parent may be a long-term goal. Retain its complete
  /// identity for both the optimistic check and the reverse operation.
  Future<TaskItem> reparentTask(
    TaskItem original,
    String? newParentId, {
    bool undo = false,
  }) {
    final target = TaskParent.fromIds(parentId: newParentId);
    return _repo.updateTask(
      UpdateTaskInput(
        taskId: original.id,
        parent: undo ? original.parent : target,
        expectedParent: undo ? target : original.parent,
      ),
    );
  }

  Future<TaskItem> copyTaskToPeriod(
    String sourceTaskId,
    String targetPeriodKey, {
    ScheduleOverlapApproval? overlapApproval,
  }) => _repo.copyTaskToPeriod(
    sourceTaskId: sourceTaskId,
    targetPeriodKey: targetPeriodKey,
    checkScheduleOverlap: true,
    overlapApproval: overlapApproval,
  );

  Future<int> countDirectLiveChildren(String parentId) {
    return _repo.countDirectLiveChildren(parentId);
  }

  Future<int> softDeleteTask(String taskId) {
    return _repo.softDeleteTask(taskId);
  }

  Future<TaskItem> unscheduleTask(String taskId) {
    return _repo.updateTask(
      UpdateTaskInput(
        taskId: taskId,
        clearSchedule: true,
      ),
    );
  }

  Future<AppSettings> setDayTimelineEnabled(bool enabled) {
    return _ref.read(settingsRepositoryProvider).setDayTimelineEnabled(enabled);
  }
}

final taskActionsProvider = Provider<TaskActionsController>(
  (Ref ref) => TaskActionsController(ref),
);

final dayPaneLayoutServiceProvider = Provider<DayPaneLayoutService>(
  (Ref ref) => const DayPaneLayoutService(),
);

final dayPaneLayoutStoreProvider = Provider<DayPaneLayoutStore>(
  (Ref ref) => InMemoryDayPaneLayoutStore(),
);

final dayPaneLayoutInitialPrefsProvider = Provider<DayPaneLayoutPrefs>(
  (Ref ref) => const DayPaneLayoutPrefs(),
);

class DayPaneLayoutNotifier extends Notifier<DayPaneLayoutPrefs> {
  Timer? _saveTimer;

  @override
  DayPaneLayoutPrefs build() {
    ref.onDispose(() {
      _saveTimer?.cancel();
      _saveTimer = null;
    });
    return ref.watch(dayPaneLayoutInitialPrefsProvider);
  }

  void resizeSidebar({
    required double totalWidth,
    required bool showTimeline,
    required double deltaX,
    double dividerWidth = 6.0,
  }) {
    final DayPaneLayoutPrefs next =
        ref.read(dayPaneLayoutServiceProvider).resizeSidebarByDelta(
              totalWidth: totalWidth,
              showTimeline: showTimeline,
              current: state,
              deltaX: deltaX,
              dividerWidth: dividerWidth,
            );
    if (next != state) {
      state = next;
      _scheduleSave();
    }
  }

  void resizeTimelineSplit({
    required double totalWidth,
    required bool showSidebar,
    required double deltaX,
    double dividerWidth = 6.0,
  }) {
    final DayPaneLayoutPrefs next =
        ref.read(dayPaneLayoutServiceProvider).resizeTimelineSplitByDelta(
              totalWidth: totalWidth,
              showSidebar: showSidebar,
              current: state,
              deltaX: deltaX,
              dividerWidth: dividerWidth,
            );
    if (next != state) {
      state = next;
      _scheduleSave();
    }
  }

  void resetSidebar() {
    state = state.copyWith(sidebarWidth: DayPaneLayoutPrefs.defaultSidebarWidth);
    _saveNow();
  }

  void resetTimelineSplit() {
    state = state.copyWith(
      timelineFraction: DayPaneLayoutPrefs.defaultTimelineFraction,
    );
    _saveNow();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), _saveNow);
  }

  void _saveNow() {
    _saveTimer?.cancel();
    _saveTimer = null;
    unawaited(ref.read(dayPaneLayoutStoreProvider).save(state));
  }
}

final dayPaneLayoutProvider =
    NotifierProvider<DayPaneLayoutNotifier, DayPaneLayoutPrefs>(
  DayPaneLayoutNotifier.new,
);
