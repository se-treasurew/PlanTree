import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/platform/backup_file_service.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/plan_batch.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/models/task_parent.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/planning_branch_service.dart';
import 'package:plantree/presentation/views/planning_preview/preview_workspace.dart';

Finder key(String name) => find.byKey(ValueKey(name));
Finder dialog(String label) =>
    find.descendant(of: find.byType(Dialog), matching: find.text(label));
Future<void> tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  late LocalPlanningRepository repo;
  late LongTermGoal goal;
  late TaskItem week, day;
  setUp(() async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    repo = LocalPlanningRepository(db, clock: () => DateTime(2026, 12, 15));
    goal = await repo.saveGoal(title: '论文提交');
    week = await repo.createTask(
      CreateTaskInput(
        title: '整理图表',
        granularity: Granularity.week,
        periodKey: '2026-W50',
        goalId: goal.id,
      ),
    );
    day = await repo.createTask(
      CreateTaskInput(
        title: '图注校对',
        granularity: Granularity.day,
        periodKey: '2026-12-15',
        parentId: week.id,
      ),
    );
  });
  Future<void> start(
    WidgetTester t, {
    Size size = const Size(1280, 800),
  }) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.crispLight().copyWith(
          platform: size.width < 960
              ? TargetPlatform.android
              : TargetPlatform.windows,
        ),
        home: PreviewWorkspace(
          files: const FileSelectorBackupFileService(),
          initial: await repo.load(),
          repository: repo,
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('切换到列表'));
  }

  Future<void> complete(WidgetTester t) async {
    await tap(t, key('open-goal:${goal.id}'));
    await tap(t, find.text('标记完成'));
    expect(find.textContaining('下级待办 2 项'), findsOneWidget);
    expect(find.textContaining('逾期 1 项'), findsOneWidget);
  }

  testWidgets(
    'default keeps all descendants; undo, direct-only and individual cancel work',
    (t) async {
      await start(t);
      await complete(t);
      await tap(t, key('commit-branch'));
      var data = await repo.load();
      expect(data.goals.values.single.isDone, isTrue);
      expect(data.tasks.values.every((t) => t.isTodo), isTrue);
      expect(find.text('仍有 2 项下级待办'), findsOneWidget);
      await tap(t, find.text('撤销'));
      await complete(t);
      await tap(t, dialog('仅直属（1）'));
      await tap(t, dialog('一并完成'));
      expect(key('decide-${day.id}'), findsNothing);
      await tap(t, key('commit-branch'));
      data = await repo.load();
      expect(data.tasks[week.id]!.isDone, isTrue);
      expect(data.tasks[day.id]!.isTodo, isTrue);
      await tap(t, find.text('撤销'));
      await complete(t);
      await tap(t, dialog('一并完成'));
      await tap(t, key('decide-${day.id}'));
      await tap(t, dialog('取消任务'));
      await tap(t, key('commit-branch'));
      data = await repo.load();
      expect(data.tasks[week.id]!.isDone, isTrue);
      expect(data.tasks[day.id]!.isCancelled, isTrue);
      await tap(t, find.text('恢复待办'));
      expect((await repo.load()).tasks[day.id]!.isCancelled, isTrue);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'archive tree is folded on restart; time still locates the original child',
    (t) async {
      await start(t);
      await tap(t, key('open-goal:${goal.id}'));
      await tap(t, find.text('归档'));
      await tap(t, key('commit-branch'));
      await t.pumpWidget(const SizedBox.shrink());
      await start(t);
      expect(key('open-archive'), findsOneWidget);
      expect(key('open-task:${day.id}'), findsNothing);
      await tap(t, find.text('按时间'));
      await tap(t, key('open-task:${day.id}'));
      expect(find.textContaining('上级「论文提交」已归档'), findsOneWidget);
      await tap(t, find.text('查看目标'));
      expect(key('open-goal:${goal.id}'), findsOneWidget);
      await tap(t, key('open-task:${week.id}'));
      expect(find.text('添加下级任务'), findsNothing);
      await tap(t, find.text('更换上级'));
      await tap(t, dialog('独立任务'));
      expect((await repo.load()).archiveSource(day), isNull);
    },
  );

  testWidgets(
    'a late week deferral preserves day, exposes immutable visit and undo',
    (t) async {
      await start(t);
      await tap(t, key('open-task:${week.id}'));
      await tap(t, find.text('顺延'));
      await tap(t, key('period_picker_confirm'));
      expect(find.text('下级时间保持不变'), findsOneWidget);
      await tap(t, key('commit-branch'));
      final data = await repo.load();
      expect(data.tasks[week.id]!.periodKey, '2026-W51');
      expect(data.tasks[day.id], day);
      await tap(t, key('visit-2026-W50'));
      expect(find.text('历史安排 · 只读'), findsOneWidget);
      expect(find.text('标记完成'), findsNothing);
      expect(find.text('编辑'), findsNothing);
      expect(find.text('曾逾期 · 此安排已结束'), findsOneWidget);
      await tap(t, find.text('定位当前安排'));
      await tap(t, find.text('查看操作记录（2）'));
      expect(find.text('2026-12-15 · 顺延 · 曾逾期'), findsOneWidget);
      await tap(t, find.byTooltip('关闭记录'));
      await tap(t, find.text('撤销'));
      expect((await repo.load()).tasks[week.id]!.periodKey, week.periodKey);
    },
  );

  testWidgets(
    'deferral warns about a cross-period child before changing any rows',
    (t) async {
      final other = await repo.createTask(
        CreateTaskInput(
          title: '保留旧日期',
          granularity: Granularity.day,
          periodKey: '2026-12-10',
          parentId: week.id,
        ),
      );
      await start(t);
      await tap(t, key('open-task:${week.id}'));
      await tap(t, find.text('顺延'));
      await tap(t, key('period_picker_confirm'));
      expect(find.textContaining('与上级跨期'), findsOneWidget);
      expect(find.text('下级时间保持不变 · 跨期 1 项'), findsOneWidget);
      await tap(t, dialog('返回'));
      final data = await repo.load();
      expect(data.tasks[week.id], week);
      expect(data.tasks[other.id], other);
    },
  );

  testWidgets(
    'long deferrals collapse in detail and reveal a middle visit without changing the task',
    (t) async {
      for (var i = 1; i <= 10; i++) {
        final impact = const PlanningBranchService().inspect(
          await repo.load(),
          TaskParent.task(day.id),
        );
        await repo.apply(
          PlanBatch(
            impact: impact,
            action: PlanAction.defer,
            period: Granularity.day.shiftPeriodKey(day.periodKey, i),
          ),
        );
      }
      await start(t);
      await tap(t, key('open-task:${day.id}'));
      expect(key('visit-2026-12-19'), findsNothing);
      await tap(t, key('expand-journey'));
      await tap(t, key('visit-2026-12-19'));
      expect(find.text('历史安排 · 只读'), findsOneWidget);
      expect(find.text('2026-12-19  →  2026-12-20'), findsOneWidget);
      await tap(t, find.text('定位当前安排'));
      expect((await repo.load()).tasks[day.id]!.periodKey, '2026-12-25');
    },
  );

  for (final size in [const Size(320, 640), const Size(760, 360)]) {
    testWidgets(
      'phone $size archives a branch separately, undoes, then completes all',
      (t) async {
        await start(t, size: size);
        await tap(t, key('open-goal:${goal.id}'));
        await tap(t, find.text('归档'));
        await tap(t, dialog('移为独立任务'));
        expect(find.text('移出 1 个分支 · 随上级移出 1 项'), findsOneWidget);
        await tap(t, key('commit-branch'));
        final data = await repo.load();
        expect(data.tasks[week.id]!.parent.isIndependent, isTrue);
        expect(data.tasks[day.id]!.parentId, week.id);
        await tap(t, find.text('撤销'));
        await complete(t);
        await tap(t, dialog('一并完成'));
        await tap(t, key('commit-branch'));
        expect((await repo.load()).tasks.values.every((t) => t.isDone), isTrue);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets(
      'phone $size changes time without creating a historical calendar occurrence',
      (t) async {
        await start(t, size: size);
        await tap(t, key('open-task:${day.id}'));
        await tap(t, find.text('调整时段'));
        await tap(t, key('editor_enable_schedule'));
        await t.enterText(key('editor_开始_input'), '915');
        await t.pumpAndSettle();
        await tap(t, dialog('保存时段'));
        final data = await repo.load();
        expect(data.tasks[day.id]!.startMinute, 555);
        expect(data.history, isEmpty);
        expect(data.eventsFor(day.id).last.action, 'schedule');
        expect(t.takeException(), isNull);
      },
    );
  }
}
