import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/desktop_note_snapshot.dart';
import 'package:plantree/domain/models/task_status.dart';
import 'package:plantree/presentation/desktop_note/desktop_note_app.dart';
import 'package:plantree/presentation/desktop_note/desktop_note_timeline_canvas.dart';
import 'package:plantree/presentation/desktop_note/desktop_note_view.dart';

DesktopNoteSnapshot _buildSampleSnapshot({
  String selectedDateKey = '2026-11-30',
  String dateLabel = '11月30日',
  String weekdayLabel = '周一',
  DesktopNoteViewMode viewMode = DesktopNoteViewMode.list,
  bool locked = false,
}) {
  return DesktopNoteSnapshot(
    todayKey: '2026-11-30',
    selectedDateKey: selectedDateKey,
    dateLabel: dateLabel,
    weekdayLabel: weekdayLabel,
    tasks: const <DesktopNoteTaskEntry>[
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
    locked: locked,
    opacityPercent: 100,
    viewMode: viewMode,
  );
}

Widget _wrapNote({
  required DesktopNoteSnapshot snapshot,
  required List<String> events,
}) {
  return MaterialApp(
    theme: AppTheme.crispLight(),
    home: Scaffold(
      body: DesktopNoteView(
        snapshot: snapshot,
        localClock: () => DateTime(2026, 11, 30, 10, 30),
        onStartDrag: () => events.add('drag'),
        onShiftDate: (int delta) => events.add('shift:$delta'),
        onGoToday: () => events.add('goToday'),
        onSelectViewMode: (DesktopNoteViewMode m) =>
            events.add('mode:${m.wireValue}'),
        onQuickAdd: (String title) => events.add('add:$title'),
        onCreateScheduledTask: (String title, int s, int e) async {
          events.add('createSched:$title:$s-$e');
          return true;
        },
        onScheduleTask: (String id, int s, int e) =>
            events.add('sched:$id:$s-$e'),
        onUnscheduleTask: (String id) => events.add('unsched:$id'),
        onToggleDone: (DesktopNoteTaskEntry t) => events.add('toggle:${t.id}'),
        onDeferTomorrow: (String id) => events.add('defer:$id'),
        onCancelTask: (String id) => events.add('cancel:$id'),
        onDeleteTask: (String id) => events.add('delete:$id'),
        onToggleAlwaysOnTop: () => events.add('pin'),
        onToggleLocked: () => events.add('lock'),
        onCycleOpacity: () => events.add('opacity'),
        onOpenMainPanel: ({bool jumpToDay = false, bool openToday = false}) =>
            events.add('openMain:$jumpToDay:$openToday'),
        onCloseNote: () => events.add('close'),
      ),
    ),
  );
}

void main() {
  testWidgets('note confirms overlap and keeps the draft after cancel', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(260, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const MethodChannel channel = MethodChannel('com.plantree.app/desktop_note_client');
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final List<Map<String, Object?>> actions = <Map<String, Object?>>[];
    messenger.setMockMethodCallHandler(channel, (MethodCall call) async {
      if (call.method == 'dispatchActionJson') {
        actions.add(jsonDecode(call.arguments as String) as Map<String, Object?>);
      }
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final DesktopNoteSnapshot base = _buildSampleSnapshot(viewMode: DesktopNoteViewMode.timeline);

    Future<void> push({DesktopNoteScheduleFeedback? feedback}) async {
      final Map<String, Object?> snapshot = <String, Object?>{
        ...base.toMap(),
        'todayKey': '2026-12-07',
        'scheduleScopeId': 'workspace',
        'scheduleFeedback': ?feedback?.toMap(),
      };
      await messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall('onSnapshotJson', jsonEncode(snapshot))),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(const DesktopNoteApp());
    await push();
    final Rect existing = tester.getRect(find.byKey(const ValueKey<String>('note_timeline_block_t_sched')));
    await tester.tapAt(Offset(existing.center.dx, existing.top - 12));
    await tester.pump();
    const ValueKey<String> inputKey = ValueKey<String>('note_timeline_create_input');
    await tester.enterText(find.byKey(inputKey), '保留这份草稿');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    final String requestId = actions.last['requestId']! as String;
    expect(actions.last['action'], 'createScheduledTask');
    await push(feedback: DesktopNoteScheduleFeedback(
      requestId: requestId,
      overlap: DesktopNoteScheduleOverlap(
        confirmationId: 'confirmation',
        periodKey: base.effectiveDateKey,
        startMinute: 540,
        endMinute: 570,
        conflicts: base.scheduledTasks,
      ),
    ));
    expect(find.text('日程重叠'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('返回调整'));
    await tester.pump();
    expect(actions.last['confirmed'], isFalse);
    await push(feedback: DesktopNoteScheduleFeedback(requestId: requestId));
    expect(find.text('日程重叠'), findsNothing);
    expect(find.text('保留这份草稿'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'DesktopNoteView renders cleanly at min size 260x300 with date nav & task actions',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(260, 300);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final List<String> events = <String>[];
      await tester.pumpWidget(
        _wrapNote(snapshot: _buildSampleSnapshot(), events: events),
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey<String>('note_date_label')), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);
      expect(find.text('09:00–10:00'), findsOneWidget);
      expect(find.text('↳ Q4 规划'), findsOneWidget);
      expect(find.text('逾期 3 项 →'), findsOneWidget);

      // Date nav prev/next and mode switch buttons
      await tester.tap(find.byKey(const ValueKey<String>('note_prev_day')));
      await tester.tap(find.byKey(const ValueKey<String>('note_next_day')));
      await tester.tap(find.byKey(const ValueKey<String>('note_mode_timeline')));
      await tester.tap(find.byKey(const ValueKey<String>('note_mode_split')));
      await tester.pump();
      expect(
        events,
        containsAllInOrder(<String>['shift:-1', 'shift:1', 'mode:timeline', 'mode:split']),
      );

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

      // Right-click 0ms context menu -> unschedule & defer
      final Offset pos = tester.getCenter(
        find.byKey(const ValueKey<String>('note_task_t_sched')),
      );
      await tester.tapAt(pos, buttons: kSecondaryButton);
      await tester.pump();
      expect(find.text('取消排期'), findsOneWidget);
      expect(find.text('顺延至次日'), findsOneWidget);
      await tester.tap(find.text('取消排期'));
      await tester.pump();
      expect(events, contains('unsched:t_sched'));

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
      await tester.tap(find.byKey(const ValueKey<String>('note_opacity_cycle')));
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
          'openMain:true:false',
          'openMain:true:true',
          'close',
        ]),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DesktopNoteView timeline mode renders unscheduled tray, blocks, and inline blank-slot creation',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 460);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final List<String> events = <String>[];
      await tester.pumpWidget(
        _wrapNote(
          snapshot: _buildSampleSnapshot(viewMode: DesktopNoteViewMode.timeline),
          events: events,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey<String>('note_unscheduled_tray')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('note_tray_chip_t_todo')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('note_timeline_block_t_sched')), findsOneWidget);

      // Right-click timeline block -> 取消排期
      final Offset blockCenter = tester.getCenter(
        find.byKey(const ValueKey<String>('note_timeline_block_t_sched')),
      );
      await tester.tapAt(blockCenter, buttons: kSecondaryButton);
      await tester.pump();
      await tester.tap(find.text('取消排期'));
      await tester.pump();
      expect(events, contains('unsched:t_sched'));

      // Tap blank timeline canvas below the block -> opens inline scheduled create bar
      final Rect blockRect = tester.getRect(
        find.byKey(const ValueKey<String>('note_timeline_block_t_sched')),
      );
      await tester.tapAt(Offset(blockRect.center.dx, blockRect.bottom + 36));
      await tester.pump();

      expect(find.byKey(const ValueKey<String>('note_timeline_create_input')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey<String>('note_timeline_create_input')),
        '下午对焦会',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(
        events.any((String e) => e.startsWith('createSched:下午对焦会:')),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DesktopNoteView split mode renders dual panes and non-today jump-to-today controls & shortcuts',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(640, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final List<String> events = <String>[];
      await tester.pumpWidget(
        _wrapNote(
          snapshot: _buildSampleSnapshot(
            selectedDateKey: '2026-12-01',
            dateLabel: '12月1日',
            weekdayLabel: '周二',
            viewMode: DesktopNoteViewMode.split,
          ),
          events: events,
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      // Wide mode shows full Chinese mode labels + neutral return-to-today action (undo icon + 今日).
      expect(find.text('清单'), findsOneWidget);
      expect(find.text('时间轴'), findsOneWidget);
      expect(find.text('双栏'), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsOneWidget);
      expect(find.text('今日'), findsOneWidget);
      // Both left list pane and right timeline pane are mounted simultaneously.
      expect(find.byKey(const ValueKey<String>('note_split_list_drop_target')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('note_timeline_scroll')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('note_task_t_todo')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('note_timeline_block_t_sched')), findsOneWidget);

      // Clicking return-to-today triggers goToday.
      await tester.tap(find.byKey(const ValueKey<String>('note_go_today')));
      await tester.pump();
      expect(events, contains('goToday'));

      // Window shortcuts Alt+Left / Alt+Right / Ctrl+T work directly.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyT);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();

      expect(events, containsAllInOrder(<String>['goToday', 'shift:-1', 'goToday']));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DesktopNoteView today status pill is non-interactive on today and empty timeline hides unscheduled banner',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(340, 460);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final List<String> events = <String>[];
      const DesktopNoteSnapshot emptyTodayTimeline = DesktopNoteSnapshot(
        todayKey: '2026-11-30',
        selectedDateKey: '2026-11-30',
        dateLabel: '11月30日',
        weekdayLabel: '周一',
        tasks: <DesktopNoteTaskEntry>[],
        overdueCount: 0,
        alwaysOnTop: false,
        locked: false,
        opacityPercent: 100,
        viewMode: DesktopNoteViewMode.timeline,
      );

      await tester.pumpWidget(
        _wrapNote(snapshot: emptyTodayTimeline, events: events),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      // Viewing today shows calm 今天 status badge with no undo icon, and tapping does not dispatch goToday.
      expect(find.text('今天'), findsOneWidget);
      expect(find.byIcon(Icons.undo_rounded), findsNothing);
      await tester.tap(find.byKey(const ValueKey<String>('note_go_today')));
      await tester.pump();
      expect(events, isNot(contains('goToday')));

      // Unscheduled tray collapses cleanly to zero height when there are no unscheduled tasks.
      expect(
        tester.getSize(find.byKey(const ValueKey<String>('note_unscheduled_tray'))).height,
        0.0,
      );

      // Compact timeline zoom controls work and reset cleanly to 100%.
      expect(find.byKey(const ValueKey<String>('note_timeline_zoom_reset')), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('note_timeline_zoom_in')));
      await tester.pump();
      expect(find.text('115%'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('note_timeline_zoom_reset')));
      await tester.pump();
      expect(find.text('100%'), findsOneWidget);

      // Disabling timelineZoomPanEnabled hides compact zoom controls cleanly.
      const DesktopNoteSnapshot zoomDisabled = DesktopNoteSnapshot(
        todayKey: '2026-11-30',
        selectedDateKey: '2026-11-30',
        dateLabel: '11月30日',
        weekdayLabel: '周一',
        tasks: <DesktopNoteTaskEntry>[],
        overdueCount: 0,
        alwaysOnTop: false,
        locked: false,
        opacityPercent: 100,
        viewMode: DesktopNoteViewMode.timeline,
        timelineZoomPanEnabled: false,
      );
      await tester.pumpWidget(_wrapNote(snapshot: zoomDisabled, events: events));
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('note_timeline_zoom_reset')), findsNothing);
    },
  );

  testWidgets(
    'DesktopNoteView timeline zooms down to 20% overview with micro-bars and zero overflow',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 420);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final List<String> events = <String>[];
      await tester.pumpWidget(
        _wrapNote(
          snapshot: _buildSampleSnapshot(viewMode: DesktopNoteViewMode.timeline),
          events: events,
        ),
      );
      await tester.pump();

      for (int i = 0; i < 15; i++) {
        await tester.tap(find.byKey(const ValueKey<String>('note_timeline_zoom_out')));
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
      expect(find.text('20%'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('note_timeline_block_t_sched')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('note_tl_resize_bottom_t_sched')), findsNothing);

      // Reset restores 100% and re-enables resize handles
      await tester.tap(find.byKey(const ValueKey<String>('note_timeline_zoom_reset')));
      await tester.pump();
      expect(find.text('100%'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('note_tl_resize_bottom_t_sched')), findsOneWidget);

      // Fast single-frame drag (72px at 0.8 px/min = 90 minutes, NOT 30m)
      final Rect blockRect = tester.getRect(
        find.byKey(const ValueKey<String>('note_timeline_block_t_sched')),
      );
      final Offset dragStart = Offset(blockRect.center.dx, blockRect.bottom + 24);
      final TestGesture fastDrag = await tester.startGesture(dragStart);
      await tester.pump();
      await fastDrag.moveBy(const Offset(0, 72));
      await tester.pump();
      await fastDrag.up();
      await tester.pump();

      expect(find.byKey(const ValueKey<String>('note_timeline_create_input')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey<String>('note_timeline_create_input')),
        '便笺快速框选',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      final String createdEvt = events.lastWhere(
        (String e) => e.startsWith('createSched:便笺快速框选:'),
      );
      final List<String> parts = createdEvt.split(':').last.split('-');
      final int createdDuration = int.parse(parts[1]) - int.parse(parts[0]);
      expect(createdDuration, 90);
    },
  );

  testWidgets(
    'DesktopNoteView mouse hover before first drag preserves recognizer and opens create bar immediately',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(340, 460);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final List<String> events = <String>[];
      await tester.pumpWidget(
        _wrapNote(
          snapshot: _buildSampleSnapshot(viewMode: DesktopNoteViewMode.timeline),
          events: events,
        ),
      );
      await tester.pump();

      final State canvasStateInitial = tester.state(
        find.byType(DesktopNoteTimelineCanvas),
      );
      final Rect blockRect = tester.getRect(
        find.byKey(const ValueKey<String>('note_timeline_block_t_sched')),
      );
      final Offset dragStart = Offset(blockRect.center.dx, blockRect.bottom + 24);

      // 1. Real mouse hover mounts DesktopNoteHoverSlotOverlay before drag begins.
      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(dragStart);
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('note_timeline_hover_overlay')),
        findsOneWidget,
      );

      // 2. First drag crosses 4px threshold (+8px -> 15m preview), then continues +64px (total 72px = 90m).
      await mouse.down(dragStart);
      await tester.pump();
      await mouse.moveBy(const Offset(0, 8));
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('note_timeline_preview_overlay')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('note_timeline_hover_overlay')),
        findsNothing,
      );
      expect(
        identical(
          tester.state(find.byType(DesktopNoteTimelineCanvas)),
          canvasStateInitial,
        ),
        isTrue,
      );

      await mouse.moveBy(const Offset(0, 64));
      await tester.pump();
      await mouse.up();
      await tester.pump();

      // Inline create bar opens on the VERY FIRST drag and keeps viewport mounted.
      expect(
        find.byKey(const ValueKey<String>('note_timeline_create_input')),
        findsOneWidget,
      );
      expect(
        identical(
          tester.state(find.byType(DesktopNoteTimelineCanvas)),
          canvasStateInitial,
        ),
        isTrue,
      );

      await tester.enterText(
        find.byKey(const ValueKey<String>('note_timeline_create_input')),
        '首次悬停框选',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      final String firstEvt = events.lastWhere(
        (String e) => e.startsWith('createSched:首次悬停框选:'),
      );
      final List<String> firstParts = firstEvt.split(':').last.split('-');
      expect(int.parse(firstParts[1]) - int.parse(firstParts[0]), 90);
      expect(
        identical(
          tester.state(find.byType(DesktopNoteTimelineCanvas)),
          canvasStateInitial,
        ),
        isTrue,
      );

      // 3. Re-hovering after commit and dragging again also succeeds on the first try.
      final Offset secondStart = Offset(blockRect.center.dx, blockRect.bottom + 36);
      await mouse.moveTo(secondStart);
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('note_timeline_hover_overlay')),
        findsOneWidget,
      );
      await mouse.down(secondStart);
      await tester.pump();
      await mouse.moveBy(const Offset(0, 8));
      await tester.pump();
      await mouse.moveBy(const Offset(0, 40));
      await tester.pump();
      await mouse.up();
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('note_timeline_create_input')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('note_timeline_create_input')),
        '二次悬停框选',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      final String secondEvt = events.lastWhere(
        (String e) => e.startsWith('createSched:二次悬停框选:'),
      );
      final List<String> secondParts = secondEvt.split(':').last.split('-');
      expect(int.parse(secondParts[1]) - int.parse(secondParts[0]), 60);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'DesktopNoteView split mode drag-create succeeds on first try after clicking elsewhere in the note',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(640, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final List<String> events = <String>[];
      await tester.pumpWidget(
        _wrapNote(
          snapshot: _buildSampleSnapshot(viewMode: DesktopNoteViewMode.split),
          events: events,
        ),
      );
      await tester.pump();

      // Click elsewhere in the Desktop Note (quick-add input in the left list pane).
      await tester.tap(find.byKey(const ValueKey<String>('note_quick_add_input')));
      await tester.pump();

      final Rect blockRect = tester.getRect(
        find.byKey(const ValueKey<String>('note_timeline_block_t_sched')),
      );
      final Offset dragStart = Offset(blockRect.center.dx, blockRect.bottom + 24);

      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(dragStart);
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('note_timeline_hover_overlay')),
        findsOneWidget,
      );

      await mouse.down(dragStart);
      await tester.pump();
      await mouse.moveBy(const Offset(0, 8));
      await tester.pump();
      await mouse.moveBy(const Offset(0, 64));
      await tester.pump();
      await mouse.up();
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('note_timeline_create_input')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('note_timeline_create_input')),
        '点击别处后再框选',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      final String createdEvt = events.lastWhere(
        (String e) => e.startsWith('createSched:点击别处后再框选:'),
      );
      final List<String> parts = createdEvt.split(':').last.split('-');
      expect(int.parse(parts[1]) - int.parse(parts[0]), 90);
      expect(tester.takeException(), isNull);
    },
  );
}
