import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/platform/backup_file_service.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/services/backup_validator_service.dart';
import 'package:plantree/domain/services/planning_trial.dart';
import 'package:plantree/presentation/views/planning_preview/preview_canvas.dart';
import 'package:plantree/presentation/views/planning_preview/preview_controller.dart';
import 'package:plantree/presentation/views/planning_preview/preview_inspector.dart';
import 'package:plantree/presentation/views/planning_preview/preview_node.dart';
import 'package:plantree/presentation/views/planning_preview/preview_source.dart';
import 'package:plantree/presentation/views/planning_preview/preview_workspace.dart';
import 'package:plantree/presentation/widgets/linear_surface_button.dart';
import 'package:uuid/uuid.dart';

class _Picker implements BackupFileService {
  String? json;
  @override
  Future<String?> pickOpenJsonPath() async => json == null ? null : 'in-memory';
  @override
  Future<String> readUtf8File(String path) async => json!;
  @override
  Future<String?> pickSaveJsonPath({required String suggestedFileName}) =>
      throw StateError('No saving');
  @override
  Future<void> writeUtf8File(String path, String content) =>
      throw StateError('No writing');
}

Future<PreviewController> _start(
  WidgetTester tester, {
  Size size = const Size(1280, 800),
  _Picker? picker,
  bool phone = false,
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.crispLight().copyWith(
        platform: phone ? TargetPlatform.android : TargetPlatform.windows,
      ),
      home: PreviewWorkspace(files: picker ?? _Picker()),
    ),
  );
  await tester.pumpAndSettle();
  return tester.widget<PreviewCanvas>(find.byType(PreviewCanvas)).controller;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets(
    'a dense month opens at a readable scale without selecting an unrelated task',
    (tester) async {
      final c = await _start(tester, size: const Size(390, 800), phone: true);
      final source = c.selected!.task!;
      final tasks = List.generate(120, (i) {
        final key = '2027-01-${(i ~/ 4 + 1).toString().padLeft(2, '0')}';
        return source.copyWith(
          id: const Uuid().v7(),
          title: '一月任务 $i',
          parentId: null,
          periodKey: key,
          originalPeriodKey: key,
          deferCount: 0,
          sortOrder: i.toDouble(),
        );
      });
      c.load(
        PlanningSnapshot(
          tasks: [source.copyWith(parentId: null), ...tasks],
          today: c.data.today,
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('按时间'));
      await _tap(tester, find.byTooltip('下个月'));
      expect(c.monthKey, '2027-01');
      expect(c.selected, isNull);
      expect(c.cameras[c.perspective]!.entry(0, 0), greaterThanOrEqualTo(.7));
      expect(_key('open-task:${tasks.first.id}').hitTestable(), findsOneWidget);
      expect(find.byType(PreviewNode).evaluate().length, lessThan(30));
      await _tap(tester, find.byTooltip('适合屏幕'));
      expect(c.cameras[c.perspective]!.entry(0, 0), lessThan(.2));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('history accessibility target matches the visible action', (
    tester,
  ) async {
    final c = await _start(tester, size: const Size(390, 800), phone: true);
    c.locate(c.selected!.task!, record: c.data.history.last);
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('节点详情'));
    final label = find.text('定位当前安排');
    final target = tester.getSemantics(label);
    final button = find.ancestor(
      of: label,
      matching: find.byType(LinearSurfaceButton),
    );
    expect(target.rect.size, tester.getSize(button));
    expect(target.rect.height, greaterThanOrEqualTo(44));
    await _tap(tester, label);
    expect(c.selected!.task!.id, c.data.history.last.taskId);
  });

  test(
    'large JSON opens off the UI isolate and keeps the original task IDs',
    () async {
      final trial = PlanningTrial.example();
      final source = trial.tasks[trial.history.first.taskId]!;
      final tasks = List.generate(
        240,
        (i) => source.copyWith(
          id: const Uuid().v7(),
          title: '大备份任务 $i',
          parentId: null,
        ),
      );
      final picker = _Picker()
        ..json = jsonEncode(
          const BackupValidatorService().serializeBackup(tasks),
        );
      expect(picker.json!.length, greaterThan(65536));
      final result = (await pickPreview(picker))!;
      expect(result.readOnly, isTrue);
      expect(result.tasks.keys, unorderedEquals(tasks.map((task) => task.id)));
      expect(result.tasks[tasks.last.id]!.deferCount, 2);
      expect(result.history, isEmpty);
    },
  );

  testWidgets('touch pinch below 100% keeps the selected occurrence tappable', (
    tester,
  ) async {
    final c = await _start(tester, size: const Size(375, 775), phone: true);
    final id = c.selected!.nodeId;
    final point = tester.getCenter(_key('open-$id'));
    double zoom() => c.cameras[c.perspective]!.entry(0, 0);
    final before = zoom();
    final left = await tester.startGesture(
      point - const Offset(66, 0),
      pointer: 1,
    );
    final right = await tester.startGesture(
      point + const Offset(66, 0),
      pointer: 2,
    );
    await tester.pump();
    for (final dx in [54.0, 44.0, 35.0]) {
      await left.moveTo(point - Offset(dx, 0));
      await right.moveTo(point + Offset(dx, 0));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    expect(zoom(), lessThan(before));
    expect(c.selected!.nodeId, id);
    expect(find.byType(PreviewInspector), findsNothing);
    await _tap(tester, _key('open-$id'));
    expect(find.byType(PreviewInspector), findsOneWidget);
    expect(c.selected!.nodeId, id);
    expect(tester.takeException(), isNull);
  });

  test('selection follows task identity through a folded branch, with a return link to its record', () {
    final c = PreviewController(PlanningTrial.example());
    addTearDown(c.dispose);
    final task = c.selected!.task!;
    c.toggleFold(c.projection.roots.first);
    c.locate(task, record: c.data.history.first);
    final historical = c.selected!.nodeId;
    c.switchPerspective(TreePerspective.goal);
    expect(c.selected!.taskId, task.id);
    expect(c.folded, isEmpty);
    c.switchPerspective(TreePerspective.time);
    expect(c.selected!.nodeId, historical);
    c.toggleHistory();
    expect(c.selected!.task, task);
    expect(c.projection.nodes.where((n) => n.record != null), isEmpty);
  });

  testWidgets(
    'desktop visits the previous Friday, the current task, and the list',
    (tester) async {
      final c = await _start(tester);
      final id = c.selected!.task!.id;
      await _tap(tester, _key('visit-2026-12-18'));
      expect(c.byTime, isTrue);
      expect(c.selected!.record!.taskId, id);
      expect(find.text('历史安排 · 只读'), findsOneWidget);
      expect(find.text('试用顺延'), findsNothing);
      await _tap(tester, find.text('定位当前安排'));
      expect(c.selected!.task!.periodKey, '2026-12-21');
      await _tap(tester, find.byTooltip('切换到列表'));
      expect(find.byType(PreviewList), findsOneWidget);
      await _tap(tester, find.text('按目标'));
      expect(c.selected!.taskId, id);
      expect(
        c.projection.nodes.where((node) => node.taskId == id),
        hasLength(1),
      );
      await _tap(tester, find.byTooltip('切换到树形图'));
      for (final label in ['缩小', '放大', '定位选中节点', '适合屏幕', '切换横纵布局']) {
        await _tap(tester, find.byTooltip(label));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'three successive zoom-outs below 100% reverse exactly and survive a round trip',
    (tester) async {
      final c = await _start(tester, size: const Size(1200, 735));
      final task = c.selected!.taskId;
      double zoom() => c.cameras[c.perspective]!.entry(0, 0);
      final initial = zoom();
      expect(initial, lessThan(1));
      for (int i = 0; i < 3; i++) {
        final before = zoom();
        await _tap(tester, find.byTooltip('缩小'));
        expect(zoom(), closeTo(before / 1.25, 0.00001));
      }
      final small = zoom();
      await _tap(tester, find.text('按时间'));
      await _tap(tester, find.text('按目标'));
      expect(c.selected!.taskId, task);
      expect(zoom(), closeTo(small, 0.00001));
      for (int i = 0; i < 3; i++) {
        await _tap(tester, find.byTooltip('放大'));
      }
      expect(zoom(), closeTo(initial, 0.00001));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('create goal and add a day without intermediate containers', (
    tester,
  ) async {
    final c = await _start(tester);
    await _tap(tester, find.byTooltip('新建样例'));
    await _tap(
      tester,
      find.descendant(of: find.byType(Dialog), matching: find.text('长期目标')),
    );
    await tester.enterText(_key('trial-title'), '读完十本书');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('创建'));
    expect(find.byType(Dialog), findsNothing);
    expect(c.selected!.goal!.title, '读完十本书');
    await _tap(tester, find.text('添加下级任务'));
    await _tap(tester, find.text('日任务').last);
    await tester.enterText(_key('trial-title'), '打开第一章');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('创建'));
    final task = c.selected!.task!;
    expect(c.data.pathFor(task), ['读完十本书']);
    await _tap(tester, find.text('查看时间'));
    expect(c.selected!.taskId, task.id);
    expect(tester.takeException(), isNull);
  });

  testWidgets('trial weekly deferral crosses a week and has one active node', (
    tester,
  ) async {
    final c = await _start(tester);
    final independent = c.projection.nodes.firstWhere(
      (n) => n.title == '提交报销单',
    );
    await _tap(tester, _key('open-${independent.nodeId}'));
    await _tap(tester, find.text('试用顺延'));
    await _tap(tester, _key('period_picker_confirm'));
    expect(c.byTime, isTrue);
    expect(c.selected!.task!.periodKey, '2026-W53');
    expect(c.data.recordsFor(independent.taskId!).single.origin, '2026-W52');
    expect(c.data.recordsFor(independent.taskId!).single.wasOverdue, isFalse);
    await _tap(tester, find.byTooltip('下个月'));
    expect(c.monthKey, '2027-01');
    expect(c.projection[independent.nodeId], isNotNull);
    expect(c.selected!.nodeId, independent.nodeId);
    await _tap(tester, find.byTooltip('下个月'));
    expect(c.monthKey, '2027-02');
    expect(c.selected, isNull);
    await _tap(tester, find.byTooltip('上个月'));
    expect(c.selected, isNull);
    await _tap(tester, find.byTooltip('上个月'));
    expect(c.monthKey, '2026-12');
  });

  testWidgets(
    'read-only preview never writes, cancel and parse failure preserve state',
    (tester) async {
      final picker = _Picker();
      final c = await _start(tester, picker: picker);
      final previous = c.data;
      Future<void> open() async {
        await _tap(tester, find.byTooltip('切换数据'));
        await _tap(tester, find.text('只读打开 JSON 备份'));
      }

      await open();
      expect(c.data, same(previous));
      picker.json = 'not-json';
      await open();
      expect(c.data, same(previous));
      expect(find.textContaining('无法读取'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      picker.json = jsonEncode(
        const BackupValidatorService().serializeBackup([
          for (final task in previous.tasks.values) task.copyWith(goalId: null),
        ]),
      );
      await open();
      expect(c.data.readOnly, isTrue);
      expect(c.data.history, isEmpty);
      expect(find.textContaining('无法还原中间经过'), findsOneWidget);
      expect(find.byTooltip('新建样例'), findsNothing);
      expect(find.text('试用顺延'), findsNothing);
      await _tap(tester, find.byTooltip('切换数据'));
      await _tap(tester, find.text('返回我的样例'));
      expect(c.data, same(previous));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rotation and all three phone layouts keep the same record in view',
    (tester) async {
      final c = await _start(tester, size: const Size(375, 775), phone: true);
      final task = c.selected!.task!;
      final record = c.data.history.first;
      c.locate(task, record: record);
      await tester.pumpAndSettle();
      void expectVisible() {
        expect(c.selected!.record, same(record));
        expect(_key('open-record:${record.id}').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      }

      expectVisible();
      for (final compact in [false, false, true]) {
        await _tap(tester, find.byTooltip('切换横纵布局'));
        expect(c.compactPhone, compact);
        expectVisible();
      }
      for (final size in [const Size(775, 375), const Size(375, 775)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expectVisible();
        await _tap(tester, find.byTooltip('切换到列表'));
        expectVisible();
        await _tap(tester, find.byTooltip('切换到树形图'));
        expectVisible();
      }
      await _tap(tester, _key('open-record:${record.id}'));
      await _tap(tester, find.text('定位当前安排'));
      expect(c.selected!.task, same(task));
      expect(_key('open-task:${task.id}').hitTestable(), findsOneWidget);
    },
  );

  for (final size in [
    const Size(320, 680),
    const Size(780, 360),
    const Size(412, 845),
  ]) {
    testWidgets('touch sheet and perspective switching at $size', (
      tester,
    ) async {
      final c = await _start(tester, size: size, phone: true, scale: 1.15);
      expect(tester.takeException(), isNull);
      final id = c.selected!.taskId;
      await _tap(tester, find.text('按时间'));
      expect(c.selected!.taskId, id);
      await _tap(tester, find.byTooltip('节点详情'));
      expect(find.byType(PreviewInspector), findsOneWidget);
      if (size.height < 480) {
        await tester.drag(
          find.descendant(
            of: find.byType(PreviewInspector),
            matching: find.byType(ListView),
          ),
          const Offset(0, -280),
        );
        await tester.pumpAndSettle();
      }
      await _tap(tester, _key('visit-2026-12-18'));
      expect(c.selected!.record!.taskId, id);
      expect(find.byType(PreviewInspector), findsNothing);
      await _tap(tester, find.byTooltip('隐藏历史安排'));
      expect(c.selected!.taskId, id);
      await _tap(tester, find.byTooltip('切换到列表'));
      await _tap(tester, find.text('按目标'));
      expect(c.selected!.taskId, id);
      expect(tester.takeException(), isNull);
    });
  }
}
