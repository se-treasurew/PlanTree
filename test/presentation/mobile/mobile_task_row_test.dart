import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/core/theme/app_tokens.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/presentation/mobile/mobile_task_row.dart';
import 'package:plantree/presentation/providers/day_view_providers.dart';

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
            showPeriod: true,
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

  testWidgets('done and cancelled rows share muted line-through treatment', (
    WidgetTester tester,
  ) async {
    for (final TaskStatus status in <TaskStatus>[
      TaskStatus.done,
      TaskStatus.cancelled,
    ]) {
      await _pumpRow(tester, _task(status: status));
      final Text title = tester.widget<Text>(find.text('移动任务'));
      expect(title.style?.color, AppTokens.crispLight.textMuted);
      expect(title.style?.decoration, TextDecoration.lineThrough);
    }

    final GestureDetector cancelledStatus = tester.widget<GestureDetector>(
      key('mobile_task_status_task'),
    );
    expect(cancelledStatus.onTap, isNull);
    expect(find.text('已取消'), findsOneWidget);
  });
}
