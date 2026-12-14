import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../domain/services/tree_graph_layout_service.dart';
import '../../providers/workspace_providers.dart';
import '../../widgets/linear_surface_button.dart';

/// Top toolbar of [TreeReviewView] housing mode switcher (`树形图 / 列表`),
/// orientation switcher (`横向树 / 纵向树`), filter buttons, and quick create.
class TreeReviewHeaderBar extends StatelessWidget {
  const TreeReviewHeaderBar({
    super.key,
    required this.totalNodes,
    required this.mode,
    required this.orientation,
    required this.filter,
    required this.onSelectMode,
    required this.onToggleOrientation,
    required this.onSelectFilter,
    required this.onCreateTask,
  });

  final int totalNodes;
  final TreeOverviewMode mode;
  final TreeGraphOrientation orientation;
  final TreeOverviewFilter filter;
  final ValueChanged<TreeOverviewMode> onSelectMode;
  final VoidCallback onToggleOrientation;
  final ValueChanged<TreeOverviewFilter> onSelectFilter;
  final VoidCallback onCreateTask;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: EdgeInsets.symmetric(
        horizontal: tokens.space4,
        vertical: tokens.space2,
      ),
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          bottom: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Wrap(
              spacing: tokens.space2,
              runSpacing: tokens.space2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '目标树总览',
                      key: const ValueKey<String>('workspace_title'),
                      style: textTheme.titleLarge,
                    ),
                    SizedBox(width: tokens.space2),
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: tokens.space2,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.bgCanvas,
                        borderRadius: BorderRadius.circular(tokens.radiusSm),
                        border: Border.all(
                          color: tokens.borderSubtle,
                          width: tokens.borderWidth,
                        ),
                      ),
                      child: Text(
                        '$totalNodes',
                        key: const ValueKey('tree_match_count'),
                        style: AppTheme.tabular(textTheme.labelSmall!),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: tokens.space1,
                  runSpacing: tokens.space1,
                  children: [
                    for (final TreeOverviewMode m
                        in TreeOverviewMode.values) ...<Widget>[
                      LinearSurfaceButton(
                        key: ValueKey<String>('tree_mode_${m.name}'),
                        icon: m == TreeOverviewMode.graph
                            ? Icons.account_tree_outlined
                            : Icons.format_list_bulleted,
                        label: m.label,
                        compact: true,
                        isActive: mode == m,
                        onTap: () => onSelectMode(m),
                      ),
                    ],
                    if (mode == TreeOverviewMode.graph) ...<Widget>[
                      LinearSurfaceButton(
                        key: const ValueKey<String>('tree_orientation_toggle'),
                        icon: orientation == TreeGraphOrientation.horizontal
                            ? Icons.swap_horiz
                            : Icons.swap_vert,
                        label: orientation.label,
                        compact: true,
                        tooltip: '切换横向 / 纵向树形布局',
                        onTap: onToggleOrientation,
                      ),
                    ],
                  ],
                ),
                Wrap(
                  spacing: tokens.space1,
                  runSpacing: tokens.space1,
                  children: <Widget>[
                    for (final TreeOverviewFilter opt
                        in TreeOverviewFilter.values)
                      LinearSurfaceButton(
                        key: ValueKey<String>('tree_filter_${opt.name}'),
                        label: opt.label,
                        compact: true,
                        isActive: filter == opt,
                        onTap: () => onSelectFilter(opt),
                      ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(width: tokens.space2),
          LinearSurfaceButton(
            key: const ValueKey<String>('create_task_button'),
            icon: Icons.add,
            label: '新建任务',
            isPrimary: true,
            onTap: onCreateTask,
          ),
        ],
      ),
    );
  }
}
