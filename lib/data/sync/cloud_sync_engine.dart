import 'dart:async';

import '../../domain/repositories/sync_backend.dart';
import '../../domain/services/sync_engine.dart';
import 'sync_pull_runner.dart';
import 'sync_record.dart';

/// Coordinates one active account. Push receipts only acknowledge their batch.
/// Pull commits are the sole source of cursor advancement.
class CloudSyncEngine implements SyncEngine {
  CloudSyncEngine({
    required this._local,
    required this._remote,
    required this._deviceId,
    this._pollInterval = const Duration(seconds: 60),
    this._debounce = const Duration(seconds: 2),
    this.onTaskColorSupport,
    this.planningSync,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final LocalSyncBackend _local;
  final SyncRemote _remote;
  late final SyncPullRunner _pullRunner = SyncPullRunner(
    local: _local,
    remote: _remote,
    isCancelled: () => _closed,
    onTaskColorSupport: (bool supported) {
      _taskColorsSupported = supported;
      onTaskColorSupport?.call(supported);
    },
  );
  final void Function(bool)? onTaskColorSupport;
  final Future<void> Function()? planningSync;
  final String _deviceId;
  final Duration _pollInterval;
  final Duration _debounce;
  final DateTime Function() _clock;
  final StreamController<SyncStatus> _status = StreamController.broadcast();
  SyncStatus _current = const SyncStatus(phase: SyncPhase.pending);
  DateTime? _lastSync;
  StreamSubscription<void>? _writes;
  StreamSubscription<int>? _events;
  Timer? _pollTimer;
  Timer? _debounceTimer;
  Timer? _eventReconnect;
  Future<void>? _running;
  bool _started = false;
  bool _closed = false;
  bool _rerun = false;
  bool _taskColorsSupported = false;
  int _reconnectSeconds = 2;

  @override
  SyncStatus get currentStatus => _current;

  @override
  Stream<SyncStatus> get status => _status.stream;

  @override
  void start() {
    if (_started || _closed) return;
    _started = true;
    _writes = _local.watchChanges().listen((_) => _schedule(_debounce));
    _pollTimer = Timer.periodic(_pollInterval, (_) => _schedule(Duration.zero));
    _openEvents();
    _schedule(Duration.zero);
  }

  void _schedule(Duration delay) {
    if (_closed) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, () => unawaited(synchronize()));
  }

  void _openEvents() {
    if (_closed) return;
    _events = _remote.subscribe().listen(
      (_) {
        _reconnectSeconds = 2;
        _schedule(Duration.zero);
      },
      onError: (Object _) {},
      onDone: () {
        if (_closed) return;
        _eventReconnect?.cancel();
        _eventReconnect = Timer(
          Duration(seconds: _reconnectSeconds),
          _openEvents,
        );
        if (_reconnectSeconds < 60) {
          _reconnectSeconds = (_reconnectSeconds * 2).clamp(2, 60);
        }
      },
    );
  }

  @override
  Future<void> synchronize() {
    if (_closed) return Future<void>.value();
    final Future<void>? active = _running;
    if (active != null) {
      _rerun = true;
      return active;
    }
    return _running = _synchronize().whenComplete(() {
      _running = null;
      if (_rerun) {
        _rerun = false;
        _schedule(Duration.zero);
      }
    });
  }

  Future<void> _synchronize() async {
    int pending = _current.pending;
    bool rejected = false;
    try {
      pending = await _local.pendingCount();
      if (_closed) return;
      _report(SyncPhase.syncing, pending);
      if (planningSync case final sync?) {
        await sync();
        if (_closed) return;
        onTaskColorSupport?.call(true);
      } else {
        rejected = await _syncLegacy();
      }
      if (_closed) return;
      pending = await _local.pendingCount();
      _lastSync = _clock();
      _report(
        rejected
            ? SyncPhase.needsAttention
            : (pending == 0 ? SyncPhase.synced : SyncPhase.pending),
        pending,
        error: rejected ? '部分修改需要处理' : null,
      );
      if (pending > 0) _schedule(_debounce);
    } on SyncRemoteException catch (error) {
      final bool upgradeRequired = error.code == taskColorsUpgradeRequiredCode;
      _report(
        upgradeRequired ||
                error.code == 'sync_protocol_mismatch' ||
                error.code == 'planning_unavailable' ||
                error.code == 'sync_reset_required' ||
                error.code == 'account_mismatch' ||
                error.status == 401
            ? SyncPhase.needsAttention
            : SyncPhase.offline,
        pending,
        error: error.code,
        taskColorsUpgradeRequired: upgradeRequired,
      );
    } on Object catch (error) {
      _report(SyncPhase.needsAttention, pending, error: error.toString());
    }
  }

  Future<bool> _syncLegacy() async {
    bool rejected = false;
    String? epoch = await _pullRunner.pull();
    for (int round = 0; round < 16 && !_closed && epoch != null; round++) {
      final SyncJson? request = await _local.preparePush(
        epoch,
        _deviceId,
        taskColorsSupported: _taskColorsSupported,
      );
      if (_closed || request == null) break;
      try {
        final SyncJson response = await _remote.push(request);
        if (_closed) return false;
        await _local.acknowledge(request, response);
      } on SyncRemoteException catch (error) {
        if (_closed) return false;
        if (error.code == 'sync_reset_required') {
          epoch = await _pullRunner.recoverBaseline();
          continue;
        }
        if (!_isRejectedBatch(error)) rethrow;
        if (error.code == 'invalid_sync' && pushRequiresTaskColors(request)) {
          // A proxy or restore can replace the peer after a successful Pull.
          // Recheck before the normal rejection path can remove the draft.
          await _pullRunner.pull();
          if (_closed) return false;
          if (!_taskColorsSupported) {
            throw const SyncRemoteException(taskColorsUpgradeRequiredCode);
          }
        }
        await _local.rejectPush(request, error.toString());
        rejected = true;
      }
      epoch = await _pullRunner.pull();
    }
    return rejected;
  }

  bool _isRejectedBatch(SyncRemoteException error) =>
      error.code == 'invalid_sync' ||
      error.code == 'batch_id_reused' ||
      error.status == 413;

  void _report(
    SyncPhase phase,
    int pending, {
    String? error,
    bool taskColorsUpgradeRequired = false,
  }) {
    if (_closed) return;
    _current = SyncStatus(
      phase: phase,
      pending: pending,
      error: error,
      lastSyncedAt: _lastSync,
      taskColorsUpgradeRequired: taskColorsUpgradeRequired,
    );
    _status.add(_current);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _pollTimer?.cancel();
    _debounceTimer?.cancel();
    _eventReconnect?.cancel();
    final Future<void>? eventShutdown = _events?.cancel();
    _remote.dispose();
    try {
      await eventShutdown;
    } on SyncRemoteException {
      // Closing the socket is expected to interrupt the event stream.
    }
    await _writes?.cancel();
    await _running;
    await _status.close();
  }
}
