import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../domain/models/planning_snapshot.dart';
import '../../widgets/linear_surface_button.dart';
import 'preview_controller.dart';

class WorkspaceViewTabs extends StatelessWidget {
  const WorkspaceViewTabs({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.compact,
  });

  final TreePerspective selected;
  final ValueChanged<TreePerspective> onSelect;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    Widget tab(TreePerspective view, String label, IconData icon) => Semantics(
      selected: selected == view,
      child: LinearSurfaceButton(
        key: ValueKey('workspace-tab-${view.name}'),
        label: label,
        icon: compact ? null : icon,
        isActive: selected == view,
        compact: true,
        touchTarget: compact,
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
    if (compact) {
      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.5,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: context.tokens.space1,
          children: [
            Flexible(child: goal),
            Flexible(child: time),
          ],
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: context.tokens.space1,
          children: [goal, time],
        ),
      ),
    );
  }
}

class WorkspaceBranchControls extends StatelessWidget {
  const WorkspaceBranchControls({
    super.key,
    required this.controller,
    required this.wide,
    required this.touch,
  });

  final WorkspaceTreeController controller;
  final bool wide;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    final expand = controller.canExpandAll;
    final collapse = controller.canCollapseAll;
    final largeText = MediaQuery.textScalerOf(context).scale(12) > 15;
    if (!wide || largeText) {
      // Leave room for both perspective labels on a 320 dp phone. The
      // menu itself still uses the full system text size.
      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: touch ? 1.2 : double.infinity,
        child: LinearSurfaceButton(
          key: const ValueKey('workspace-branches'),
          tooltip: '展开与折叠',
          label: '分支',
          icon: touch && largeText ? null : Icons.arrow_drop_down,
          compact: true,
          touchTarget: touch,
          isActive: expand,
          onTap: expand || collapse ? () => _menu(context) : null,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: context.tokens.space1,
      children: [
        LinearSurfaceButton(
          label: '全部展开',
          icon: Icons.unfold_more,
          compact: true,
          touchTarget: touch,
          onTap: expand ? () => controller.setAllFolded(collapse: false) : null,
        ),
        LinearSurfaceButton(
          label: '全部折叠',
          icon: Icons.unfold_less,
          compact: true,
          touchTarget: touch,
          onTap: collapse
              ? () => controller.setAllFolded(collapse: true)
              : null,
        ),
      ],
    );
  }

  Future<void> _menu(BuildContext context) async {
    final t = context.tokens;
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final point = box.localToGlobal(
      box.size.bottomLeft(Offset.zero),
      ancestor: overlay,
    );
    final collapse = await showMenu<bool>(
      context: context,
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
          value: false,
          enabled: controller.canExpandAll,
          child: const Text('全部展开'),
        ),
        PopupMenuItem(
          value: true,
          enabled: controller.canCollapseAll,
          child: const Text('全部折叠'),
        ),
      ],
    );
    if (collapse != null && context.mounted) {
      controller.setAllFolded(collapse: collapse);
    }
  }
}
