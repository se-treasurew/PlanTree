import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/sync_profile.dart';
import 'package:plantree/domain/models/sync_session.dart';
import 'package:plantree/domain/repositories/account_sync_controller.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/services/sync_engine.dart';
import 'package:plantree/presentation/providers/account_sync_providers.dart';
import 'package:plantree/presentation/views/settings/account_sync_section.dart';

void main() {
  testWidgets('checks address capability and waits for an import choice', (
    tester,
  ) async {
    final _Controller controller = _Controller();
    addTearDown(controller.dispose);
    await _open(tester, controller);

    expect(find.text('离线模式'), findsOneWidget);
    expect(controller.checks, 0);
    await tester.tap(find.text('连接账号'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('account_sync_server')),
      'https://sync.example.invalid',
    );
    await tester.tap(find.text('检测服务器'));
    await tester.pumpAndSettle();
    expect(find.text('连接正常 · 注册关闭'), findsOneWidget);
    expect(find.text('注册账号'), findsNothing);
    await _enterLogin(tester);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(controller.connectChoice, isNull);

    await tester.tap(find.text('连接账号'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('检测服务器'));
    await tester.pumpAndSettle();
    await _enterLogin(tester);
    await tester.tap(find.text('合并上传'));
    await tester.pumpAndSettle();
    expect(controller.connectChoice, OfflineImportChoice.merge);
    expect(find.text('在线模式 · planner'), findsOneWidget);
  });

  testWidgets('allows registration and hides server error details', (
    tester,
  ) async {
    final _Controller controller = _Controller()
      ..allowRegistration = true
      ..connectError = const SyncRemoteException(
        'username_taken',
        'untrusted server text',
      );
    addTearDown(controller.dispose);
    await _open(tester, controller);
    await tester.tap(find.text('连接账号'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('检测服务器'));
    await tester.pumpAndSettle();
    expect(find.text('连接正常 · 已开放注册'), findsOneWidget);
    await tester.tap(find.text('注册账号'));
    await _enterLogin(tester);
    await tester.tap(find.text('仅使用账号数据'));
    await tester.pumpAndSettle();
    expect(controller.registered, isTrue);
    expect(find.text('此用户名已被使用。'), findsOneWidget);
    expect(find.textContaining('untrusted server text'), findsNothing);
  });

  testWidgets(
    'restores a conflict and keeps account active when export is canceled',
    (tester) async {
      final _Controller controller = _Controller()
        ..setOnline(pending: 2)
        ..copies.add(
          const SyncConflictItem(
            id: 'sample',
            taskId: 'task',
            field: 'note',
            localValue: 'losing note',
            remoteValue: 'agreed note',
            createdAt: 1000,
          ),
        );
      addTearDown(controller.dispose);
      int exports = 0;
      await _open(
        tester,
        controller,
        export: () async {
          exports++;
          return false;
        },
      );
      expect(find.text('待上传 2 条'), findsOneWidget);
      expect(find.text('1 处同步冲突待处理'), findsOneWidget);
      await tester.tap(find.text('查看冲突'));
      await tester.pumpAndSettle();
      expect(find.text('losing note'), findsOneWidget);
      await tester.tap(find.text('恢复副本'));
      await tester.pumpAndSettle();
      expect(controller.restored, 'sample');
      expect(find.text('暂无待处理的同步冲突。'), findsOneWidget);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('切回离线'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('导出后退出'));
      await tester.pumpAndSettle();
      expect(exports, 1);
      expect(controller.disconnections, 0);
      await tester.tap(find.text('切回离线'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('退出账号'));
      await tester.pumpAndSettle();
      expect(controller.disconnections, 1);
      expect(find.text('离线模式'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _enterLogin(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey<String>('account_sync_username')),
    'planner',
  );
  await tester.enterText(
    find.byKey(const ValueKey<String>('account_sync_password')),
    'test-only password',
  );
  await tester.tap(find.text('继续'));
  await tester.pumpAndSettle();
  expect(find.text('切换到在线模式'), findsOneWidget);
}

Future<void> _open(
  WidgetTester tester,
  _Controller controller, {
  Future<bool> Function()? export,
}) async {
  tester.view.physicalSize = const Size(368, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [accountSyncControllerProvider.overrideWithValue(controller)],
      child: MaterialApp(
        theme: AppTheme.crispLight(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccountSyncSection(exportBackup: export ?? () async => true),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _Controller implements AccountSyncController {
  final StreamController<AccountSyncState> _changes =
      StreamController<AccountSyncState>.broadcast();
  final List<SyncConflictItem> copies = <SyncConflictItem>[];
  final Uri server = Uri.parse('https://sync.example.invalid');
  bool allowRegistration = false;
  bool registered = false;
  int checks = 0;
  int disconnections = 0;
  String? restored;
  Object? connectError;
  OfflineImportChoice? connectChoice;

  @override
  AccountSyncState state = const AccountSyncState();

  @override
  Stream<AccountSyncState> get changes => _changes.stream;

  @override
  Uri get defaultServer => server;

  @override
  Future<SyncServerHealth> checkServer(Uri server) async {
    checks++;
    return SyncServerHealth(
      serverVersion: '2',
      epoch: 'epoch',
      allowRegistration: allowRegistration,
      requireEmailVerification: false,
    );
  }

  @override
  Future<void> connect({
    required Uri server,
    required String username,
    required String password,
    required bool register,
    required OfflineImportChoice importChoice,
  }) async {
    registered = register;
    connectChoice = importChoice;
    if (connectError case final Object error) throw error;
    setOnline();
  }

  @override
  Future<void> disconnect() async {
    disconnections++;
    state = const AccountSyncState();
    _changes.add(state);
  }

  @override
  Future<void> syncNow() async {}

  @override
  Future<List<SyncConflictItem>> conflicts() async =>
      List<SyncConflictItem>.of(copies);

  @override
  Future<void> resolveConflict(String id, {required bool restore}) async {
    if (restore) restored = id;
    copies.removeWhere((SyncConflictItem item) => item.id == id);
  }

  void setOnline({int pending = 0}) {
    state = AccountSyncState(
      account: SyncAccount(server: server, userId: 'user', username: 'planner'),
      sync: SyncStatus(
        phase: pending == 0 ? SyncPhase.synced : SyncPhase.pending,
        pending: pending,
      ),
    );
    _changes.add(state);
  }

  Future<void> dispose() => _changes.close();
}
