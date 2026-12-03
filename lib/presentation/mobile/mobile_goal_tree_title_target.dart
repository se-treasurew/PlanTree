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
