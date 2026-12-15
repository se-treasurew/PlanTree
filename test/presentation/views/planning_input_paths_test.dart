import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/app.dart';
import 'package:plantree/core/platform/desktop_note_bounds_store.dart';
import 'package:plantree/core/platform/desktop_note_coordinator.dart';
import 'package:plantree/core/platform/desktop_note_service.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/desktop_note_snapshot.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';

class _Note extends NoopDesktopNoteService {
  @override
  bool get isSupported => true;

  @override
  Future<bool> openOrShow({
    required DesktopNoteWindowState windowState,
    required bool alwaysOnTop,
    required bool locked,
    required DesktopNoteSnapshot snapshot,
    bool activateOnOpen = true,
  }) async => true;
}

void main() {
  late AppDatabase db;
  late LocalPlanningRepository plans;
  late LocalTaskRepository tasks;
  late LocalSettingsRepository settings;
  final today = DateTime(2026, 12, 31, 9);

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);
    plans = LocalPlanningRepository(db, clock: () => today);
    await plans.saveGoal(title: '隔离工作区');
    tasks = LocalTaskRepository(db, clockUtc: () => today.toUtc());
    settings = LocalSettingsRepository(db);
  });

  Finder key(String name) => find.byKey(ValueKey(name));

  Future<void> mount(WidgetTester t, {required bool phone}) async {
    t.view.physicalSize = phone ? const Size(390, 780) : const Size(1280, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          desktopLifecycleServiceProvider.overrideWithValue(
            NoopDesktopLifecycleService(),
          ),
          taskRepositoryProvider.overrideWithValue(tasks),
          settingsRepositoryProvider.overrideWithValue(settings),
          localClockProvider.overrideWithValue(() => today),
        ],
        child: phone
            ? MaterialApp(
                theme: AppTheme.crispLight(),
                home: const MobileWorkspace(
                  platformSettings: SizedBox.shrink(),
                ),
              )
            : const PlanTreeApp(),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'desktop quick entry, timeline drag and completion emit revisions only in planning scope',
    (t) async {
      await mount(t, phone: false);
      await t.enterText(key('day_quick_add_input'), '拖到时间轴');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      final id = (await tasks.getAllLive()).single.id;
      final position = t.getCenter(find.text('拖到时间轴'));
      final timeline = t.getRect(key('day_timeline_scroll'));
      final drag = await t.startGesture(position);
      await t.pump();
      await drag.moveTo(Offset(timeline.center.dx, timeline.top + 120));
      await t.pump();
      await drag.up();
      await t.pumpAndSettle();
      expect((await tasks.getById(id))!.isScheduled, isTrue);
      await t.tap(key('task_check_$id').first);
      await t.pumpAndSettle();
      final snapshot = await plans.load();
      expect(snapshot.eventsFor(id).map((e) => e.action), [
        'create',
        'schedule',
        'complete',
      ]);
      expect(snapshot.history, isEmpty);
      expect(snapshot.tasks[id]!.isDone, isTrue);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'mobile quick entry uses selected day, single identity and no synthetic history',
    (t) async {
      await mount(t, phone: true);
      await t.tap(key('mobile_next_period'));
      await t.pumpAndSettle();
      await t.enterText(key('mobile_day_quick_title'), '元旦安排');
      await t.pump();
      await t.tap(key('mobile_day_quick_submit'));
      await t.pumpAndSettle();
      final snapshot = await plans.load();
      expect(snapshot.tasks.values.single.periodKey, '2027-01-01');
      expect(snapshot.events.single.taskId, snapshot.tasks.keys.single);
      expect(snapshot.events.single.localDay, '2026-12-31');
      expect(snapshot.history, isEmpty);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  test('note coordinator confirms a request once, preserves scope and records deferral across New Year', () async {
    final note = DesktopNoteCoordinator(
      taskRepository: tasks,
      settingsRepository: settings,
      noteService: _Note(),
      boundsStore: InMemoryDesktopNoteBoundsStore(),
      lifecycleService: NoopDesktopLifecycleService(
        isDesktopSupported: true,
        isTrayActive: true,
      ),
      localClock: () => today,
    );
    addTearDown(note.dispose);
    await note.start();
    await note.toggleNoteEnabled();
    await note.handleClientAction({'action': 'quickAdd', 'title': '年末便笺'});
    final original = (await tasks.getAllLive()).single;
    final request = {
      'action': 'deferTomorrow',
      'requestId': 'abc',
      'taskId': original.id,
      'scheduleScopeId': note.buildSnapshot().scheduleScopeId,
    };
    await note.handleClientAction({...request, 'scheduleScopeId': 'stale'});
    expect((await plans.load()).events, hasLength(1));
    await note.handleClientAction(request);
    await note.handleClientAction(request);
    final snapshot = await plans.load();
    expect(snapshot.events.map((e) => e.action), ['create', 'defer']);
    expect(snapshot.history.single.origin, '2026-12-31');
    expect(snapshot.history.single.destination, '2027-01-01');
    expect(snapshot.history.single.wasOverdue, isFalse);
    expect(snapshot.tasks.values.single.deferCount, 1);
    expect(await db.select(db.syncOutbox).get(), isEmpty);
  });
}
