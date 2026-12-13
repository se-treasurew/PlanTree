import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// Preserves pointer gestures while making a custom desktop control reachable
/// by Tab. The focus outline is painted over the existing hit area.
class LinearActionTarget extends StatefulWidget {
  const LinearActionTarget({
    super.key,
    required this.onTap,
    required this.child,
    this.primary = false,
    this.checked,
    this.semanticLabel,
    this.onDoubleTap,
    this.onSecondaryTapUp,
  });

  final VoidCallback? onTap;
  final Widget child;
  final bool primary;
  final bool? checked;
  final String? semanticLabel;
  final VoidCallback? onDoubleTap;
  final GestureTapUpCallback? onSecondaryTapUp;

  @override
  State<LinearActionTarget> createState() => _LinearActionTargetState();
}

class _LinearActionTargetState extends State<LinearActionTarget> {
  bool _highlight = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final VoidCallback? activate = widget.onTap;
    final Widget pointer = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: activate,
      onDoubleTap: widget.onDoubleTap,
      onSecondaryTapUp: widget.onSecondaryTapUp,
      child: widget.child,
    );
    if (Theme.of(context).platform == TargetPlatform.android) return pointer;
    return Semantics(
      label: widget.semanticLabel,
      button: widget.checked == null ? true : null,
      checked: widget.checked,
      enabled: activate != null,
      child: FocusableActionDetector(
        enabled: activate != null,
        onShowFocusHighlight: (bool show) => setState(() => _highlight = show),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              activate?.call();
              return null;
            },
          ),
        },
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              widget.checked == null ? tokens.radiusMd : tokens.radiusSm,
            ),
            border: _highlight && activate != null
                ? Border.all(
                    color: widget.primary
                        ? tokens.textPrimary
                        : tokens.accentPrimary,
                    width: tokens.borderWidth * 2,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  )
                : null,
          ),
          child: pointer,
        ),
      ),
    );
  }
}
