import 'package:drift/drift.dart' show DatabaseConnection, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plantree/app.dart';
import 'package:plantree/core/platform/noop_desktop_lifecycle_service.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_settings_repository.dart';
import 'package:plantree/data/repositories/local_task_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/providers/repository_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  Future<
      ({
        AppDatabase db,
        LocalTaskRepository taskRepo,
        LocalSettingsRepository settingsRepo,
      })> pumpTimelineApp(
    WidgetTester tester, {
    Size viewportSize = const Size(1280, 780),
    Future<void> Function(LocalTaskRepository repo)? seed,
  }) async {
    tester.view.physicalSize = viewportSize;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final DateTime fixedNow = DateTime(2026, 11, 30, 9, 15);
    final AppDatabase db = AppDatabase(
      DatabaseConnection(
        NativeDatabase.memory(),
        closeStreamsSynchronously: true,
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await db.close();
    });

    final LocalTaskRepository taskRepo = LocalTaskRepository(
      db,
      clockUtc: () => fixedNow.toUtc(),
    );
    final LocalSettingsRepository settingsRepo = LocalSettingsRepository(db);

    if (seed != null) {
      await seed(taskRepo);
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          desktopLifecycleServiceProvider.overrideWithValue(
            NoopDesktopLifecycleService(),
          ),
          taskRepositoryProvider.overrideWithValue(taskRepo),
          settingsRepositoryProvider.overrideWithValue(settingsRepo),
          localClockProvider.overrideWithValue(() => fixedNow),
        ],
        child: const PlanTreeApp(),
      ),
    );
    await tester.pumpAndSettle();
    return (db: db, taskRepo: taskRepo, settingsRepo: settingsRepo);
  }

  testWidgets('splits scheduled/unscheduled tasks and persists day_timeline_enabled toggle', (
    WidgetTester tester,
  ) async {
    late TaskItem unscheduled;
    late TaskItem scheduled;

    final env = await pumpTimelineApp(
      tester,
      seed: (LocalTaskRepository repo) async {
        unscheduled = await repo.createTask(
          const CreateTaskInput(
            title: '无时间待办',
            granularity: Granularity.day,
            periodKey: '2026-11-30',
          ),
        );
        scheduled = await repo.createTask(
          const CreateTaskInput(
            title: '晨间评审',
            granularity: Granularity.day,
            periodKey: '2026-11-30',
            startMinute: 540,
            endMinute: 600,
          ),
        );
      },
    );

    // Timeline defaults to enabled and scrolled to 08:00 (480px)
    expect(find.byKey(const ValueKey<String>('day_timeline_pane')), findsOneWidget);
    final SingleChildScrollView scrollView = tester.widget<SingleChildScrollView>(
      find.byKey(const ValueKey<String>('day_timeline_scroll')),
    );
    expect(scrollView.controller!.offset, 480.0);

    // Center list shows BOTH unscheduled and scheduled tasks in split sections;
    // right timeline simultaneously displays the scheduled block.
    expect(find.byKey(const ValueKey<String>('day_section_unscheduled')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('day_section_scheduled')), findsOneWidget);
    expect(find.byKey(ValueKey<String>('day_task_${unscheduled.id}')), findsOneWidget);
    expect(find.byKey(ValueKey<String>('day_task_${scheduled.id}')), findsOneWidget);
    expect(find.byKey(ValueKey<String>('timeline_block_${scheduled.id}')), findsOneWidget);

    // Dragging the scheduled tile slightly inside the center list must NOT unschedule it
    final Offset leftScheduledPos = tester.getCenter(
      find.byKey(ValueKey<String>('day_task_${scheduled.id}')),
    );
    final TestGesture intraListDrag = await tester.startGesture(leftScheduledPos);
    await tester.pump();
    await intraListDrag.moveBy(const Offset(0, 24));
    await tester.pump();
    await intraListDrag.up();
    await tester.pumpAndSettle();
    expect((await env.taskRepo.getById(scheduled.id))!.isScheduled, isTrue);

    // Toggle timeline OFF -> hides timeline, keeps both tasks in center with badge
    await tester.tap(find.byKey(const ValueKey<String>('toggle_day_timeline')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('day_timeline_pane')), findsNothing);
    expect(find.byKey(ValueKey<String>('day_task_${unscheduled.id}')), findsOneWidget);
    expect(find.byKey(ValueKey<String>('day_task_${scheduled.id}')), findsOneWidget);
    expect(find.text('09:00–10:00'), findsOneWidget);

    expect((await env.settingsRepo.getSettings()).dayTimelineEnabled, isFalse);
    final TaskItem preserved = (await env.taskRepo.getById(scheduled.id))!;
    expect(preserved.startMinute, 540);
    expect(preserved.endMinute, 600);
  });

  testWidgets('right-clicking a timeline block opens context menu and unschedules', (
    WidgetTester tester,
  ) async {
    late TaskItem scheduled;
    final env = await pumpTimelineApp(
      tester,
      seed: (LocalTaskRepository repo) async {
        scheduled = await repo.createTask(
          const CreateTaskInput(
            title: '右键取消排期任务',
            granularity: Granularity.day,
            periodKey: '2026-11-30',
            startMinute: 540,
            endMinute: 600,
          ),
        );
      },
    );

    await tester.tap(
      find.byKey(ValueKey<String>('timeline_block_${scheduled.id}')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();

    expect(find.text('取消排期'), findsOneWidget);
    await tester.tap(find.text('取消排期'));
    await tester.pumpAndSettle();

    final TaskItem after = (await env.taskRepo.getById(scheduled.id))!;
    expect(after.isScheduled, isFalse);
    expect(find.byKey(ValueKey<String>('timeline_block_${scheduled.id}')), findsNothing);
    expect(find.byKey(ValueKey<String>('day_task_${scheduled.id}')), findsOneWidget);
  });

  testWidgets('drags unscheduled task into timeline (default 30m), resizes bottom edge, and drags back to unschedule', (
    WidgetTester tester,
  ) async {
    late TaskItem unscheduled;

    final env = await pumpTimelineApp(
      tester,
      seed: (LocalTaskRepository repo) async {
        unscheduled = await repo.createTask(
          const CreateTaskInput(
            title: '拖拽排期任务',
            granularity: Granularity.day,
            periodKey: '2026-11-30',
            // Initially unscheduled
          ),
        );
      },
    );

    // Drag unscheduled task from center pane into visible timeline area
    final Offset startPos = tester.getCenter(find.text('拖拽排期任务'));
    final Rect timelineRect = tester.getRect(
      find.byKey(const ValueKey<String>('day_timeline_scroll')),
    );
    // Drop ~120px below top of scroll viewport (scroll offset is 480 => ~10:00)
    final Offset dropPos = Offset(timelineRect.center.dx, timelineRect.top + 120);

    final TestGesture drag = await tester.startGesture(startPos);
    await tester.pump();
    await drag.moveTo(dropPos);
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();

    final TaskItem scheduled = (await env.taskRepo.getById(unscheduled.id))!;
    expect(scheduled.isScheduled, isTrue);
    expect(scheduled.endMinute! - scheduled.startMinute!, 30);
    expect(scheduled.startMinute! % 15, 0);
    expect(find.byKey(ValueKey<String>('timeline_block_${scheduled.id}')), findsOneWidget);

    // Resize bottom edge downward by +30px (+30 minutes)
    final int originalEnd = scheduled.endMinute!;
    final Offset bottomHandle = tester.getCenter(
      find.byKey(ValueKey<String>('timeline_resize_bottom_${scheduled.id}')),
    );
    final TestGesture resizeDrag = await tester.startGesture(bottomHandle);
    await tester.pump();
    await resizeDrag.moveBy(const Offset(0, 10));
    await tester.pump();
    await resizeDrag.moveBy(const Offset(0, 20));
    await tester.pump();
    await resizeDrag.up();
    await tester.pumpAndSettle();

    final TaskItem resized = (await env.taskRepo.getById(scheduled.id))!;
    expect(resized.endMinute, originalEnd + 30);

    // Attach a reminder so we also verify unscheduling clears remind_offset_minutes
    await env.taskRepo.updateTask(
      UpdateTaskInput(taskId: scheduled.id, remindOffsetMinutes: 10),
    );
    await tester.pumpAndSettle();

    // Drag scheduled block back to center unschedule drop zone
    final Offset blockCenter = tester.getCenter(
      find.byKey(ValueKey<String>('timeline_block_${scheduled.id}')),
    );
    final Offset centerPanePos = tester.getCenter(
      find.byKey(const ValueKey<String>('unschedule_drop_zone')),
    );
    final TestGesture unscheduleDrag = await tester.startGesture(blockCenter);
    await tester.pump();
    await unscheduleDrag.moveTo(centerPanePos);
    await tester.pump();
    await unscheduleDrag.up();
    await tester.pumpAndSettle();

    final TaskItem unscheduledAgain = (await env.taskRepo.getById(scheduled.id))!;
    expect(unscheduledAgain.startMinute, isNull);
    expect(unscheduledAgain.endMinute, isNull);
    expect(unscheduledAgain.remindOffsetMinutes, isNull);
    expect(find.byKey(ValueKey<String>('day_task_${scheduled.id}')), findsOneWidget);
  });

  testWidgets('taps blank timeline slot to open editor prefilled with 30m slot and saves', (
    WidgetTester tester,
  ) async {
    final env = await pumpTimelineApp(tester);

    final Rect scrollRect = tester.getRect(
      find.byKey(const ValueKey<String>('day_timeline_scroll')),
    );
    // Tap inside blank area (~90px down from 08:00 viewport top -> ~09:15/09:30)
    await tester.tapAt(Offset(scrollRect.center.dx, scrollRect.top + 90));
    await tester.pumpAndSettle();

    // Editor opens with schedule already enabled (clear schedule button visible)
    expect(find.byKey(const ValueKey<String>('editor_clear_schedule')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey<String>('editor_title_input')),
      '空白槽位直接新建',
    );
    await tester.tap(find.byKey(const ValueKey<String>('editor_save_button')));
    await tester.pumpAndSettle();

    final List<TaskItem> dayTasks =
        await env.taskRepo.getByPeriod(Granularity.day, '2026-11-30');
    expect(dayTasks, hasLength(1));
    expect(dayTasks.single.title, '空白槽位直接新建');
    expect(dayTasks.single.isScheduled, isTrue);
    expect(dayTasks.single.endMinute! - dayTasks.single.startMinute!, 30);
    expect(
      find.byKey(ValueKey<String>('timeline_block_${dayTasks.single.id}')),
      findsOneWidget,
    );
  });

  testWidgets('renders all 3 Day View panes without overflow at minimum 900x620 viewport', (
    WidgetTester tester,
  ) async {
    await pumpTimelineApp(tester, viewportSize: const Size(900, 620));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey<String>('day_reference_sidebar')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('day_timeline_pane')), findsOneWidget);
  });

  testWidgets('supports timeline zoom controls, right-drag pan, reset to 100%/08:00, and settings toggle', (
    WidgetTester tester,
  ) async {
    final env = await pumpTimelineApp(tester);

    expect(find.byKey(const ValueKey<String>('day_timeline_zoom_reset')), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);

    // Zoom in via + button -> updates percentage
    await tester.tap(find.byKey(const ValueKey<String>('day_timeline_zoom_in')));
    await tester.pumpAndSettle();
    expect(find.text('115%'), findsOneWidget);

    // Right-button drag pans timeline vertically
    final SingleChildScrollView scrollView = tester.widget<SingleChildScrollView>(
      find.byKey(const ValueKey<String>('day_timeline_scroll')),
    );
    final double offsetBeforePan = scrollView.controller!.offset;
    final Offset center = tester.getCenter(
      find.byKey(const ValueKey<String>('day_timeline_scroll')),
    );
    final TestGesture pan = await tester.startGesture(
      center,
      buttons: kSecondaryMouseButton,
    );
    await tester.pump();
    await pan.moveBy(const Offset(0, -10));
    await tester.pump();
    await pan.moveBy(const Offset(0, -90));
    await tester.pump();
    await pan.up();
    await tester.pumpAndSettle();
    expect(scrollView.controller!.offset, greaterThan(offsetBeforePan));

    // Clicking reset restores both 100% scale and default 08:00 (480px) offset
    await tester.tap(find.byKey(const ValueKey<String>('day_timeline_zoom_reset')));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(scrollView.controller!.offset, closeTo(480.0, 1.0));

    // Disabling timeline_zoom_pan_enabled in settings hides zoom controls immediately
    await env.settingsRepo.setTimelineZoomPanEnabled(false);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('day_timeline_zoom_reset')), findsNothing);
  });

  testWidgets('prevents hair-trigger drag jitter, preserves grab offset, supports Esc cancel, Undo, and 20% overview zoom', (
    WidgetTester tester,
  ) async {
    late TaskItem scheduled;
    final env = await pumpTimelineApp(
      tester,
      seed: (LocalTaskRepository repo) async {
        scheduled = await repo.createTask(
          const CreateTaskInput(
            title: '深度架构设计',
            granularity: Granularity.day,
            periodKey: '2026-11-30',
            startMinute: 540, // 09:00
            endMinute: 660, // 11:00 (120px tall at 100%)
            remindOffsetMinutes: 15,
          ),
        );
      },
    );

    final Finder blockFinder =
        find.byKey(ValueKey<String>('timeline_block_${scheduled.id}'));
    final Rect blockRect = tester.getRect(blockFinder);

    // 1. Slight mouse jitter (6px) in the lower half of the 2-hour block must NOT move it!
    final Offset lowerHalfGrab = Offset(blockRect.center.dx, blockRect.top + 90);
    final TestGesture jitter = await tester.startGesture(lowerHalfGrab);
    await tester.pump();
    await jitter.moveBy(const Offset(0, 6));
    await tester.pump();
    await jitter.up();
    await tester.pumpAndSettle();
    // Note: small tap may open editor if within tap slop -> dismiss if opened
    if (find.text('取消').evaluate().isNotEmpty) {
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
    }
    TaskItem current = (await env.taskRepo.getById(scheduled.id))!;
    expect(current.startMinute, 540);
    expect(current.endMinute, 660);

    // 2. Intentional drag from lower half (+90px inside block) by +60px moves 09:00->10:00 (preserves grab offset!)
    final TestGesture moveDrag = await tester.startGesture(lowerHalfGrab);
    await tester.pump();
    await moveDrag.moveBy(const Offset(0, 20));
    await tester.pump();
    await moveDrag.moveBy(const Offset(0, 40));
    await tester.pump();
    await moveDrag.up();
    await tester.pumpAndSettle();

    current = (await env.taskRepo.getById(scheduled.id))!;
    expect(current.startMinute, 600);
    expect(current.endMinute, 720);

    // 3. One-click Undo restores original 09:00-11:00 and remindOffsetMinutes=15
    expect(find.byKey(const ValueKey<String>('snackbar_action_button')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('snackbar_action_button')));
    await tester.pumpAndSettle();
    current = (await env.taskRepo.getById(scheduled.id))!;
    expect(current.startMinute, 540);
    expect(current.endMinute, 660);
    expect(current.remindOffsetMinutes, 15);

    // 4. Pressing Esc during drag aborts the reschedule cleanly
    final Rect restoredRect = tester.getRect(blockFinder);
    final TestGesture escDrag = await tester.startGesture(restoredRect.center);
    await tester.pump();
    await escDrag.moveBy(const Offset(0, 90));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await escDrag.up();
    await tester.pumpAndSettle();
    current = (await env.taskRepo.getById(scheduled.id))!;
    expect(current.startMinute, 540);
    expect(current.endMinute, 660);

    // 5. Zooming out reaches 20% overview mode cleanly with zero overflow and locks resize handles
    for (int i = 0; i < 15; i++) {
      await tester.tap(find.byKey(const ValueKey<String>('day_timeline_zoom_out')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('20%'), findsOneWidget);
    expect(find.text('全览缩放 · 放大至 ≥40% 可拖动改期'), findsOneWidget);
    expect(
      find.byKey(ValueKey<String>('timeline_resize_bottom_${scheduled.id}')),
      findsNothing,
    );

    // Reset restores 100% and re-enables resize handles
    await tester.tap(find.byKey(const ValueKey<String>('day_timeline_zoom_reset')));
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsOneWidget);
    expect(
      find.byKey(ValueKey<String>('timeline_resize_bottom_${scheduled.id}')),
      findsOneWidget,
    );

    // 6. Configurable drag-lock threshold: 100% locks as soon as zoomed below 100% (87%)
    await env.settingsRepo.setTimelineDragLockThresholdPercent(100);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('day_timeline_zoom_out')));
    await tester.pumpAndSettle();
    expect(find.text('全览缩放 · 放大至 ≥100% 可拖动改期'), findsOneWidget);
    expect(
      find.byKey(ValueKey<String>('timeline_resize_bottom_${scheduled.id}')),
      findsNothing,
    );

    // Setting threshold to 0% disables the zoom lock even at 20%
    await env.settingsRepo.setTimelineDragLockThresholdPercent(0);
    await tester.pumpAndSettle();
    for (int i = 0; i < 15; i++) {
      await tester.tap(find.byKey(const ValueKey<String>('day_timeline_zoom_out')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('20%'), findsOneWidget);
    expect(find.textContaining('全览缩放'), findsNothing);
    // At 20% a 2-hour block is 24px tall (>= 22px) so resize handles stay available when threshold=0%
    expect(
      find.byKey(ValueKey<String>('timeline_resize_bottom_${scheduled.id}')),
      findsOneWidget,
    );
  });

  testWidgets('blank timeline drag-create honors fast, diagonal, low-zoom drags without falling back to 30m tap, and cancels on Esc', (
    WidgetTester tester,
  ) async {
    final env = await pumpTimelineApp(tester);
    final Rect scrollRect = tester.getRect(
      find.byKey(const ValueKey<String>('day_timeline_scroll')),
    );

    // 1. Fast single-frame downward drag (90px at 100% = 90 minutes, NOT 30m!)
    final Offset start1 = Offset(scrollRect.center.dx, scrollRect.top + 60);
    final TestGesture fastDrag = await tester.startGesture(start1);
    await tester.pump();
    await fastDrag.moveBy(const Offset(0, 90));
    await tester.pump();
    await fastDrag.up();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('editor_title_input')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey<String>('editor_title_input')),
      '快速框选90分钟',
    );
    await tester.tap(find.byKey(const ValueKey<String>('editor_save_button')));
    await tester.pumpAndSettle();

    List<TaskItem> dayTasks =
        await env.taskRepo.getByPeriod(Granularity.day, '2026-11-30');
    final TaskItem tFast =
        dayTasks.firstWhere((TaskItem t) => t.title == '快速框选90分钟');
    expect(tFast.endMinute! - tFast.startMinute!, 90);

    // 2. Diagonal drag with slight initial upward wobble -> still creates 60m, NOT 30m!
    final Offset start2 = Offset(scrollRect.center.dx, scrollRect.top + 210);
    final TestGesture wobbleDrag = await tester.startGesture(start2);
    await tester.pump();
    await wobbleDrag.moveBy(const Offset(24, -3));
    await tester.pump();
    await wobbleDrag.moveBy(const Offset(24, 63));
    await tester.pump();
    await wobbleDrag.up();
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('editor_title_input')),
      '斜向框选60分钟',
    );
    await tester.tap(find.byKey(const ValueKey<String>('editor_save_button')));
    await tester.pumpAndSettle();

    dayTasks = await env.taskRepo.getByPeriod(Granularity.day, '2026-11-30');
    final TaskItem tWobble =
        dayTasks.firstWhere((TaskItem t) => t.title == '斜向框选60分钟');
    expect(tWobble.endMinute! - tWobble.startMinute!, 60);

    // 3. Pressing Esc during drag-select aborts cleanly without opening editor
    final Offset start3 = Offset(scrollRect.center.dx, scrollRect.top + 300);
    final TestGesture escSelect = await tester.startGesture(start3);
    await tester.pump();
    await escSelect.moveBy(const Offset(0, 75));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await escSelect.up();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('editor_title_input')), findsNothing);

    // 4. Low-zoom (20% = 0.20 px/min) short 18px drag = 90 minutes (must NOT collapse to 30m!)
    for (int i = 0; i < 15; i++) {
      await tester.tap(find.byKey(const ValueKey<String>('day_timeline_zoom_out')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('20%'), findsOneWidget);

    final Offset lowZoomStart = Offset(scrollRect.center.dx, scrollRect.top + 180);
    final TestGesture lowZoomDrag = await tester.startGesture(lowZoomStart);
    await tester.pump();
    await lowZoomDrag.moveBy(const Offset(0, 18));
    await tester.pump();
    await lowZoomDrag.up();
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('editor_title_input')),
      '低缩放框选90分钟',
    );
    await tester.tap(find.byKey(const ValueKey<String>('editor_save_button')));
    await tester.pumpAndSettle();

    dayTasks = await env.taskRepo.getByPeriod(Granularity.day, '2026-11-30');
    final TaskItem tLow =
        dayTasks.firstWhere((TaskItem t) => t.title == '低缩放框选90分钟');
    expect(tLow.endMinute! - tLow.startMinute!, 90);
  });
}
