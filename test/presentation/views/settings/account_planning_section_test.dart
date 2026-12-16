import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/planning_draft.dart';
import 'package:plantree/domain/models/schedule_overlap.dart';
import 'package:plantree/domain/models/sync_profile.dart';
import 'package:plantree/domain/repositories/account_sync_controller.dart';
import 'package:plantree/domain/repositories/planning_account_controller.dart';
import 'package:plantree/domain/services/sync_engine.dart';
import 'package:plantree/presentation/providers/account_sync_providers.dart';
import 'package:plantree/presentation/views/settings/account_planning_section.dart';
import 'package:plantree/presentation/views/settings/account_sync_feedback.dart';
import 'package:plantree/presentation/views/settings/settings_section_card.dart';

final _account = SyncAccount(
  server: Uri.parse('http://127.0.0.1:18105'),
  userId: 'user',
  username: 'test',
);

class _Manager implements PlanningAccountController {
  _Manager(this.next);
  final PlanningTransition next;
  int checks = 0;
  int exports = 0;
  bool saved = true;
  final confirmed = <(PlanningTransition, bool, bool)>[];

  @override
  Future<PlanningReview> inspectPlanning() async {
    checks++;
    return (
      accountId: _account.userId,
      server: _account.server,
      transition: next,
      epoch: 'b',
      latest: 3,
      localEpoch: 'a',
      sequence: 1,
      pending: next == PlanningTransition.review ? 2 : 0,
      inFlight: false,
    );
  }

  @override
  Future<void> confirmPlanning(
    PlanningReview review, {
    required bool backupConfirmed,
    required bool devicesSynced,
  }) async {
    confirmed.add((review.transition, backupConfirmed, devicesSynced));
  }

  @override
  Future<List<PlanningDraft>> planningDrafts() async => const [];

  @override
  Future<bool> hasOfflinePlanningContent() async => false;

  @override
  Future<void> resolvePlanningDraft(
    PlanningDraft draft, {
    required bool apply,
    required List<ScheduleOverlapApproval> approvals,
  }) => throw UnimplementedError();
}

Future<void> _mount(WidgetTester t, _Manager manager) async {
  t.view.physicalSize = const Size(320, 568);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        planningAccountProvider.overrideWithValue(manager),
        accountSyncStateProvider.overrideWith(
          (ref) => Stream.value(
            AccountSyncState(
              account: _account,
              planningActive: manager.next == PlanningTransition.restore,
            ),
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.crispLight().copyWith(platform: TargetPlatform.android),
        home: Scaffold(
          body: SettingsLayout(
            touch: true,
            child: SingleChildScrollView(
              child: AccountPlanningSection(
                exportBackup: () async {
                  manager.exports++;
                  return manager.saved;
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  expect(manager.checks, 0);
  expect(manager.confirmed, isEmpty);
}

Future<void> _tap(WidgetTester t, String label) async {
  final finder = find.text(label);
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  test('同步提示只展示核对指引，不显示原始服务端或存储错误', () {
    String? message(String error) => accountSyncStatusDescription(
      AccountSyncState(
        sync: SyncStatus(
          phase: SyncPhase.needsAttention,
          error: error,
          pending: 2,
        ),
      ),
    );
    expect(message('sync_protocol_mismatch'), contains('双树与计划历史'));
    expect(message('sync_reset_required'), contains('备份'));
    expect(message('other private context'), isNot(contains('private')));
    expect(message('unknown'), contains('待上传 2 条'));
  });

  testWidgets('手动升级前必须完成备份和第二次确认，任一步取消均保持原协议', (t) async {
    final manager = _Manager(PlanningTransition.upgrade)..saved = false;
    await _mount(t, manager);
    await _tap(t, '检查双树同步');
    await _tap(t, '取消');
    expect(manager.exports, 0);
    await _tap(t, '检查双树同步');
    await _tap(t, '导出本机备份');
    expect(find.textContaining('已取消备份'), findsOneWidget);
    expect(find.text('各设备已同步，启用 V3'), findsNothing);
    expect(manager.confirmed, isEmpty);
    manager.saved = true;
    await _tap(t, '检查双树同步');
    await _tap(t, '导出本机备份');
    await _tap(t, '取消');
    expect(manager.confirmed, isEmpty);
    await _tap(t, '检查双树同步');
    await _tap(t, '导出本机备份');
    expect(manager.confirmed, isEmpty);
    await _tap(t, '各设备已同步，启用 V3');
    expect(manager.exports, 3);
    expect(manager.confirmed, [(PlanningTransition.upgrade, true, true)]);
  });

  for (final (transition, confirm, backup) in [
    (PlanningTransition.join, '加入双树同步', false),
    (PlanningTransition.review, '保留草稿并加入', true),
    (PlanningTransition.restore, '重新下载并核对', true),
  ]) {
    testWidgets('核对 $transition 不隐式执行切换', (t) async {
      final manager = _Manager(transition);
      await _mount(t, manager);
      await _tap(
        t,
        transition == PlanningTransition.restore ? '核对同步状态' : '检查双树同步',
      );
      if (backup) {
        if (transition == PlanningTransition.review) {
          expect(find.textContaining('2 条待发修改'), findsOneWidget);
        }
        await _tap(t, '导出本机备份');
      }
      expect(manager.confirmed, isEmpty);
      await _tap(t, confirm);
      expect(manager.exports, backup ? 1 : 0);
      expect(manager.confirmed, [(transition, backup, false)]);
    });
  }
}
