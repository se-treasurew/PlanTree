import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../providers/workspace_providers.dart';
import '../widgets/linear_surface_button.dart';
import 'mobile_goal_tree_orientation.dart';

class MobileGoalTreeHeader extends ConsumerWidget {
  const MobileGoalTreeHeader({
    super.key,
    required this.filter,
    required this.graphMode,
    required this.nodeCount,
    required this.onModeChanged,
    required this.onCreateTask,
  });

  final TreeOverviewFilter filter;
  final bool graphMode;
  final int nodeCount;
  final ValueChanged<bool> onModeChanged;
  final VoidCallback onCreateTask;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool isFiltered = filter != TreeOverviewFilter.all;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: Border(
          bottom: BorderSide(
            color: tokens.borderSubtle,
            width: tokens.borderWidth,
          ),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space3,
          vertical: tokens.space1,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          '目标树',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleLarge,
                        ),
                        SizedBox(width: tokens.space2),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.bgCanvas,
                            borderRadius: BorderRadius.circular(
                              tokens.radiusSm,
                            ),
                            border: Border.all(
                              color: tokens.borderSubtle,
                              width: tokens.borderWidth,
                            ),
                          ),
                          child: Text(
                            '$nodeCount',
                            key: const ValueKey('tree_match_count'),
                            style: AppTheme.tabular(
                              textTheme.labelSmall!.copyWith(
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isFiltered)
                    GestureDetector(
                      onTap: () => _showFilterSheet(context, ref, filter),
                      child: Text(
                        filter.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall?.copyWith(
                          color: tokens.accentPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(width: tokens.space1),
            MobileGoalTreeOrientationButton(showGraphOptions: graphMode),
            SizedBox(width: tokens.space1),
            LinearSurfaceButton(
              key: const ValueKey<String>('mobile_tree_mode'),
              icon: graphMode
                  ? Icons.list_alt_outlined
                  : Icons.account_tree_outlined,
              tooltip: graphMode ? '切换为紧凑列表' : '切换为树形图',
              compact: true,
              touchTarget: true,
              onTap: () => onModeChanged(!graphMode),
            ),
            SizedBox(width: tokens.space1),
            LinearSurfaceButton(
              key: const ValueKey<String>('mobile_tree_filter'),
              icon: Icons.filter_list_outlined,
              tooltip: '筛选目标树节点',
              isActive: isFiltered,
              compact: true,
              touchTarget: true,
              onTap: () => _showFilterSheet(context, ref, filter),
            ),
            SizedBox(width: tokens.space1),
            LinearSurfaceButton(
              key: const ValueKey<String>('mobile_tree_create'),
              icon: Icons.add,
              tooltip: '新建任务',
              isPrimary: true,
              compact: true,
              touchTarget: true,
              onTap: onCreateTask,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showFilterSheet(
    BuildContext context,
    WidgetRef ref,
    TreeOverviewFilter current,
  ) async {
    final AppTokens tokens = context.tokens;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.bgSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(tokens.radiusLg),
        ),
        side: BorderSide(width: tokens.borderWidth, color: tokens.borderSubtle),
      ),
      builder: (BuildContext sheetContext) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.symmetric(vertical: tokens.space2),
          children: <Widget>[
            for (final TreeOverviewFilter option in TreeOverviewFilter.values)
              ListTile(
                key: ValueKey<String>('mobile_tree_filter_${option.name}'),
                minTileHeight: tokens.touchTargetMin,
                title: Text(option.label),
                textColor: tokens.textPrimary,
                trailing: option == current
                    ? Icon(Icons.check, color: tokens.accentPrimary)
                    : null,
                onTap: () {
                  ref.read(treeOverviewFilterProvider.notifier).select(option);
                  Navigator.pop(sheetContext);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class MobileGoalTreeEmptyState extends StatelessWidget {
  const MobileGoalTreeEmptyState({
    super.key,
    required this.filtered,
    required this.onClear,
    required this.onCreateTask,
  });

  final bool filtered;
  final VoidCallback onClear;
  final VoidCallback onCreateTask;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(tokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: tokens.space3,
          children: <Widget>[
            Icon(
              Icons.account_tree_outlined,
              size: 32,
              color: tokens.textMuted,
            ),
            Text(
              filtered ? '暂无符合条件的任务节点' : '创建任务后可以在这里查看上级目标和子任务。',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: tokens.textSecondary),
            ),
            if (filtered)
              LinearSurfaceButton(
                key: const ValueKey<String>('mobile_tree_filter_clear'),
                label: '清除筛选',
                touchTarget: true,
                onTap: onClear,
              )
            else
              LinearSurfaceButton(
                key: const ValueKey<String>('mobile_tree_empty_create'),
                label: '新建年度目标',
                icon: Icons.add,
                isPrimary: true,
                touchTarget: true,
                onTap: onCreateTask,
              ),
          ],
        ),
      ),
    );
  }
}
