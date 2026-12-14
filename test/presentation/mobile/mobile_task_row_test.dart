import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/core/theme/app_tokens.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/presentation/mobile/mobile_task_row.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';
import 'package:plantree/presentation/widgets/task_color_mark.dart';

TaskItem _task({
  TaskStatus status = TaskStatus.todo,
  String periodKey = '2026-12-01',
  String? parentId,
}) => TaskItem(
  id: 'task',
  title: '移动任务',
  note: '  单行备注预览  ',
  parentId: parentId,
  granularity: Granularity.day,
  periodKey: periodKey,
  originalPeriodKey: periodKey,
  startMinute: 540,
  endMinute: 570,
  remindOffsetMinutes: 10,
  status: status,
  createdAtUtcMs: 1000,
  updatedAtUtcMs: 1000,
);

Future<void> _pumpRow(
  WidgetTester tester,
  TaskItem task, {
  TaskItem? parent,
  bool viewHidden = false,
  bool showPeriod = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        liveTasksByIdProvider.overrideWithValue(
          parent == null
              ? const <String, TaskItem>{}
              : <String, TaskItem>{parent.id: parent},
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.crispLight(),
        home: Scaffold(
          body: MobileTaskRow(
            task: task,
            anchorDate: DateTime(2026, 12, 2),
            today: DateTime(2026, 12, 2),
            showPeriod: showPeriod,
            viewHidden: viewHidden,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  Finder key(String value) => find.byKey(ValueKey<String>(value));

  testWidgets(
    'touch menu keeps real reminder detail and neutral deferral history',
    (tester) async {
      final task = _task(periodKey: '2026-12-02')
          .copyWith(deferCount: 3, color: TaskColor.blue);
      await _pumpRow(tester, task);
      expect(find.bySemanticsLabel('完成任务，移动任务'), findsOneWidget);
      final summary = tester.getSemantics(key('mobile_task_edit_task')).label;
      expect(summary, contains('移动任务'));
      expect(summary, contains('09:00–09:30'));
      expect(summary, contains('顺延 3 次'));
      expect(find.text('逾期'), findsNothing);
      await tester.longPress(key('mobile_task_edit_task'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('09:00–09:30 · 提前 10 分钟提醒 · 顺延 3 次'),
        findsOneWidget,
      );
      expect(key('mobile_task_action_add_child'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('touch row shows note, independent badges, and 48px targets', (
    WidgetTester tester,
  ) async {
    const TaskItem parent = TaskItem(
      id: 'parent',
      title: '月度目标',
      granularity: Granularity.month,
      periodKey: '2026-12',
      originalPeriodKey: '2026-12',
      createdAtUtcMs: 1000,
      updatedAtUtcMs: 1000,
    );
    await _pumpRow(tester, _task(parentId: parent.id), parent: parent);

    final Text title = tester.widget<Text>(find.text('移动任务'));
    expect(title.style?.color, AppTokens.crispLight.semanticOverdue);
    expect(title.maxLines, 2);
    expect(find.text('单行备注预览'), findsOneWidget);
    expect(find.textContaining('月度目标'), findsOneWidget);
    expect(find.text('日 · 2026-12-01'), findsOneWidget);
    expect(find.text('09:00–09:30'), findsOneWidget);
    expect(find.text('提醒'), findsOneWidget);
    expect(find.text('逾期'), findsOneWidget);
    expect(tester.getSize(key('mobile_task_status_task')).height, 48);
    expect(tester.getSize(key('mobile_task_status_task')).width, 48);
    expect(tester.getSize(key('mobile_task_menu_task')).height, 48);
    expect(tester.getSize(key('mobile_task_menu_task')).width, 48);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a short task fits one touch row while a long title keeps two lines',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final TaskItem short = _task(periodKey: '2026-12-02').copyWith(
        note: null,
        startMinute: null,
        endMinute: null,
        remindOffsetMinutes: null,
      );
      await _pumpRow(tester, short, showPeriod: false);
      final Finder edit = key('mobile_task_edit_task');
      expect(tester.getSize(edit).height, 48);
      final double lineHeight = tester.getSize(find.text(short.title)).height;
      final TaskItem long = short.copyWith(
        title: '向团队汇报项目进展并核对上线前最后一轮验收清单',
        color: TaskColor.blue,
      );
      for (final String? note in <String?>[null, '  ', '明天前完成']) {
        await _pumpRow(tester, long.copyWith(note: note), showPeriod: false);
        expect(tester.widget<Text>(find.text(long.title)).maxLines, 2);
        expect(
          tester.getSize(find.text(long.title)).height,
          greaterThan(lineHeight),
        );
        expect(
          tester.widget<TaskColorMark>(find.byType(TaskColorMark)).color,
          TaskColor.blue,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('hidden views keep their distinct muted label even when done', (
    WidgetTester tester,
  ) async {
    for (final TaskStatus status in TaskStatus.values) {
      await _pumpRow(tester, _task(status: status), viewHidden: true);
      final Text title = tester.widget<Text>(find.text('移动任务'));
      expect(title.style?.color, AppTokens.crispLight.textMuted);
      expect(find.text('视图已隐藏'), findsOneWidget);
    }
  });

  testWidgets(
    'done and cancelled rows share secondary line-through treatment',
    (WidgetTester tester) async {
      for (final TaskStatus status in <TaskStatus>[
        TaskStatus.done,
        TaskStatus.cancelled,
      ]) {
        await _pumpRow(tester, _task(status: status));
        final Text title = tester.widget<Text>(find.text('移动任务'));
        expect(title.style?.color, AppTokens.crispLight.textSecondary);
        expect(title.style?.decoration, TextDecoration.lineThrough);
      }

      final GestureDetector cancelledStatus = tester.widget<GestureDetector>(
        key('mobile_task_status_task'),
      );
      expect(cancelledStatus.onTap, isNull);
      expect(find.text('已取消'), findsOneWidget);
    },
  );
}
