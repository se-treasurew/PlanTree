import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plantree/core/theme/app_theme.dart';
import 'package:plantree/domain/models/domain_exception.dart';
import 'package:plantree/domain/models/sync_profile.dart';
import 'package:plantree/domain/models/sync_session.dart';
import 'package:plantree/domain/repositories/account_sync_controller.dart';
import 'package:plantree/domain/repositories/sync_backend.dart';
import 'package:plantree/domain/services/sync_engine.dart';
import 'package:plantree/presentation/providers/account_sync_providers.dart';
import 'package:plantree/presentation/providers/shell_navigation_provider.dart';
import 'package:plantree/presentation/shell/nav_rail_bar.dart';
import 'package:plantree/presentation/views/settings/account_sync_feedback.dart';
import 'package:plantree/presentation/views/settings/account_sync_section.dart';

void main() {
  testWidgets('late password read respects an explicit opt-out until sign-in', (
    tester,
  ) async {
    final pending = Completer<String?>();
    final controller = _Controller()
      ..allowRegistration = true
      ..rememberedUsername = 'planner'
      ..rememberedPasswordFlag = true
      ..pendingPassword = pending;
    addTearDown(controller.dispose);
    await _open(tester, controller);
    await tester.tap(find.text('连接服务器'));
    await tester.pumpAndSettle();
    final remember = find.byKey(
      const ValueKey('account_sync_remember_password'),
    );
    final password = find.byKey(const ValueKey('account_sync_password'));
    expect(tester.widget<Checkbox>(remember).value, isTrue);
    await tester.tap(remember);
    await tester.pumpAndSettle();
    expect(tester.widget<Checkbox>(remember).value, isFalse);

    pending.complete('previous credential');
    await tester.pumpAndSettle();
    void checkOptOut() {
      expect(tester.widget<Checkbox>(remember).value, isFalse);
      expect(tester.widget<TextFormField>(password).controller!.text, isEmpty);
    }

    checkOptOut();
    await tester.tap(find.text('注册账号'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('登录账号'));
    await tester.pumpAndSettle();
    checkOptOut();
    await tester.enterText(password, 'OnlyForThisTest!');
    await tester.tap(find.text('连接并同步'));
    await tester.pumpAndSettle();
    expect(controller.connectedRememberPassword, isFalse);
    expect(controller.connectedPassword, 'OnlyForThisTest!');
  });

  testWidgets('delayed saved password never populates the registration form', (
    tester,
  ) async {
    final pending = Completer<String?>();
    final controller = _Controller()
      ..allowRegistration = true
      ..rememberedUsername = 'planner'
      ..pendingPassword = pending;
    addTearDown(controller.dispose);
    await _open(tester, controller, viewport: const Size(320, 640));
    await tester.tap(find.text('连接服务器'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('注册账号'));
    await tester.pumpAndSettle();
    pending.complete('synthetic password');
    await tester.pumpAndSettle();
    String password() => tester
        .widget<EditableText>(
          find.descendant(
            of: find.byKey(const ValueKey('account_sync_password')),
            matching: find.byType(EditableText),
          ),
        )
        .controller
        .text;
    expect(password(), isEmpty);
    await tester.tap(find.text('登录账号'));
    await tester.pumpAndSettle();
    expect(password(), 'synthetic password');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'sign-in fields remain editable with a short landscape viewport',
    (tester) async {
      final controller = _Controller();
      addTearDown(controller.dispose);
      await _open(tester, controller, viewport: const Size(700, 360));
      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();
      final name = find.byKey(const ValueKey('account_sync_username'));
      await tester.ensureVisible(name);
      await tester.pumpAndSettle();
      await tester.enterText(name, 'planner');
      tester.view.viewInsets = const FakeViewPadding(bottom: 228);
      await tester.pumpAndSettle();
      await tester.ensureVisible(name);
      await tester.pumpAndSettle();
      expect(tester.getCenter(name).dy, lessThan(132));
      expect(find.text('planner'), findsOneWidget);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('planner'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'checks server capability, shows inline offline merge choice, and connects',
    (tester) async {
      final _Controller controller = _Controller()..offlineTasks = 5;
      addTearDown(controller.dispose);
      await _open(tester, controller);

      expect(find.text('离线模式'), findsOneWidget);
      expect(controller.checks, 0);
      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('account_sync_server')),
        'https://sync.example.invalid',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_check_server')),
      );
      await tester.pumpAndSettle();
      expect(find.text('连接正常 · 注册关闭'), findsOneWidget);
      expect(find.text('注册账号'), findsOneWidget);
      expect(find.text('本机离线任务处理（共 5 条）'), findsOneWidget);
      await tester.tap(find.text('注册账号'));
      await tester.pumpAndSettle();
      expect(find.textContaining('当前服务器未开放自助注册'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(controller.connectChoice, isNull);

      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_check_server')),
      );
      await tester.pumpAndSettle();
      await _enterCredentialsAndSubmit(tester, submitLabel: '连接并同步');
      expect(controller.connectChoice, OfflineImportChoice.merge);
      expect(find.text('在线模式 · planner'), findsOneWidget);
    },
  );

  testWidgets(
    'surfaces error instead of hiding offline tasks when offlineTaskCount fails',
    (tester) async {
      final _Controller controller = _Controller()
        ..offlineCountError = StateError('db upgrade failed');
      addTearDown(controller.dispose);
      await _open(tester, controller);

      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();
      expect(find.text('连接同步服务器'), findsNothing);
      expect(find.text('无法读取本机离线任务，请重启应用后重试。'), findsOneWidget);
    },
  );

  testWidgets(
    'requires explicit HTTP consent for non-loopback HTTP and keeps dialog open on error',
    (tester) async {
      final _Controller controller = _Controller()
        ..allowRegistration = true
        ..offlineTasks = 3
        ..connectError = const SyncRemoteException(
          'username_taken',
          'untrusted server text',
        );
      addTearDown(controller.dispose);
      await _open(tester, controller);
      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('account_sync_server')),
        'http://192.168.1.25:8080',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('account_sync_allow_http')),
        findsOneWidget,
      );

      // Blocked until user explicitly confirms HTTP risk.
      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_check_server')),
      );
      await tester.pumpAndSettle();
      expect(controller.checks, 0);
      expect(find.textContaining('请先勾选确认明文 HTTP 风险'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_allow_http')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_check_server')),
      );
      await tester.pumpAndSettle();
      expect(controller.checks, 1);
      expect(controller.checkedAllowHttp, isTrue);
      expect(find.text('连接正常 · 已开放注册'), findsOneWidget);

      await tester.tap(find.text('注册账号'));
      await tester.pumpAndSettle();

      // Registration enforces >= 8 chars with at least 2 of letter/digit/symbol.
      for (final String weak in <String>['abc1234', 'abcdefgh', '12345678']) {
        await _enterCredentialsAndSubmit(
          tester,
          password: weak,
          submitLabel: '注册并同步',
        );
        expect(find.text('密码至少 8 位，且须包含字母、数字、符号中的至少两种。'), findsOneWidget);
        expect(controller.connectChoice, isNull);
      }
      expect(isValidAccountPassword('abcd1234'), isTrue);
      expect(isValidAccountPassword('abcd!@#\$'), isTrue);
      expect(isValidAccountPassword('1234!@#\$'), isTrue);
      expect(isValidAccountPassword('!@#\$%^&*'), isFalse);

      await tester.tap(
        find.byKey(const ValueKey<String>('account_import_account_only')),
      );
      await tester.pumpAndSettle();
      await _enterCredentialsAndSubmit(
        tester,
        password: 'abcd1234',
        submitLabel: '注册并同步',
      );
      expect(controller.registered, isTrue);
      expect(controller.connectedAllowHttp, isTrue);
      expect(controller.connectChoice, OfflineImportChoice.accountOnly);
      // Dialog remains open with error shown and form preserved.
      expect(find.text('连接同步服务器'), findsOneWidget);
      expect(find.text('此用户名已被使用。'), findsOneWidget);
      expect(find.textContaining('untrusted server text'), findsNothing);
    },
  );

  testWidgets('prefills saved server, username, and HTTP consent', (
    tester,
  ) async {
    final _Controller controller = _Controller()
      ..server = Uri.parse('http://192.168.1.63:8080')
      ..rememberedUsername = 'saved_user'
      ..rememberedAllowHttp = true;
    addTearDown(controller.dispose);
    await _open(tester, controller);

    await tester.tap(find.text('连接服务器'));
    await tester.pumpAndSettle();
    expect(find.text('http://192.168.1.63:8080'), findsOneWidget);
    expect(find.text('saved_user'), findsOneWidget);
    final Checkbox box = tester.widget<Checkbox>(
      find.byKey(const ValueKey<String>('account_sync_allow_http')),
    );
    expect(box.value, isTrue);
  });

  testWidgets(
    'remembers password when opted in, prefills after disconnect, and clears autofill on username edit',
    (tester) async {
      final _Controller controller = _Controller()
        ..server = Uri.parse('https://sync.example.invalid')
        ..rememberedUsername = 'planner';
      addTearDown(controller.dispose);
      await _open(tester, controller);

      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('account_sync_password')),
        'Plan2026!',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_remember_password')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('连接并同步'));
      await tester.pumpAndSettle();
      expect(controller.connectedRememberPassword, isTrue);
      expect(find.text('在线模式 · planner'), findsOneWidget);

      // Sign out and reopen: saved password is prefilled and submits directly.
      await tester.tap(find.text('切回离线'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('退出账号'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();
      final Checkbox rememberBox = tester.widget<Checkbox>(
        find.byKey(const ValueKey<String>('account_sync_remember_password')),
      );
      expect(rememberBox.value, isTrue);
      final EditableText prefilledPw = tester.widget<EditableText>(
        find.descendant(
          of: find.byKey(const ValueKey<String>('account_sync_password')),
          matching: find.byType(EditableText),
        ),
      );
      expect(prefilledPw.controller.text, 'Plan2026!');

      // Editing username clears the autofilled password so it is never sent for another user.
      await tester.enterText(
        find.byKey(const ValueKey<String>('account_sync_username')),
        'other_user',
      );
      await tester.pumpAndSettle();
      expect(prefilledPw.controller.text, isEmpty);

      // Reopening with saved username again allows one-click sign-in without re-typing password.
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('连接并同步'));
      await tester.pumpAndSettle();
      expect(find.text('在线模式 · planner'), findsOneWidget);
      expect(controller.connectedPassword, 'Plan2026!');
    },
  );

  testWidgets(
    'connects directly without requiring server check while keeping check button usable',
    (tester) async {
      final _Controller controller = _Controller()
        ..server = Uri.parse('https://sync.example.invalid')
        ..rememberedUsername = 'planner'
        ..offlineTasks = 4;
      addTearDown(controller.dispose);
      await _open(tester, controller);

      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();

      // Offline merge selector, segmented register tab, and submit work without manual check.
      expect(find.text('本机离线任务处理（共 4 条）'), findsOneWidget);
      expect(find.text('注册账号'), findsOneWidget);
      expect(find.text('检测'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey<String>('account_sync_password')),
        'Plan2026',
      );
      await tester.tap(find.text('连接并同步'));
      await tester.pumpAndSettle();

      expect(controller.checks, 0);
      expect(controller.connectChoice, OfflineImportChoice.merge);
      expect(find.text('在线模式 · planner'), findsOneWidget);
    },
  );

  testWidgets(
    'switching to register tab and tapping forgot password probe server capabilities on demand',
    (tester) async {
      final _Controller controller = _Controller()
        ..allowRegistration = true
        ..requireEmailVerification = true
        ..emailEnabled = true
        ..offlineTasks = 25;
      addTearDown(controller.dispose);
      await _open(tester, controller, viewport: const Size(360, 780));

      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();
      expect(controller.checks, 0);

      // Tapping register tab automatically probes server capabilities and shows email fields.
      await tester.tap(find.text('注册账号'));
      await tester.pumpAndSettle();
      expect(controller.checks, 1);
      expect(find.text('连接正常 · 已开放注册'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('account_sync_email')),
        findsOneWidget,
      );

      // Switching back to login and tapping forgot password opens reset dialog cleanly.
      await tester.tap(find.text('登录账号'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_forgot_password')),
      );
      await tester.pumpAndSettle();
      expect(find.text('通过邮箱重置密码'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tapping forgot password without email configured probes and explains clearly',
    (tester) async {
      final _Controller controller = _Controller()..emailEnabled = false;
      addTearDown(controller.dispose);
      await _open(tester, controller);

      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_forgot_password')),
      );
      await tester.pumpAndSettle();
      expect(controller.checks, 1);
      expect(find.textContaining('当前服务器未配置邮件服务'), findsOneWidget);
    },
  );

  testWidgets(
    'restores a conflict, forwards domain validation messages, and signs out cleanly',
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
      expect(
        accountSyncErrorText(
          const DomainValidationException('原任务已删除。你可以复制此处保存的文本。'),
        ),
        '原任务已删除。你可以复制此处保存的文本。',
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

  testWidgets(
    'supports password visibility toggle, email registration, bind email, and change password logout',
    (tester) async {
      final _Controller controller = _Controller()
        ..allowRegistration = true
        ..requireEmailVerification = true
        ..emailEnabled = true;
      addTearDown(controller.dispose);
      await _open(tester, controller);

      await tester.tap(find.text('连接服务器'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_check_server')),
      );
      await tester.pumpAndSettle();

      // Password field starts obscured and toggles cleanly via eye button.
      final Finder pwInput = find.descendant(
        of: find.byKey(const ValueKey<String>('account_sync_password')),
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(pwInput).obscureText, isTrue);
      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_password_toggle')),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(pwInput).obscureText, isFalse);

      // Register with email verification code.
      await tester.tap(find.text('注册账号'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('account_sync_username')),
        'new_planner',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('account_sync_email')),
        'new@example.com',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('account_sync_send_code')),
      );
      await tester.pumpAndSettle();
      expect(controller.sentPurposes, <String>['register']);
      await tester.enterText(
        find.byKey(const ValueKey<String>('account_sync_email_code')),
        '123456',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('account_sync_password')),
        'Plan2026',
      );
      await tester.tap(find.text('注册并同步'));
      await tester.pumpAndSettle();
      expect(controller.registeredEmail, 'new@example.com');
      expect(controller.registeredCode, '123456');
      expect(find.text('在线模式 · new_planner'), findsOneWidget);

      // Change password signs out this device and shows re-login guidance.
      await _submitPasswordChange(tester);
      expect(controller.passwordChanges, 1);
      expect(find.text('离线模式'), findsOneWidget);
      expect(find.textContaining('密码已修改，所有设备均已退出登录'), findsOneWidget);
    },
  );

  testWidgets('shows explicit recovery after remote password change', (
    tester,
  ) async {
    final _Controller controller = _Controller()
      ..setOnline()
      ..passwordChangeResult = AccountPasswordChange.requiresSignIn;
    addTearDown(controller.dispose);
    await _open(tester, controller);
    await _submitPasswordChange(tester);

    const String guidance = '密码已修改，请使用新密码重新登录或切回离线。';
    expect(find.text(guidance), findsAtLeastNWidgets(1));
    expect(find.text('同步操作未完成，请稍后重试。'), findsNothing);
    expect(find.text('internal credential error'), findsNothing);
    final Finder submit = find.byKey(
      const ValueKey<String>('change_pw_submit'),
    );
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(controller.passwordChanges, 1);

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text(guidance), findsOneWidget);
    expect(find.text('重新登录'), findsOneWidget);
    expect(find.text('切回离线'), findsOneWidget);
  });

  testWidgets(
    'shows credential warning after the settings workspace is rebuilt',
    (tester) async {
      final _Controller controller = _Controller()
        ..setOnline()
        ..passwordChangeResult =
            AccountPasswordChange.signedOutWithCredentialWarning;
      addTearDown(controller.dispose);
      await _open(tester, controller);
      await _submitPasswordChange(tester);

      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester, controller);
      expect(find.text('离线模式'), findsOneWidget);
      expect(find.text('连接服务器'), findsOneWidget);
      expect(find.textContaining('部分已保存凭据暂时无法清除'), findsOneWidget);
      expect(find.text('修改密码'), findsNothing);
    },
  );

  testWidgets('legacy account without email can bind email from settings', (
    tester,
  ) async {
    final _Controller controller = _Controller()..setOnline();
    addTearDown(controller.dispose);
    await _open(tester, controller);

    expect(find.textContaining('未绑定邮箱'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('account_sync_bind_email')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('account_sync_email')),
      'legacy@example.com',
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('account_sync_send_code')),
    );
    await tester.pumpAndSettle();
    expect(controller.sentBindEmails, <String>['legacy@example.com']);
    await tester.enterText(
      find.byKey(const ValueKey<String>('account_sync_email_code')),
      '654321',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('bind_email_password')),
      'Plan2026',
    );
    await tester.tap(find.byKey(const ValueKey<String>('bind_email_submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('邮箱：legacy@example.com'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('account_sync_bind_email')),
      findsNothing,
    );
  });

  testWidgets('NavRailBar shows offline/online sync entry and opens settings', (
    tester,
  ) async {
    AppSection? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.crispLight(),
        home: Scaffold(
          body: NavRailBar(
            activeSection: AppSection.day,
            onSelect: (AppSection next) => selected = next,
            syncState: const AccountSyncState(),
          ),
        ),
      ),
    );
    expect(find.text('离线'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('nav_sync_status')));
    await tester.pumpAndSettle();
    expect(selected, AppSection.settings);
  });
}

