import 'dart:async';

import 'package:uuid/uuid.dart';

import '../../domain/models/app_settings.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../../domain/models/domain_exception.dart';
import '../../domain/models/granularity.dart';
import '../../domain/models/schedule_overlap.dart';
import '../../domain/models/task_item.dart';
import '../../domain/models/task_status.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/task_repository.dart';
import '../utils/period_key_utils.dart';
import 'desktop_lifecycle_service.dart';
import 'desktop_note_bounds_store.dart';
import 'desktop_note_service.dart';

/// Main-engine coordinator synchronizing today's tasks and settings with the
/// secondary Desktop Today Note window via [DesktopNoteService].
///
/// Keeps the main engine's [TaskRepository] and [SettingsRepository] as the
/// single source of truth—no second SQLite connection or Drift isolate is ever
/// spawned by the desktop note window.
class DesktopNoteCoordinator {
  DesktopNoteCoordinator({
    required this.taskRepository,
    required this.settingsRepository,
    required this.noteService,
    required this.boundsStore,
    required this.lifecycleService,
    DateTime Function()? localClock,
    this.onOpenDayViewInMainPanel,
  }) : _localClock = localClock ?? _defaultLocalNow;

  static DateTime _defaultLocalNow() => DateTime.now();

  final TaskRepository taskRepository;
  final SettingsRepository settingsRepository;
  final DesktopNoteService noteService;
  final DesktopNoteBoundsStore boundsStore;
  final DesktopLifecycleService lifecycleService;
  final DateTime Function() _localClock;
  final void Function(DateTime? targetDate)? onOpenDayViewInMainPanel;

  StreamSubscription<AppSettings>? _settingsSub;
  StreamSubscription<List<TaskItem>>? _tasksSub;
  Timer? _midnightTimer;

  AppSettings _settings = AppSettings.defaults;
  List<TaskItem> _liveTasks = const <TaskItem>[];
  DesktopNoteWindowState _windowState = const DesktopNoteWindowState();
  String _currentTodayKey = '';
  String _selectedDateKey = '';
  bool _isNoteVisible = false;
  bool _started = false;
  bool _disposed = false;
  String _scheduleScopeId = const Uuid().v7();
  _PendingNoteSchedule? _pendingSchedule;
  DesktopNoteScheduleFeedback? _scheduleFeedback;

  String get selectedDateKey => _selectedDateKey;

