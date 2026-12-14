import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/account_settings_repository.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/sync/local_sync_backend.dart';
import 'package:plantree/domain/models/app_settings.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/granularity.dart';

void main() {
  late LocalSettingsRepository device;
  late LocalSettingsRepository account;
  late DriftSyncBackend sync;
  late AccountSettingsRepository combined;

  setUp(() async {
    final bool previousWarning =
        driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(() {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = previousWarning;
    });
    final AppDatabase deviceDatabase = AppDatabase(NativeDatabase.memory());
    final AppDatabase accountDatabase = AppDatabase(NativeDatabase.memory());
    addTearDown(deviceDatabase.close);
    addTearDown(accountDatabase.close);
    device = LocalSettingsRepository(deviceDatabase);
    account = LocalSettingsRepository(accountDatabase);
    combined = AccountSettingsRepository(device, account);
    sync = DriftSyncBackend(accountDatabase);
    await sync.initializeAccount('test-account');
  });

  test(
    'mobile overdue expansion is durable, workspace-local and never synced',
    () async {
      expect((await combined.getSettings()).mobileOverdueExpanded, isFalse);
      await combined.setMobileOverdueExpanded(true);
      final reopened = AccountSettingsRepository(device, account);
      expect(
        (await reopened.watchSettings().first).mobileOverdueExpanded,
        isTrue,
      );
      expect((await device.getSettings()).mobileOverdueExpanded, isFalse);
      await reopened.setMobileOverdueExpanded(false);
      expect((await account.getSettings()).mobileOverdueExpanded, isFalse);
      expect(await sync.pendingCount(), 0);
    },
  );

  test(
    'routes all setters to their scope and returns merged snapshots',
    () async {
      await device.setViewEnabled(Granularity.day, false);
      await account.setDesktopNoteEnabled(false);

      await combined.setDesktopNoteEnabled(true);
      await combined.setDesktopNoteAlwaysOnTop(true);
      await combined.setDesktopNoteLocked(true);
      await combined.setLaunchAtStartupEnabled(true);
      await combined.setTimelineZoomPanEnabled(false);
      final AppSettings localUpdate = await combined.setWindowCloseBehavior(
        WindowCloseBehavior.exit,
      );
      expect(localUpdate.dayViewEnabled, isTrue);
      expect(localUpdate.desktopNoteEnabled, isTrue);
      expect(localUpdate.windowCloseBehavior, WindowCloseBehavior.exit);
      expect(await sync.pendingCount(), 0);

      await combined.setViewEnabled(Granularity.week, false);
      await combined.setViewEnabled(Granularity.month, false);
      await combined.setViewEnabled(Granularity.year, false);
      await expectLater(
        combined.setViewEnabled(Granularity.day, false),
        throwsA(isA<LastVisibleViewException>()),
      );
      await combined.setDayTimelineEnabled(false);
      final AppSettings syncedUpdate = await combined
          .setTimelineDragLockThresholdPercent(75);
      expect(syncedUpdate.enabledViewCount, 1);
      expect(syncedUpdate.dayTimelineEnabled, isFalse);
      expect(syncedUpdate.timelineDragLockThresholdPercent, 75);
      expect(syncedUpdate.desktopNoteAlwaysOnTop, isTrue);
      expect(syncedUpdate.desktopNoteLocked, isTrue);
      expect(syncedUpdate.launchAtStartupEnabled, isTrue);
      expect(syncedUpdate.timelineZoomPanEnabled, isFalse);
      expect(await combined.getSettings(), syncedUpdate);
      expect(await sync.pendingCount(), 5);

      final AppSettings offline = await device.getSettings();
      expect(offline.dayViewEnabled, isFalse);
      expect(offline.weekViewEnabled, isTrue);
      expect(offline.dayTimelineEnabled, isTrue);
      expect(
        offline.timelineDragLockThresholdPercent,
        AppSettings.defaultTimelineDragLockThresholdPercent,
      );
      final AppSettings synced = await account.getSettings();
      expect(synced.desktopNoteEnabled, isFalse);
      expect(synced.desktopNoteAlwaysOnTop, isFalse);
      expect(synced.desktopNoteLocked, isFalse);
      expect(synced.launchAtStartupEnabled, isFalse);
      expect(synced.windowCloseBehavior, WindowCloseBehavior.ask);
      expect(synced.timelineZoomPanEnabled, isTrue);
    },
  );

  test('watcher observes both scopes and can cancel a paused stream', () async {
    final StreamIterator<AppSettings> updates = StreamIterator<AppSettings>(
      combined.watchSettings(),
    );
    addTearDown(updates.cancel);

    expect(await updates.moveNext(), isTrue);
    expect(updates.current, AppSettings.defaults);
    await device.setDesktopNoteEnabled(true);
    expect(await updates.moveNext(), isTrue);
    expect(updates.current.desktopNoteEnabled, isTrue);
    expect(updates.current.dayTimelineEnabled, isTrue);

    await account.setDayTimelineEnabled(false);
    expect(await updates.moveNext(), isTrue);
    expect(updates.current.desktopNoteEnabled, isTrue);
    expect(updates.current.dayTimelineEnabled, isFalse);
    await updates.cancel();
  });
}
