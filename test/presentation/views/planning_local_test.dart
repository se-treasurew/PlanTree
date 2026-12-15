import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/platform/backup_file_service.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/task_item.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/domain/services/backup_validator_service.dart';
import 'package:plantree/presentation/views/planning_preview/preview_workspace.dart';

class _Files implements BackupFileService {
  String? source;
  String? saved;
  @override
  Future<String?> pickOpenJsonPath() async => source == null ? null : 'input';
  @override
  Future<String> readUtf8File(String path) async => source!;
  @override
  Future<String?> pickSaveJsonPath({required String suggestedFileName}) async =>
      'output';
  @override
  Future<void> writeUtf8File(String path, String content) async {
    saved = content;
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _key(String value) => find.byKey(ValueKey(value));
Finder _dialog(String label) =>
    find.descendant(of: find.byType(Dialog), matching: find.text(label));

void main() {
  late LocalPlanningRepository repo;
  late _Files files;
  late AppDatabase db;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = LocalPlanningRepository(db, clock: () => DateTime(2026, 12, 15));
    files = _Files();
    addTearDown(db.close);
  });

  Future<void> start(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.crispLight().copyWith(
          platform: size.width < 900
              ? TargetPlatform.android
              : TargetPlatform.windows,
        ),
        home: PreviewWorkspace(
          files: files,
          initial: await repo.load(),
          repository: repo,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> add(WidgetTester t, String title) async {
    await t.enterText(_key('planning-title'), title);
    await t.pumpAndSettle();
    await _tap(t, _dialog('创建'));
    expect(find.byType(Dialog), findsNothing);
  }

  testWidgets(
    'desktop creates, edits and moves a branch, then deletes its attribution root',
    (t) async {
      await start(t);
      expect(find.text('本机规划'), findsOneWidget);
      await _tap(t, find.text('新建长期目标'));
      await add(t, '研究项目');
      await _tap(t, find.text('添加下级任务'));
      await _tap(t, _dialog('周任务'));
      await add(t, '本周目标');
      await _tap(t, find.text('添加下级任务'));
      await add(t, '核对样本');
      var data = await repo.load();
      final day = data.tasks.values.firstWhere(
        (task) => task.granularity == Granularity.day,
      );
      expect(data.pathFor(day), ['研究项目', '本周目标']);
      await _tap(t, find.text('标记完成'));
      await _tap(t, find.text('编辑'));
      await t.enterText(_key('planning-note'), '复核完成');
      await _tap(t, _dialog('保存'));
      expect(find.text('复核完成'), findsOneWidget);
      await _tap(t, find.text('查看时间'));
      await _tap(t, find.text('更换上级'));
      await t.enterText(_key('planning-parent-search'), '研究');
      await t.pumpAndSettle();
      await _tap(t, _dialog('研究项目'));
      data = await repo.load();
      expect(data.tasks[day.id]!.goalId, data.goals.keys.single);
      expect(data.tasks[day.id]!.isDone, isTrue);
      expect(data.tasks[day.id]!.note, '复核完成');
      await _tap(t, _key('open-goal:${data.goals.keys.single}'));
      await _tap(t, find.text('归档'));
      expect(_dialog('保留待办'), findsOneWidget);
      await _tap(t, _key('commit-branch'));
      expect(find.text('添加下级任务'), findsNothing);
      await _tap(t, find.text('取消归档'));
      await _tap(t, find.text('删除'));
      expect(find.textContaining('直属的 2 项任务'), findsOneWidget);
      await _tap(t, _dialog('确认删除'));
      expect(
        (await repo.load()).tasks.values.every(
          (task) => task.parent.isIndependent,
        ),
        isTrue,
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('create with an optional parent and cancel a cross-period move', (
    t,
  ) async {
    final goal = await repo.saveGoal(title: '零件测试');
    final year = await repo.createTask(
      const CreateTaskInput(
        title: '跨年计划',
        periodKey: '2027',
        granularity: Granularity.year,
      ),
    );
    await start(t);
    await _tap(t, find.byTooltip('新建任务或长期目标'));
    await _tap(t, _key('planning-parent'));
    await _tap(t, _dialog('零件测试'));
    await add(t, '采购');
    final task = (await repo.load()).tasks.values.singleWhere(
      (v) => v.title == '采购',
    );
    expect(task.goalId, goal.id);
    Future<void> move() async {
      await _tap(t, find.text('更换上级'));
      await _tap(t, _dialog('跨年计划'));
      expect(find.text('确认跨期关联'), findsOneWidget);
    }

    await move();
    await _tap(t, _dialog('取消'));
    expect((await repo.load()).tasks[task.id]!.goalId, goal.id);
    await move();
    await _tap(t, _dialog('仍然关联'));
    final result = (await repo.load()).tasks[task.id]!;
    expect(result.parentId, year.id);
    expect(result.periodKey, task.periodKey);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'read-only, trial and local data stay independent, restore requires confirmation',
    (t) async {
      files.source = jsonEncode(
        const BackupValidatorService().serializeBackup([
          const TaskItem(
            id: 'test',
            title: '旧版任务',
            granularity: Granularity.day,
            periodKey: '2026-12-15',
            originalPeriodKey: '2026-11-01',
            deferCount: 3,
            createdAtUtcMs: 1,
            updatedAtUtcMs: 2,
          ),
        ]),
      );
      await start(t);
      Future<void> source(String action) async {
        await _tap(t, find.byTooltip('切换数据'));
        await _tap(t, _dialog(action));
      }

      await source('只读打开 JSON 备份');
      expect(find.text('编辑'), findsNothing);
      expect(find.text('更换上级'), findsNothing);
      await source('返回本机数据');
      expect((await repo.load()).canRestore, isTrue);
      await source('从 JSON 恢复到空库');
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await _tap(t, _dialog('取消'));
      expect((await repo.load()).canRestore, isTrue);
      await source('从 JSON 恢复到空库');
      await _tap(t, _dialog('确认恢复'));
      expect((await repo.load()).tasks.keys, ['test']);
      expect(find.textContaining('无法还原中间经过'), findsOneWidget);
      expect(find.text('试用顺延'), findsNothing);
      await source('打开演示样例');
      expect(find.text('试用顺延'), findsOneWidget);
      await source('返回本机数据');
      await source('导出本机备份');
      final output = jsonDecode(files.saved!) as Map<String, dynamic>;
      expect(output['format_version'], 2);
      expect(output['plan_events'], isEmpty);
      expect(output, equals(await repo.exportBackup()));
      expect(t.takeException(), isNull);
    },
  );

  for (final size in [const Size(320, 640), const Size(760, 360)]) {
    testWidgets('phone $size supports goal creation, search and detachment', (
      t,
    ) async {
      final goal = await repo.saveGoal(title: '考研冲刺');
      final task = await repo.createTask(
        const CreateTaskInput(
          title: '复习',
          periodKey: '2026-W51',
          granularity: Granularity.week,
        ),
      );
      await start(t, size: size);
      await _tap(t, find.text('按时间'));
      expect(find.text('本机'), findsOneWidget);
      expect(find.byTooltip('隐藏历史安排'), findsNothing);
      await _tap(t, find.text('按目标'));
      await _tap(t, _key('open-task:${task.id}'));
      await _tap(t, find.text('更换上级'));
      await _tap(t, _dialog('考研冲刺'));
      expect((await repo.load()).tasks[task.id]!.goalId, goal.id);
      await _tap(t, _key('open-task:${task.id}'));
      await _tap(t, find.text('更换上级'));
      await _tap(t, _dialog('独立任务'));
      expect((await repo.load()).tasks[task.id]!.parent.isIndependent, isTrue);
      await _tap(t, find.byTooltip('新建任务或长期目标'));
      await _tap(t, _dialog('长期目标'));
      await add(t, '完成论文');
      expect((await repo.load()).goals, hasLength(2));
      expect(t.takeException(), isNull);
    });
  }
}
