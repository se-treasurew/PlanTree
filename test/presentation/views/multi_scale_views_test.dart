import 'dart:convert';

import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryMouseButton, kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/app.dart';
import 'package:plantree/core/platform/backup_file_service.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/core/platform/startup_launch_service.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';
import 'package:plantree/presentation/providers/workspace_providers.dart';
import 'package:plantree/presentation/views/tree_review/tree_graph_parts.dart';
import 'package:plantree/presentation/views/tree_review/tree_review_view.dart';

import '../tree_component_host.dart';

class _FakeBackupFileService implements BackupFileService {
  String? nextSavePath;
  String? nextOpenPath;
  final Map<String, String> files = <String, String>{};

  @override
  Future<String?> pickSaveJsonPath({required String suggestedFileName}) async {
    return nextSavePath;
  }

  @override
  Future<String?> pickOpenJsonPath() async {
    return nextOpenPath;
  }

  @override
  Future<void> writeUtf8File(String path, String content) async {
    files[path] = content;
  }

  @override
  Future<String> readUtf8File(String path) async {
    final String? content = files[path];
    if (content == null) {
      throw StateError('Missing fake file: $path');
    }
    return content;
  }
}

class _FakeStartupLaunchService implements StartupLaunchService {
  @override
  bool get isSupported => true;

  bool enabled = false;
  bool shouldFail = false;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<void> setEnabled(bool nextEnabled) async {
    if (shouldFail) {
      throw StateError('注册表写入被拒绝');
    }
    enabled = nextEnabled;
  }

  @override
  Future<void> syncIfEnabled({required bool persistedEnabled}) async {}
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  final DateTime fixedNow = DateTime(2026, 11, 30, 10, 0);

  Future<({
    AppDatabase db,
    LocalTaskRepository taskRepo,
    LocalSettingsRepository settingsRepo,
    _FakeBackupFileService backupFiles,
  })> pumpWorkspace(
    WidgetTester tester, {
    AppDatabase? existingDb,
    _FakeBackupFileService? backupFiles,
    _FakeStartupLaunchService? startupService,
    Future<void> Function(
      LocalTaskRepository taskRepo,
      LocalSettingsRepository settingsRepo,
    )? seed,
  }) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final AppDatabase db = existingDb ??
        AppDatabase(
          DatabaseConnection(
            NativeDatabase.memory(),
            closeStreamsSynchronously: true,
          ),
        );
    final LocalTaskRepository taskRepo = LocalTaskRepository(db);
    final LocalSettingsRepository settingsRepo = LocalSettingsRepository(db);
    final _FakeBackupFileService fakeFiles =
        backupFiles ?? _FakeBackupFileService();

    if (seed != null) {
      await seed(taskRepo, settingsRepo);
    }

