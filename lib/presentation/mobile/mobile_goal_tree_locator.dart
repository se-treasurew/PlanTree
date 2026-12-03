import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/app_tokens.dart';
import '../../domain/models/task_tree_node.dart';
import '../widgets/linear_surface_button.dart';
import '../widgets/period_formatters.dart';

/// Returns the selected task ID from the current filtered forest. Collapsed
/// descendants remain searchable because the locator reads the original trees.
Future<String?> showMobileTreeLocator(
  BuildContext context,
  List<TaskTreeNode> forest,
) {
  final AppTokens tokens = context.tokens;
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: tokens.bgSurface,
    elevation: 0,
    isScrollControlled: true,
    useSafeArea: true,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(tokens.radiusLg),
      ),
      side: BorderSide(width: tokens.borderWidth, color: tokens.borderSubtle),
    ),
    builder: (BuildContext sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: FractionallySizedBox(
        heightFactor: 0.9,
        child: SafeArea(top: false, child: _TreeLocator(forest: forest)),
      ),
    ),
  );
}

typedef _LocatorEntry = ({
  TaskTreeNode node,
  String ancestors,
  String period,
  String searchable,
});

class _TreeLocator extends StatefulWidget {
  const _TreeLocator({required this.forest});

  final List<TaskTreeNode> forest;

  @override
  State<_TreeLocator> createState() => _TreeLocatorState();
}

class _TreeLocatorState extends State<_TreeLocator> {
  late final List<_LocatorEntry> _entries = _flatten(widget.forest);
  String _query = '';

  static List<_LocatorEntry> _flatten(List<TaskTreeNode> forest) {
    final List<_LocatorEntry> entries = <_LocatorEntry>[];
    void walk(List<TaskTreeNode> nodes, String ancestors) {
      for (final TaskTreeNode node in nodes) {
        final String title = node.task.title;
        final String period = PeriodFormatters.formatPeriodBadge(
          node.task.granularity,
          node.task.periodKey,
        );
        entries.add((
          node: node,
          ancestors: ancestors,
          period: period,
          searchable: '$title $period'.toLowerCase(),
        ));
        if (node.children.isNotEmpty) {
          walk(
            node.children,
            ancestors.isEmpty ? title : '$ancestors › $title',
          );
        }
      }
    }

    walk(forest, '');
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme typography = Theme.of(context).textTheme;
    final List<_LocatorEntry> results = _query.isEmpty
        ? _entries
        : _entries
              .where((_LocatorEntry entry) => entry.searchable.contains(_query))
              .toList();
    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(tokens.space3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text('定位任务', style: typography.titleLarge),
                      ),
                    ),
                    LinearSurfaceButton(
                      icon: Icons.close,
                      tooltip: '关闭定位',
                      touchTarget: true,
                      onTap: () => Navigator.pop(context),
                    ),
                  ],
                ),
                SizedBox(height: tokens.space2),
                TextField(
                  key: const ValueKey<String>('mobile_tree_locate_query'),
                  decoration: InputDecoration(
                    labelText: '搜索标题或周期',
                    prefixIcon: Icon(Icons.search, color: tokens.textSecondary),
                  ),
                  textInputAction: TextInputAction.search,
                  onChanged: (String value) {
                    final String query = value.trim().toLowerCase();
                    if (query == _query) return;
                    setState(() => _query = query);
                  },
                ),
              ],
            ),
          ),
        ),
        if (results.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(tokens.space3),
              child: Text('没有匹配的任务', style: typography.bodyMedium),
            ),
          )
        else
          SliverList.builder(
            itemCount: results.length,
            itemBuilder: (BuildContext context, int index) {
              final _LocatorEntry entry = results[index];
              final String id = entry.node.task.id;
              final String details = <String>[
                entry.period,
                if (entry.node.isViewHidden) '视图已隐藏',
                if (entry.ancestors.isNotEmpty) entry.ancestors,
              ].join(' · ');
              return ListTile(
                key: ValueKey<String>('mobile_tree_locate_result_$id'),
                minTileHeight: tokens.touchTargetMin,
                title: Text(entry.node.task.title),
                subtitle: Text(
                  details,
                  style: AppTheme.tabular(typography.bodySmall!),
                ),
                onTap: () => Navigator.pop(context, id),
              );
            },
          ),
      ],
    );
  }
}
