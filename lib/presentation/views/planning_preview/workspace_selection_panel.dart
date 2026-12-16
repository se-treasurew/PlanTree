import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import 'preview_controller.dart';
import 'preview_label.dart';

class WorkspaceSelectionPanel extends StatelessWidget {
  const WorkspaceSelectionPanel({super.key, required this.controller});
  final WorkspaceTreeController controller;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final style = Theme.of(context).textTheme;
    final items = [
      for (final id in controller.editor.nodeIds) ?controller.projection[id],
    ];
    return ColoredBox(
      color: t.bgSurface,
      child: ListView.builder(
        padding: EdgeInsets.all(t.space3),
        itemCount: items.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  controller.layout.active ? '所选卡片' : '所选任务',
                  style: style.titleMedium,
                ),
                SizedBox(height: t.space2),
                Text(
                  controller.layout.active
                      ? '拖动所选卡片一起移动，锁定项留在原位。只选当前任务时可批量编辑。'
                      : '只选择当前任务。改挂保留分支，改期保留上级。确认前可查看每一项变化。',
                  style: style.bodySmall?.copyWith(color: t.textSecondary),
                ),
                SizedBox(height: t.space3),
              ],
            );
          }
          final item = items[i - 1];
          final label = PreviewLabel.forNode(item, controller.data.today, t);
          return Row(
            children: [
              if (controller.layout.locked(item.nodeId)) ...[
                Icon(Icons.lock, size: 14, color: t.textSecondary),
                SizedBox(width: t.space1),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      label.caption,
                      style: AppTheme.tabular(style.bodySmall!),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 16),
                tooltip: '从选择中移除',
                onPressed: () => controller.editor.pick(item),
              ),
            ],
          );
        },
      ),
    );
  }
}
