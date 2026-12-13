import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/core/theme/app_tokens.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_color.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/domain/services/timeline_layout_service.dart';
import 'package:plantree/presentation/views/day/day_timeline_pane.dart';
import 'package:plantree/presentation/views/day/timeline_task_card.dart';
import 'package:plantree/presentation/widgets/defer_badge.dart';

const TaskItem _task = TaskItem(
  id: 'a',
  title: '核对排期',
  granularity: Granularity.day,
  periodKey: '2026-11-30',
  originalPeriodKey: '2026-11-29',
  startMinute: 540,
  endMinute: 600,
  color: TaskColor.blue,
  deferCount: 2,
  createdAtUtcMs: 1,
  updatedAtUtcMs: 1,
);

Future<void> _pumpPane(
  WidgetTester tester,
  List<TaskItem> tasks, {
  double width = 520,
  ValueChanged<TaskItem>? onEdit,
  ValueChanged<TaskItem>? onTree,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.crispLight(),
      home: Scaffold(
        body: SizedBox(
          width: width,
          child: DayTimelinePane(
            scheduledTasks: tasks,
            layoutService: const TimelineLayoutService(),
            isToday: tasks.first.periodKey == '2026-11-30',
            localNow: DateTime(2026, 11, 30, 13),
            onScheduleTask: (_, _, _) {},
            onCreateScheduledSlot: (_, _) {},
            onEditTask: onEdit ?? (_) {},
            onOpenTree: onTree,
            onToggleDone: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  const AppTokens tokens = AppTokens.crispLight;
  Finder byKey(String key) => find.byKey(ValueKey<String>(key));
  Finder tooltip(String message) =>
      find.byWidgetPredicate((w) => w is Tooltip && w.message == message);
  testWidgets(
    'only a past TODO is overdue, independently of stripe and deferral',
    (tester) async {
      for (final (String period, TaskStatus status, bool overdue) in [
        ('2026-11-29', TaskStatus.todo, true),
        ('2026-11-29', TaskStatus.done, false),
        ('2026-11-29', TaskStatus.cancelled, false),
        ('2026-11-30', TaskStatus.todo, false),
        ('2026-12-01', TaskStatus.todo, false),
      ]) {
        final task = _task.copyWith(periodKey: period, status: status);
        await _pumpPane(tester, [task]);
        final card = tester.widget<TimelineTaskCard>(
          find.byType(TimelineTaskCard),
        );
        expect(card.isOverdue, overdue);
        expect(
          tester.widget<ColoredBox>(byKey('timeline_stripe_a')).color,
          tokens.taskColor(TaskColor.blue),
        );
        final title = tester.widget<Text>(find.text(task.title));
        expect(
          title.style!.color,
          overdue
              ? tokens.semanticOverdue
              : (task.isTodo ? tokens.textPrimary : tokens.textMuted),
        );
        final surface =
            tester
                    .widget<AnimatedContainer>(
                      find.descendant(
                        of: find.byType(TimelineTaskCard),
                        matching: find.byType(AnimatedContainer),
                      ),
                    )
                    .decoration!
                as BoxDecoration;
        expect(surface.color, task.isTodo ? tokens.bgSurface : tokens.bgCanvas);
        expect(
          surface.border!.top.color,
          overdue ? tokens.semanticOverdue : tokens.borderStrong,
        );
        expect(find.byType(DeferBadge), findsOneWidget);
        final statusText = overdue
            ? '，逾期'
            : (task.isTodo ? '' : '，${status.label}');
        final message = '核对排期，09:00–10:00，色标：蓝色$statusText，顺延 2 次';
        expect(tooltip(message), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(RegExp.escape(message))),
          findsOneWidget,
        );
      }
      await _pumpPane(tester, [_task.copyWith(color: null, deferCount: 0)]);
      expect(
        tester.widget<ColoredBox>(byKey('timeline_stripe_a')).color,
        tokens.textMuted,
      );
      expect(find.byType(DeferBadge), findsNothing);
    },
    variant: windows,
  );

  testWidgets(
    'narrow overlaps preserve complete descriptions through overview zoom',
    (tester) async {
      final tasks = List<TaskItem>.generate(
        3,
        (i) => _task.copyWith(id: 'item$i', title: '并排任务$i', endMinute: 555),
      );
      await _pumpPane(tester, tasks, width: 310, onTree: (_) {});
      const message = '并排任务0，09:00–09:15，色标：蓝色，顺延 2 次';
      expect(find.text('并排任务0'), findsOneWidget);
      expect(find.text('09:00–09:15'), findsNothing);
      expect(tooltip(message), findsOneWidget);
      for (int i = 0; i < 8; i++) {
        await tester.tap(byKey('day_timeline_zoom_out'));
        await tester.pumpAndSettle();
      }
      expect(
        tester
            .widget<TimelineTaskCard>(find.byType(TimelineTaskCard).first)
            .isMicro,
        isTrue,
      );
      expect(find.text('并排任务0'), findsNothing);
      expect(tooltip(message), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(RegExp.escape(message))),
        findsOneWidget,
      );
      await tester.tap(byKey('day_timeline_zoom_reset'));
      await tester.pumpAndSettle();
      expect(find.text('并排任务0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: windows,
  );

  testWidgets('dense overlaps keep every column positive in a narrow pane', (
    tester,
  ) async {
    final tasks = List<TaskItem>.generate(
      64,
      (i) => _task.copyWith(id: 'item$i'),
    );
    await _pumpPane(tester, tasks, width: 300);
    final rects =
        tasks
            .map((item) => tester.getRect(byKey('timeline_block_${item.id}')))
            .toList()
          ..sort((a, b) => a.left.compareTo(b.left));
    expect(rects.first.width, greaterThan(0));
    for (int i = 1; i < rects.length; i++) {
      expect(rects[i].left, greaterThanOrEqualTo(rects[i - 1].right));
    }
    expect(rects.last.right, closeTo(300 - DayTimelinePane.rightPadding, 0.01));
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets(
    'keyboard activation distinguishes editing a block from opening its tree',
    (tester) async {
      final actions = <String>[];
      await _pumpPane(
        tester,
        [_task],
        onEdit: (t) => actions.add('edit ${t.id}'),
        onTree: (t) => actions.add('tree ${t.id}'),
      );
      for (final key in [
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.space,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }
      expect(actions, ['edit a', 'tree a']);
      await tester.tap(byKey('timeline_tree_a'));
      // The parent block also accepts double-click to complete.
      await tester.pump(kDoubleTapTimeout);
      await tester.pumpAndSettle();
      expect(actions, ['edit a', 'tree a', 'tree a']);
    },
    variant: windows,
  );
}
