import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/backup_file_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/domain_exception.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/planning_trial.dart';
import '../../widgets/linear_surface_button.dart';
import 'planning_dialog.dart';
import 'preview_controller.dart';

PlanningSnapshot _parseBackup(String raw) =>
    PlanningTrial.readBackup(raw, DateTime.now());

Future<PlanningSnapshot?> pickPreview(BackupFileService files) async {
  final file = await files.pickOpenJsonPath();
  if (file == null) return null;
  final raw = await files.readUtf8File(file);
  return raw.length < 65536 ? _parseBackup(raw) : compute(_parseBackup, raw);
}

enum PreviewSource { local, trial, preview, restore, exportBackup }

Future<PreviewSource?> choosePreviewSource(
  BuildContext context,
  PreviewController controller,
) {
  final t = context.tokens;
  final data = controller.data;
  final local = data.isLocal;
  final supportsLocal = controller.repository != null;
  return showDialog<PreviewSource>(
    context: context,
    builder: (dialog) {
      Widget action(
        String label,
        PreviewSource value,
        IconData icon, {
        bool primary = false,
      }) => Padding(
        padding: EdgeInsets.only(top: t.space2),
        child: LinearSurfaceButton(
          label: label,
          icon: icon,
          isPrimary: primary,
          touchTarget: Theme.of(context).platform == TargetPlatform.android,
          onTap: () => Navigator.pop(dialog, value),
        ),
      );
      return PlanningDialog(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              supportsLocal ? '切换数据' : '选择演示数据',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            SizedBox(height: t.space3),
            Text(
              local
                  ? '本机数据自动保存。导出包含长期目标、任务及已删除记录，请妥善保存备份。'
                  : '样例只保留到本次退出。只读打开会预览 JSON，原文件与本机数据保持不变。',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            SizedBox(height: t.space2),
            if (local) ...[
              if (data.canRestore)
                action(
                  '从 JSON 恢复到空库',
                  PreviewSource.restore,
                  Icons.file_download_outlined,
                  primary: true,
                )
              else ...[
                action(
                  '导出本机备份',
                  PreviewSource.exportBackup,
                  Icons.file_upload_outlined,
                  primary: true,
                ),
                SizedBox(height: t.space2),
                Text(
                  '恢复仅限空库，已删除的记录也计入。可以随时只读查看其他备份。',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ] else if (supportsLocal)
              action(
                '返回本机数据',
                PreviewSource.local,
                Icons.storage_outlined,
                primary: true,
              ),
            action(
              '只读打开 JSON 备份',
              PreviewSource.preview,
              Icons.folder_open,
              primary: !supportsLocal,
            ),
            action(
              local
                  ? '打开演示样例'
                  : data.readOnly
                  ? '返回我的样例'
                  : '重置样例并清除试用改动',
              PreviewSource.trial,
              Icons.dataset_outlined,
            ),
            SizedBox(height: t.space3),
            LinearSurfaceButton(
              label: '取消',
              onTap: () => Navigator.pop(dialog),
            ),
          ],
        ),
      );
    },
  );
}

Map<String, dynamic> _decodeBackup(String raw) {
  final parsed = jsonDecode(raw);
  if (parsed is! Map<String, dynamic>) {
    throw const BackupValidationException('请使用 PlanTree 导出的 JSON 备份。');
  }
  return parsed;
}

Future<void> applySource(
  BuildContext context,
  PreviewController c,
  PreviewSource source,
  BackupFileService files,
) async {
  switch (source) {
    case PreviewSource.local:
      c.load(await c.repository!.load());
    case PreviewSource.trial:
      c.openTrial();
    case PreviewSource.preview:
      final next = await pickPreview(files);
      if (next != null) c.load(next);
    case PreviewSource.exportBackup:
      if (!c.data.isLocal) return;
      final payload = await c.repository!.exportBackup();
      final json = c.data.tasks.length + c.data.goals.length < 256
          ? jsonEncode(payload)
          : await compute(jsonEncode, payload);
      if (!context.mounted) return;
      final file = await files.pickSaveJsonPath(
        suggestedFileName:
            'PlanTree-local-${DateTime.now().millisecondsSinceEpoch}.json',
      );
      if (file == null) return;
      await files.writeUtf8File(file, json);
      if (context.mounted) planningMessage(context, '本机备份已导出。');
    case PreviewSource.restore:
      if (!c.data.isLocal || !c.data.canRestore) return;
      final file = await files.pickOpenJsonPath();
      if (file == null) return;
      final raw = await files.readUtf8File(file);
      final payload = raw.length < 65536
          ? _decodeBackup(raw)
          : await compute(_decodeBackup, raw);
      if (!context.mounted) return;
      final accepted = await confirmPlanningAction(
        context,
        title: '恢复到本机空库',
        message: '任务和长期目标将保存到本机独立库。原备份保持不变。恢复后，这个库将不能再导入其他备份。',
        confirm: '确认恢复',
      );
      if (!accepted || !context.mounted) return;
      final count = await c.repository!.restore(payload);
      c.load(await c.repository!.load());
      if (context.mounted) planningMessage(context, '已恢复 $count 条任务记录，包含已删除项。');
  }
}
