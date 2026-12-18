import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../widgets/linear_surface_button.dart';

/// The original graph remains available from More and keeps its own state.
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
    final classic = selected == null
        ? tab(null, '经典树图', Icons.schema_outlined)
        : Builder(
            builder: (anchor) => LinearSurfaceButton(
              key: const ValueKey('workspace-more'),
              tooltip: '更多',
              label: compact ? null : '更多',
              icon: Icons.more_horiz,
              compact: true,
              touchTarget: touch,
              onTap: () => _more(anchor),
            ),
          );
    if (compact && touch) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        spacing: context.tokens.space1,
        children: [
          Flexible(flex: 3, child: goal),
          Flexible(flex: 3, child: time),
          Flexible(flex: selected == null ? 4 : 3, child: classic),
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

  Future<void> _more(BuildContext anchor) async {
    final t = anchor.tokens;
    final box = anchor.findRenderObject()! as RenderBox;
    final overlay = Overlay.of(anchor).context.findRenderObject()! as RenderBox;
    final point = box.localToGlobal(
      box.size.bottomLeft(Offset.zero),
      ancestor: overlay,
    );
    final open = await showMenu<bool>(
      context: anchor,
      position: RelativeRect.fromRect(
        point & Size(box.size.width, 0),
        Offset.zero & overlay.size,
      ),
      color: t.bgSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: t.borderStrong, width: t.borderWidth),
        borderRadius: BorderRadius.circular(t.radiusLg),
      ),
      items: [
        PopupMenuItem(
          key: const ValueKey('workspace-tab-classic'),
          value: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: t.space2,
            children: const [
              Icon(Icons.schema_outlined, size: 16),
              Text('经典树图'),
            ],
          ),
        ),
      ],
    );
    if (open == true && anchor.mounted) onSelect(null);
  }
}
