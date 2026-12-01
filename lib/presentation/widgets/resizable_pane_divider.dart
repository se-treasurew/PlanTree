import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// Crisp Light 6px-hit-target vertical splitter displaying a 1px subtle border
/// at rest and highlighting to a 2px indigo guide line on hover or drag.
///
/// Double-clicking resets the split back to its default proportion.
class ResizablePaneDivider extends StatefulWidget {
  const ResizablePaneDivider({
    super.key,
    required this.onDragDelta,
    required this.onReset,
    this.tooltip = '左右拖动调整栏宽 · 双击恢复默认',
  });

  static const double layoutWidth = 6.0;

  final ValueChanged<double> onDragDelta;
  final VoidCallback onReset;
  final String tooltip;

  @override
  State<ResizablePaneDivider> createState() => _ResizablePaneDividerState();
}

class _ResizablePaneDividerState extends State<ResizablePaneDivider> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final bool active = _hovered || _dragging;

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: (_) => setState(() => _dragging = true),
          onHorizontalDragUpdate: (DragUpdateDetails details) {
            if (details.delta.dx != 0) {
              widget.onDragDelta(details.delta.dx);
            }
          },
          onHorizontalDragEnd: (_) => setState(() => _dragging = false),
          onHorizontalDragCancel: () => setState(() => _dragging = false),
          onDoubleTap: widget.onReset,
          child: SizedBox(
            width: ResizablePaneDivider.layoutWidth,
            child: Center(
              child: AnimatedContainer(
                duration: tokens.hoverDuration,
                width: active ? 2.0 : tokens.borderWidth,
                color: active ? tokens.accentPrimary : tokens.borderSubtle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
