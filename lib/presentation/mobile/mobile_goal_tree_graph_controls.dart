import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../widgets/linear_surface_button.dart';
import 'mobile_goal_tree_graph_scene.dart' show TreeDetachState;

/// Compact floating bottom-right control pill overlaid on the tree canvas so
/// portrait and landscape views never lose vertical space to a docked bar.
class MobileGoalTreeGraphControls extends StatelessWidget {
  const MobileGoalTreeGraphControls({
    super.key,
    required this.detachToolbarState,
    required this.onFit,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onLocate,
    required this.onExpandAll,
    required this.onCollapseAll,
  });

  final ValueNotifier<TreeDetachState> detachToolbarState;
  final VoidCallback onFit;
  final VoidCallback? onZoomIn;
  final VoidCallback? onZoomOut;
  final VoidCallback onLocate;
  final VoidCallback? onExpandAll;
  final VoidCallback? onCollapseAll;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return ValueListenableBuilder<TreeDetachState>(
      valueListenable: detachToolbarState,
      builder: (BuildContext context, TreeDetachState state, Widget? child) {
        if (state != TreeDetachState.idle) return const SizedBox.shrink();
        final bool showExpand = onExpandAll != null;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
            border: Border.all(
              color: tokens.borderSubtle,
              width: tokens.borderWidth,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 2,
              children: <Widget>[
                _button('zoom_out', Icons.remove, '缩小树形图', onZoomOut),
                _button(
                  'graph_reset',
                  Icons.center_focus_strong_outlined,
                  '适合屏幕',
                  onFit,
                ),
                _button('zoom_in', Icons.add, '放大树形图', onZoomIn),
                _button('locate', Icons.search_rounded, '定位任务', onLocate),
                if (showExpand)
                  _button('expand_all', Icons.unfold_more, '展开全部', onExpandAll)
                else
                  _button(
                    'collapse_all',
                    Icons.unfold_less,
                    '全部折叠',
                    onCollapseAll,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _button(String id, IconData icon, String label, VoidCallback? onTap) =>
      LinearSurfaceButton(
        key: ValueKey<String>('mobile_tree_$id'),
        icon: icon,
        tooltip: label,
        compact: true,
        touchTarget: true,
        onTap: onTap,
      );
}

/// Floating top-center detach drop bar shown during active drag reparenting.
/// Unified across portrait and landscape so fingers dragging upward never clash
/// with bottom edge auto-pan or tiny corner drop zones.
class MobileGoalTreeTopDetachBanner extends StatelessWidget {
  const MobileGoalTreeTopDetachBanner({
    super.key,
    required this.detachToolbarKey,
    required this.detachToolbarState,
  });

  final GlobalKey detachToolbarKey;
  final ValueNotifier<TreeDetachState> detachToolbarState;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    return ValueListenableBuilder<TreeDetachState>(
      valueListenable: detachToolbarState,
      builder: (BuildContext context, TreeDetachState state, Widget? child) {
        if (state == TreeDetachState.idle) return const SizedBox.shrink();
        final bool canDetach =
            state == TreeDetachState.available ||
            state == TreeDetachState.hovered;
        final bool highlighted = state == TreeDetachState.hovered;
        final Color fg = highlighted
            ? tokens.accentPrimary
            : (canDetach ? tokens.textPrimary : tokens.textSecondary);
        return SizedBox.expand(
          key: canDetach ? detachToolbarKey : null,
          child: Semantics(
            key: canDetach
                ? const ValueKey<String>('mobile_tree_detach_drop_zone')
                : null,
            label: canDetach ? '设为独立根节点' : '拖到更粗粒度的任务上',
            excludeSemantics: true,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: highlighted ? tokens.bgSelected : tokens.bgSurface,
                border: Border(
                  bottom: BorderSide(
                    color: highlighted
                        ? tokens.accentPrimary
                        : tokens.borderStrong,
                    width: highlighted
                        ? tokens.borderWidth * 2
                        : tokens.borderWidth,
                  ),
                ),
              ),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: tokens.space3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: tokens.space2,
                    children: <Widget>[
                      Icon(
                        canDetach
                            ? Icons.link_off_rounded
                            : Icons.account_tree_outlined,
                        size: 16,
                        color: fg,
                      ),
                      Flexible(
                        child: Text(
                          highlighted
                              ? '松开设为独立根节点'
                              : (canDetach
                                    ? '拖至此处设为独立根节点'
                                    : '拖到更粗粒度的任务上挂载'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: fg,
                                fontWeight: highlighted
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
