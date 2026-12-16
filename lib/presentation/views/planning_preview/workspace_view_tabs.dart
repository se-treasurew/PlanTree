import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../widgets/linear_surface_button.dart';

/// Classic has its own graph and filters. It is a sibling in navigation,
/// not a third projection of the planning data.
class WorkspaceViewTabs extends StatelessWidget {
  const WorkspaceViewTabs({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.compact,
    required this.touch,
  });

  final TreePerspective? selected;
  final ValueChanged<TreePerspective?> onSelect;
  final bool compact;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    Widget tab(TreePerspective? view, String label, IconData icon) => Semantics(
      selected: selected == view,
      child: LinearSurfaceButton(
        key: ValueKey('workspace-tab-${view?.name ?? 'classic'}'),
        label: label,
        icon: compact ? null : icon,
        isActive: selected == view,
        compact: true,
        touchTarget: touch,
        onTap: () {
          if (selected != view) onSelect(view);
        },
      ),
    );
    final goal = tab(TreePerspective.goal, '按目标', Icons.account_tree_outlined);
    final time = tab(
      TreePerspective.time,
      '按时间',
      Icons.calendar_today_outlined,
    );
    final classic = tab(null, '经典树图', Icons.schema_outlined);
    if (compact && touch) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: context.tokens.space1,
        children: [
          Flexible(flex: 3, child: goal),
          Flexible(flex: 3, child: time),
          Flexible(flex: 4, child: classic),
        ],
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: context.tokens.space1,
          children: [goal, time, classic],
        ),
      ),
    );
  }
}
