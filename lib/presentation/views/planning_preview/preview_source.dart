import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import '../../../core/platform/backup_file_service.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../../domain/services/planning_trial.dart';
import '../../widgets/linear_surface_button.dart';

PlanningSnapshot _parseBackup(String raw) =>
    PlanningTrial.readBackup(raw, DateTime.now());

Future<PlanningSnapshot?> pickPreview(BackupFileService files) async {
  final file = await files.pickOpenJsonPath();
  if (file == null) return null;
  final raw = await files.readUtf8File(file);
  return raw.length < 65536 ? _parseBackup(raw) : compute(_parseBackup, raw);
}

Future<bool?> choosePreviewSource(BuildContext context, bool readOnly) {
  final t = context.tokens;
  return showDialog<bool>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: t.bgSurface,
      elevation: 0,
      insetPadding: EdgeInsets.all(t.space4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(t.radiusLg),
        side: BorderSide(color: t.borderSubtle, width: t.borderWidth),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 416),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(t.space4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('选择演示数据', style: Theme.of(context).textTheme.titleMedium),
              SizedBox(height: t.space3),
              Text(
                '样例可试用目标拆解与顺延。打开备份只会在本次预览中读取 JSON，不会导入、上传或覆盖任务。',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              SizedBox(height: t.space4),
              LinearSurfaceButton(
                label: '只读打开 JSON 备份',
                icon: Icons.folder_open,
                isPrimary: true,
                onTap: () => Navigator.pop(context, true),
              ),
              SizedBox(height: t.space2),
              LinearSurfaceButton(
                label: readOnly ? '返回我的样例' : '重置样例并清除试用改动',
                onTap: () => Navigator.pop(context, false),
              ),
              SizedBox(height: t.space2),
              LinearSurfaceButton(
                label: '取消',
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
