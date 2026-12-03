import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../widgets/linear_surface_button.dart';
import 'mobile_goal_tree_graph_scene.dart' show TreeDetachState;

class MobileGoalTreeGraphControls extends StatelessWidget {
  const MobileGoalTreeGraphControls({
    super.key,
    required this.vertical,
    required this.detachToolbarKey,
    required this.detachToolbarState,
    required this.onFit,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onLocate,
    required this.onExpandAll,
  });

  final bool vertical;
  final GlobalKey detachToolbarKey;
  final ValueNotifier<TreeDetachState> detachToolbarState;
  final VoidCallback onFit;
  final VoidCallback? onZoomIn;
  final VoidCallback? onZoomOut;
  final VoidCallback onLocate;
  final VoidCallback? onExpandAll;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final BorderSide divider = BorderSide(
      color: tokens.borderSubtle,
      width: tokens.borderWidth,
    );
    final List<Widget> buttons = <Widget>[
      _button('zoom_out', Icons.remove, '缩小树形图', onZoomOut),
      _button('graph_reset', Icons.center_focus_strong_outlined, '适合屏幕', onFit),
      _button('zoom_in', Icons.add, '放大树形图', onZoomIn),
      _button('locate', Icons.search_rounded, '定位任务', onLocate),
      _button('expand_all', Icons.unfold_more, '展开全部', onExpandAll),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.bgSurface,
        border: vertical ? Border(left: divider) : Border(top: divider),
      ),
      child: ValueListenableBuilder<TreeDetachState>(
        valueListenable: detachToolbarState,
        child: vertical
            ? SingleChildScrollView(
                primary: false,
                padding: EdgeInsets.all(tokens.space1),
                child: Column(spacing: tokens.space1, children: buttons),
              )
            : Padding(
                padding: EdgeInsets.all(tokens.space1),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: tokens.space1,
                  runSpacing: tokens.space1,
                  children: buttons,
                ),
              ),
        builder: (BuildContext context, TreeDetachState state, Widget? child) =>
            Stack(
              fit: StackFit.passthrough,
              children: <Widget>[
                Visibility(
                  visible: state == TreeDetachState.idle,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: child!,
                ),
                if (state != TreeDetachState.idle)
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.all(tokens.space1),
                      child: Align(
                        alignment: vertical
                            ? Alignment.topCenter
                            : Alignment.center,
                        child: SizedBox(
                          key: detachToolbarKey,
                          height: tokens.touchTargetMin,
                          width: vertical
                              ? tokens.touchTargetMin
                              : double.infinity,
                          child: _DetachToolbarTarget(
                            vertical: vertical,
                            highlighted: state == TreeDetachState.hovered,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
      ),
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

class _DetachToolbarTarget extends StatelessWidget {
  const _DetachToolbarTarget({
    required this.vertical,
    required this.highlighted,
  });

  final bool vertical;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color foreground = highlighted
        ? tokens.accentPrimary
        : tokens.textPrimary;
    final TextStyle? textStyle = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: foreground);
    return Semantics(
      key: const ValueKey<String>('mobile_tree_detach_drop_zone'),
      label: '设为独立根节点',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: highlighted ? tokens.bgSelected : tokens.bgCanvas,
          borderRadius: BorderRadius.circular(tokens.radiusMd),
          border: Border.all(
            color: highlighted ? tokens.accentPrimary : tokens.borderStrong,
            width: tokens.borderWidth,
          ),
        ),
        child: Center(
          child: vertical
              ? Text('解除\n挂载', textAlign: TextAlign.center, style: textStyle)
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: tokens.space2,
                  children: <Widget>[
                    Icon(Icons.link_off_rounded, size: 16, color: foreground),
                    Flexible(
                      child: Text(
                        '设为独立根节点',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textStyle,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
