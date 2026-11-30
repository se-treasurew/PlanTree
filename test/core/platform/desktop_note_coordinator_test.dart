import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/core/platform/desktop_note_bounds_store.dart';
import 'package:plantree/core/platform/desktop_note_coordinator.dart';
import 'package:plantree/core/platform/desktop_note_service.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/core/platform/windows_desktop_note_service.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/app_settings.dart';
import 'package:plantree/domain/models/desktop_note_snapshot.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/repositories/task_repository.dart';

class _FakeDesktopNoteService implements DesktopNoteService {
  Future<void> Function(Map<Object?, Object?> payload)? onAction;
  void Function(int x, int y, int width, int height)? onBoundsChanged;
  VoidCallback? onClientReady;

  int openCount = 0;
  int hideCount = 0;
  int styleUpdateCount = 0;
  bool lastAlwaysOnTop = false;
  bool lastLocked = false;
  int lastOpacity = 100;
  final List<DesktopNoteSnapshot> pushedSnapshots = <DesktopNoteSnapshot>[];

  @override
  bool get isSupported => true;

  @override
  void setCallbacks({
    Future<void> Function(Map<Object?, Object?> payload)? onAction,
    void Function(int x, int y, int width, int height)? onBoundsChanged,
    VoidCallback? onClientReady,
  }) {
    this.onAction = onAction;
    this.onBoundsChanged = onBoundsChanged;
    this.onClientReady = onClientReady;
  }

  @override
  Future<bool> openOrShow({
    required DesktopNoteWindowState windowState,
    required bool alwaysOnTop,
    required bool locked,
    required DesktopNoteSnapshot snapshot,
  }) async {
    openCount++;
    lastAlwaysOnTop = alwaysOnTop;
    lastLocked = locked;
    lastOpacity = windowState.opacityPercent;
    pushedSnapshots.add(snapshot);
    return true;
  }

  @override
  Future<void> hide() async {
    hideCount++;
  }

  @override
  Future<void> updateWindowStyle({
    required bool alwaysOnTop,
    required bool locked,
    required int opacityPercent,
  }) async {
    styleUpdateCount++;
    lastAlwaysOnTop = alwaysOnTop;
    lastLocked = locked;
    lastOpacity = opacityPercent;
  }

  @override
  Future<void> pushSnapshot(DesktopNoteSnapshot snapshot) async {
    pushedSnapshots.add(snapshot);
  }
}

class _TrackingLifecycle extends NoopDesktopLifecycleService {
  _TrackingLifecycle() : super(isDesktopSupported: true, isTrayActive: true);
  int showMainCount = 0;

  @override
  Future<void> showAndFocusWindow() async {
    showMainCount++;
  }
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('DesktopNoteSnapshot encodes and decodes cleanly via Map', () {
    const DesktopNoteSnapshot original = DesktopNoteSnapshot(
      todayKey: '2026-11-30',
      dateLabel: '11月30日',
      weekdayLabel: '周一',
      tasks: <DesktopNoteTaskEntry>[
        DesktopNoteTaskEntry(
          id: 't1',
          title: '站会同步',
          status: TaskStatus.todo,
          deferCount: 1,
          startMinute: 540,
          endMinute: 570,
          parentTitle: 'Q4 目标',
        ),
      ],
      overdueCount: 2,
      alwaysOnTop: true,
      locked: true,
      opacityPercent: 92,
    );

    final DesktopNoteSnapshot decoded =
        DesktopNoteSnapshot.fromMap(original.toMap());
    expect(decoded.todayKey, '2026-11-30');
    expect(decoded.dateLabel, '11月30日');
    expect(decoded.weekdayLabel, '周一');
    expect(decoded.overdueCount, 2);
    expect(decoded.alwaysOnTop, isTrue);
    expect(decoded.locked, isTrue);
    expect(decoded.opacityPercent, 92);
    expect(decoded.tasks.length, 1);
    expect(decoded.tasks.first.parentTitle, 'Q4 目标');
    expect(decoded.tasks.first.startMinute, 540);
    expect(decoded.tasks.first.endMinute, 570);
    expect(decoded.tasks.first.deferCount, 1);
  });

