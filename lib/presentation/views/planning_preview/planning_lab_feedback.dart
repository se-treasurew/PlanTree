import 'package:material_ui/material_ui.dart';

import '../../../domain/models/domain_exception.dart';
import '../../../domain/models/planning_draft.dart';
import '../../../domain/repositories/sync_backend.dart';
import 'planning_dialog.dart';
import 'planning_lab_views.dart';

Future<bool?> reviewDraft(
  BuildContext context,
  PlanningDraft draft,
  int remaining,
) async {
  final apply = await showDialog<bool>(
    context: context,
    builder: (_) => LabDraftDialog(draft: draft, remaining: remaining),
  );
  if (!context.mounted || apply == null) return null;
  if (apply && draft.deletes) {
    final confirmed = await confirmPlanningAction(
      context,
      title: '重新应用删除',
      message: '将删除这条记录，当前直属下级会解除挂载，下级自身不会删除。',
      confirm: '确认删除',
      danger: true,
    );
    if (!context.mounted || !confirmed) return null;
  }

  return apply;
}

String labError(Object error) {
  if (error is DomainException) return error.message;
  if (error is SyncRemoteException) {
    return switch (error.code) {
      'planning_unavailable' ||
      'sync_protocol_mismatch' => '服务暂不支持本账号的同步协议，待发修改已保留。',
      'sync_cursor_changed' => '其他设备刚上传了修改，请刷新并重新核对备份。',
      'operation_too_large' => '本次修改超过同步上限，请先导出备份。待发修改已保留。',
      'legacy_pending' => '发现旧版待发修改，请先核对。',
      'network' || 'timeout' => '暂时无法连接演练服务，修改会留在本机。请稍后点「立即同步」。',
      _ => '同步暂停，已保留本机修改。请刷新重试。',
    };
  }
  return '演练未完成，请检查本机服务和存储空间后重试。';
}