    if (existingDb == null) {
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await db.close();
      });
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          desktopLifecycleServiceProvider.overrideWithValue(
            NoopDesktopLifecycleService(),
          ),
          taskRepositoryProvider.overrideWithValue(taskRepo),
          settingsRepositoryProvider.overrideWithValue(settingsRepo),
          backupFileServiceProvider.overrideWithValue(fakeFiles),
          startupLaunchServiceProvider.overrideWithValue(
            startupService ?? _FakeStartupLaunchService(),
          ),
          localClockProvider.overrideWithValue(() => fixedNow),
        ],
        child: const PlanTreeApp(),
      ),
    );
    await tester.pumpAndSettle();

    return (
      db: db,
      taskRepo: taskRepo,
      settingsRepo: settingsRepo,
      backupFiles: fakeFiles,
    );
  }

  ProviderContainer workspaceContainer(WidgetTester tester) {
    return ProviderScope.containerOf(
      tester.element(find.byType(PlanTreeApp)),
      listen: false,
    );
  }

  testWidgets('content drill-down follows Year, Month, Week, then Day', (
    WidgetTester tester,
  ) async {
    await pumpWorkspace(tester);
    final ProviderContainer container = workspaceContainer(tester);

    await tester.tap(find.byKey(const ValueKey<String>('nav_year')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey<String>('year_month_card_2026-12')),
    );
    await tester.pumpAndSettle();
    expect(container.read(shellNavigationProvider), AppSection.month);
    expect(container.read(selectedDateProvider), DateTime(2026, 12, 1));

    await tester.tap(
      find.byKey(const ValueKey<String>('month_cell_2026-12-02')),
    );
    await tester.pumpAndSettle();
    expect(container.read(shellNavigationProvider), AppSection.week);
    expect(container.read(selectedDateProvider), DateTime(2026, 12, 2));

    await tester.tap(
      find.byKey(const ValueKey<String>('week_day_date_2026-12-03')),
    );
    await tester.pumpAndSettle();
    expect(container.read(shellNavigationProvider), AppSection.day);
    expect(container.read(selectedDateProvider), DateTime(2026, 12, 3));
  });

  testWidgets(
    'Week period picker selects a date without leaving the full week',
    (WidgetTester tester) async {
      await pumpWorkspace(tester);
      final ProviderContainer container = workspaceContainer(tester);
      await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('period_picker_trigger')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('mini_cal_day_2026-12-02')),
      );
      await tester.pumpAndSettle();

      expect(container.read(shellNavigationProvider), AppSection.week);
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 2));
      expect(find.text('2026-W49 · 11/30–12/06'), findsOneWidget);
      for (final String dayKey in <String>[
        '2026-11-30',
        '2026-12-01',
        '2026-12-02',
        '2026-12-03',
        '2026-12-04',
        '2026-12-05',
        '2026-12-06',
      ]) {
        expect(
          find.byKey(ValueKey<String>('week_day_header_$dayKey')),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'Week date and weekday drill down while plus only opens the editor',
    (WidgetTester tester) async {
      await pumpWorkspace(tester);
      final ProviderContainer container = workspaceContainer(tester);
      await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('week_add_day_2026-12-02')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('editor_title_input')),
        findsOneWidget,
      );
      expect(find.text('日 · 2026-12-02'), findsOneWidget);
      expect(container.read(shellNavigationProvider), AppSection.week);
      expect(container.read(selectedDateProvider), DateTime(2026, 11, 30));
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      for (final String tapKey in <String>[
        'week_day_weekday_2026-12-02',
        'week_day_date_2026-12-02',
      ]) {
        await tester.tap(find.byKey(ValueKey<String>(tapKey)));
        await tester.pumpAndSettle();
        expect(container.read(shellNavigationProvider), AppSection.day);
        expect(container.read(selectedDateProvider), DateTime(2026, 12, 2));
        await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'fallback details leave the source workspace and date anchor intact',
    (WidgetTester tester) async {
      final env = await pumpWorkspace(
        tester,
        seed: (LocalTaskRepository _, LocalSettingsRepository settings) async {
          await settings.setViewEnabled(Granularity.day, false);
          await settings.setViewEnabled(Granularity.week, false);
        },
      );
      final ProviderContainer container = workspaceContainer(tester);
      expect(container.read(shellNavigationProvider), AppSection.month);

      // November's trailing December cell must not move the month behind the dialog.
      await tester.tap(
        find.byKey(const ValueKey<String>('month_cell_2026-12-02')),
      );
      await tester.pumpAndSettle();
      expect(find.text('日 · 2026-12-02 · 任务明细'), findsOneWidget);
      expect(container.read(shellNavigationProvider), AppSection.month);
      expect(container.read(selectedDateProvider), DateTime(2026, 11, 30));
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey<String>('period_detail_dialog')),
          matching: find.byIcon(Icons.close),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2026年11月'), findsOneWidget);

      await env.settingsRepo.setViewEnabled(Granularity.month, false);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('year_month_card_2026-03')),
      );
      await tester.pumpAndSettle();
      expect(find.text('月 · 2026-03 · 任务明细'), findsOneWidget);
      expect(container.read(shellNavigationProvider), AppSection.year);
      expect(container.read(selectedDateProvider), DateTime(2026, 11, 30));
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey<String>('period_detail_dialog')),
          matching: find.byIcon(Icons.close),
        ),
      );
      await tester.pumpAndSettle();

      await env.settingsRepo.setViewEnabled(Granularity.week, true);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('week_day_date_2026-12-02')),
      );
      await tester.pumpAndSettle();
      expect(find.text('日 · 2026-12-02 · 任务明细'), findsOneWidget);
      expect(container.read(shellNavigationProvider), AppSection.week);
      expect(container.read(selectedDateProvider), DateTime(2026, 11, 30));
    },
  );

  testWidgets('Week View shows weekly goals, 7-day board, and jumps to Day View',
      (WidgetTester tester) async {
    await pumpWorkspace(
      tester,
      seed: (LocalTaskRepository tasks, LocalSettingsRepository _) async {
        await tasks.createTask(
          const CreateTaskInput(
            title: '完成 Slice 5 周目标',
            granularity: Granularity.week,
            periodKey: '2026-W49',
          ),
        );
        await tasks.createTask(
          const CreateTaskInput(
            title: '周三评审',
            granularity: Granularity.day,
            periodKey: '2026-12-02',
          ),
        );
      },
    );

    await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
    await tester.pumpAndSettle();

    expect(find.text('完成 Slice 5 周目标'), findsOneWidget);
    expect(find.text('周三评审'), findsOneWidget);
    expect(find.text('周一'), findsOneWidget);
    expect(find.text('周日'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey<String>('week_day_header_2026-12-02')),
    );
    await tester.pumpAndSettle();

    expect(find.text('2026年12月02日 · 周三'), findsOneWidget);
    expect(find.text('周三评审'), findsOneWidget);

    // Verify zero dead-padding edges on week day header AND blank column body jump in ONE click
    final ProviderContainer container = workspaceContainer(tester);
    await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
    await tester.pumpAndSettle();

    final Rect headerRect = tester.getRect(
      find.byKey(const ValueKey<String>('week_day_header_2026-12-02')),
    );
    for (final Offset edgePoint in <Offset>[
      Offset(headerRect.left + 2, headerRect.top + 2),
      Offset(headerRect.left + 2, headerRect.bottom - 2),
      Offset(headerRect.center.dx, headerRect.top + 2),
    ]) {
      await tester.tapAt(edgePoint);
      await tester.pumpAndSettle();
      expect(container.read(shellNavigationProvider), AppSection.day);
      expect(container.read(selectedDateProvider), DateTime(2026, 12, 2));
      await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
      await tester.pumpAndSettle();
    }

    // Blank day column body also opens Day View on a single click
    await tester.tap(
      find.byKey(const ValueKey<String>('week_day_body_2026-12-03')),
    );
    await tester.pumpAndSettle();
    expect(container.read(shellNavigationProvider), AppSection.day);
    expect(container.read(selectedDateProvider), DateTime(2026, 12, 3));

    // Clicking a task card inside Week View opens edit dialog without jumping to Day View
    await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('周三评审'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('editor_title_input')), findsOneWidget);
    expect(container.read(shellNavigationProvider), AppSection.week);
  });

  testWidgets(
      'Month View drills into Week View, skips to Day View when Week hidden, and opens detail dialog when both hidden',
      (WidgetTester tester) async {
    final env = await pumpWorkspace(
      tester,
      seed: (
        LocalTaskRepository tasks,
        LocalSettingsRepository settings,
      ) async {
        await settings.setViewEnabled(Granularity.day, false);
        await tasks.createTask(
          const CreateTaskInput(
            title: '十一月里程碑',
            granularity: Granularity.month,
            periodKey: '2026-11',
          ),
        );
        await tasks.createTask(
          const CreateTaskInput(
            title: '月底结项清单',
            granularity: Granularity.day,
            periodKey: '2026-11-30',
          ),
        );
      },
    );

    // Cold-start with Day View hidden opens Week View automatically.
    expect(find.text('2026-W49 · 11/30–12/06'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('nav_day')), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('nav_month')));
    await tester.pumpAndSettle();

    expect(find.text('十一月里程碑'), findsOneWidget);
    expect(find.text('月底结项清单'), findsOneWidget);

    // Clicking a date cell in Month View drills down cleanly to Week View!
    await tester.tap(
      find.byKey(const ValueKey<String>('month_cell_2026-11-30')),
    );
    await tester.pumpAndSettle();
    expect(find.text('2026-W49 · 11/30–12/06'), findsOneWidget);
    expect(find.text('月底结项清单'), findsOneWidget);

    // Now disable Week View too (leaving Month & Year) -> falls back to detail dialog
    await env.settingsRepo.setViewEnabled(Granularity.week, false);
    await tester.pumpAndSettle();
    // Auto-switched to Month View (finest enabled)
    await tester.tap(
      find.byKey(const ValueKey<String>('month_cell_2026-11-30')),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('period_detail_dialog')),
      findsOneWidget,
    );
    expect(find.text('（对应视图已隐藏）'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey<String>('period_detail_quick_add')),
      '明细面板快捷新增任务',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('period_detail_dialog')),
        matching: find.text('明细面板快捷新增任务'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey<String>('month_cell_2026-11-30')),
        matching: find.text('明细面板快捷新增任务'),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey<String>('period_detail_dialog')),
        matching: find.byIcon(Icons.close),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('period_detail_dialog')),
      findsNothing,
    );

    // Re-enable Day View (keeping Week disabled) -> Month skips Week directly into Day View
    await env.settingsRepo.setViewEnabled(Granularity.day, true);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey<String>('month_cell_2026-11-30')),
        matching: find.text('30'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2026年11月30日 · 周一'), findsOneWidget);
  });

  testWidgets(
      'Year View drills down along Month -> Week -> Day -> PeriodDetailDialog',
      (WidgetTester tester) async {
    final env = await pumpWorkspace(
      tester,
      seed: (
        LocalTaskRepository tasks,
        LocalSettingsRepository settings,
      ) async {
        await settings.setViewEnabled(Granularity.month, false);
        await tasks.createTask(
          const CreateTaskInput(
            title: '2026 年度核心目标',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
        await tasks.createTask(
          const CreateTaskInput(
            title: '十一月月度目标',
            granularity: Granularity.month,
            periodKey: '2026-11',
          ),
        );
      },
    );

    await tester.tap(find.byKey(const ValueKey<String>('nav_year')));
    await tester.pumpAndSettle();

    expect(find.text('2026 年度核心目标'), findsOneWidget);
    expect(find.text('十一月月度目标'), findsOneWidget);

    // Month hidden & Week enabled -> clicking 2026-11 jumps to Week View (2026-W44)
    await tester.tap(
      find.byKey(const ValueKey<String>('year_month_card_2026-11')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('2026-W44'), findsOneWidget);

    // Disable Week and Day (only Year remains) -> opens PeriodDetailDialog(MONTH)
    await env.settingsRepo.setViewEnabled(Granularity.day, false);
    await env.settingsRepo.setViewEnabled(Granularity.week, false);
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('year_month_card_2026-11')),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('period_detail_dialog')),
      findsOneWidget,
    );
    expect(find.text('月 · 2026-11 · 任务明细'), findsOneWidget);
  });

  testWidgets(
      'Relations support reparenting and the goal tree keeps hidden calendar tasks',
      (WidgetTester tester) async {
    late TaskItem yearTask;
    late TaskItem monthTask;
    late TaskItem weekTask;
    late TaskItem dayTask;

    final env = await pumpWorkspace(
      tester,
      seed: (
        LocalTaskRepository tasks,
        LocalSettingsRepository settings,
      ) async {
        await settings.setViewEnabled(Granularity.month, false);
        yearTask = await tasks.createTask(
          const CreateTaskInput(
            title: '年度研发路线',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
        monthTask = await tasks.createTask(
          CreateTaskInput(
            title: '十一月架构升级',
            granularity: Granularity.month,
            periodKey: '2026-11',
            parentId: yearTask.id,
          ),
        );
        weekTask = await tasks.createTask(
          CreateTaskInput(
            title: '本周交付 Sprint',
            granularity: Granularity.week,
            periodKey: '2026-W49',
            parentId: yearTask.id,
          ),
        );
        dayTask = await tasks.createTask(
          CreateTaskInput(
            title: '实现关联树抽屉',
            granularity: Granularity.day,
            periodKey: '2026-11-30',
            parentId: monthTask.id,
          ),
        );
      },
    );

    // Open relation tree drawer from Day task tree icon
    await tester.tap(
      find.byKey(ValueKey<String>('task_tree_${dayTask.id}')),
    );
    await tester.pumpAndSettle();

    final Finder drawerFinder =
        find.byKey(const ValueKey<String>('relation_tree_drawer'));
    expect(drawerFinder, findsOneWidget);
    expect(tester.getSize(drawerFinder).width, 380.0);
    expect(find.text('关联复盘树'), findsOneWidget);
    expect(find.text('视图已隐藏'), findsOneWidget);
    expect(find.text('月 · 2026-11'), findsOneWidget);

    // Reparent dayTask from hidden monthTask to weekTask
    await tester.tap(
      find.byKey(ValueKey<String>('tree_reparent_${dayTask.id}')),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(ValueKey<String>('reparent_option_${weekTask.id}')),
    );
    await tester.pumpAndSettle();

    final TaskItem? updated = await env.taskRepo.getById(dayTask.id);
    expect(updated?.parentId, weekTask.id);

    // Esc closes the right-side drawer
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(drawerFinder, findsNothing);

    // Show the same family in the current goal view, without progress bars.
    await tester.tap(find.byKey(const ValueKey<String>('nav_tree')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('workspace-tab-goal')), findsOneWidget);
    await tester.tap(find.byTooltip('切换到列表'));
    await tester.pumpAndSettle();
    expect(find.text('年度研发路线'), findsOneWidget);
    expect(find.text('十一月架构升级'), findsOneWidget);
    expect(find.textContaining('视图已隐藏'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets(
      'Settings enforces minimum-1 enabled time view invariant and updates NavRailBar',
      (WidgetTester tester) async {
    await pumpWorkspace(tester);

    await tester.tap(find.byKey(const ValueKey<String>('nav_settings')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('setting_toggle_day')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey<String>('setting_toggle_month')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('setting_toggle_year')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('nav_day')), findsNothing);
    expect(find.byKey(const ValueKey<String>('nav_month')), findsNothing);
    expect(find.byKey(const ValueKey<String>('nav_year')), findsNothing);
    expect(find.byKey(const ValueKey<String>('nav_week')), findsOneWidget);
    expect(find.text('至少保留一个时间尺度视图开启'), findsOneWidget);

    // Attempting to turn off the final Week view is blocked
    await tester.tap(find.byKey(const ValueKey<String>('setting_toggle_week')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('nav_week')), findsOneWidget);
  });

  testWidgets(
      'Settings JSON backup exports tasks & restores cleanly into an empty database',
      (WidgetTester tester) async {
    final _FakeBackupFileService sharedFiles = _FakeBackupFileService()
      ..nextSavePath = 'D:/backups/plantree_test.json'
      ..nextOpenPath = 'D:/backups/plantree_test.json';

    final env1 = await pumpWorkspace(
      tester,
      backupFiles: sharedFiles,
      seed: (LocalTaskRepository tasks, LocalSettingsRepository _) async {
        final TaskItem year = await tasks.createTask(
          const CreateTaskInput(
            title: '导出测试年目标',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
        await tasks.createTask(
          CreateTaskInput(
            title: '导出测试日任务',
            granularity: Granularity.day,
            periodKey: '2026-11-30',
            parentId: year.id,
          ),
        );
        final TaskItem deleted = await tasks.createTask(
          const CreateTaskInput(
            title: '已删除历史任务',
            granularity: Granularity.day,
            periodKey: '2026-11-29',
          ),
        );
        await tasks.softDeleteTask(deleted.id);
      },
    );

    await tester.tap(find.byKey(const ValueKey<String>('nav_settings')));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('settings_export_json_button')),
    );
    await tester.pumpAndSettle();

    expect(sharedFiles.files.containsKey('D:/backups/plantree_test.json'), isTrue);
    final Map<String, dynamic> decoded = jsonDecode(
      sharedFiles.files['D:/backups/plantree_test.json']!,
    ) as Map<String, dynamic>;
    expect(decoded['format_version'], 1);
    final List<dynamic> exportedTasks = decoded['tasks'] as List<dynamic>;
    expect(exportedTasks.length, 3);
    for (final dynamic item in exportedTasks) {
      expect((item as Map<String, dynamic>).containsKey('notified_at'), isFalse);
    }

    // Restoring into a non-empty DB fails cleanly
    await tester.tap(
      find.byKey(const ValueKey<String>('settings_restore_json_button')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('空'), findsWidgets);

    // Tear down first app/db and mount a brand new empty DB to test restore
    await tester.pumpWidget(const SizedBox.shrink());
    await env1.db.close();

    final AppDatabase emptyDb = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await emptyDb.close();
    });

    final env2 = await pumpWorkspace(
      tester,
      existingDb: emptyDb,
      backupFiles: sharedFiles,
    );

    await tester.tap(find.byKey(const ValueKey<String>('nav_settings')));
    await tester.pumpAndSettle();

    // First verify invalid JSON rollback leaves DB empty
    sharedFiles.files['D:/backups/broken.json'] = '{not-valid-json';
    sharedFiles.nextOpenPath = 'D:/backups/broken.json';
    await tester.tap(
      find.byKey(const ValueKey<String>('settings_restore_json_button')),
    );
    await tester.pumpAndSettle();
    expect(await env2.taskRepo.getAllLive(), isEmpty);

    // Now restore the valid exported backup
    sharedFiles.nextOpenPath = 'D:/backups/plantree_test.json';
    await tester.tap(
      find.byKey(const ValueKey<String>('settings_restore_json_button')),
    );
    await tester.pumpAndSettle();

    final List<TaskItem> restoredLive = await env2.taskRepo.getAllLive();
    expect(restoredLive.length, 2);
    final TaskItem restoredYear = restoredLive.firstWhere(
      (TaskItem t) => t.granularity == Granularity.year,
    );
    final TaskItem restoredDay = restoredLive.firstWhere(
      (TaskItem t) => t.granularity == Granularity.day,
    );
    expect(restoredDay.parentId, restoredYear.id);
  });

  testWidgets(
      'Settings launch-at-startup switch syncs OS service and leaves DB clean on OS error',
      (WidgetTester tester) async {
    final _FakeStartupLaunchService fakeStartup = _FakeStartupLaunchService();
    final env = await pumpWorkspace(
      tester,
      startupService: fakeStartup,
    );

    await tester.tap(find.byKey(const ValueKey<String>('nav_settings')));
    await tester.pumpAndSettle();

    final Finder autostartToggle = find.byKey(
      const ValueKey<String>('setting_toggle_launch_at_startup'),
    );
    await tester.ensureVisible(autostartToggle);
    await tester.tap(autostartToggle);
    await tester.pumpAndSettle();

    expect(fakeStartup.enabled, isTrue);
    expect((await env.settingsRepo.getSettings()).launchAtStartupEnabled, isTrue);

    // Simulate OS failure when disabling -> DB stays consistent with OS
    fakeStartup.shouldFail = true;
    await tester.tap(autostartToggle);
    await tester.pumpAndSettle();

    expect(find.textContaining('注册表写入被拒绝'), findsOneWidget);
    expect((await env.settingsRepo.getSettings()).launchAtStartupEnabled, isTrue);
  });

  Future<void> rightClickTree(WidgetTester tester, Offset point) async {
    await tester.tapAt(
      point,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Tree graph blank menu creates four root types from the selected date',
    (WidgetTester tester) async {
      final env = await pumpWorkspace(tester);
      await env.settingsRepo.setViewEnabled(Granularity.week, false);
      workspaceContainer(tester)
          .read(selectedDateProvider.notifier)
          .selectDate(DateTime(2027, 1, 1));
      await showTreeComponent(tester, const TreeReviewView());
      expect(find.text('暂无符合条件的任务节点'), findsOneWidget);

      // The first click is on the empty tree. Subsequent clicks are on the
      // canvas, near the right edge so the menu must open to the left.
      final blank = tester.getBottomRight(find.byKey(const ValueKey('create_task_button'))) +
          const Offset(-8, 64);
      const periods = <Granularity, String>{
        Granularity.year: '2027',
        Granularity.month: '2027-01',
        Granularity.week: '2026-W53',
        Granularity.day: '2027-01-01',
      };
      final menu = find.byKey(const ValueKey('instant_context_menu'));
      for (final entry in periods.entries) {
        await rightClickTree(tester, blank);
        expect(tester.getRect(menu).right, lessThanOrEqualTo(blank.dx));
        final items = find.descendant(of: menu, matching: find.byType(Text));
        expect(
          tester.widgetList<Text>(items).map((text) => text.data),
          ['新建年任务', '新建月任务', '新建周任务', '新建日任务'],
        );
        await tester.tap(find.text('新建${entry.key.label}任务'));
        await tester.pumpAndSettle();
        expect(menu, findsNothing);
        final title = '跨年${entry.key.label}计划';
        await tester.enterText(find.byKey(const ValueKey('editor_title_input')), title);
        await tester.tap(find.byKey(const ValueKey('editor_save_button')));
        await tester.pumpAndSettle();

        final tasks = await env.taskRepo.getAllLive();
        final created = tasks.singleWhere((task) => task.title == title);
        expect(created.granularity, entry.key);
        expect(created.periodKey, entry.value);
        expect(created.parentId, isNull);
        expect(find.byKey(ValueKey('graph_node_${created.id}')), findsOneWidget);
      }
      expect(await env.taskRepo.getAllLive(), hasLength(4));
      expect(find.text('视图已隐藏'), findsOneWidget);
    },
  );

  testWidgets(
    'Tree hint, hidden badges and blank menu fit the minimum desktop window',
    (WidgetTester tester) async {
      final env = await pumpWorkspace(tester);
      await env.settingsRepo.setViewEnabled(Granularity.week, false);
      final week = await env.taskRepo.createTask(const CreateTaskInput(
        title: '跨年周计划', granularity: Granularity.week, periodKey: '2026-W53',
      ));
      await env.taskRepo.createTask(CreateTaskInput(
        title: '整理笔记',
        granularity: Granularity.day,
        periodKey: '2027-01-01',
        parentId: week.id,
      ));
      await showTreeComponent(tester, const TreeReviewView());
      tester.view.physicalSize = const Size(900, 620);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();

      final hint = tester.getRect(find.byType(TreeCanvasHintPill));
      final controls = tester.getRect(find.byKey(const ValueKey('tree_canvas_controls')));
      expect(find.text('空白处右键新建'), findsOneWidget);
      expect(hint.right, lessThan(controls.left));
      expect(find.text('视图已隐藏'), findsOneWidget);
      final point = controls.topRight - const Offset(4, 24);
      await rightClickTree(tester, point);
      final menu = tester.getRect(find.byKey(const ValueKey('instant_context_menu')));
      expect(menu.bottomRight, point);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Tree graph keeps blank clicks separate from panning, controls and list mode',
    (WidgetTester tester) async {
      final env = await pumpWorkspace(tester);
      final root = await env.taskRepo.createTask(const CreateTaskInput(
        title: '年度计划', granularity: Granularity.year, periodKey: '2026',
      ));
      await showTreeComponent(tester, const TreeReviewView());
      final menu = find.byKey(const ValueKey('instant_context_menu'));
      final node = find.byKey(ValueKey('graph_node_${root.id}'));
      final blank = tester.getCenter(find.byKey(const ValueKey('tree_graph_pan_surface')));
      await tester.tapAt(blank);
      await tester.pumpAndSettle();
      expect(menu, findsNothing);
      await rightClickTree(tester, tester.getCenter(find.byKey(const ValueKey('tree_reset_zoom'))));
      expect(menu, findsNothing);

      final before = tester.getTopLeft(node);
      final drag = await tester.startGesture(
        blank,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      const delta = Offset(46, 25);
      await drag.moveBy(delta);
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(node), before + delta);
      expect(menu, findsNothing);

      await rightClickTree(tester, blank);
      expect(tester.getTopLeft(menu), blank);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(menu, findsNothing);

      await tester.tap(find.byKey(const ValueKey('tree_orientation_toggle')));
      await tester.pumpAndSettle();
      await rightClickTree(tester, blank);
      await tester.tap(find.text('新建日任务'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('editor_cancel_button')));
      await tester.pumpAndSettle();
      expect(await env.taskRepo.getAllLive(), hasLength(1));

      await tester.tap(find.byKey(const ValueKey('tree_mode_list')));
      await tester.pumpAndSettle();
      await rightClickTree(tester, blank);
      expect(menu, findsNothing);
      await tester.tap(find.byKey(const ValueKey('tree_filter_linkedOnly')));
      await tester.pumpAndSettle();
      expect(find.text('暂无符合条件的任务节点'), findsOneWidget);
      await rightClickTree(tester, blank);
      expect(menu, findsNothing);
      await tester.tap(find.byKey(const ValueKey('tree_mode_graph')));
      await tester.pumpAndSettle();
      await rightClickTree(tester, blank);
      expect(find.text('新建周任务'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(menu, findsNothing);
      expect(await env.taskRepo.getAllLive(), hasLength(1));
    },
  );

  testWidgets(
      'Tree Overview switches between visual Tree Graph (click-to-collapse + orientation) and List view with right-click menus',
      (WidgetTester tester) async {
    late TaskItem yearTask;
    late TaskItem monthTask;
    late TaskItem dayTask;

    await pumpWorkspace(
      tester,
      seed: (LocalTaskRepository tasks, LocalSettingsRepository _) async {
        yearTask = await tasks.createTask(
          const CreateTaskInput(
            title: '2026 年度规划根',
            granularity: Granularity.year,
            periodKey: '2026',
          ),
        );
        monthTask = await tasks.createTask(
          CreateTaskInput(
            title: '十一月目标节点',
            granularity: Granularity.month,
            periodKey: '2026-11',
            parentId: yearTask.id,
          ),
        );
        dayTask = await tasks.createTask(
          CreateTaskInput(
            title: '当日叶子任务',
            granularity: Granularity.day,
            periodKey: '2026-11-30',
            parentId: monthTask.id,
          ),
        );
      },
    );

    // Open Tree Overview -> defaults to visual Tree Graph mode
    await showTreeComponent(tester, const TreeReviewView());

    expect(find.byKey(const ValueKey<String>('tree_graph_canvas')), findsOneWidget);
    expect(find.byKey(ValueKey<String>('graph_node_${yearTask.id}')), findsOneWidget);
    expect(find.byKey(ValueKey<String>('graph_node_${monthTask.id}')), findsOneWidget);
    expect(find.byKey(ValueKey<String>('graph_node_${dayTask.id}')), findsOneWidget);

    // Clicking parent node collapses its entire subtree & shows +2 badge
    await tester.tap(find.byKey(ValueKey<String>('graph_node_${yearTask.id}')));
    await tester.pumpAndSettle();

    expect(find.byKey(ValueKey<String>('graph_node_${monthTask.id}')), findsNothing);
    expect(find.byKey(ValueKey<String>('graph_node_${dayTask.id}')), findsNothing);
    expect(find.text('+2'), findsOneWidget);

    // Clicking parent node again re-expands its subtree
    await tester.tap(find.byKey(ValueKey<String>('graph_node_${yearTask.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey<String>('graph_node_${dayTask.id}')), findsOneWidget);

    // Toggle horizontal -> vertical orientation cleanly
    expect(find.text('横向树'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('tree_orientation_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('纵向树'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Right-click graph leaf node opens instant menu on a single frame (0ms)
    await tester.tap(
      find.byKey(ValueKey<String>('graph_node_${dayTask.id}')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey<String>('instant_context_menu')),
      findsOneWidget,
    );
    expect(find.text('编辑任务'), findsOneWidget);
    expect(find.text('重新挂载父任务…'), findsOneWidget);
    expect(find.text('新建年任务'), findsNothing);
    expect(find.text('删除任务'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    // Switch to classic List view and verify list collapse toggle works too
    await tester.tap(find.byKey(const ValueKey<String>('tree_mode_list')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('tree_list_view')), findsOneWidget);
    expect(find.byKey(ValueKey<String>('overview_node_${dayTask.id}')), findsOneWidget);

    await tester.tap(find.byKey(ValueKey<String>('list_node_toggle_${yearTask.id}')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey<String>('overview_node_${dayTask.id}')), findsNothing);

    // Switch back to visual Tree Graph mode
    await tester.tap(find.byKey(const ValueKey<String>('tree_mode_graph')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('tree_graph_canvas')), findsOneWidget);
  });

  testWidgets(
    'Cross-month Week View highlights month boundary and Week/Month/Year nav pills distinguish current vs other periods',
    (WidgetTester tester) async {
      await pumpWorkspace(tester);

      // Week View on 2026-W49 (11/30–12/06) -> shows 12月 boundary pill on 2026-12-01.
      await tester.tap(find.byKey(const ValueKey<String>('nav_week')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('week_month_boundary_2026-12-01')),
        findsOneWidget,
      );
      expect(find.text('12月'), findsOneWidget);
      expect(find.text('本周目标 (0)'), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsNothing);

      // Next week -> undo return button + dynamic goal title.
      await tester.tap(find.byKey(const ValueKey<String>('nav_next_period')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.undo_rounded), findsOneWidget);
      expect(find.text('当周目标 (0)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('nav_today_period')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.undo_rounded), findsNothing);

      // Month View current vs next month.
      await tester.tap(find.byKey(const ValueKey<String>('nav_month')));
      await tester.pumpAndSettle();
      expect(find.text('本月目标 (0)'), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsNothing);
      await tester.tap(find.byKey(const ValueKey<String>('nav_next_period')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.undo_rounded), findsOneWidget);
      expect(find.text('12月目标 (0)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('nav_today_period')));
      await tester.pumpAndSettle();

      // Year View current vs next year.
      await tester.tap(find.byKey(const ValueKey<String>('nav_year')));
      await tester.pumpAndSettle();
      expect(find.text('今年目标 (0)'), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsNothing);
      await tester.tap(find.byKey(const ValueKey<String>('nav_next_period')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.undo_rounded), findsOneWidget);
      expect(find.text('2027年目标 (0)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('nav_today_period')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.undo_rounded), findsNothing);
    },
  );

  testWidgets(
    'Tree Graph supports mind-map drag reparenting with auto-expand, Undo, detach-to-root, week tooltip, and rejects illegal drops',
    (WidgetTester tester) async {
      late TaskItem yearA;
      late TaskItem yearB;
      late TaskItem monthA;
      late TaskItem weekB;
      late TaskItem dayA;

      final env = await pumpWorkspace(
        tester,
        seed: (LocalTaskRepository tasks, LocalSettingsRepository _) async {
          yearA = await tasks.createTask(
            const CreateTaskInput(title: '年度主线 A', granularity: Granularity.year, periodKey: '2026'),
          );
          yearB = await tasks.createTask(
            const CreateTaskInput(title: '年度主线 B', granularity: Granularity.year, periodKey: '2026'),
          );
          monthA = await tasks.createTask(
            CreateTaskInput(title: '十一月模块 A', granularity: Granularity.month, periodKey: '2026-11', parentId: yearA.id),
          );
          weekB = await tasks.createTask(
            CreateTaskInput(title: '跨月周任务 B', granularity: Granularity.week, periodKey: '2026-W49', parentId: yearB.id),
          );
          dayA = await tasks.createTask(
            CreateTaskInput(title: '待改挂日任务', granularity: Granularity.day, periodKey: '2026-11-30', parentId: monthA.id),
          );
        },
      );

      await showTreeComponent(tester, const TreeReviewView());

      // Week node badge exposes Monday–Sunday date tooltip.
      final Tooltip weekTip = tester.widget<Tooltip>(
        find.ancestor(
          of: find.text('周 · 2026-W49'),
          matching: find.byType(Tooltip),
        ).first,
      );
      expect(weekTip.message, '2026-W49 · 11/30–12/06');

      // Collapse yearB first to verify dropping onto a collapsed parent auto-expands it.
      await tester.tap(find.byKey(ValueKey<String>('graph_node_${yearB.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey<String>('graph_node_${weekB.id}')), findsNothing);

      // Drag dayA onto collapsed yearB using a REAL Windows mouse with small
      // 3px incremental steps (regresses InteractiveViewer 2px mouse-slop hijack).
      final Offset dayStart = tester.getCenter(find.byKey(ValueKey<String>('graph_node_${dayA.id}')));
      final Offset yearBTarget = tester.getCenter(find.byKey(ValueKey<String>('graph_node_${yearB.id}')));
      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        pointer: 777,
      );
      await mouse.addPointer(location: dayStart);
      await tester.pump();
      await mouse.down(dayStart);
      await tester.pump();
      await mouse.moveTo(dayStart + const Offset(3, 0));
      await tester.pump();
      await mouse.moveTo(dayStart + const Offset(6, 0));
      await tester.pump();
      await mouse.moveTo(dayStart + const Offset(12, 0));
      await tester.pump();
      await mouse.moveTo(yearBTarget);
      await tester.pump();
      await mouse.up();
      await tester.pumpAndSettle();

      expect((await env.taskRepo.getById(dayA.id))?.parentId, yearB.id);
      expect(find.byKey(ValueKey<String>('graph_node_${weekB.id}')), findsOneWidget);
      expect(find.text('撤销'), findsOneWidget);

      // Click Undo -> restores dayA back under monthA.
      await tester.tap(find.text('撤销'));
      await tester.pumpAndSettle();
      expect((await env.taskRepo.getById(dayA.id))?.parentId, monthA.id);

      // Drag dayA up to the detach-to-root drop zone with mouse -> standalone root.
      final Offset dayStart2 = tester.getCenter(find.byKey(ValueKey<String>('graph_node_${dayA.id}')));
      await mouse.moveTo(dayStart2);
      await tester.pump();
      await mouse.down(dayStart2);
      await tester.pump();
      await mouse.moveTo(dayStart2 + const Offset(0, -4));
      await tester.pump();
      await mouse.moveTo(dayStart2 + const Offset(0, -14));
      await tester.pump();
      final Finder detachZone = find.byKey(const ValueKey<String>('tree_detach_root_drop_zone'));
      expect(detachZone, findsOneWidget);
      await mouse.moveTo(tester.getCenter(detachZone));
      await tester.pump();
      await mouse.up();
      await tester.pumpAndSettle();
      expect((await env.taskRepo.getById(dayA.id))?.parentId, isNull);

      // Right-click drag starting ON a node card pans canvas without opening context menu.
      await mouse.removePointer();
      final Offset yearABeforeRightPan = tester.getTopLeft(find.byKey(ValueKey<String>('graph_node_${yearA.id}')));
      final Offset yearACenter = tester.getCenter(find.byKey(ValueKey<String>('graph_node_${yearA.id}')));
      final TestGesture rightMouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await rightMouse.addPointer(location: yearACenter);
      await tester.pump();
      await rightMouse.down(yearACenter);
      await tester.pump();
      await rightMouse.moveTo(yearACenter + const Offset(50, 30));
      await tester.pump();
      await rightMouse.up();
      await tester.pumpAndSettle();
      final Offset yearAAfterRightPan = tester.getTopLeft(find.byKey(ValueKey<String>('graph_node_${yearA.id}')));
      expect(yearAAfterRightPan.dx, greaterThan(yearABeforeRightPan.dx + 30));
      expect(find.text('编辑任务'), findsNothing);

      // Stationary right-click on a node card still opens context menu cleanly.
      await tester.pump(const Duration(milliseconds: 200));
      final Offset yearACenter2 = tester.getCenter(find.byKey(ValueKey<String>('graph_node_${yearA.id}')));
      await rightMouse.moveTo(yearACenter2);
      await tester.pump();
      await rightMouse.down(yearACenter2);
      await tester.pump();
      await rightMouse.up();
      await tester.pumpAndSettle();
      expect(find.text('编辑任务'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await rightMouse.removePointer();

      // Auto-edge pan while dragging a node near viewport right edge + mid-drag
      // right-click pan without cancelling the drag!
      final Offset dayStartEdge = tester.getCenter(find.byKey(ValueKey<String>('graph_node_${dayA.id}')));
      final Rect canvasRect = tester.getRect(find.byKey(const ValueKey<String>('tree_graph_canvas')));
      final Offset yearABeforeEdge = tester.getTopLeft(find.byKey(ValueKey<String>('graph_node_${yearA.id}')));
      await mouse.addPointer(location: dayStartEdge);
      await tester.pump();
      await mouse.down(dayStartEdge);
      await tester.pump();
      await mouse.moveTo(dayStartEdge + const Offset(14, 0));
      await tester.pump();
      // Hold near the right edge so 60fps edge auto-scroll shifts canvas left.
      await mouse.moveTo(Offset(canvasRect.right - 12, canvasRect.center.dy));
      await tester.pump(const Duration(milliseconds: 160));
      final Offset yearAAfterEdge = tester.getTopLeft(find.byKey(ValueKey<String>('graph_node_${yearA.id}')));
      expect(yearAAfterEdge.dx, lessThan(yearABeforeEdge.dx - 20));
      // Mid-drag right-click move pans canvas right without cancelling left-drag.
      await tester.sendEventToBinding(
        PointerMoveEvent(
          pointer: 777,
          kind: PointerDeviceKind.mouse,
          buttons: kPrimaryMouseButton | kSecondaryMouseButton,
          position: Offset(canvasRect.center.dx, canvasRect.center.dy),
          delta: const Offset(45, 0),
        ),
      );
      await tester.pump();
      final Offset yearAAfterMidRight = tester.getTopLeft(find.byKey(ValueKey<String>('graph_node_${yearA.id}')));
      expect(yearAAfterMidRight.dx, greaterThan(yearAAfterEdge.dx + 20));
      // Finish dropping dayA onto weekB to confirm drag stayed alive!
      final Offset weekBTarget = tester.getCenter(find.byKey(ValueKey<String>('graph_node_${weekB.id}')));
      await mouse.moveTo(weekBTarget);
      await tester.pump();
      await mouse.up();
      await tester.pumpAndSettle();
      expect((await env.taskRepo.getById(dayA.id))?.parentId, weekB.id);

      // Reset zoom/pan and detach dayA back to null for subsequent checks.
      await tester.tap(find.byKey(const ValueKey<String>('tree_reset_zoom')));
      await tester.pumpAndSettle();
      await env.taskRepo.reparentTask(taskId: dayA.id, newParentId: null);
      await tester.pumpAndSettle();

      // Blank canvas left-mouse drag also still pans smoothly.
      final Offset yearABeforePan = tester.getTopLeft(find.byKey(ValueKey<String>('graph_node_${yearA.id}')));
      final Offset blankPoint = Offset(canvasRect.right - 40, canvasRect.top + 40);
      await mouse.moveTo(blankPoint);
      await tester.pump();
      await mouse.down(blankPoint);
      await tester.pump();
      await mouse.moveTo(blankPoint + const Offset(60, 40));
      await tester.pump();
      await mouse.up();
      await tester.pumpAndSettle();
      final Offset yearAAfterPan = tester.getTopLeft(find.byKey(ValueKey<String>('graph_node_${yearA.id}')));
      expect(yearAAfterPan.dx, greaterThan(yearABeforePan.dx + 20));

      // Attempt illegal drag: monthA onto finer dayA -> rejected cleanly.
      final Offset monthStart = tester.getCenter(find.byKey(ValueKey<String>('graph_node_${monthA.id}')));
      final Offset dayTarget = tester.getCenter(find.byKey(ValueKey<String>('graph_node_${dayA.id}')));
      await mouse.moveTo(monthStart);
      await tester.pump();
      await mouse.down(monthStart);
      await tester.pump();
      await mouse.moveTo(monthStart + const Offset(12, 0));
      await tester.pump();
      await mouse.moveTo(dayTarget);
      await tester.pump();
      await mouse.up();
      await tester.pumpAndSettle();
      expect((await env.taskRepo.getById(monthA.id))?.parentId, yearA.id);

      // Switch to List View and verify mouse drag-to-reparent works there too.
      await tester.tap(find.byKey(const ValueKey<String>('tree_mode_list')));
      await tester.pumpAndSettle();
      final Offset listDayStart = tester.getCenter(find.byKey(ValueKey<String>('overview_node_${dayA.id}')));
      final Offset listWeekTarget = tester.getCenter(find.byKey(ValueKey<String>('overview_node_${weekB.id}')));
      await mouse.moveTo(listDayStart);
      await tester.pump();
      await mouse.down(listDayStart);
      await tester.pump();
      await mouse.moveTo(listDayStart + const Offset(12, 0));
      await tester.pump();
      await mouse.moveTo(listWeekTarget);
      await tester.pump();
      await mouse.up();
      await tester.pumpAndSettle();
      expect((await env.taskRepo.getById(dayA.id))?.parentId, weekB.id);

      await env.taskRepo.reparentTask(taskId: dayA.id, newParentId: yearA.id);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('snackbar_action_button')));
      await tester.pumpAndSettle();
      expect((await env.taskRepo.getById(dayA.id))?.parentId, yearA.id);
      expect(find.textContaining('上级目标已变化'), findsOneWidget);

      await mouse.removePointer();
      expect(tester.takeException(), isNull);
    },
  );
}
