import 'dart:async';

import '../../domain/models/app_settings.dart';
import '../../domain/models/granularity.dart';
import '../../domain/repositories/settings_repository.dart';

/// Presents account calendar preferences alongside settings for this device.
class AccountSettingsRepository implements SettingsRepository {
  const AccountSettingsRepository(this._device, this._account);

  final SettingsRepository _device;
  final SettingsRepository _account;

  @override
  Stream<AppSettings> watchSettings() {
    final List<StreamSubscription<AppSettings>> subscriptions =
        <StreamSubscription<AppSettings>>[];
    AppSettings? device;
    AppSettings? account;
    int completed = 0;
    late final StreamController<AppSettings> controller;

    void emit() {
      final AppSettings? local = device;
      final AppSettings? synced = account;
      if (!controller.isClosed &&
          !controller.isPaused &&
          local != null &&
          synced != null) {
        controller.add(_combine(local, synced));
      }
    }

    void sourceDone() {
      if (++completed == 2) {
        unawaited(controller.close());
      }
    }

    controller = StreamController<AppSettings>(
      onListen: () {
        subscriptions.add(
          _device.watchSettings().listen(
            (AppSettings value) {
              device = value;
              emit();
            },
            onError: controller.addError,
            onDone: sourceDone,
          ),
        );
        subscriptions.add(
          _account.watchSettings().listen(
            (AppSettings value) {
              account = value;
              emit();
            },
            onError: controller.addError,
            onDone: sourceDone,
          ),
        );
      },
      // Keep both source snapshots current while the consumer is paused.
      onResume: emit,
      onCancel: () => Future.wait<void>(
        subscriptions.map((StreamSubscription<AppSettings> s) => s.cancel()),
      ),
    );
    return controller.stream.distinct();
  }

  @override
  Future<AppSettings> getSettings() async {
    final List<AppSettings> snapshots = await Future.wait(<Future<AppSettings>>[
      _device.getSettings(),
      _account.getSettings(),
    ]);
    return _combine(snapshots[0], snapshots[1]);
  }

  @override
  Future<AppSettings> setViewEnabled(Granularity granularity, bool enabled) =>
      _withAccount(_account.setViewEnabled(granularity, enabled));

  @override
  Future<AppSettings> setDayTimelineEnabled(bool enabled) =>
      _withAccount(_account.setDayTimelineEnabled(enabled));

  @override
  Future<AppSettings> setMobileOverdueExpanded(bool expanded) =>
      _withAccount(_account.setMobileOverdueExpanded(expanded));

  @override
  Future<AppSettings> setTimelineDragLockThresholdPercent(int percent) =>
      _withAccount(_account.setTimelineDragLockThresholdPercent(percent));

  @override
  Future<AppSettings> setTimelineZoomPanEnabled(bool enabled) =>
      _withDevice(_device.setTimelineZoomPanEnabled(enabled));

  @override
  Future<AppSettings> setLaunchAtStartupEnabled(bool enabled) =>
      _withDevice(_device.setLaunchAtStartupEnabled(enabled));

  @override
  Future<AppSettings> setWindowCloseBehavior(WindowCloseBehavior behavior) =>
      _withDevice(_device.setWindowCloseBehavior(behavior));

  @override
  Future<AppSettings> setDesktopNoteEnabled(bool enabled) =>
      _withDevice(_device.setDesktopNoteEnabled(enabled));

  @override
  Future<AppSettings> setDesktopNoteAlwaysOnTop(bool alwaysOnTop) =>
      _withDevice(_device.setDesktopNoteAlwaysOnTop(alwaysOnTop));

  @override
  Future<AppSettings> setDesktopNoteLocked(bool locked) =>
      _withDevice(_device.setDesktopNoteLocked(locked));

  Future<AppSettings> _withAccount(Future<AppSettings> change) async {
    final AppSettings account = await change;
    return _combine(await _device.getSettings(), account);
  }

  Future<AppSettings> _withDevice(Future<AppSettings> change) async {
    final AppSettings device = await change;
    return _combine(device, await _account.getSettings());
  }

  AppSettings _combine(AppSettings device, AppSettings account) =>
      device.copyWith(
        dayViewEnabled: account.dayViewEnabled,
        weekViewEnabled: account.weekViewEnabled,
        monthViewEnabled: account.monthViewEnabled,
        yearViewEnabled: account.yearViewEnabled,
        dayTimelineEnabled: account.dayTimelineEnabled,
        mobileOverdueExpanded: account.mobileOverdueExpanded,
        timelineDragLockThresholdPercent:
            account.timelineDragLockThresholdPercent,
      );
}
