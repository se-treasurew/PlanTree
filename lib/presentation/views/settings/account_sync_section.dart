import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/sync_profile.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import '../../../domain/services/sync_engine.dart';
import '../../providers/account_sync_providers.dart';
import 'account_bind_email_dialog.dart';
import 'account_change_password_dialog.dart';
import 'account_conflicts_dialog.dart';
import 'account_mode_dialogs.dart';
import 'account_sign_in_dialog.dart';
import 'account_sync_button.dart';
import 'account_sync_feedback.dart';
import 'settings_section_card.dart';

class AccountSyncSection extends ConsumerStatefulWidget {
  const AccountSyncSection({super.key, required this.exportBackup});

  final Future<bool> Function() exportBackup;

  @override
  ConsumerState<AccountSyncSection> createState() => _AccountSyncSectionState();
}

class _AccountSyncSectionState extends ConsumerState<AccountSyncSection> {
  bool _running = false;
  String? _error;
  String? _notice;
  Future<void> _run(Future<void> Function() action) async {
    if (_running) return;
    setState(() {
      _running = true;
      _error = null;
      _notice = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = accountSyncErrorText(error));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _signIn(
    AccountSyncController controller, {
    SyncAccount? account,
  }) async {
    try {
      final plans = ref.read(planningAccountProvider);
      final protect =
          account == null &&
          (await plans?.hasOfflinePlanningContent() ?? false);
      final count = account != null || protect
          ? 0
          : await controller.offlineTaskCount();
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => AccountSignInDialog(
          controller: controller,
          account: account,
          offlineTaskCount: count,
          protectPlanning: protect,
        ),
      );
      if (ok == true && mounted) setState(() => _notice = null);
    } catch (_) {
      if (mounted) setState(() => _error = '无法读取本机离线任务，请重启应用后重试。');
    }
  }

  Future<void> _changePassword(AccountSyncController controller) async {
    setState(() => _error = _notice = null);
    await showDialog<void>(
      context: context,
      builder: (_) => AccountChangePasswordDialog(controller: controller),
    );
  }

  Future<void> _bindEmail(AccountSyncController controller) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (_) => AccountBindEmailDialog(controller: controller),
    );
    if (ok == true && mounted) {
      setState(() {
        _error = null;
        _notice = '邮箱已绑定，之后可使用用户名或邮箱登录。';
      });
    }
  }

  Future<void> _signOut(AccountSyncController controller) async {
    final AccountLogoutAction? choice = await showAccountLogoutDialog(context);
    if (choice == null || !mounted) return;
    await _run(() async {
      if (choice == AccountLogoutAction.export &&
          !await widget.exportBackup()) {
        return;
      }
      await controller.disconnect();
    });
  }

  Future<void> _showConflicts(AccountSyncController controller) async {
    await showDialog<void>(
      context: context,
      builder: (_) => AccountConflictsDialog(controller: controller),
    );
    if (mounted) ref.invalidate(accountSyncConflictsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final AccountSyncController? controller = ref.watch(
      accountSyncControllerProvider,
    );
    if (controller == null) return const SizedBox.shrink();
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AccountSyncState state =
        ref.watch(accountSyncStateProvider).value ?? controller.state;
    final SyncAccount? account = state.account;
    final bool online = account != null;
    final bool busy = state.changing || _running;
    final AccountPasswordChange? passwordChange = state.passwordChange;
    final bool needsSignIn =
        passwordChange == AccountPasswordChange.requiresSignIn;
    final String? notice = accountPasswordChangeText(passwordChange) ?? _notice;
    final bool warning =
        _error != null ||
        (passwordChange != null &&
            passwordChange != AccountPasswordChange.signedOut);
    final int conflictCount = online
        ? ref.watch(accountSyncConflictsProvider).value?.length ?? 0
        : 0;
    return SettingsGroup(
      title: '账号与同步',
      children: <Widget>[
        SettingsActionRow(
          label: online ? '在线模式 · ${account.username}' : '离线模式',
          description: online
              ? accountSummaryDescription(account)
              : '数据仅保存在本机，无需服务器即可使用。输入服务器地址可切换为在线同步。',
          trailing: Wrap(
            spacing: tokens.space2,
            runSpacing: tokens.space2,
            children: <Widget>[
              if (!online)
                AccountSyncButton(
                  key: const ValueKey<String>('account_sync_open'),
                  label: '连接服务器',
                  isPrimary: true,
                  onTap: busy ? null : () => unawaited(_signIn(controller)),
                )
              else ...<Widget>[
                if (state.sync.phase == SyncPhase.needsAttention)
                  AccountSyncButton(
                    label: '重新登录',
                    isPrimary: true,
                    onTap: busy
                        ? null
                        : () =>
                              unawaited(_signIn(controller, account: account)),
                  ),
                if (account.email == null || account.email!.isEmpty)
                  AccountSyncButton(
                    key: const ValueKey<String>('account_sync_bind_email'),
                    label: '绑定邮箱',
                    onTap: busy
                        ? null
                        : () => unawaited(_bindEmail(controller)),
                  ),
                AccountSyncButton(
                  key: const ValueKey<String>('account_sync_change_password'),
                  label: '修改密码',
                  onTap: busy || needsSignIn
                      ? null
                      : () => unawaited(_changePassword(controller)),
                ),
                AccountSyncButton(
                  label: '切回离线',
                  onTap: busy ? null : () => unawaited(_signOut(controller)),
                ),
              ],
            ],
          ),
          footer: busy || _error != null || notice != null
              ? Semantics(
                  liveRegion: true,
                  child: Text(
                    _error ?? notice ?? '正在处理账号操作…',
                    style: textTheme.bodySmall?.copyWith(
                      color: warning
                          ? tokens.semanticOverdue
                          : notice != null
                          ? tokens.semanticDone
                          : tokens.textSecondary,
                    ),
                  ),
                )
              : null,
        ),
        if (online)
          SettingsActionRow(
            label: accountSyncPhaseLabel(state.sync),
            description: accountSyncStatusDescription(state),
            trailing: Wrap(
              spacing: tokens.space2,
              runSpacing: tokens.space2,
              children: <Widget>[
                AccountSyncButton(
                  label: '立即同步',
                  onTap: busy
                      ? null
                      : () => unawaited(_run(controller.syncNow)),
                ),
                AccountSyncButton(
                  key: const ValueKey<String>('account_sync_conflicts'),
                  label: '查看冲突',
                  onTap: busy
                      ? null
                      : () => unawaited(_showConflicts(controller)),
                ),
              ],
            ),
            footer: conflictCount == 0
                ? null
                : Semantics(
                    liveRegion: true,
                    child: Text(
                      '$conflictCount 处同步冲突待处理',
                      style: AppTheme.tabular(
                        textTheme.labelSmall!.copyWith(
                          color: tokens.semanticOverdue,
                        ),
                      ),
                    ),
                  ),
          ),
      ],
    );
  }
}