  test(
    'DesktopNoteCoordinator syncs today tasks, handles all actions, and rolls over at midnight',
    () async {
      final AppDatabase db = AppDatabase(
        DatabaseConnection(
          NativeDatabase.memory(),
          closeStreamsSynchronously: true,
        ),
      );
      addTearDown(db.close);

      final LocalTaskRepository tasks = LocalTaskRepository(db);
      final LocalSettingsRepository settings = LocalSettingsRepository(db);
      final _FakeDesktopNoteService noteService = _FakeDesktopNoteService();
      final InMemoryDesktopNoteBoundsStore boundsStore =
          InMemoryDesktopNoteBoundsStore();
      final _TrackingLifecycle lifecycle = _TrackingLifecycle();

      DateTime now = DateTime(2026, 11, 30, 10, 0);
      int openDayPanelCount = 0;

      // Seed: upper WEEK goal, scheduled today task, unscheduled today task,
      // yesterday overdue task, tomorrow task.
      final TaskItem weekGoal = await tasks.createTask(
        const CreateTaskInput(
          title: '发布 V1.0',
          granularity: Granularity.week,
          periodKey: '2026-W49',
        ),
      );
      final TaskItem unscheduled = await tasks.createTask(
        CreateTaskInput(
          title: '整理文档',
          granularity: Granularity.day,
          periodKey: '2026-11-30',
          parentId: weekGoal.id,
        ),
      );
      await tasks.createTask(
        const CreateTaskInput(
          title: '上午评审',
          granularity: Granularity.day,
          periodKey: '2026-11-30',
          startMinute: 540,
          endMinute: 600,
        ),
      );
      await tasks.createTask(
        const CreateTaskInput(
          title: '昨日未完成',
          granularity: Granularity.day,
          periodKey: '2026-11-29',
        ),
      );
      await tasks.createTask(
        const CreateTaskInput(
          title: '明日计划',
          granularity: Granularity.day,
          periodKey: '2026-12-01',
        ),
      );

      final DesktopNoteCoordinator coordinator = DesktopNoteCoordinator(
        taskRepository: tasks,
        settingsRepository: settings,
        noteService: noteService,
        boundsStore: boundsStore,
        lifecycleService: lifecycle,
        localClock: () => now,
        onOpenDayViewInMainPanel: () => openDayPanelCount++,
      );
      addTearDown(coordinator.dispose);

      await coordinator.start();
      // Default disabled -> window not opened yet.
      expect(noteService.openCount, 0);

      // Enable via Settings / toggle.
      await coordinator.toggleNoteEnabled();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.openCount, 1);

      final DesktopNoteSnapshot initial = noteService.pushedSnapshots.last;
      expect(initial.todayKey, '2026-11-30');
      expect(initial.overdueCount, 1);
      expect(initial.tasks.map((DesktopNoteTaskEntry e) => e.title), <String>[
        '上午评审',
        '整理文档',
      ]);
      expect(initial.tasks[1].parentTitle, '发布 V1.0');

      // Quick-add from desktop note.
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'quickAdd',
        'title': '便笺新建任务',
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        noteService.pushedSnapshots.last.tasks.any(
          (DesktopNoteTaskEntry e) => e.title == '便笺新建任务',
        ),
        isTrue,
      );

      // Toggle done.
      await coordinator.handleClientAction(<String, Object?>{
        'action': 'toggleDone',
        'taskId': unscheduled.id,
        'currentlyDone': false,
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.pushedSnapshots.last.doneCount, 1);

      // Pin mode, lock, opacity cycle, and bounds persistence.
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'toggleAlwaysOnTop',
      });
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'toggleLocked',
      });
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'cycleOpacity',
      });
      noteService.onBoundsChanged?.call(1200, 48, 340, 480);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final AppSettings latestSettings = await settings.getSettings();
      expect(latestSettings.desktopNoteAlwaysOnTop, isTrue);
      expect(latestSettings.desktopNoteLocked, isTrue);
      expect(noteService.lastOpacity, 92);
      final DesktopNoteWindowState savedBounds = await boundsStore.load();
      expect(savedBounds.hasPosition, isTrue);
      expect(savedBounds.x, 1200);
      expect(savedBounds.width, 340);

      // Open main panel jump-to-day.
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'openMainPanel',
        'jumpToDay': true,
      });
      expect(lifecycle.showMainCount, 1);
      expect(openDayPanelCount, 1);

      // Midnight rollover to Dec 1 -> '明日计划' becomes today's task.
      now = DateTime(2026, 12, 1, 0, 1);
      await coordinator.checkDateRollover();
      final DesktopNoteSnapshot nextDay = noteService.pushedSnapshots.last;
      expect(nextDay.todayKey, '2026-12-01');
      expect(
        nextDay.tasks.map((DesktopNoteTaskEntry e) => e.title),
        contains('明日计划'),
      );

      // Close note from note header -> persists disabled & hides note.
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'closeNote',
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect((await settings.getSettings()).desktopNoteEnabled, isFalse);
    },
  );

  test(
    'WindowsDesktopNoteService decodes UTF-8 JSON IPC actions and ignores malformed payloads',
    () async {
      final WindowsDesktopNoteService service = WindowsDesktopNoteService();
      final List<Map<Object?, Object?>> receivedActions =
          <Map<Object?, Object?>>[];
      int readyCount = 0;
      (int, int, int, int)? lastBounds;

      service.setCallbacks(
        onAction: (Map<Object?, Object?> payload) async {
          receivedActions.add(payload);
        },
        onBoundsChanged: (int x, int y, int width, int height) {
          lastBounds = (x, y, width, height);
        },
        onClientReady: () => readyCount++,
      );

      final bool handledValid = await service.handleHostMethodCall(
        MethodCall(
          'onDesktopNoteActionJson',
          jsonEncode(const <String, Object?>{
            'action': 'quickAdd',
            'title': '便笺跨进程新增',
          }),
        ),
      );
      expect(handledValid, isTrue);
      expect(receivedActions.length, 1);
      expect(receivedActions.first['action'], 'quickAdd');
      expect(receivedActions.first['title'], '便笺跨进程新增');

      // Malformed JSON must not throw or dispatch garbage.
      final bool handledBroken = await service.handleHostMethodCall(
        const MethodCall('onDesktopNoteActionJson', '{not-valid-json'),
      );
      expect(handledBroken, isTrue);
      expect(receivedActions.length, 1);

      await service.handleHostMethodCall(
        const MethodCall('onDesktopNoteBoundsChanged', <String, Object?>{
          'x': 1280,
          'y': 40,
          'width': 330,
          'height': 460,
        }),
      );
      expect(lastBounds, (1280, 40, 330, 460));

      await service.handleHostMethodCall(
        const MethodCall('onDesktopNoteReady'),
      );
      expect(readyCount, 1);
    },
  );
}
