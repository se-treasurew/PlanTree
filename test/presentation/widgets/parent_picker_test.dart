import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/presentation/widgets/reparent_task_dialog.dart';
import 'package:plantree/presentation/widgets/task_editor_dialog.dart';

TaskItem _sampleTask({
  required String id,
  required String title,
  required Granularity granularity,
  required String periodKey,
  String? parentId,
  TaskStatus status = TaskStatus.todo,
}) {
  return TaskItem(
    id: id,
    title: title,
    parentId: parentId,
    granularity: granularity,
    periodKey: periodKey,
    originalPeriodKey: periodKey,
    status: status,
    sortOrder: 0.0,
    createdAtUtcMs: 1000,
    updatedAtUtcMs: 1000,
    completedAtUtcMs: status == TaskStatus.done ? 2000 : null,
  );
}

List<TaskItem> _buildSamplePool() => <TaskItem>[
      _sampleTask(id: 'week_cur', title: '本周核心冲刺', granularity: Granularity.week, periodKey: '2026-W49'),
      _sampleTask(id: 'month_cur', title: '十二月版本发布', granularity: Granularity.month, periodKey: '2026-12'),
      _sampleTask(id: 'year_cur', title: '年度产品路线', granularity: Granularity.year, periodKey: '2026'),
      _sampleTask(id: 'week_next', title: '下周架构预研', granularity: Granularity.week, periodKey: '2026-W50'),
      _sampleTask(id: 'month_prev', title: '十一月收尾优化', granularity: Granularity.month, periodKey: '2026-11'),
      _sampleTask(id: 'week_done', title: '本周已完成目标', granularity: Granularity.week, periodKey: '2026-W49', status: TaskStatus.done),
    ];

void _testWindowsWidgets(
  String description,
  Future<void> Function(WidgetTester tester) callback,
) {
  testWidgets(
    description,
    callback,
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}

void main() {
  _testWindowsWidgets(
    'TaskEditorDialog parent selector defaults to current-period active parents, supports expand/search, and displays cross-period badge',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      TaskEditorResult? editorResult;
      final List<TaskItem> pool = _buildSamplePool();

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.crispLight(),
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) {
                return Center(
                  child: ElevatedButton(
                    key: const ValueKey<String>('open_editor_btn'),
                    onPressed: () async {
                      editorResult = await showTaskEditorDialog(
                        context,
                        anchorDate: DateTime(2026, 12, 1),
                        today: DateTime(2026, 12, 1),
                        allLiveTasks: pool,
                        initialGranularity: Granularity.day,
                        initialPeriodKey: '2026-12-01',
                      );
                    },
                    child: const Text('Open'),
                  ),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('open_editor_btn')));
      await tester.pumpAndSettle();

      // Default trigger shows focused current-period count.
      expect(find.text('无父任务（当前周期 3 项可选）'), findsOneWidget);

      // Open parent picker dialog.
      await tester.tap(find.byKey(const ValueKey<String>('editor_parent_dropdown')));
      await tester.pumpAndSettle();

      // Current-period TODO parents are visible immediately.
      expect(find.byKey(const ValueKey<String>('reparent_option_week_cur')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('reparent_option_month_cur')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('reparent_option_year_cur')), findsOneWidget);

      // Cross-period and finished parents stay collapsed behind toggle by default.
      expect(find.byKey(const ValueKey<String>('reparent_option_week_next')), findsNothing);
      expect(find.byKey(const ValueKey<String>('reparent_option_month_prev')), findsNothing);
      expect(find.byKey(const ValueKey<String>('reparent_option_week_done')), findsNothing);
      expect(find.text('显示其他周期与已完成 (3)'), findsOneWidget);

      // Expand toggle reveals cross-period & finished options with explicit pills.
      await tester.tap(find.byKey(const ValueKey<String>('parent_picker_toggle_others')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('reparent_option_week_next')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('reparent_option_month_prev')), findsOneWidget);
      expect(find.text('跨周期'), findsNWidgets(2));
      final Finder pickerScrollable = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey<String>('reparent_option_week_done')),
        80,
        scrollable: pickerScrollable,
      );
      expect(find.byKey(const ValueKey<String>('reparent_option_week_done')), findsOneWidget);
      expect(find.text('已完成'), findsOneWidget);

      // Collapse again, then find a cross-period parent directly via live search.
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey<String>('parent_picker_toggle_others')),
        -80,
        scrollable: pickerScrollable,
      );
      await tester.tap(find.byKey(const ValueKey<String>('parent_picker_toggle_others')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('reparent_option_week_next')), findsNothing);

      await tester.enterText(find.byKey(const ValueKey<String>('parent_picker_search')), '预研');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('reparent_option_week_next')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('reparent_option_week_cur')), findsNothing);

      // Select the cross-period parent -> editor row shows the 跨周期 badge.
      await tester.tap(find.byKey(const ValueKey<String>('reparent_option_week_next')));
      await tester.pumpAndSettle();
      expect(find.textContaining('下周架构预研'), findsOneWidget);
      expect(find.text('跨周期'), findsOneWidget);

      // Enter task title & submit.
      await tester.enterText(find.byKey(const ValueKey<String>('editor_title_input')), '跨周准备材料');
      await tester.tap(find.byKey(const ValueKey<String>('editor_save_button')));
      await tester.pumpAndSettle();

      expect(editorResult, isNotNull);
      expect(editorResult!.title, '跨周准备材料');
      expect(editorResult!.parentId, 'week_next');
      expect(tester.takeException(), isNull);
    },
  );

  _testWindowsWidgets(
    'showReparentTaskDialog pins currently bound cross-period parent and expands cleanly without duplicate keys',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      ReparentChoice? choice;
      final List<TaskItem> pool = _buildSamplePool();
      final TaskItem dayTask = _sampleTask(
        id: 'day_1',
        title: '收尾补丁',
        granularity: Granularity.day,
        periodKey: '2026-12-01',
        parentId: 'month_prev',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.crispLight(),
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) {
                return Center(
                  child: ElevatedButton(
                    key: const ValueKey<String>('open_reparent_btn'),
                    onPressed: () async {
                      choice = await showReparentTaskDialog(
                        context,
                        task: dayTask,
                        allLiveTasks: <TaskItem>[...pool, dayTask],
                      );
                    },
                    child: const Text('Reparent'),
                  ),
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey<String>('open_reparent_btn')));
      await tester.pumpAndSettle();

      // Currently bound cross-period parent is pinned at the top while other cross-period items stay hidden.
      expect(find.text('当前已关联'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('reparent_option_month_prev')), findsOneWidget);
      expect(find.text('跨周期'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('reparent_option_week_next')), findsNothing);

      // Expanding shows all others without duplicate keys (pinned section folds into full section).
      await tester.tap(find.byKey(const ValueKey<String>('parent_picker_toggle_others')));
      await tester.pumpAndSettle();
      expect(find.text('当前已关联'), findsNothing);
      expect(find.byKey(const ValueKey<String>('reparent_option_month_prev')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('reparent_option_week_next')), findsOneWidget);

      // Selecting standalone root detaches cleanly.
      await tester.tap(find.byKey(const ValueKey<String>('reparent_option_root')));
      await tester.pumpAndSettle();
      expect(choice, isNotNull);
      expect(choice!.parentId, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