  Future<void> start({bool silentStartup = false}) async {
    if (_started || _disposed || !noteService.isSupported) {
      return;
    }
    _started = true;
    _windowState = await boundsStore.load();
    if (_windowState.viewMode == DesktopNoteViewMode.split &&
        _windowState.width < DesktopNoteWindowState.splitCollapseThresholdWidth) {
      _windowState = _windowState.copyWith(viewMode: DesktopNoteViewMode.list);
    }
    _currentTodayKey = PeriodKeyUtils.formatDayKey(_localClock());
    _selectedDateKey = _currentTodayKey;

    noteService.setCallbacks(
      onAction: handleClientAction,
      onBoundsChanged: _handleBoundsChanged,
      onClientReady: () {
        if (!_disposed && _settings.desktopNoteEnabled) {
          unawaited(noteService.pushSnapshot(buildSnapshot()));
        }
      },
    );

    try {
      _settings = await settingsRepository.getSettings();
      _liveTasks = await taskRepository.getAllLive();
    } catch (_) {
      // Fall back to stream updates below if startup query fails transiently.
    }

    if (_disposed) {
      return;
    }

    await _syncWindowWithState(
      forceStyleSync: true,
      activateOnOpen: !silentStartup,
    );

    _settingsSub = settingsRepository.watchSettings().listen(
      (AppSettings next) {
        if (_disposed) return;
        final bool styleOrVisibilityChanged =
            next.desktopNoteEnabled != _settings.desktopNoteEnabled ||
                next.desktopNoteAlwaysOnTop !=
                    _settings.desktopNoteAlwaysOnTop ||
                next.desktopNoteLocked != _settings.desktopNoteLocked ||
                next.timelineZoomPanEnabled !=
                    _settings.timelineZoomPanEnabled ||
                next.timelineDragLockThresholdPercent !=
                    _settings.timelineDragLockThresholdPercent;
        _settings = next;
        if (styleOrVisibilityChanged) {
          unawaited(
            _syncWindowWithState(forceStyleSync: true, activateOnOpen: true),
          );
        }
      },
      onError: (_) {},
    );

    _tasksSub = taskRepository.watchAllLive().listen(
      (List<TaskItem> tasks) {
        if (_disposed) return;
        _liveTasks = tasks;
        if (_isNoteVisible) {
          unawaited(noteService.pushSnapshot(buildSnapshot()));
        }
      },
      onError: (_) {},
    );

    // Check every 30s for local midnight rollover so the desktop note stays
    // strictly synced to today's tasks even if PlanTree runs overnight.
    _midnightTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      checkDateRollover();
    });
  }

  /// Checks whether local calendar date has rolled over; automatically follows
  /// the new day only when the user was viewing the previous local today.
  Future<void> checkDateRollover() async {
    if (_disposed) {
      return;
    }
    final String latestKey = PeriodKeyUtils.formatDayKey(_localClock());
    if (latestKey == _currentTodayKey) {
      return;
    }
    final bool wasViewingToday =
        _selectedDateKey.isEmpty || _selectedDateKey == _currentTodayKey;
    _currentTodayKey = latestKey;
    if (wasViewingToday) {
      _selectedDateKey = latestKey;
    }
    if (_isNoteVisible) {
      await noteService.pushSnapshot(buildSnapshot());
    }
  }

  Future<void> toggleNoteEnabled() async {
    if (_disposed) {
      return;
    }
    final AppSettings current = await settingsRepository.getSettings();
    await settingsRepository.setDesktopNoteEnabled(!current.desktopNoteEnabled);
  }

  String _activeSelectedDateKey() {
    if (_selectedDateKey.isNotEmpty) {
      return _selectedDateKey;
    }
    return PeriodKeyUtils.formatDayKey(_localClock());
  }

  DesktopNoteSnapshot buildSnapshot() {
    final DateTime localNow = _localClock();
    final DateTime today = PeriodKeyUtils.dateOnly(localNow);
    final String todayKey = PeriodKeyUtils.formatDayKey(today);
    if (_currentTodayKey.isEmpty) {
      _currentTodayKey = todayKey;
    }
    if (_selectedDateKey.isEmpty) {
      _selectedDateKey = todayKey;
    }
    final DateTime selectedDate =
        PeriodKeyUtils.tryParseDayKey(_selectedDateKey) ?? today;
    final String effectiveSelectedKey =
        PeriodKeyUtils.formatDayKey(selectedDate);
    _selectedDateKey = effectiveSelectedKey;

    final Map<String, String> titlesById = <String, String>{
      for (final TaskItem t in _liveTasks) t.id: t.title,
    };

    final List<TaskItem> dayTasks = <TaskItem>[];
    int overdueCount = 0;

    for (final TaskItem task in _liveTasks) {
      if (task.granularity != Granularity.day) {
        continue;
      }
      if (task.periodKey == effectiveSelectedKey) {
        if (!task.isCancelled) {
          dayTasks.add(task);
        }
      }
      if (task.isTodo && task.periodKey.compareTo(todayKey) < 0) {
        overdueCount++;
      }
    }

    dayTasks.sort(_compareTodayTasks);

    final List<DesktopNoteTaskEntry> entries = <DesktopNoteTaskEntry>[
      for (final TaskItem task in dayTasks)
        DesktopNoteTaskEntry(
          id: task.id,
          title: task.title,
          color: task.color,
          status: task.status,
          deferCount: task.deferCount,
          startMinute: task.startMinute,
          endMinute: task.endMinute,
          parentTitle:
              task.parentId == null ? null : titlesById[task.parentId!],
        ),
    ];

    final String dateLabel = selectedDate.year == today.year
        ? '${selectedDate.month}月${selectedDate.day}日'
        : '${selectedDate.year}年${selectedDate.month}月${selectedDate.day}日';

    return DesktopNoteSnapshot(
      todayKey: todayKey,
      selectedDateKey: effectiveSelectedKey,
      dateLabel: dateLabel,
      weekdayLabel: _weekdayLabel(selectedDate.weekday),
      tasks: List<DesktopNoteTaskEntry>.unmodifiable(entries),
      overdueCount: overdueCount,
      alwaysOnTop: _settings.desktopNoteAlwaysOnTop,
      locked: _settings.desktopNoteLocked,
      opacityPercent: _windowState.opacityPercent,
      viewMode: _windowState.viewMode,
      timelineZoomPanEnabled: _settings.timelineZoomPanEnabled,
      timelineDragLockThresholdPercent:
          _settings.timelineDragLockThresholdPercent,
      scheduleScopeId: _scheduleScopeId,
      scheduleFeedback: _scheduleFeedback,
    );
  }

  int _compareTodayTasks(TaskItem a, TaskItem b) {
    if (a.isScheduled != b.isScheduled) {
      return a.isScheduled ? -1 : 1;
    }
    if (a.isScheduled && b.isScheduled) {
      final int startCmp = a.startMinute!.compareTo(b.startMinute!);
      if (startCmp != 0) return startCmp;
      final int endCmp = a.endMinute!.compareTo(b.endMinute!);
      if (endCmp != 0) return endCmp;
    } else if (a.isDone != b.isDone) {
      return a.isDone ? 1 : -1;
    }
    final int sortCmp = a.sortOrder.compareTo(b.sortOrder);
    if (sortCmp != 0) return sortCmp;
    return a.createdAtUtcMs.compareTo(b.createdAtUtcMs);
  }

  static String _weekdayLabel(int weekday) {
    const List<String> names = <String>[
      '周一',
      '周二',
      '周三',
      '周四',
      '周五',
      '周六',
      '周日',
    ];
    return names[(weekday - 1).clamp(0, 6)];
  }

  Future<void> _syncWindowWithState({
    required bool forceStyleSync,
    bool activateOnOpen = true,
  }) async {
    if (_disposed || !noteService.isSupported) {
      return;
    }
    if (_settings.desktopNoteEnabled) {
      final DesktopNoteSnapshot snapshot = buildSnapshot();
      if (!_isNoteVisible) {
        final bool opened = await noteService.openOrShow(
          windowState: _windowState,
          alwaysOnTop: _settings.desktopNoteAlwaysOnTop,
          locked: _settings.desktopNoteLocked,
          snapshot: snapshot,
          activateOnOpen: activateOnOpen,
        );
        _isNoteVisible = opened;
      } else {
        if (forceStyleSync) {
          await noteService.updateWindowStyle(
            alwaysOnTop: _settings.desktopNoteAlwaysOnTop,
            locked: _settings.desktopNoteLocked,
            opacityPercent: _windowState.opacityPercent,
          );
        }
        await noteService.pushSnapshot(snapshot);
      }
    } else if (_isNoteVisible) {
      _isNoteVisible = false;
      _resetScheduleScope();
      await noteService.hide();
    }
  }

  void _handleBoundsChanged(int x, int y, int width, int height) {
    if (_disposed) {
      return;
    }
    DesktopNoteViewMode nextMode = _windowState.viewMode;
    bool modeChanged = false;
    if (nextMode == DesktopNoteViewMode.split &&
        width < DesktopNoteWindowState.splitCollapseThresholdWidth) {
      nextMode = DesktopNoteViewMode.list;
      modeChanged = true;
    }
    final int nextSingleWidth = nextMode == DesktopNoteViewMode.split
        ? _windowState.singleWidth
        : width;
    final int nextSplitWidth = nextMode == DesktopNoteViewMode.split
        ? width
        : _windowState.splitWidth;

    _windowState = _windowState.copyWith(
      x: x,
      y: y,
      width: width,
      height: height,
      hasPosition: true,
      viewMode: nextMode,
      singleWidth: nextSingleWidth,
      splitWidth: nextSplitWidth,
    );
    unawaited(boundsStore.save(_windowState));
    if (modeChanged && _isNoteVisible) {
      unawaited(noteService.pushSnapshot(buildSnapshot()));
    }
  }

  void _resetScheduleScope() {
    _scheduleScopeId = const Uuid().v7();
    _pendingSchedule = null;
    _scheduleFeedback = null;
  }

  Future<void> _beginSchedule(
    Map<Object?, Object?> payload,
    Future<TaskItem> Function(ScheduleOverlapApproval?) write,
  ) async {
    final String? requestId = payload['requestId'] as String?;
    if (!_isNoteVisible ||
        payload['scheduleScopeId'] != _scheduleScopeId ||
        requestId == null ||
        requestId.isEmpty ||
        (_pendingSchedule != null && _scheduleFeedback?.overlap == null) ||
        _scheduleFeedback?.requestId == requestId) {
      return;
    }
    final _PendingNoteSchedule pending = _PendingNoteSchedule(requestId, write);
    _pendingSchedule = pending;
    _scheduleFeedback = null;
    await _writeSchedule(pending, null);
  }

  Future<void> _writeSchedule(
    _PendingNoteSchedule pending,
    ScheduleOverlapApproval? approval,
  ) async {
    DesktopNoteScheduleFeedback feedback;
    try {
      await pending.write(approval);
      feedback = DesktopNoteScheduleFeedback(
        requestId: pending.requestId,
        saved: true,
      );
    } on ScheduleOverlapException catch (overlap) {
      pending.approval = overlap.approval;
      feedback = DesktopNoteScheduleFeedback(
        requestId: pending.requestId,
        overlap: DesktopNoteScheduleOverlap(
          confirmationId: const Uuid().v7(),
          periodKey: overlap.periodKey,
          startMinute: overlap.startMinute,
          endMinute: overlap.endMinute,
          conflicts: List<DesktopNoteTaskEntry>.unmodifiable(
            <DesktopNoteTaskEntry>[
              for (final TaskItem task in overlap.conflicts)
                DesktopNoteTaskEntry(
                  id: task.id,
                  title: task.title,
                  status: task.status,
                  deferCount: task.deferCount,
                  startMinute: task.startMinute,
                  endMinute: task.endMinute,
                ),
            ],
          ),
        ),
      );
    } on Object catch (error) {
      feedback = DesktopNoteScheduleFeedback(
        requestId: pending.requestId,
        errorMessage: error is DomainException ? error.message : '保存排期失败，请重试。',
      );
    }
    if (_disposed || !identical(_pendingSchedule, pending)) return;
    if (feedback.overlap == null) _pendingSchedule = null;
    _scheduleFeedback = feedback;
    await noteService.pushSnapshot(buildSnapshot());
  }

  Future<void> _answerSchedule(Map<Object?, Object?> payload) async {
    final _PendingNoteSchedule? pending = _pendingSchedule;
    final DesktopNoteScheduleOverlap? overlap = _scheduleFeedback?.overlap;
    if (!_isNoteVisible ||
        pending == null ||
        overlap == null ||
        payload['scheduleScopeId'] != _scheduleScopeId ||
        payload['requestId'] != pending.requestId ||
        payload['confirmationId'] != overlap.confirmationId) {
      return;
    }
    _scheduleFeedback = null;
    if (payload['confirmed'] == true) {
      await _writeSchedule(pending, pending.approval!);
    } else {
      _pendingSchedule = null;
      _scheduleFeedback = DesktopNoteScheduleFeedback(
        requestId: pending.requestId,
      );
      await noteService.pushSnapshot(buildSnapshot());
    }
  }

  Future<void> handleClientAction(Map<Object?, Object?> payload) async {
    if (_disposed) {
      return;
    }
    final String action = (payload['action'] as String?) ?? '';
    try {
      switch (action) {
        case 'shiftDate':
          final int deltaDays = (payload['deltaDays'] as num?)?.toInt() ?? 0;
          if (deltaDays == 0) return;
          _selectedDateKey = PeriodKeyUtils.shiftDayKey(
            _activeSelectedDateKey(),
            deltaDays,
          );
          if (_isNoteVisible) {
            await noteService.pushSnapshot(buildSnapshot());
          }
        case 'goToday':
          final String todayKey = PeriodKeyUtils.formatDayKey(_localClock());
          _currentTodayKey = todayKey;
          _selectedDateKey = todayKey;
          if (_isNoteVisible) {
            await noteService.pushSnapshot(buildSnapshot());
          }
        case 'setViewMode':
          final DesktopNoteViewMode targetMode =
              DesktopNoteViewMode.fromWireValue(payload['mode'] as String?);
          if (targetMode == _windowState.viewMode) return;
          if (targetMode == DesktopNoteViewMode.split &&
              _settings.desktopNoteLocked &&
              _windowState.width < DesktopNoteWindowState.minSplitWidth) {
            return;
          }
          final bool wasSplit =
              _windowState.viewMode == DesktopNoteViewMode.split;
          final bool willBeSplit = targetMode == DesktopNoteViewMode.split;
          int? resizeTargetWidth;
          if (!wasSplit && willBeSplit && !_settings.desktopNoteLocked) {
            if (_windowState.width < DesktopNoteWindowState.minSplitWidth) {
              resizeTargetWidth = _windowState.splitWidth;
            }
          } else if (wasSplit && !willBeSplit && !_settings.desktopNoteLocked) {
            resizeTargetWidth = _windowState.singleWidth;
          }
          _windowState = _windowState.copyWith(
            viewMode: targetMode,
            width: resizeTargetWidth ?? _windowState.width,
          );
          await boundsStore.save(_windowState);
          if (_isNoteVisible) {
            if (resizeTargetWidth != null) {
              await noteService.resizeWidth(resizeTargetWidth);
            }
            await noteService.pushSnapshot(buildSnapshot());
          }
        case 'quickAdd':
          final String title = ((payload['title'] as String?) ?? '').trim();
          if (title.isEmpty) return;
          await taskRepository.createTask(
            CreateTaskInput(
              title: title,
              granularity: Granularity.day,
              periodKey: _activeSelectedDateKey(),
            ),
          );
        case 'createScheduledTask':
          final String title = ((payload['title'] as String?) ?? '').trim();
          final int? startMinute = (payload['startMinute'] as num?)?.toInt();
          final int? endMinute = (payload['endMinute'] as num?)?.toInt();
          if (title.isEmpty || startMinute == null || endMinute == null) {
            return;
          }
          final String periodKey =
              payload['periodKey'] as String? ?? _activeSelectedDateKey();
          await _beginSchedule(
            payload,
            (ScheduleOverlapApproval? approval) => taskRepository.createTask(
              CreateTaskInput(
                title: title,
                granularity: Granularity.day,
                periodKey: periodKey,
                startMinute: startMinute,
                endMinute: endMinute,
              ),
              checkScheduleOverlap: true,
              overlapApproval: approval,
            ),
          );
        case 'scheduleTask':
          final String taskId = (payload['taskId'] as String?) ?? '';
          final int? startMinute = (payload['startMinute'] as num?)?.toInt();
          final int? endMinute = (payload['endMinute'] as num?)?.toInt();
          if (taskId.isEmpty || startMinute == null || endMinute == null) {
            return;
          }
          TaskItem? expected;
          await _beginSchedule(payload, (
            ScheduleOverlapApproval? approval,
          ) async {
            expected ??= await taskRepository.getById(taskId);
            if (expected == null) throw TaskNotFoundException(taskId);
            return taskRepository.updateTask(
              UpdateTaskInput(
                taskId: taskId,
                startMinute: startMinute,
                endMinute: endMinute,
                expectedSchedule: expected,
              ),
              checkScheduleOverlap: true,
              overlapApproval: approval,
            );
          });
        case 'answerSchedule':
          await _answerSchedule(payload);
        case 'unscheduleTask':
          final String taskId = (payload['taskId'] as String?) ?? '';
          if (taskId.isEmpty) return;
          await taskRepository.updateTask(
            UpdateTaskInput(taskId: taskId, clearSchedule: true),
          );
        case 'toggleDone':
          final String taskId = (payload['taskId'] as String?) ?? '';
          final bool currentlyDone =
              (payload['currentlyDone'] as bool?) ?? false;
          if (taskId.isEmpty) return;
          await taskRepository.setTaskStatus(
            taskId: taskId,
            status: currentlyDone ? TaskStatus.todo : TaskStatus.done,
          );
        case 'deferTomorrow':
          final String taskId = (payload['taskId'] as String?) ?? '';
          if (taskId.isEmpty) return;
          String? nextDay;
          await _beginSchedule(payload, (
            ScheduleOverlapApproval? approval,
          ) async {
            if (nextDay == null) {
              final TaskItem? task = await taskRepository.getById(taskId);
              if (task == null) throw TaskNotFoundException(taskId);
              nextDay = PeriodKeyUtils.shiftDayKey(task.periodKey, 1);
            }
            return taskRepository.deferTask(
              taskId: taskId,
              targetPeriodKey: nextDay!,
              checkScheduleOverlap: true,
              overlapApproval: approval,
            );
          });
        case 'cancelTask':
          final String taskId = (payload['taskId'] as String?) ?? '';
          if (taskId.isEmpty) return;
          await taskRepository.setTaskStatus(
            taskId: taskId,
            status: TaskStatus.cancelled,
          );
        case 'deleteTask':
          final String taskId = (payload['taskId'] as String?) ?? '';
          if (taskId.isEmpty) return;
          await taskRepository.softDeleteTask(taskId);
        case 'toggleAlwaysOnTop':
          await settingsRepository.setDesktopNoteAlwaysOnTop(
            !_settings.desktopNoteAlwaysOnTop,
          );
        case 'toggleLocked':
          await settingsRepository.setDesktopNoteLocked(
            !_settings.desktopNoteLocked,
          );
        case 'cycleOpacity':
          _windowState = _windowState.copyWith(
            opacityPercent: _windowState.nextOpacityPercent(),
          );
          await boundsStore.save(_windowState);
          if (_isNoteVisible) {
            await noteService.updateWindowStyle(
              alwaysOnTop: _settings.desktopNoteAlwaysOnTop,
              locked: _settings.desktopNoteLocked,
              opacityPercent: _windowState.opacityPercent,
            );
            await noteService.pushSnapshot(buildSnapshot());
          }
        case 'openMainPanel':
          final bool jumpToDay = (payload['jumpToDay'] as bool?) ?? false;
          final bool openToday = (payload['openToday'] as bool?) ?? false;
          if (jumpToDay) {
            final DateTime? targetDate = openToday
                ? null
                : PeriodKeyUtils.tryParseDayKey(_activeSelectedDateKey());
            onOpenDayViewInMainPanel?.call(targetDate);
          }
          await lifecycleService.showAndFocusWindow();
        case 'closeNote':
          _isNoteVisible = false;
          _resetScheduleScope();
          await noteService.hide();
          await settingsRepository.setDesktopNoteEnabled(false);
      }
    } catch (_) {
      // Keep coordinator resilient against stale task IDs or rapid concurrent actions.
    }
  }

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _resetScheduleScope();
    _midnightTimer?.cancel();
    _midnightTimer = null;
    noteService.setCallbacks();
    await _settingsSub?.cancel();
    _settingsSub = null;
    await _tasksSub?.cancel();
    _tasksSub = null;
  }
}

class _PendingNoteSchedule {
  _PendingNoteSchedule(this.requestId, this.write);

  final String requestId;
  final Future<TaskItem> Function(ScheduleOverlapApproval?) write;
  ScheduleOverlapApproval? approval;
}
