import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/presentation/mobile/mobile_day_list.dart';

TaskItem _task(
  String id,
  String title, {
  TaskStatus status = TaskStatus.todo,
  bool scheduled = false,
}) => TaskItem(
  id: id,
  title: title,
  granularity: Granularity.day,
  periodKey: '2026-12-02',
  originalPeriodKey: '2026-12-02',
  startMinute: scheduled ? 540 : null,
  endMinute: scheduled ? 570 : null,
  status: status,
  createdAtUtcMs: 1000,
  updatedAtUtcMs: 1000,
);

Future<void> _pumpList(
  WidgetTester tester,
  List<TaskItem> tasks, {
  required bool groupSchedule,
}) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.crispLight(),
      home: Scaffold(
        body: MobileDayList(
          day: '2026-12-02',
          all: tasks,
          scheduled: tasks.where((TaskItem task) => task.isScheduled).toList(),
          groupSchedule: groupSchedule,
          overdue: (_) => const SizedBox.shrink(),
          row: (TaskItem task) =>
              Text(task.title, key: ValueKey<String>('row_${task.id}')),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('scheduled grouping keeps finished tasks in their own section', (
    WidgetTester tester,
  ) async {
    final List<TaskItem> tasks = <TaskItem>[
      _task('todo', '待办任务'),
      _task('scheduled', '待办排期', scheduled: true),
      _task('done', '完成排期', status: TaskStatus.done, scheduled: true),
      _task('cancelled', '取消任务', status: TaskStatus.cancelled),
    ];
    await _pumpList(tester, tasks, groupSchedule: true);

    expect(find.text('待排期'), findsOneWidget);
    expect(find.text('已排期'), findsOneWidget);
    expect(find.text('1'), findsNWidgets(2));
    expect(find.text('已完成 / 已取消'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    for (final TaskItem task in tasks) {
      expect(find.byKey(ValueKey<String>('row_${task.id}')), findsOneWidget);
    }
    expect(
      tester.getTopLeft(find.text('完成排期')).dy,
      greaterThan(tester.getTopLeft(find.text('已完成 / 已取消')).dy),
    );
    expect(
      tester.getTopLeft(find.text('取消任务')).dy,
      greaterThan(tester.getTopLeft(find.text('已完成 / 已取消')).dy),
    );
  });

  testWidgets('plain list separates finished tasks without duplicating rows', (
    WidgetTester tester,
  ) async {
    await _pumpList(tester, <TaskItem>[
      _task('todo', '待办任务', scheduled: true),
      _task('done', '完成任务', status: TaskStatus.done),
    ], groupSchedule: false);

    expect(find.text('当日任务'), findsOneWidget);
    expect(find.text('已排期'), findsNothing);
    expect(find.text('已完成 / 已取消'), findsOneWidget);
    expect(find.text('1'), findsNWidgets(2));
    expect(find.byKey(const ValueKey<String>('row_todo')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('row_done')), findsOneWidget);
  });
}
