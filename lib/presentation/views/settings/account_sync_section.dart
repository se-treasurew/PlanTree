import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/sync_profile.dart';
import '../../../domain/repositories/account_sync_controller.dart';
import '../../../domain/services/sync_engine.dart';
import '../../providers/account_sync_providers.dart';
import '../../widgets/linear_surface_button.dart';
import 'account_conflicts_dialog.dart';
import 'account_mode_dialogs.dart';
import 'account_sign_in_dialog.dart';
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

  Future<void> _run(Future<void> Function() action) async {
    if (_running) return;
    setState(() {
      _running = true;
      _error = null;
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
    final AccountSignIn? form = await showDialog<AccountSignIn>(
      context: context,
      builder: (_) =>
          AccountSignInDialog(controller: controller, account: account),
    );
    if (form == null || !mounted) return;
    final OfflineImportChoice? choice = account == null
        ? await showAccountImportDialog(context)
        : OfflineImportChoice.accountOnly;
    if (choice == null || !mounted) return;
    await _run(
      () => controller.connect(
        server: form.server,
        username: form.username,
        password: form.password,
        register: form.register,
        importChoice: choice,
      ),
    );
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
    final int conflictCount = online
        ? ref.watch(accountSyncConflictsProvider).value?.length ?? 0
        : 0;
    return SettingsGroup(
      title: '账号与同步',
      children: <Widget>[
        SettingsActionRow(
          label: online ? '在线模式 · ${account.username}' : '离线模式',
          description: online
              ? account.server.toString()
              : '任务保存在这台设备。登录后可在多台设备同步。',
          trailing: Wrap(
            spacing: tokens.space2,
            runSpacing: tokens.space2,
            children: <Widget>[
              if (!online)
                LinearSurfaceButton(
                  key: const ValueKey<String>('account_sync_open'),
                  label: '连接账号',
                  isPrimary: true,
                  onTap: busy ? null : () => unawaited(_signIn(controller)),
                )
              else ...<Widget>[
                if (state.sync.phase == SyncPhase.needsAttention)
                  LinearSurfaceButton(
                    label: '重新登录',
                    onTap: busy
                        ? null
                        : () =>
                              unawaited(_signIn(controller, account: account)),
                  ),
                LinearSurfaceButton(
                  label: '切回离线',
                  onTap: busy ? null : () => unawaited(_signOut(controller)),
                ),
              ],
            ],
          ),
          footer: busy || _error != null
              ? Semantics(
                  liveRegion: true,
                  child: Text(
                    _error ?? '正在处理账号操作…',
                    style: textTheme.bodySmall?.copyWith(
                      color: _error == null
                          ? tokens.textSecondary
                          : tokens.semanticOverdue,
                    ),
                  ),
                )
              : null,
        ),
        if (online)
          SettingsActionRow(
            label: _statusLabel(state.sync),
            description: state.sync.pending == 0
                ? null
                : '待上传 ${state.sync.pending} 条',
            trailing: Wrap(
              spacing: tokens.space2,
              runSpacing: tokens.space2,
              children: <Widget>[
                LinearSurfaceButton(
                  label: '立即同步',
                  onTap: busy
                      ? null
                      : () => unawaited(_run(controller.syncNow)),
                ),
                LinearSurfaceButton(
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

String _statusLabel(SyncStatus sync) => switch (sync.phase) {
  SyncPhase.offline => '连接中断，修改已本地保存',
  SyncPhase.pending => '等待同步',
  SyncPhase.syncing => '正在同步',
  SyncPhase.synced => '已同步',
  SyncPhase.needsAttention => '同步需要处理',
};
