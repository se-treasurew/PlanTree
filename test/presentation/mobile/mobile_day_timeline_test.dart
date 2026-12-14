import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/presentation/mobile/mobile_day_timeline.dart';

void main() {
  final DateTime day = DateTime(2026, 12, 2);

  testWidgets('taps create 30-minute slots and clamp at midnight', (
    tester,
  ) async {
    final _TimelineCalls calls = _TimelineCalls();
    await _show(tester, calls, day);

    expect(find.byTooltip('新建排期任务'), findsOneWidget);
    expect(tester.getSize(_key('mobile_timeline_blank')).height, 1440 * 2.5);
    expect(_key('mobile_timeline_current_time'), findsOneWidget);
    await tester.tapAt(_pointAt(tester, 495));
    expect(calls.created, <(int, int)>[(495, 525)]);

    final ScrollController scroll = _scrollController(tester);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.tapAt(_pointAt(tester, 1430));
    expect(calls.created.last, (1425, 1440));
  });

  testWidgets(
    'scrolling before 250 ms does not create and holding 250 ms allows range creation',
    (tester) async {
      final _TimelineCalls calls = _TimelineCalls();
      await _show(tester, calls, day);
      final ScrollController scroll = _scrollController(tester);
      final double previousOffset = scroll.offset;
      final TestGesture scrollBeforeHold = await tester.startGesture(
        _pointAt(tester, 580),
      );
      await tester.pump(const Duration(milliseconds: 249));
      await scrollBeforeHold.moveBy(const Offset(0, -40));
      await scrollBeforeHold.moveBy(const Offset(0, -60));
      await scrollBeforeHold.up();
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(previousOffset));
      expect(calls.created, isEmpty);

      scroll.jumpTo(previousOffset);
      await tester.pumpAndSettle();
      final TestGesture gesture = await tester.startGesture(
        _pointAt(tester, 525),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await gesture.moveBy(const Offset(0, 112.5));
      await tester.pump();
      expect(_key('mobile_timeline_preview'), findsOneWidget);
      expect(calls.created, isEmpty);
      await gesture.up();
      await tester.pump();
      expect(calls.created, <(int, int)>[(525, 570)]);

      final TestGesture unaligned = await _hold(tester, _pointAt(tester, 524));
      await unaligned.moveBy(const Offset(0, 25));
      await unaligned.up();
      await tester.pump();
      expect(calls.created.last, (510, 540));
    },
  );

  testWidgets(
    'a tap that starts while blank creation is disabled never creates',
    (tester) async {
      final _TimelineCalls calls = _TimelineCalls();
      await _show(tester, calls, day, allowBlankCreate: false);

      final TestGesture dismiss = await tester.startGesture(
        _pointAt(tester, 495),
      );
      await _show(tester, calls, day);
      await dismiss.up();
      expect(calls.created, isEmpty);

      await tester.tapAt(_pointAt(tester, 495));
      expect(calls.created, <(int, int)>[(495, 525)]);
    },
  );

  testWidgets('puts overlaps in columns and edits via drag and edge controls', (
    tester,
  ) async {
    final TaskItem first = _task('one', 540, 600);
    final TaskItem second = _task('two', 555, 615);
    final _TimelineCalls calls = _TimelineCalls();
    await _show(tester, calls, day, tasks: <TaskItem>[first, second]);
    final Finder firstBlock = _key('mobile_timeline_block_one');
    final Finder secondBlock = _key('mobile_timeline_block_two');
    expect(
      tester.getRect(firstBlock).right + 4,
      tester.getRect(secondBlock).left,
    );

    final TestGesture move = await tester.startGesture(
      tester.getCenter(firstBlock),
    );
    const Duration blankHold = Duration(milliseconds: 250);
    await tester.pump(blankHold);
    expect(_key('mobile_timeline_resize_start'), findsNothing);
    await tester.pump(
      kLongPressTimeout - blankHold + const Duration(milliseconds: 10),
    );
    await move.moveBy(const Offset(0, 75));
    await tester.pump();
    expect(calls.scheduled, isEmpty);
    await move.up();
    await tester.pump();
    expect(calls.scheduled, <(TaskItem, int, int)>[(first, 570, 630)]);

    await tester.drag(
      _key('mobile_timeline_resize_start'),
      const Offset(0, -37.5),
    );
    await tester.pump();
    expect(calls.scheduled.last, (first, 525, 600));
    await tester.drag(
      _key('mobile_timeline_resize_end'),
      const Offset(0, 37.5),
    );
    await tester.pump();
    expect(calls.scheduled.last, (first, 540, 615));
    expect(calls.scheduled, hasLength(3));

    await tester.tap(find.byTooltip('编辑排期任务'));
    await tester.tap(find.byTooltip('取消排期'));
    expect(calls.edited, <TaskItem>[first]);
    expect(calls.unscheduled, <TaskItem>[first]);
  });

  testWidgets(
    'zoom keeps the center minute and creation aligned across all three scales',
    (tester) async {
      final calls = _TimelineCalls();
      await _show(
        tester,
        calls,
        day,
        size: const Size(320, 640),
        textScaler: const TextScaler.linear(1.5),
      );
      final track = _key('mobile_timeline_blank');
      final scroll = _key('mobile_timeline_scroll');
      final center = tester.getCenter(scroll);
      double centerMinute() =>
          (center.dy - tester.getTopLeft(track).dy) *
          1440 /
          tester.getSize(track).height;
      final expected = centerMinute();
      for (final (name, ppm) in [
        ('compact', 1.5),
        ('detail', 4.0),
        ('standard', 2.5),
      ]) {
        final button = _key('mobile_timeline_zoom_$name');
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(tester.getSize(track).height, 1440 * ppm);
        expect(centerMinute(), closeTo(expected, 0.01));
        await tester.tapAt(center);
        await tester.pump();
        expect(calls.created.last, (
          expected ~/ 15 * 15,
          expected ~/ 15 * 15 + 30,
        ));
      }
      expect(calls.created, hasLength(3));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'compact zoom handles, move and resize preserve precise task duration',
    (tester) async {
      final task = _task('short', 600, 603);
      final calls = _TimelineCalls();
      await _show(tester, calls, day, tasks: [task]);
      await tester.tap(_key('mobile_timeline_zoom_compact'));
      await tester.pumpAndSettle();
      final block = _key('mobile_timeline_block_short');
      expect(tester.getSize(block).height, greaterThanOrEqualTo(20));
      final move = await _hold(tester, tester.getCenter(block));
      await move.moveBy(const Offset(0, 45));
      await move.up();
      await tester.pumpAndSettle();
      expect(calls.scheduled.single, (task, 630, 633));
      expect(_key('mobile_timeline_zoom_standard'), findsNothing);
      await tester.drag(
        _key('mobile_timeline_resize_end'),
        const Offset(0, 45),
      );
      await tester.pumpAndSettle();
      expect(calls.scheduled.last, (task, 600, 630));
      await tester.tap(_key('mobile_timeline_clear'));
      await tester.pumpAndSettle();
      expect(_key('mobile_timeline_resize_end'), findsNothing);
      expect(_key('mobile_timeline_zoom_standard'), findsOneWidget);
    },
  );

  testWidgets('tall narrow blocks wrap titles and retain exact semantics', (
    tester,
  ) async {
    final task = _task('向客户同步排期变动', 555, 600);
    await _show(
      tester,
      _TimelineCalls(),
      day,
      tasks: [task, _task('交接', 540, 585)],
      size: const Size(320, 680),
      textScaler: const TextScaler.linear(1.5),
    );
    await tester.tap(_key('mobile_timeline_zoom_detail'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.text(task.title)).maxLines, 3);
    expect(find.text('09:15'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('向客户同步排期变动，09:15–10:00')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('discards cancelled, stale and previous-period drags', (
    tester,
  ) async {
    final TaskItem task = _task('moving', 540, 600);
    final _TimelineCalls calls = _TimelineCalls();
    await _show(tester, calls, day, tasks: <TaskItem>[task]);

    final TestGesture cancelled = await _hold(tester, _pointAt(tester, 495));
    await cancelled.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(_key('mobile_timeline_preview'), findsOneWidget);
    await cancelled.cancel();
    await tester.pump();
    expect(_key('mobile_timeline_preview'), findsNothing);

    final TestGesture stale = await _hold(
      tester,
      tester.getCenter(_key('mobile_timeline_block_moving')),
    );
    await stale.moveBy(const Offset(0, 60));
    await tester.pump();
    await _show(
      tester,
      calls,
      day,
      tasks: <TaskItem>[task.copyWith(endMinute: 630)],
    );
    expect(_key('mobile_timeline_preview'), findsNothing);
    expect(find.text('任务排期已变化，已取消本次调整'), findsOneWidget);
    await stale.up();
    await tester.pump();
    expect(calls.scheduled, isEmpty);

    final TestGesture previous = await _hold(tester, _pointAt(tester, 495));
    await previous.moveBy(const Offset(0, 60));
    await tester.pump();
    await _show(tester, calls, day, date: DateTime(2026, 12, 3));
    await previous.up();
    await tester.pump();
    expect(_key('mobile_timeline_preview'), findsNothing);
    expect(_key('mobile_timeline_current_time'), findsNothing);
    expect(calls.created, isEmpty);
  });

  testWidgets('selects and edits a short offscreen task with large text', (
    tester,
  ) async {
    final TaskItem short = _task('当晚的长标题短时段任务', 1438, 1440);
    final _TimelineCalls calls = _TimelineCalls();
    await _show(
      tester,
      calls,
      day,
      tasks: <TaskItem>[short],
      size: const Size(700, 360),
      textScaler: const TextScaler.linear(1.5),
    );

    await tester.tap(find.byTooltip('浏览已排期任务'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, short.title));
    await tester.pumpAndSettle();
    expect(_key('mobile_timeline_resize_start').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('编辑排期任务'));
    expect(calls.edited, <TaskItem>[short]);
    expect(tester.takeException(), isNull);
  });
}

class _TimelineCalls {
  final List<(int, int)> created = <(int, int)>[];
  final List<(TaskItem, int, int)> scheduled = <(TaskItem, int, int)>[];
  final List<TaskItem> edited = <TaskItem>[];
  final List<TaskItem> unscheduled = <TaskItem>[];
}

TaskItem _task(String id, int start, int end) => TaskItem(
  id: id,
  title: id,
  granularity: Granularity.day,
  periodKey: '2026-12-02',
  originalPeriodKey: '2026-12-02',
  startMinute: start,
  endMinute: end,
  createdAtUtcMs: 0,
  updatedAtUtcMs: 0,
);

Finder _key(String name) => find.byKey(ValueKey<String>(name));

ScrollController _scrollController(WidgetTester tester) => tester
    .widget<SingleChildScrollView>(_key('mobile_timeline_scroll'))
    .controller!;

Offset _pointAt(WidgetTester tester, int minute) {
  final Offset topLeft = tester.getTopLeft(_key('mobile_timeline_blank'));
  final double ppm =
      tester.getSize(_key('mobile_timeline_blank')).height / 1440;
  return topLeft.translate(42, ppm * minute + 1);
}

Future<TestGesture> _hold(WidgetTester tester, Offset globalPoint) async {
  final TestGesture gesture = await tester.startGesture(globalPoint);
  await tester.pump(kLongPressTimeout + const Duration(milliseconds: 10));
  return gesture;
}

Future<void> _show(
  WidgetTester tester,
  _TimelineCalls calls,
  DateTime today, {
  DateTime? date,
  List<TaskItem> tasks = const <TaskItem>[],
  Size size = const Size(360, 700),
  TextScaler textScaler = TextScaler.noScaling,
  bool allowBlankCreate = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.crispLight(),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: child!,
        ),
        home: Scaffold(
          body: MobileDayTimeline(
            date: date ?? today,
            today: today,
            scheduled: tasks,
            allowBlankCreate: allowBlankCreate,
            onCreate: (start, end) => calls.created.add((start, end)),
            onEdit: calls.edited.add,
            onSchedule: (task, start, end) =>
                calls.scheduled.add((task, start, end)),
            onUnschedule: calls.unscheduled.add,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
