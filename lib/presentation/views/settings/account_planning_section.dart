import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_draft.dart';
import '../../../domain/repositories/planning_account_controller.dart';
import '../../providers/account_sync_providers.dart';
import '../planning_preview/planning_dialog.dart';
import '../planning_preview/planning_lab_feedback.dart';
import '../planning_preview/planning_workflow.dart';
import 'account_sync_button.dart';
import 'account_sync_feedback.dart';
import 'settings_section_card.dart';

class AccountPlanningSection extends ConsumerStatefulWidget {
  const AccountPlanningSection({super.key, required this.exportBackup});
  final Future<bool> Function() exportBackup;

  @override
  ConsumerState<AccountPlanningSection> createState() =>
      _AccountPlanningState();
}

class _AccountPlanningState extends ConsumerState<AccountPlanningSection> {
  bool _running = false;
  String? _message;

  Future<void> _run(Future<String?> Function() action) async {
    if (_running) return;
    setState(() {
      _running = true;
      _message = null;
    });
    String? result;
    try {
      result = await action();
    } on Object catch (e) {
      result = accountSyncErrorText(e);
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
          _message = result;
        });
      }
    }
  }

  Future<String?> _check(PlanningAccountController manager) async {
    final review = await manager.inspectPlanning();
    if (!mounted) return null;
    final next = review.transition;
    if (next == PlanningTransition.current) {
      return '本机与服务器都已启用双树同步。';
    }
    final needsFile = next != PlanningTransition.join;
    final (title, explanation, confirm) = switch (next) {
      PlanningTransition.upgrade => (
        '启用双树同步',
        '请先让其他设备完成同步。升级后，该账号的旧客户端将无法继续同步，已保存在本机的修改仍会保留。',
        '各设备已同步，启用 V3',
      ),
      PlanningTransition.join => (
        '在本机使用双树',
        '该账号已在另一台设备升级。加入后将下载长期目标和计划历史，离线库保持不变。',
        '加入双树同步',
      ),
      PlanningTransition.review => (
        '保留旧版修改',
        '该账号已升级。本机还有 ${review.pending} 条待发修改或未确认请求。它们会转入待核对草稿，再下载服务器的当前安排。请逐条核对。',
        '保留草稿并加入',
      ),
      PlanningTransition.restore => (
        '服务器已恢复备份',
        '服务器的同步记录已重置。将重新下载服务器数据，保留本机待发修改并检查冲突。备份之后仅存在于旧服务器的修改可能缺失。',
        '重新下载并核对',
      ),
      PlanningTransition.current => throw StateError('Already enabled'),
    };
    if (needsFile) {
      final proceed = await confirmPlanningAction(
        context,
        title: title,
        message: '$explanation\n\n请先导出本机备份，保存后还有一步确认。',
        confirm: '导出本机备份',
      );
      if (!mounted || !proceed) return null;
      if (!await widget.exportBackup()) return '已取消备份，账号同步方式未更改。';
      if (!mounted) return null;
    }
    final accepted = await confirmPlanningAction(
      context,
      title: title,
      message: needsFile ? '已导出本机备份。$explanation' : explanation,
      confirm: confirm,
    );
    if (!mounted || !accepted) return null;
    await manager.confirmPlanning(
      review,
      backupConfirmed: needsFile,
      devicesSynced: next == PlanningTransition.upgrade,
    );
    return '双树同步已启用。请从「目标树」查看目标和时间安排。';
  }

  Future<String?> _review(
    PlanningAccountController manager,
    List<PlanningDraft> drafts,
  ) async {
    final draft = drafts.first;
    final apply = await reviewDraft(context, draft, drafts.length);
    if (!mounted || apply == null) return null;
    final ok = await withPlanningConflicts(
      context,
      (approvals) => manager.resolvePlanningDraft(
        draft,
        apply: apply,
        approvals: approvals,
      ),
    );
    if (!mounted || !ok) return null;
    ref.invalidate(planningDraftsProvider);
    return apply ? '已重新应用草稿。' : '已保留当前安排。';
  }

  @override
  Widget build(BuildContext context) {
    final manager = ref.watch(planningAccountProvider);
    final state = ref.watch(accountSyncStateProvider).value;
    if (manager == null || state == null || state.account == null) {
      return const SizedBox.shrink();
    }
    final t = context.tokens;
    final active = state.planningActive;
    final busy = _running || state.changing;
    final drafts = active ? ref.watch(planningDraftsProvider) : null;
    final items = drafts?.value ?? const <PlanningDraft>[];
    return Padding(
      padding: EdgeInsets.only(top: t.space4),
      child: SettingsGroup(
        title: '双树与计划历史',
        children: [
          SettingsActionRow(
            label: active ? '已启用双树同步' : '当前使用旧版同步',
            description: active
                ? '长期目标、任务与历史一起同步。遇到服务器恢复时，请先核对同步状态。'
                : '可按目标和时间查看、编辑普通任务。同步长期目标和计划历史需手动升级，检查服务器不会自动升级账号。',
            trailing: Wrap(
              spacing: t.space2,
              runSpacing: t.space2,
              children: [
                AccountSyncButton(
                  label: active ? '核对同步状态' : '检查双树同步',
                  onTap: busy
                      ? null
                      : () => unawaited(_run(() => _check(manager))),
                ),
                if (items.isNotEmpty)
                  AccountSyncButton(
                    label: '核对草稿（${items.length}）',
                    isPrimary: true,
                    onTap: busy
                        ? null
                        : () => unawaited(_run(() => _review(manager, items))),
                  ),
                if (drafts?.hasError == true)
                  AccountSyncButton(
                    label: '重试读取草稿',
                    onTap: busy
                        ? null
                        : () => ref.invalidate(planningDraftsProvider),
                  ),
              ],
            ),
            footer: _message == null && !_running
                ? null
                : Semantics(
                    liveRegion: true,
                    child: Text(
                      _message ?? '正在核对…',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
