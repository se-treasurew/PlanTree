import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/app.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/local/planning_scope.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/data/sync/local_sync_backend.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/mobile/mobile_workspace.dart';
import 'package:plantree/presentation/providers/planning_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';
import 'package:plantree/presentation/views/planning_preview/preview_workspace.dart';

void main() {
  late AppDatabase db;
  late DriftSyncBackend sync;
  late LocalTaskRepository tasks;
  final today = DateTime(2026, 12, 18, 9);

  setUp(() async {
    db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(db.close);
    sync = DriftSyncBackend(db);
    await sync.initializeAccount('task-only');
    await sync.applyPull({
      'epoch': 'test',
      'next_seq': 0,
      'has_more': false,
      'commits': <Object?>[],
    });
    tasks = LocalTaskRepository(db);
  });

  Finder key(String value) => find.byKey(ValueKey(value));
  Future<void> tap(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder.first);
    await t.pumpAndSettle();
    await t.tap(finder.first);
    await t.pumpAndSettle();
  }

  Future<void> openApp(WidgetTester t, bool phone) async {
    t.view.physicalSize = phone ? const Size(360, 720) : const Size(1200, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(() => t.pumpWidget(const SizedBox.shrink()));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          desktopLifecycleServiceProvider.overrideWithValue(
            NoopDesktopLifecycleService(),
          ),
          taskRepositoryProvider.overrideWithValue(tasks),
          settingsRepositoryProvider.overrideWithValue(
            LocalSettingsRepository(db),
          ),
          localClockProvider.overrideWithValue(() => today),
        ],
        child: phone
            ? MaterialApp(
                theme: AppTheme.crispLight().copyWith(
                  platform: TargetPlatform.android,
                ),
                home: const MobileWorkspace(
                  platformSettings: SizedBox.shrink(),
                ),
              )
            : const PlanTreeApp(),
      ),
    );
    await t.pumpAndSettle();
  }

  void checkTree(WidgetTester t) {
    final workspace = find.byType(PreviewWorkspace);
    expect(workspace, findsOneWidget);
    final scope = ProviderScope.containerOf(
      t.element(workspace),
      listen: false,
    );
    expect(scope.read(planningRepositoryProvider), isNull);
    expect(key('workspace-tab-goal'), findsOneWidget);
    expect(key('workspace-tab-time'), findsOneWidget);
    expect(key('workspace-tab-classic'), findsNothing);
    expect(key('workspace-more'), findsNothing);
    expect(find.text('经典树图'), findsNothing);
    expect(find.text('规划工作区尚未准备好'), findsNothing);
    expect(find.text('新建长期目标'), findsNothing);
    expect(find.byTooltip('显示历史安排'), findsNothing);
    expect(key('workspace-multi'), findsNothing);
    expect(key('layout-free'), findsNothing);
    expect(t.takeException(), isNull);
  }

  Future<void> save(WidgetTester t, String title) async {
    await t.enterText(key('editor_title_input'), title);
    await t.pumpAndSettle();
    await tap(t, key('editor_save_button'));
    expect(key('editor_title_input'), findsNothing);
  }

  Future<List<Map<String, Object?>>> checkQueue() async {
    expect(await hasPlanningData(db), isFalse);
    expect(await hasPlanningContent(db), isFalse);
    expect(await sync.pendingCount(), greaterThan(0));
    final batch = await sync.preparePush('test', 'device');
    expect(batch, isNotNull);
    expect(
      batch!.keys,
      unorderedEquals(['epoch', 'device_id', 'batch_id', 'tasks']),
    );
    final changes = batch['tasks']! as List<Map<String, Object?>>;
    expect(changes, isNotEmpty);
    for (final task in changes) {
      expect(task, isNot(contains('goal_id')));
      expect(task, isNot(contains('plan_revision_id')));
      expect(task, isNot(contains('archived_at')));
    }
    return changes;
  }

  Future<void> pull(int version, String title) => sync.applyPull({
    'epoch': 'test',
    'next_seq': version,
    'has_more': false,
    'commits': [
      {
        'seq': version,
        'tasks': [
          {
            'id': 'existing',
            'title': title,
            'note': null,
            'parent_id': null,
            'granularity': 1,
            'period_key': '2026-12-18',
            'original_period_key': '2026-12-18',
            'defer_count': 0,
            'start_minute': null,
            'end_minute': null,
            'remind_offset_minutes': null,
            'status': 0,
            'sort_order': 1000.0,
            'created_at': 1000,
            'updated_at': 1000 * version,
            'completed_at': null,
            'deleted_at': null,
            'server_version': version,
            'server_seq': version,
            'last_modified_by': 'other-device',
          },
        ],
      },
    ],
  });

  for (final phone in [false, true]) {
    final platform = TargetPlatformVariant.only(
      phone ? TargetPlatform.android : TargetPlatform.windows,
    );
    testWidgets(
      'task-only account creates, locates and edits through both views, phone=$phone',
      (t) async {
        await openApp(t, phone);
        await tap(t, key(phone ? 'mobile_nav_tree' : 'nav_tree'));
        checkTree(t);
        expect(await sync.pendingCount(), 0);
        await tap(t, find.byTooltip('新建任务'));
        await save(t, '实验记录');
        final item = (await tasks.getAllLive()).single;
        expect(item.periodKey, '2026-12-18');
        await tap(t, find.byTooltip('搜索定位'));
        await t.enterText(key('workspace-search'), '实验');
        await t.pumpAndSettle();
        await tap(t, key('result-task:${item.id}'));
        await tap(t, key('workspace-tab-time'));
        checkTree(t);
        await tap(t, find.byTooltip('切换到列表'));
        await tap(t, key('open-task:${item.id}'));
        await tap(t, find.text('编辑'));
        await save(t, '归档实验记录');
        expect((await tasks.getById(item.id))!.title, '归档实验记录');
        await tap(t, key('workspace-tab-goal'));
        expect(find.text('归档实验记录'), findsWidgets);
        await tap(t, key('open-task:${item.id}'));
        expect(key('editor_title_input'), findsNothing);
        await tap(t, find.text('编辑'));
        await save(t, '整理实验记录');
        expect((await tasks.getAllLive()).single.id, item.id);
        expect((await tasks.getById(item.id))!.title, '整理实验记录');
        await checkQueue();
      },
      variant: platform,
    );

    testWidgets(
      'a pull updates an open tree without writing back until the user acts, phone=$phone',
      (t) async {
        await pull(1, '保留原账号');
        await openApp(t, phone);
        await tap(t, key(phone ? 'mobile_nav_tree' : 'nav_tree'));
        await tap(t, key('workspace-tab-time'));
        if (phone) {
          t.view.physicalSize = const Size(720, 360);
          await t.pumpAndSettle();
          final nav = t.getRect(key('mobile_nav_tree'));
          final canvas = t.getRect(find.byType(PreviewWorkspace));
          expect(nav.right, lessThanOrEqualTo(canvas.left + 1));
        }
        await tap(t, find.byTooltip('搜索定位'));
        await t.enterText(key('workspace-search'), '原账号');
        await t.pumpAndSettle();
        await tap(t, key('result-task:existing'));
        final c = t
            .widget<PreviewWorkspace>(find.byType(PreviewWorkspace))
            .workspaceController!;
        expect(c.selected?.taskId, 'existing');
        await pull(2, '来自另一台设备');
        await t.pumpAndSettle();
        expect(c.byTime, isTrue);
        expect(c.selected?.title, '来自另一台设备');
        expect(await sync.pendingCount(), 0);
        if (!phone) {
          c.editor.focus.requestFocus();
          await t.pump();
          await t.sendKeyEvent(LogicalKeyboardKey.keyV);
          expect(c.editor.multi, isFalse);
        }
        await tap(t, key('open-task:existing'));
        final hint = find.text('旧版同步只记录首次周期、当前周期和顺延次数。');
        if (phone) {
          await t.scrollUntilVisible(
            hint,
            100,
            scrollable: find
                .descendant(
                  of: key('inspector-task:existing'),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          await t.pumpAndSettle();
        }
        expect(hint, findsOneWidget);
        await tap(t, find.text('标记完成'));
        expect((await tasks.getById('existing'))!.isDone, isTrue);
        final mutation = (await checkQueue()).single;
        expect(mutation['base_version'], 2);
        expect(mutation['id'], 'existing');
        expect(mutation['status'], 1);
        expect(mutation['title'], '来自另一台设备');
        checkTree(t);
      },
      variant: platform,
    );

    testWidgets(
      'task relations open the selected task without upgrading, phone=$phone',
      (t) async {
        final parent = await tasks.createTask(
          const CreateTaskInput(
            title: '实验',
            granularity: Granularity.month,
            periodKey: '2026-12',
          ),
        );
        final item = await tasks.createTask(
          CreateTaskInput(
            title: '详细记录',
            parentId: parent.id,
            granularity: Granularity.day,
            periodKey: '2026-12-18',
          ),
        );
        await openApp(t, phone);
        if (phone) {
          await tap(t, key('mobile_task_menu_${item.id}'));
          await tap(t, find.text('查看关联复盘树'));
          await tap(t, key('mobile_relations_open_tree'));
        } else {
          await tap(t, key('task_tree_${item.id}'));
          await tap(t, key('drawer_open_overview'));
        }
        checkTree(t);
        final controller = t
            .widget<PreviewWorkspace>(find.byType(PreviewWorkspace))
            .workspaceController!;
        expect(controller.selected?.taskId, item.id);
        await tap(t, key('workspace-tab-time'));
        expect(controller.selected?.taskId, item.id);
        await tap(t, key('open-task:${item.id}'));
        await tap(t, find.text('在日历查看'));
        expect(find.byType(PreviewWorkspace), findsNothing);
        expect(find.text('详细记录'), findsWidgets);
        expect((await tasks.getById(item.id))!.parentId, parent.id);
        await checkQueue();
      },
      variant: platform,
    );
  }

  testWidgets('annual tasks created in a month remain visible after saving', (
    t,
  ) async {
    await openApp(t, false);
    await tap(t, key('nav_tree'));
    await tap(t, key('workspace-tab-time'));
    final c = t
        .widget<PreviewWorkspace>(find.byType(PreviewWorkspace))
        .workspaceController!;
    c.goToMonth(DateTime(2027, 1));
    await t.pumpAndSettle();
    expect(c.onlyMonth, isTrue);
    await tap(t, find.byTooltip('新建任务'));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(key('editor_title_input'), findsNothing);
    expect(c.onlyMonth, isTrue);
    expect(await sync.pendingCount(), 0);
    await t.tapAt(const Offset(230, 320), buttons: kSecondaryMouseButton);
    await t.pumpAndSettle();
    await tap(t, find.text('新建年任务'));
    await save(t, '新年目标');
    final year = (await tasks.getAllLive()).single;
    expect(year.periodKey, '2027');
    expect(key('open-task:${year.id}'), findsOneWidget);
    expect(c.selected?.taskId, year.id);
    await checkQueue();
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('empty task-only time canvas creates in its visible month', (
    t,
  ) async {
    await openApp(t, false);
    await tap(t, key('nav_tree'));
    await tap(t, key('workspace-tab-time'));
    final c = t
        .widget<PreviewWorkspace>(find.byType(PreviewWorkspace))
        .workspaceController!;
    c.goToMonth(DateTime(2027, 1));
    await t.pumpAndSettle();
    await t.tapAt(const Offset(230, 320), buttons: kSecondaryMouseButton);
    await t.pumpAndSettle();
    for (final scale in Granularity.values) {
      expect(find.text('新建${scale.label}任务'), findsOneWidget);
    }
    await tap(t, find.text('新建月任务'));
    await save(t, '新年计划');
    final month = (await tasks.getAllLive()).single;
    expect(month.periodKey, '2027-01');
    await tap(t, key('open-task:${month.id}'));
    await tap(t, find.text('添加下级任务'));
    await save(t, '准备材料');
    final child = (await tasks.getAllLive()).singleWhere(
      (x) => x.id != month.id,
    );
    expect(child.parentId, month.id);
    expect(child.periodKey, '2026-W53');
    await checkQueue();
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
