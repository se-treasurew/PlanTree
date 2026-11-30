import 'dart:async';

import '../../domain/models/task_item.dart';
import '../../domain/repositories/task_repository.dart';
import '../../domain/services/reminder_evaluation_service.dart';
import 'notification_service.dart';

/// Serial 30-second background reminder polling coordinator.
///
/// Guarantees (AGENTS.md §6):
/// - Serial execution (`_isScanning` + `_rescanRequested` prevents overlapping
///   scans from sending duplicate notifications).
/// - Active scan on app startup, every 30 seconds, on Windows `WM_POWERBROADCAST`
///   system resume, and if wall-clock jumps forward unexpectedly (> 60s).
/// - Writes `notified_at` ONLY after [NotificationService.showReminder] returns
///   `true`, via [TaskRepository.markNotifiedIfScheduleMatches] (preserving
///   business `updated_at` and double-checking the schedule against concurrent
///   edits). Failed sends remain eligible for subsequent retries.
class ReminderPollingRunner {
  ReminderPollingRunner({
    required this.taskRepository,
    required this.notificationService,
    this.evaluationService = const ReminderEvaluationService(),
    DateTime Function()? localClock,
    DateTime Function()? utcClock,
    this.pollInterval = const Duration(seconds: 30),
  })  : _localClock = localClock ?? _defaultLocalNow,
        _utcClock = utcClock ?? _defaultUtcNow;

  static DateTime _defaultLocalNow() => DateTime.now();
  static DateTime _defaultUtcNow() => DateTime.now().toUtc();

  final TaskRepository taskRepository;
  final NotificationService notificationService;
  final ReminderEvaluationService evaluationService;
  final DateTime Function() _localClock;
  final DateTime Function() _utcClock;
  final Duration pollInterval;

  Timer? _timer;
  bool _started = false;
  bool _disposed = false;
  bool _isScanning = false;
  bool _rescanRequested = false;
  DateTime? _lastTickLocal;
  Completer<void>? _activeScanCompleter;

  bool get isRunning => _started && !_disposed;

  /// Starts periodic 30-second scanning and immediately performs the startup
  /// catch-up scan.
  Future<void> start() async {
    if (_disposed || _started) {
      return;
    }
    _started = true;
    _lastTickLocal = _localClock();
    _timer = Timer.periodic(pollInterval, (_) {
      final DateTime now = _localClock();
      _lastTickLocal = now;
      unawaited(scanNow());
    });
    await scanNow();
  }

  /// Invoked when Windows resumes from sleep/hibernation (`WM_POWERBROADCAST`)
  /// or when an immediate catch-up pass is desired.
  Future<void> triggerResumeScan() {
    _lastTickLocal = _localClock();
    return scanNow();
  }

  /// Executes a serialized scan pass. Concurrent callers coalesce into at most
  /// one follow-up pass after the active scan completes.
  Future<void> scanNow() async {
    if (_disposed) {
      return;
    }
    if (_isScanning) {
      _rescanRequested = true;
      await _activeScanCompleter?.future;
      return;
    }

    _isScanning = true;
    final Completer<void> completer = Completer<void>();
    _activeScanCompleter = completer;

    try {
      do {
        _rescanRequested = false;
        if (_disposed) {
          break;
        }
        await _executeSinglePass();
      } while (_rescanRequested && !_disposed);
    } finally {
      _isScanning = false;
      _activeScanCompleter = null;
      if (!completer.isCompleted) {
        completer.complete();
      }
    }
  }

  Future<void> _executeSinglePass() async {
    final DateTime localNow = _localClock();
    _lastTickLocal = localNow;

    final List<TaskItem> candidates;
    try {
      candidates = await taskRepository.getPendingReminderCandidates(localNow);
    } catch (_) {
      return;
    }
    if (_disposed || candidates.isEmpty) {
      return;
    }

    final List<DueReminderItem> dueItems =
        evaluationService.evaluateDueReminders(
      candidates: candidates,
      localNow: localNow,
    );

    for (final DueReminderItem item in dueItems) {
      if (_disposed) {
        return;
      }

      bool delivered = false;
      try {
        delivered = await notificationService.showReminder(item);
      } catch (_) {
        delivered = false;
      }
      if (!delivered || _disposed) {
        continue;
      }

      try {
        await taskRepository.markNotifiedIfScheduleMatches(
          taskId: item.task.id,
          expectedPeriodKey: item.task.periodKey,
          expectedStartMinute: item.task.startMinute!,
          expectedRemindOffsetMinutes: item.task.remindOffsetMinutes!,
          notifiedAtUtc: _utcClock(),
        );
      } catch (_) {
        // DB closed during shutdown or transient error; safe to stop/retry.
      }
    }
  }

  /// Last observed local wall-clock timestamp (useful for diagnostics).
  DateTime? get lastTickLocal => _lastTickLocal;

  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    _rescanRequested = false;
    _timer?.cancel();
    _timer = null;
    await _activeScanCompleter?.future;
    await notificationService.dispose();
  }
}
