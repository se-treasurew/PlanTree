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
import 'package:plantree/domain/models/task_color.dart';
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
  bool lastActivateOnOpen = true;
  int lastOpacity = 100;
  final List<int> resizedWidths = <int>[];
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
    bool activateOnOpen = true,
  }) async {
    openCount++;
    lastAlwaysOnTop = alwaysOnTop;
    lastLocked = locked;
    lastActivateOnOpen = activateOnOpen;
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
  Future<void> resizeWidth(int widthDp, {bool anchorNearestEdge = true}) async {
    resizedWidths.add(widthDp);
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
      selectedDateKey: '2026-12-01',
      dateLabel: '12月1日',
      weekdayLabel: '周二',
      tasks: <DesktopNoteTaskEntry>[
        DesktopNoteTaskEntry(
          id: 't1',
          title: '站会同步',
          status: TaskStatus.todo,
          deferCount: 1,
          startMinute: 540,
          endMinute: 570,
          parentTitle: 'Q4 目标',
          color: TaskColor.orange,
        ),
      ],
      overdueCount: 2,
      alwaysOnTop: true,
      locked: true,
      opacityPercent: 92,
      viewMode: DesktopNoteViewMode.split,
      timelineDragLockThresholdPercent: 65,
    );

    final DesktopNoteSnapshot decoded =
        DesktopNoteSnapshot.fromMap(original.toMap());
    expect(decoded.todayKey, '2026-11-30');
    expect(decoded.selectedDateKey, '2026-12-01');
    expect(decoded.isViewingToday, isFalse);
    expect(decoded.viewMode, DesktopNoteViewMode.split);
    expect(decoded.timelineDragLockThresholdPercent, 65);
    expect(decoded.dateLabel, '12月1日');
    expect(decoded.weekdayLabel, '周二');
    expect(decoded.overdueCount, 2);
    expect(decoded.alwaysOnTop, isTrue);
    expect(decoded.locked, isTrue);
    expect(decoded.opacityPercent, 92);
    expect(decoded.tasks.length, 1);
    expect(decoded.tasks.first.parentTitle, 'Q4 目标');
    expect(decoded.tasks.first.color, TaskColor.orange);
    expect(decoded.tasks.first.startMinute, 540);
    expect(decoded.tasks.first.endMinute, 570);
    expect(decoded.tasks.first.deferCount, 1);
  });

  test(
    'Desktop Note confirms and rechecks overlaps in the active workspace',
    () async {
      final AppDatabase db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final LocalTaskRepository tasks = LocalTaskRepository(db);
      final LocalSettingsRepository settings = LocalSettingsRepository(db);
      await settings.setDesktopNoteEnabled(true);
      final _FakeDesktopNoteService notes = _FakeDesktopNoteService();
      final DesktopNoteCoordinator coordinator = DesktopNoteCoordinator(
        taskRepository: tasks,
        settingsRepository: settings,
        noteService: notes,
        boundsStore: InMemoryDesktopNoteBoundsStore(),
        lifecycleService: _TrackingLifecycle(),
        localClock: () => DateTime(2026, 12, 7, 9),
      );
      addTearDown(coordinator.dispose);
      await coordinator.start();
      final String scopeId = coordinator.buildSnapshot().scheduleScopeId;

      Future<TaskItem> place(String title, int start, int end) =>
          tasks.createTask(
            CreateTaskInput(
              title: title,
              granularity: Granularity.day,
              periodKey: '2026-12-07',
              startMinute: start,
              endMinute: end,
            ),
          );

      Future<void> create(String requestId) =>
          coordinator.handleClientAction(<String, Object?>{
            'action': 'createScheduledTask',
            'scheduleScopeId': scopeId,
            'requestId': requestId,
            'title': '便笺草稿',
            'startMinute': 550,
            'endMinute': 580,
          });

      Future<void> answer(
        String requestId,
        String confirmationId,
        bool confirmed,
      ) => coordinator.handleClientAction(<String, Object?>{
        'action': 'answerSchedule',
        'scheduleScopeId': scopeId,
        'requestId': requestId,
        'confirmationId': confirmationId,
        'confirmed': confirmed,
      });

      await place('原有排期', 540, 570);
      await create('first');
      final DesktopNoteSnapshot initial = DesktopNoteSnapshot.fromMap(
        notes.pushedSnapshots.last.toMap(),
      );
      final DesktopNoteScheduleOverlap first =
          initial.scheduleFeedback!.overlap!;
      expect(initial.scheduleScopeId, scopeId);
      expect(first.periodKey, '2026-12-07');
      expect(first.conflicts.single.title, '原有排期');
      expect(await tasks.getAllLive(), hasLength(1));

      await place('同步到达的排期', 560, 600);
      await answer('first', first.confirmationId, true);
      final DesktopNoteScheduleOverlap second =
          notes.pushedSnapshots.last.scheduleFeedback!.overlap!;
      expect(second.confirmationId, isNot(first.confirmationId));
      expect(
        second.conflicts.map((DesktopNoteTaskEntry task) => task.title),
        unorderedEquals(<String>['原有排期', '同步到达的排期']),
      );
      await answer('first', first.confirmationId, true);
      expect(await tasks.getAllLive(), hasLength(2));
      await answer('first', second.confirmationId, false);
      expect(notes.pushedSnapshots.last.scheduleFeedback!.saved, isFalse);
      expect(await tasks.getAllLive(), hasLength(2));

      await create('second');
      final String confirmedId =
          notes.pushedSnapshots.last.scheduleFeedback!.overlap!.confirmationId;
      await answer('second', confirmedId, true);
      expect(notes.pushedSnapshots.last.scheduleFeedback!.saved, isTrue);
      expect(await tasks.getAllLive(), hasLength(3));

      await create('closed');
      final String abandoned =
          notes.pushedSnapshots.last.scheduleFeedback!.overlap!.confirmationId;
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'closeNote',
      });
      await answer('closed', abandoned, true);
      expect(coordinator.buildSnapshot().scheduleScopeId, isNot(scopeId));
      expect(await tasks.getAllLive(), hasLength(3));
    },
  );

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
      final List<DateTime?> openedDates = <DateTime?>[];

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
        onOpenDayViewInMainPanel: (DateTime? target) => openedDates.add(target),
      );
      addTearDown(coordinator.dispose);

      await coordinator.start();
      // Default disabled -> window not opened yet.
      expect(noteService.openCount, 0);

      // Enable via Settings / toggle -> interactively activates note on top.
      await coordinator.toggleNoteEnabled();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.openCount, 1);
      expect(noteService.lastActivateOnOpen, isTrue);

      // Toggling timelineZoomPanEnabled syncs immediately into note snapshot.
      await settings.setTimelineZoomPanEnabled(false);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.pushedSnapshots.last.timelineZoomPanEnabled, isFalse);
      await settings.setTimelineZoomPanEnabled(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.pushedSnapshots.last.timelineZoomPanEnabled, isTrue);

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
      expect(openedDates, <DateTime?>[DateTime(2026, 11, 30)]);

      // Midnight rollover to Dec 1 while following today -> follows Dec 1.
      now = DateTime(2026, 12, 1, 0, 1);
      await coordinator.checkDateRollover();
      final DesktopNoteSnapshot nextDay = noteService.pushedSnapshots.last;
      expect(nextDay.todayKey, '2026-12-01');
      expect(nextDay.selectedDateKey, '2026-12-01');
      expect(nextDay.isViewingToday, isTrue);
      expect(
        nextDay.tasks.map((DesktopNoteTaskEntry e) => e.title),
        contains('明日计划'),
      );

      // Close note from note header -> immediately hides native window & persists disabled.
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'closeNote',
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.hideCount, 1);
      expect((await settings.getSettings()).desktopNoteEnabled, isFalse);

      // Re-enabling after closeNote reopens cleanly and immediately resumes button updates.
      await coordinator.toggleNoteEnabled();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.openCount, 2);
      final int snapshotsBeforePin = noteService.pushedSnapshots.length;
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'toggleAlwaysOnTop',
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.pushedSnapshots.length, greaterThan(snapshotsBeforePin));
      expect(noteService.pushedSnapshots.last.alwaysOnTop, isFalse);
    },
  );

  test(
    'DesktopNoteCoordinator handles date switching, goToday, timeline actions, split resize, and lock guard',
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

      DateTime now = DateTime(2026, 12, 31, 9, 0);
      final List<DateTime?> openedDates = <DateTime?>[];

      final TaskItem dec31Task = await tasks.createTask(
        const CreateTaskInput(
          title: '年终总结',
          granularity: Granularity.day,
          periodKey: '2026-12-31',
        ),
      );

      final DesktopNoteCoordinator coordinator = DesktopNoteCoordinator(
        taskRepository: tasks,
        settingsRepository: settings,
        noteService: noteService,
        boundsStore: boundsStore,
        lifecycleService: lifecycle,
        localClock: () => now,
        onOpenDayViewInMainPanel: (DateTime? d) => openedDates.add(d),
      );
      addTearDown(coordinator.dispose);

      await coordinator.start();
      await coordinator.toggleNoteEnabled();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Schedule & unschedule via timeline actions on today (2026-12-31).
      await coordinator.handleClientAction(<String, Object?>{
        'action': 'scheduleTask',
        'requestId': 'schedule-on-note',
        'scheduleScopeId': coordinator.buildSnapshot().scheduleScopeId,
        'taskId': dec31Task.id,
        'startMinute': 600,
        'endMinute': 660,
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.pushedSnapshots.last.scheduledTasks.length, 1);
      expect(noteService.pushedSnapshots.last.scheduledTasks.first.startMinute, 600);

      await coordinator.handleClientAction(<String, Object?>{
        'action': 'unscheduleTask',
        'taskId': dec31Task.id,
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.pushedSnapshots.last.scheduledTasks, isEmpty);

      // Shift to next day across year boundary (2027-01-01).
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'shiftDate',
        'deltaDays': 1,
      });
      final DesktopNoteSnapshot jan1 = noteService.pushedSnapshots.last;
      expect(jan1.selectedDateKey, '2027-01-01');
      expect(jan1.todayKey, '2026-12-31');
      expect(jan1.isViewingToday, isFalse);
      expect(jan1.dateLabel, '2027年1月1日');

      // Quick-add & createScheduledTask write into selected date (2027-01-01).
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'quickAdd',
        'title': '元旦待办',
      });
      await coordinator.handleClientAction(<String, Object?>{
        'action': 'createScheduledTask',
        'requestId': 'create-on-note',
        'scheduleScopeId': coordinator.buildSnapshot().scheduleScopeId,
        'title': '新年晨跑',
        'startMinute': 480,
        'endMinute': 540,
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final DesktopNoteSnapshot jan1Updated = noteService.pushedSnapshots.last;
      expect(
        jan1Updated.tasks.map((DesktopNoteTaskEntry e) => e.title),
        containsAll(<String>['新年晨跑', '元旦待办']),
      );
      expect(jan1Updated.scheduledTasks.first.startMinute, 480);

      // Open main panel jumps to selected date; overdue badge jumps to today (null).
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'openMainPanel',
        'jumpToDay': true,
        'openToday': false,
      });
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'openMainPanel',
        'jumpToDay': true,
        'openToday': true,
      });
      expect(openedDates, <DateTime?>[DateTime(2027, 1, 1), null]);

      // Midnight rollover while viewing 2027-01-01 preserves selected date (now 2027-01-01 too -> shift to Jan 2 first).
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'shiftDate',
        'deltaDays': 1,
      });
      expect(coordinator.selectedDateKey, '2027-01-02');
      now = DateTime(2027, 1, 1, 0, 5);
      await coordinator.checkDateRollover();
      expect(coordinator.selectedDateKey, '2027-01-02');
      expect(noteService.pushedSnapshots.last.todayKey, '2027-01-01');

      // Go back to today (2027-01-01).
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'goToday',
      });
      expect(noteService.pushedSnapshots.last.selectedDateKey, '2027-01-01');
      expect(noteService.pushedSnapshots.last.isViewingToday, isTrue);

      // View mode transitions: list -> split widens to 600, split -> list restores 320.
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'setViewMode',
        'mode': 'split',
      });
      expect(noteService.pushedSnapshots.last.viewMode, DesktopNoteViewMode.split);
      expect(noteService.resizedWidths, <int>[600]);

      // Manual drag narrow below 480px auto-collapses split back to list.
      noteService.onBoundsChanged?.call(900, 40, 350, 440);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.pushedSnapshots.last.viewMode, DesktopNoteViewMode.list);

      // Locking prevents entering split when narrow.
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'toggleLocked',
      });
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await coordinator.handleClientAction(const <String, Object?>{
        'action': 'setViewMode',
        'mode': 'split',
      });
      expect(noteService.pushedSnapshots.last.viewMode, DesktopNoteViewMode.list);
      expect(noteService.resizedWidths, <int>[600]);

      // Updating timelineDragLockThresholdPercent pushes live snapshot to note.
      await settings.setTimelineDragLockThresholdPercent(80);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(noteService.pushedSnapshots.last.timelineDragLockThresholdPercent, 80);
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
