import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/models/app_settings.dart';
import '../../domain/models/desktop_note_snapshot.dart';
import '../../domain/models/granularity.dart';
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
  final VoidCallback? onOpenDayViewInMainPanel;

  StreamSubscription<AppSettings>? _settingsSub;
  StreamSubscription<List<TaskItem>>? _tasksSub;
  Timer? _midnightTimer;

  AppSettings _settings = AppSettings.defaults;
  List<TaskItem> _liveTasks = const <TaskItem>[];
  DesktopNoteWindowState _windowState = const DesktopNoteWindowState();
  String _currentTodayKey = '';
  bool _isNoteVisible = false;
  bool _started = false;
  bool _disposed = false;

  Future<void> start() async {
    if (_started || _disposed || !noteService.isSupported) {
      return;
    }
    _started = true;
    _windowState = await boundsStore.load();
    _currentTodayKey = PeriodKeyUtils.formatDayKey(_localClock());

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

    await _syncWindowWithState(forceStyleSync: true);

    _settingsSub = settingsRepository.watchSettings().listen(
      (AppSettings next) {
        if (_disposed) return;
        final bool styleOrVisibilityChanged =
            next.desktopNoteEnabled != _settings.desktopNoteEnabled ||
                next.desktopNoteAlwaysOnTop !=
                    _settings.desktopNoteAlwaysOnTop ||
                next.desktopNoteLocked != _settings.desktopNoteLocked;
        _settings = next;
        if (styleOrVisibilityChanged) {
          unawaited(_syncWindowWithState(forceStyleSync: true));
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

  /// Checks whether local calendar date has rolled over; pushes a fresh
  /// snapshot when a new day begins.
  Future<void> checkDateRollover() async {
    if (_disposed) {
      return;
    }
    final String latestKey = PeriodKeyUtils.formatDayKey(_localClock());
    if (latestKey == _currentTodayKey) {
      return;
    }
    _currentTodayKey = latestKey;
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

  DesktopNoteSnapshot buildSnapshot() {
    final DateTime localNow = _localClock();
    final DateTime today = PeriodKeyUtils.dateOnly(localNow);
    final String todayKey = PeriodKeyUtils.formatDayKey(today);
    _currentTodayKey = todayKey;

    final Map<String, String> titlesById = <String, String>{
      for (final TaskItem t in _liveTasks) t.id: t.title,
    };

    final List<TaskItem> todayTasks = <TaskItem>[];
    int overdueCount = 0;

    for (final TaskItem task in _liveTasks) {
      if (task.granularity != Granularity.day) {
        continue;
      }
      if (task.periodKey == todayKey) {
        if (!task.isCancelled) {
          todayTasks.add(task);
        }
      } else if (task.isTodo && task.periodKey.compareTo(todayKey) < 0) {
        overdueCount++;
      }
    }

    todayTasks.sort(_compareTodayTasks);

    final List<DesktopNoteTaskEntry> entries = <DesktopNoteTaskEntry>[
      for (final TaskItem task in todayTasks)
        DesktopNoteTaskEntry(
          id: task.id,
          title: task.title,
          status: task.status,
          deferCount: task.deferCount,
          startMinute: task.startMinute,
          endMinute: task.endMinute,
          parentTitle:
              task.parentId == null ? null : titlesById[task.parentId!],
        ),
    ];

    return DesktopNoteSnapshot(
      todayKey: todayKey,
      dateLabel: '${today.month}月${today.day}日',
      weekdayLabel: _weekdayLabel(today.weekday),
      tasks: List<DesktopNoteTaskEntry>.unmodifiable(entries),
      overdueCount: overdueCount,
      alwaysOnTop: _settings.desktopNoteAlwaysOnTop,
      locked: _settings.desktopNoteLocked,
      opacityPercent: _windowState.opacityPercent,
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

  Future<void> _syncWindowWithState({required bool forceStyleSync}) async {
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
      await noteService.hide();
    }
  }

  void _handleBoundsChanged(int x, int y, int width, int height) {
    if (_disposed) {
      return;
    }
    _windowState = _windowState.copyWith(
      x: x,
      y: y,
      width: width,
      height: height,
      hasPosition: true,
    );
    unawaited(boundsStore.save(_windowState));
  }

  Future<void> handleClientAction(Map<Object?, Object?> payload) async {
    if (_disposed) {
      return;
    }
    final String action = (payload['action'] as String?) ?? '';
    try {
      switch (action) {
        case 'quickAdd':
          final String title = ((payload['title'] as String?) ?? '').trim();
          if (title.isEmpty) return;
          final String todayKey = PeriodKeyUtils.formatDayKey(_localClock());
          await taskRepository.createTask(
            CreateTaskInput(
              title: title,
              granularity: Granularity.day,
              periodKey: todayKey,
            ),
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
          final String tomorrow = PeriodKeyUtils.shiftDayKey(
            PeriodKeyUtils.formatDayKey(_localClock()),
            1,
          );
          await taskRepository.deferTask(
            taskId: taskId,
            targetPeriodKey: tomorrow,
          );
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
          await noteService.updateWindowStyle(
            alwaysOnTop: _settings.desktopNoteAlwaysOnTop,
            locked: _settings.desktopNoteLocked,
            opacityPercent: _windowState.opacityPercent,
          );
          await noteService.pushSnapshot(buildSnapshot());
        case 'openMainPanel':
          final bool jumpToDay = (payload['jumpToDay'] as bool?) ?? false;
          if (jumpToDay) {
            onOpenDayViewInMainPanel?.call();
          }
          await lifecycleService.showAndFocusWindow();
        case 'closeNote':
          _isNoteVisible = false;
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
    _midnightTimer?.cancel();
    _midnightTimer = null;
    noteService.setCallbacks();
    await _settingsSub?.cancel();
    _settingsSub = null;
    await _tasksSub?.cancel();
    _tasksSub = null;
  }
}
