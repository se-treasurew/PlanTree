import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/core/theme/app_tokens.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/presentation/widgets/task_text_content.dart';

TaskItem _task({
  TaskStatus status = TaskStatus.todo,
  String? note,
  String? parentId,
  bool scheduled = false,
}) => TaskItem(
  id: 'task',
  title: '任务标题',
  note: note,
  parentId: parentId,
  granularity: Granularity.day,
  periodKey: '2026-12-02',
  originalPeriodKey: '2026-12-02',
  startMinute: scheduled ? 540 : null,
  endMinute: scheduled ? 570 : null,
  remindOffsetMinutes: scheduled ? 10 : null,
  status: status,
  createdAtUtcMs: 1000,
  updatedAtUtcMs: 1000,
);

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.crispLight(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets(
    'desktop defaults retain note and core badges without touch extras',
    (WidgetTester tester) async {
      const TaskItem parent = TaskItem(
        id: 'parent',
        title: '月度目标',
        granularity: Granularity.month,
        periodKey: '2026-12',
        originalPeriodKey: '2026-12',
        createdAtUtcMs: 1000,
        updatedAtUtcMs: 1000,
      );
      await _pump(
        tester,
        TaskTextContent(
          task: _task(note: '备注内容', parentId: parent.id, scheduled: true),
          parentTask: parent,
          isOverdue: true,
        ),
      );

      final Text title = tester.widget<Text>(find.text('任务标题'));
      expect(title.style?.color, AppTokens.crispLight.semanticOverdue);
      expect(title.style?.decoration, TextDecoration.none);
      expect(find.text('备注内容'), findsOneWidget);
      expect(find.text('09:00–09:30'), findsOneWidget);
      expect(find.textContaining('月度目标'), findsOneWidget);
      expect(find.text('提醒'), findsNothing);
      expect(find.text('逾期'), findsNothing);
      expect(find.text('日 · 2026-12-02'), findsNothing);
    },
  );

  testWidgets('finished and hidden states keep distinct muted semantics', (
    WidgetTester tester,
  ) async {
    for (final TaskStatus status in <TaskStatus>[
      TaskStatus.done,
      TaskStatus.cancelled,
    ]) {
      await _pump(
        tester,
        TaskTextContent(task: _task(status: status), isOverdue: true),
      );
      final Text title = tester.widget<Text>(find.text('任务标题'));
      expect(title.style?.color, AppTokens.crispLight.textMuted);
      expect(title.style?.decoration, TextDecoration.lineThrough);
    }

    await _pump(
      tester,
      TaskTextContent(task: _task(), isOverdue: true, viewHidden: true),
    );
    final Text hiddenTitle = tester.widget<Text>(find.text('任务标题'));
    expect(hiddenTitle.style?.color, AppTokens.crispLight.textMuted);
    expect(hiddenTitle.style?.decoration, TextDecoration.none);
    expect(find.text('视图已隐藏'), findsOneWidget);
  });
}