Future<void> _enterCredentialsAndSubmit(
  WidgetTester tester, {
  String password = 'test-only password',
  required String submitLabel,
}) async {
  await tester.enterText(
    find.byKey(const ValueKey<String>('account_sync_username')),
    'planner',
  );
  await tester.enterText(
    find.byKey(const ValueKey<String>('account_sync_password')),
    password,
  );
  await tester.tap(find.text(submitLabel));
  await tester.pumpAndSettle();
}

Future<void> _submitPasswordChange(WidgetTester tester) async {
  await tester.tap(
    find.byKey(const ValueKey<String>('account_sync_change_password')),
  );
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const ValueKey<String>('change_pw_current')),
    'Plan2026',
  );
  await tester.enterText(
    find.byKey(const ValueKey<String>('change_pw_next')),
    'NextPass99',
  );
  await tester.enterText(
    find.byKey(const ValueKey<String>('change_pw_confirm')),
    'NextPass99',
  );
  await tester.tap(find.byKey(const ValueKey<String>('change_pw_submit')));
  await tester.pumpAndSettle();
}

Future<void> _open(
  WidgetTester tester,
  _Controller controller, {
  Future<bool> Function()? export,
  Size viewport = const Size(420, 820),
}) async {
  tester.view.physicalSize = viewport;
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
  final List<String> sentPurposes = <String>[];
  final List<String> sentBindEmails = <String>[];
  Uri server = Uri.parse('https://sync.example.invalid');
  String? rememberedUsername;
  bool rememberedAllowHttp = false;
  bool rememberedPasswordFlag = false;
  Completer<String?>? pendingPassword;
  final Map<String, String> savedPasswords = <String, String>{};
  bool allowRegistration = false;
  bool requireEmailVerification = false;
  bool emailEnabled = false;
  bool registered = false;
  bool checkedAllowHttp = false;
  bool connectedAllowHttp = false;
  bool connectedRememberPassword = false;
  String? connectedPassword;
  String? registeredEmail;
  String? registeredCode;
  int offlineTasks = 0;
  int checks = 0;
  int disconnections = 0;
  int passwordChanges = 0;
  AccountPasswordChange passwordChangeResult = AccountPasswordChange.signedOut;
  String? restored;
  Object? offlineCountError;
  Object? connectError;
  OfflineImportChoice? connectChoice;

  @override
  AccountSyncState state = const AccountSyncState();

  @override
  Stream<AccountSyncState> get changes => _changes.stream;

  @override
  Uri get defaultServer => server;

  @override
  String? get savedUsername => rememberedUsername;

  @override
  bool get savedAllowInsecureHttp => rememberedAllowHttp;

  @override
  bool get savedRememberPassword => rememberedPasswordFlag;

  @override
  Future<String?> loadSavedPassword({
    required Uri server,
    required String identifier,
    bool allowInsecureHttp = false,
  }) async {
    final pending = pendingPassword;
    if (pending != null) return pending.future;
    return savedPasswords['$server|${identifier.trim().toLowerCase()}'];
  }

  @override
  Future<int> offlineTaskCount() async {
    if (offlineCountError != null) throw offlineCountError!;
    return offlineTasks;
  }

  @override
  Future<SyncServerHealth> checkServer(
    Uri server, {
    bool allowInsecureHttp = false,
  }) async {
    checks++;
    checkedAllowHttp = allowInsecureHttp;
    return SyncServerHealth(
      serverVersion: '2',
      epoch: 'epoch',
      allowRegistration: allowRegistration,
      requireEmailVerification: requireEmailVerification,
      emailEnabled: emailEnabled,
    );
  }

  @override
  Future<void> sendEmailCode({
    required Uri server,
    required String email,
    required String purpose,
    bool allowInsecureHttp = false,
  }) async {
    sentPurposes.add(purpose);
  }

  @override
  Future<void> sendBindEmailCode(String email) async {
    sentBindEmails.add(email);
  }

  @override
  Future<void> bindEmail({
    required String email,
    required String code,
    required String currentPassword,
  }) async {
    final SyncAccount current = state.account!;
    state = AccountSyncState(
      account: SyncAccount(
        server: current.server,
        userId: current.userId,
        username: current.username,
        email: email,
        allowInsecureHttp: current.allowInsecureHttp,
      ),
      sync: state.sync,
    );
    _changes.add(state);
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    passwordChanges++;
    state = passwordChangeResult == AccountPasswordChange.requiresSignIn
        ? AccountSyncState(
            account: state.account,
            sync: const SyncStatus(
              phase: SyncPhase.needsAttention,
              error: 'internal credential error',
            ),
            passwordChange: passwordChangeResult,
          )
        : AccountSyncState(passwordChange: passwordChangeResult);
    _changes.add(state);
    if (passwordChangeResult != AccountPasswordChange.signedOut) {
      throw const SyncRemoteException(
        'password_changed',
        'internal credential error',
      );
    }
  }

  @override
  Future<void> resetPasswordByEmail({
    required Uri server,
    required String email,
    required String code,
    required String newPassword,
    bool allowInsecureHttp = false,
  }) async {}

  @override
  Future<void> connect({
    required Uri server,
    required String username,
    required String password,
    required bool register,
    required OfflineImportChoice importChoice,
    bool allowInsecureHttp = false,
    bool rememberPassword = false,
    String? email,
    String? emailCode,
  }) async {
    registered = register;
    registeredEmail = email;
    registeredCode = emailCode;
    connectChoice = importChoice;
    connectedAllowHttp = allowInsecureHttp;
    connectedRememberPassword = rememberPassword;
    connectedPassword = password;
    if (connectError case final Object error) throw error;
    rememberedPasswordFlag = rememberPassword;
    final String key = '$server|${username.trim().toLowerCase()}';
    if (rememberPassword) {
      savedPasswords[key] = password;
    } else {
      savedPasswords.remove(key);
    }
    setOnline(
      serverOverride: server,
      usernameOverride: username,
      emailOverride: email,
      allowHttp: allowInsecureHttp,
    );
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

  void setOnline({
    int pending = 0,
    Uri? serverOverride,
    String usernameOverride = 'planner',
    String? emailOverride,
    bool allowHttp = false,
  }) {
    state = AccountSyncState(
      account: SyncAccount(
        server: serverOverride ?? server,
        userId: 'user',
        username: usernameOverride,
        email: emailOverride,
        allowInsecureHttp: allowHttp,
      ),
      sync: SyncStatus(
        phase: pending == 0 ? SyncPhase.synced : SyncPhase.pending,
        pending: pending,
      ),
    );
    _changes.add(state);
  }

  Future<void> dispose() => _changes.close();
}
