import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_draft.dart';
import '../../../domain/repositories/planning_lab.dart';
import '../../widgets/linear_surface_button.dart';
import 'planning_dialog.dart';

class LabStrip extends StatelessWidget {
  const LabStrip({
    super.key,
    required this.label,
    required this.status,
    required this.busy,
    required this.offline,
    required this.ready,
    required this.count,
    required this.toggle,
    required this.sync,
    required this.review,
    required this.simulate,
  });
  final String label, status;
  final bool busy, offline, ready;
  final int count;
  final VoidCallback toggle, sync, review, simulate;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    Widget button(
      String name,
      IconData icon,
      VoidCallback action, {
      bool primary = false,
    }) => LinearSurfaceButton(
      label: name,
      icon: icon,
      compact: true,
      isPrimary: primary,
      onTap: busy ? null : action,
    );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: t.space3, vertical: t.space2),
      decoration: BoxDecoration(
        color: t.bgSelected,
        border: Border(
          bottom: BorderSide(color: t.borderSubtle, width: t.borderWidth),
        ),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: t.space2,
        runSpacing: t.space1,
        children: [
          Text(
            '设备 $label',
            style: style.titleSmall?.copyWith(color: t.accentPrimary),
          ),
          Icon(
            offline ? Icons.cloud_off_outlined : Icons.devices_outlined,
            size: 16,
            color: t.textSecondary,
          ),
          Text(status, style: style.bodySmall),
          if (ready) ...[
            button(
              offline ? '重新联网' : '切到离线',
              offline ? Icons.cloud_outlined : Icons.cloud_off_outlined,
              toggle,
              primary: offline,
            ),
            if (!offline) button('立即同步', Icons.sync, sync),
            if (count > 0)
              button(
                '核对草稿 · $count',
                Icons.difference_outlined,
                review,
                primary: true,
              ),
            if (!offline) button('恢复演练', Icons.restore_outlined, simulate),
          ],
        ],
      ),
    );
  }
}

class LabStart extends StatelessWidget {
  const LabStart({
    super.key,
    required this.stage,
    required this.backup,
    required this.busy,
    required this.refresh,
    required this.confirm,
  });
  final LabStage stage;
  final String? backup;
  final bool busy;
  final VoidCallback refresh, confirm;

  @override
  Widget build(BuildContext context) {
    final (title, description, accept) = switch (stage) {
      LabStage.upgrade => (
        '启用演练账号的 V3 同步',
        '已将「复核实验数据」用旧协议同步，并自动导出、回读了升级前备份。请确认其他旧设备也已同步。启用后，这个演练账号将停用旧协议。设备 B 会自动加入。',
        '确认备份和同步，启用 V3',
      ),
      LabStage.waiting => ('等待设备 A 确认', '请在设备 A 确认升级。这里会自动刷新，正式账号和数据不受影响。', ''),
      LabStage.restore => (
        '演练服务已从快照恢复',
        '旧凭据已失效，演练账号已重新登录。将重新拉取服务器数据，并核对本机待发修改。不能直接合并的内容会保留为草稿。',
        '核对并恢复待发修改',
      ),
      LabStage.review => (
        '发现旧设备的积压修改',
        '升级不会直接上传旧修改。将把本机积压转为可核对的草稿，拉取当前安排后逐条决定是否应用。',
        '保留草稿并拉取',
      ),
      _ => ('正在打开独立演练库', '只连接本机临时服务。关闭两个窗口后，演练服务会自动退出。', ''),
    };
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(t.space4),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.devices_outlined, size: 32, color: t.accentPrimary),
              SizedBox(height: t.space4),
              Text(title, style: style.titleMedium),
              SizedBox(height: t.space2),
              Text(description, style: style.bodyMedium),
              if (stage == LabStage.upgrade && backup != null) ...[
                SizedBox(height: t.space3),
                SelectableText(
                  backup!,
                  style: style.bodySmall?.copyWith(color: t.textSecondary),
                ),
              ],
              SizedBox(height: t.space4),
              Wrap(
                spacing: t.space2,
                runSpacing: t.space2,
                children: [
                  if (accept.isNotEmpty)
                    LinearSurfaceButton(
                      label: accept,
                      onTap: busy ? null : confirm,
                      isPrimary: true,
                    ),
                  LinearSurfaceButton(
                    label: '刷新',
                    icon: Icons.refresh,
                    onTap: busy ? null : refresh,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LabDraftDialog extends StatelessWidget {
  const LabDraftDialog({
    super.key,
    required this.draft,
    required this.remaining,
  });
  final PlanningDraft draft;
  final int remaining;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final legacy = draft.reason == 'plan_legacy';
    return PlanningDialog(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(legacy ? '核对旧设备修改' : '核对冲突草稿', style: style.titleMedium),
          SizedBox(height: t.space2),
          Text(
            '还有 $remaining 批待核对。草稿没有计入计划历史。重新应用会按当前安排生成新的操作，整批生效。',
            style: style.bodySmall,
          ),
          for (final item in draft.items) ...[
            SizedBox(height: t.space4),
            Text(item.title, style: style.titleSmall),
            SizedBox(height: t.space1),
            SelectableText('当前　${item.current}', style: style.bodyMedium),
            SelectableText(
              '草稿　${item.proposed}',
              style: style.bodyMedium?.copyWith(color: t.accentPrimary),
            ),
          ],
          if (!draft.canApply) ...[
            SizedBox(height: t.space3),
            Text('任务已删除或缺失，不能覆盖。可以复制草稿内容，或先恢复依赖的修改。', style: style.bodySmall),
          ],
          SizedBox(height: t.space4),
          Wrap(
            spacing: t.space2,
            runSpacing: t.space2,
            children: [
              LinearSurfaceButton(
                label: '稍后处理',
                onTap: () => Navigator.pop(context),
              ),
              LinearSurfaceButton(
                label: '保留当前',
                onTap: () => Navigator.pop(context, false),
              ),
              LinearSurfaceButton(
                label: '重新应用',
                isPrimary: true,
                onTap: draft.canApply
                    ? () => Navigator.pop(context, true)
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
