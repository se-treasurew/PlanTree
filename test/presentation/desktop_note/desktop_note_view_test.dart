import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/desktop_note_snapshot.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/presentation/desktop_note/desktop_note_view.dart';

void main() {
  testWidgets(
    'DesktopNoteView renders cleanly at min size 260x300 and handles all interactions',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(260, 300);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final List<String> events = <String>[];

      const DesktopNoteSnapshot snapshot = DesktopNoteSnapshot(
        todayKey: '2026-11-30',
        dateLabel: '11月30日',
        weekdayLabel: '周一',
        tasks: <DesktopNoteTaskEntry>[
          DesktopNoteTaskEntry(
            id: 't_sched',
            title: '产品需求评审会议',
            status: TaskStatus.todo,
            deferCount: 0,
            startMinute: 540,
            endMinute: 600,
            parentTitle: 'Q4 规划',
          ),
          DesktopNoteTaskEntry(
            id: 't_done',
            title: '已完成晨间整理',
            status: TaskStatus.done,
            deferCount: 0,
          ),
          DesktopNoteTaskEntry(
            id: 't_todo',
            title: '回复邮件并确认发布时间',
            status: TaskStatus.todo,
            deferCount: 2,
          ),
        ],
        overdueCount: 3,
        alwaysOnTop: false,
        locked: false,
        opacityPercent: 100,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.crispLight(),
          home: Scaffold(
            body: DesktopNoteView(
              snapshot: snapshot,
              onStartDrag: () => events.add('drag'),
              onQuickAdd: (String title) => events.add('add:$title'),
              onToggleDone: (DesktopNoteTaskEntry t) =>
                  events.add('toggle:${t.id}'),
              onDeferTomorrow: (String id) => events.add('defer:$id'),
              onCancelTask: (String id) => events.add('cancel:$id'),
              onDeleteTask: (String id) => events.add('delete:$id'),
              onToggleAlwaysOnTop: () => events.add('pin'),
              onToggleLocked: () => events.add('lock'),
              onCycleOpacity: () => events.add('opacity'),
              onOpenMainPanel: ({bool jumpToDay = false}) =>
                  events.add('openMain:$jumpToDay'),
              onCloseNote: () => events.add('close'),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('11月30日'), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('09:00–10:00'), findsOneWidget);
      expect(find.text('↳ Q4 规划'), findsOneWidget);
      expect(find.text('逾期 3 项 →'), findsOneWidget);

      // Quick add via Enter
      await tester.enterText(
        find.byKey(const ValueKey<String>('note_quick_add_input')),
        '新便笺待办',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(events, contains('add:新便笺待办'));

      // Toggle done on tap
      await tester.tap(find.byKey(const ValueKey<String>('note_task_t_sched')));
      await tester.pump();
      expect(events, contains('toggle:t_sched'));

      // Right-click 0ms context menu -> defer tomorrow
      final Offset pos = tester.getCenter(
        find.byKey(const ValueKey<String>('note_task_t_sched')),
      );
      await tester.tapAt(pos, buttons: kSecondaryButton);
      await tester.pump();
      expect(find.text('顺延至明天'), findsOneWidget);
      await tester.tap(find.text('顺延至明天'));
      await tester.pump();
      expect(events, contains('defer:t_sched'));

      // Toggle hide completed filter
      await tester.tap(
        find.byKey(const ValueKey<String>('note_toggle_completed')),
      );
      await tester.pump();
      expect(find.text('已完成晨间整理'), findsNothing);
      expect(find.text('显示已完成 (1)'), findsOneWidget);

      // Header actions + overdue deep link
      await tester.tap(find.byKey(const ValueKey<String>('note_pin_toggle')));
      await tester.tap(find.byKey(const ValueKey<String>('note_lock_toggle')));
      await tester.tap(
        find.byKey(const ValueKey<String>('note_opacity_cycle')),
      );
      await tester.tap(find.byKey(const ValueKey<String>('note_open_main')));
      await tester.tap(find.byKey(const ValueKey<String>('note_overdue_link')));
      await tester.tap(find.byKey(const ValueKey<String>('note_close_button')));
      await tester.pump();

      expect(
        events,
        containsAllInOrder(<String>[
          'pin',
          'lock',
          'opacity',
          'openMain:false',
          'openMain:true',
          'close',
        ]),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
