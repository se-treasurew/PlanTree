import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../providers/workspace_providers.dart';
import '../widgets/linear_surface_button.dart';
import 'mobile_goal_tree_orientation.dart';

class MobileGoalTreeHeader extends ConsumerWidget {
  const MobileGoalTreeHeader({
    super.key,
    required this.filter,
    required this.graphMode,
    required this.onModeChanged,
  });

  final TreeOverviewFilter filter;
  final bool graphMode;
  final ValueChanged<bool> onModeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = context.tokens;
    final bool landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return ColoredBox(
      color: tokens.bgSurface,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: tokens.space4,
          vertical: landscape ? tokens.space1 : tokens.space4,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '目标树总览',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    '筛选：${filter.label}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: tokens.textSecondary),
                  ),
                ],
              ),
            ),
            SizedBox(width: tokens.space2),
            MobileGoalTreeOrientationButton(showGraphOptions: graphMode),
            SizedBox(width: tokens.space2),
            LinearSurfaceButton(
              key: const ValueKey<String>('mobile_tree_mode'),
              icon: graphMode
                  ? Icons.list_alt_outlined
                  : Icons.account_tree_outlined,
              tooltip: graphMode ? '切换为紧凑列表' : '切换为树形图',
              touchTarget: true,
              onTap: () => onModeChanged(!graphMode),
            ),
            SizedBox(width: tokens.space2),
            LinearSurfaceButton(
              key: const ValueKey<String>('mobile_tree_filter'),
              icon: Icons.filter_list_outlined,
              tooltip: '筛选目标树节点',
              touchTarget: true,
              onTap: () => _showFilterSheet(context, ref, filter),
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
  });

  final bool filtered;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(tokens.space6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              filtered ? '暂无符合条件的任务节点' : '创建任务后可以在这里查看上级目标和子任务。',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: tokens.textSecondary),
            ),
            if (filtered)
              TextButton(
                key: const ValueKey<String>('mobile_tree_filter_clear'),
                onPressed: onClear,
                child: const Text('清除筛选'),
              ),
          ],
        ),
      ),
    );
  }
}
