import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/platform/backup_file_service.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/data/local/app_database.dart';
import 'package:plantree/data/repositories/local_planning_repository.dart';
import 'package:plantree/domain/models/granularity.dart';
import 'package:plantree/domain/models/planning_draft.dart';
import 'package:plantree/domain/models/planning_snapshot.dart';
import 'package:plantree/domain/models/schedule_overlap.dart';
import 'package:plantree/domain/repositories/planning_lab.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/repositories/task_repository.dart';
import 'package:plantree/presentation/views/planning_preview/planning_lab_page.dart';

class _Lab implements PlanningLab {
  _Lab(this.repository);
  @override
  final LocalPlanningRepository repository;
  @override
  String label = 'A';
  @override
  String get backupPath => 'isolated/before-upgrade-A.json';
  @override
  Stream<int> get localWrites => writes.stream;
  @override
  Stream<int> get remoteHints => hints.stream;
  final writes = StreamController<int>.broadcast();
  final hints = StreamController<int>.broadcast();
  LabStage stage = LabStage.upgrade;
  int polls = 0, restores = 0;
  bool disconnected = false;
  @override
  Future<bool> get hasLocalWorkspace async => stage == LabStage.workspace;
  bool? applied;
  List<PlanningDraft> changes = [];
  @override
  Future<void> enable() async {
    stage = LabStage.workspace;
  }

  @override
  Future<LabStage> connect({
    bool confirmedRestore = false,
    bool reviewLegacy = false,
  }) async {
    polls++;
    if (disconnected) throw const SyncRemoteException('network');
    if (confirmedRestore || reviewLegacy) stage = LabStage.workspace;
    return stage;
  }

  @override
  Future<void> close() async {
    await hints.close();
    await writes.close();
  }

  @override
  Future<PlanningSnapshot> load() => repository.load();
  @override
  Future<int> pending() async => 0;
  @override
  Future<List<PlanningDraft>> drafts() async => changes;
  @override
  Future<void> resolve(
    PlanningDraft draft,
    bool apply,
    List<ScheduleOverlapApproval> approvals,
  ) async {
    applied = apply;
    changes = [];
  }

  @override
  Future<void> simulateRestore() async {
    restores++;
    stage = LabStage.restore;
  }
}

void main() {
  late _Lab lab;
  setUp(() async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    lab = _Lab(LocalPlanningRepository(db));
    await lab.repository.createTask(
      const CreateTaskInput(
        title: '复核实验数据',
        granularity: Granularity.day,
        periodKey: '2026-12-15',
      ),
    );
  });
  Future<void> open(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.crispLight().copyWith(platform: TargetPlatform.windows),
        home: PlanningLabPage(
          lab: lab,
          files: const FileSelectorBackupFileService(),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> click(WidgetTester t, String label) async {
    final target = find.text(label);
    expect(target, findsOneWidget);
    await t.ensureVisible(target);
    await t.tap(target);
    await t.pumpAndSettle();
  }

  for (final width in [480.0, 840.0, 944.0, 1250.0]) {
    testWidgets(
      'lab width $width confirms upgrade, supports offline editing and gated restore',
      (t) async {
        await open(t, Size(width, 680));
        expect(find.text('设备 A'), findsOneWidget);
        expect(find.text('启用演练账号的 V3 同步'), findsOneWidget);
        expect(find.text('复核实验数据'), findsNothing);
        await click(t, '确认备份和同步，启用 V3');
        expect(find.text('复核实验数据'), findsWidgets);
        expect(find.byTooltip('切换数据'), findsNothing);
        expect(find.byTooltip('导出备份'), findsOneWidget);
        expect(find.textContaining('仅保存在本机'), findsNothing);
        await click(t, '切到离线');
        final n = lab.polls;
        lab.writes.add(1);
        await t.pump(const Duration(seconds: 9));
        await t.pumpAndSettle();
        expect(lab.polls, n);
        expect(find.text('立即同步'), findsNothing);
        await click(t, '重新联网');
        expect(lab.polls, greaterThan(n));
        await click(t, '恢复演练');
        await click(t, '取消');
        expect(lab.restores, 0);
        await click(t, '恢复演练');
        await click(t, '开始演练');
        expect(lab.restores, 1);
        expect(find.text('演练服务已从快照恢复'), findsOneWidget);
        await click(t, '核对并恢复待发修改');
        expect(find.text('已同步'), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
      },
    );
  }
  testWidgets(
    'after a cold restart an upgraded device can edit without a server',
    (t) async {
      lab.stage = LabStage.workspace;
      lab.disconnected = true;
      await open(t, const Size(840, 620));
      expect(find.text('同步暂停'), findsOneWidget);
      expect(find.text('复核实验数据'), findsWidgets);
      await click(t, '切到离线');
      expect(find.text('离线 · 0 条待发'), findsOneWidget);
      lab.disconnected = false;
      await click(t, '重新联网');
      expect(find.text('已同步'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('B waits for A and a draft requires an explicit choice', (
    t,
  ) async {
    lab.label = 'B';
    lab.stage = LabStage.waiting;
    await open(t, const Size(920, 640));
    expect(find.text('等待设备 A 确认'), findsOneWidget);
    lab.stage = LabStage.workspace;
    lab.changes = [
      const PlanningDraft(
        id: 'draft',
        reason: 'plan_conflict',
        version: 'r',
        canApply: true,
        items: [
          PlanningDraftItem(
            title: '复核实验数据',
            current: '2026-12-17',
            proposed: '2026-12-19',
            deletes: false,
          ),
        ],
      ),
    ];
    await click(t, '刷新');
    await click(t, '核对草稿 · 1');
    expect(find.textContaining('2026-12-19'), findsOneWidget);
    await click(t, '稍后处理');
    expect(lab.applied, isNull);
    await click(t, '核对草稿 · 1');
    await click(t, '重新应用');
    expect(lab.applied, isTrue);
    expect(find.text('核对草稿 · 1'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
