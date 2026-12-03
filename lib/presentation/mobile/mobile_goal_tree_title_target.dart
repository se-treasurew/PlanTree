part of 'mobile_goal_tree_graph_node.dart';

/// Movement before the hold timeout stays available to the canvas recognizer.
class _MobileTreeTitleTarget extends StatelessWidget {
  const _MobileTreeTitleTarget({
    super.key,
    required this.onTap,
    required this.onLongPressMenu,
    required this.onDragStart,
    required this.onDragMove,
    required this.onDragEnd,
    required this.child,
  });

  final VoidCallback onTap;
  final VoidCallback? onLongPressMenu;
  final ValueChanged<Offset> onDragStart;
  final ValueChanged<Offset> onDragMove;
  final ValueChanged<Offset> onDragEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (onLongPressMenu != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPressMenu,
        child: child,
      );
    }

    final DeviceGestureSettings? gestureSettings =
        MediaQuery.maybeGestureSettingsOf(context);
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        TapGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
              TapGestureRecognizer.new,
              (TapGestureRecognizer recognizer) => recognizer
                ..gestureSettings = gestureSettings
                ..onTap = onTap,
            ),
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(
                duration: const Duration(milliseconds: 350),
              ),
              (LongPressGestureRecognizer recognizer) => recognizer
                ..gestureSettings = gestureSettings
                ..onLongPressStart = (LongPressStartDetails details) {
                  onDragStart(details.globalPosition);
                }
                ..onLongPressMoveUpdate = (LongPressMoveUpdateDetails details) {
                  onDragMove(details.globalPosition);
                }
                ..onLongPressEnd = (LongPressEndDetails details) =>
                    onDragEnd(details.globalPosition),
            ),
      },
      child: child,
    );
  }
}

class _CollapsePill extends StatelessWidget {
  const _CollapsePill({
    super.key,
    required this.collapsed,
    required this.hiddenCount,
    required this.onTap,
  });

  final bool collapsed;
  final int hiddenCount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final Color fg = collapsed ? tokens.bgSurface : tokens.textSecondary;
    return Tooltip(
      message: collapsed ? '展开子任务' : '折叠子任务',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: collapsed ? tokens.accentPrimary : tokens.bgHover,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (collapsed && hiddenCount > 0) ...<Widget>[
                  Text(
                    '+$hiddenCount',
                    style: AppTheme.tabular(
                      Theme.of(context).textTheme.labelSmall!.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 1),
                ],
                Icon(
                  collapsed ? Icons.chevron_right : Icons.expand_more,
                  size: 14,
                  color: fg,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
