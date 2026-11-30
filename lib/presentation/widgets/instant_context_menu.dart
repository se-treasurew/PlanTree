import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';

/// Entry rendered inside [showInstantContextMenu].
sealed class InstantMenuEntry<T> {
  const InstantMenuEntry();
}

class InstantMenuActionItem<T> extends InstantMenuEntry<T> {
  const InstantMenuActionItem({
    required this.value,
    required this.icon,
    required this.label,
    this.isDanger = false,
  });

  final T value;
  final IconData icon;
  final String label;
  final bool isDanger;
}

class InstantMenuDivider<T> extends InstantMenuEntry<T> {
  const InstantMenuDivider();
}

/// Shows a zero-stagger, zero-delay Linear desktop context menu at
/// [globalPosition], flipping automatically when near viewport edges.
Future<T?> showInstantContextMenu<T>({
  required BuildContext context,
  required Offset globalPosition,
  required List<InstantMenuEntry<T>> entries,
}) {
  if (entries.isEmpty) {
    return Future<T?>.value(null);
  }
  return Navigator.of(context, rootNavigator: true).push<T>(
    _InstantContextMenuRoute<T>(
      anchor: globalPosition,
      entries: entries,
    ),
  );
}

class _InstantContextMenuRoute<T> extends PopupRoute<T> {
  _InstantContextMenuRoute({
    required this.anchor,
    required this.entries,
  });

  final Offset anchor;
  final List<InstantMenuEntry<T>> entries;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => '关闭菜单';

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final AppTokens tokens = context.tokens;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () {
          Navigator.of(context).pop();
        },
      },
      child: Focus(
        autofocus: true,
        child: CustomSingleChildLayout(
          delegate: _CursorMenuLayoutDelegate(anchor: anchor),
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              key: const ValueKey<String>('instant_context_menu'),
              constraints: const BoxConstraints(minWidth: 176, maxWidth: 228),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: tokens.bgSurface,
                borderRadius: BorderRadius.circular(tokens.radiusLg),
                border: Border.all(
                  color: tokens.borderSubtle,
                  width: tokens.borderWidth,
                ),
              ),
              child: IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (final InstantMenuEntry<T> entry in entries)
                      switch (entry) {
                        InstantMenuDivider<T>() => Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 4,
                              horizontal: 4,
                            ),
                            child: Divider(
                              height: tokens.borderWidth,
                              thickness: tokens.borderWidth,
                              color: tokens.borderSubtle,
                            ),
                          ),
                        InstantMenuActionItem<T>() => _InstantMenuRow<T>(
                            item: entry,
                            onSelect: () =>
                                Navigator.of(context).pop(entry.value),
                          ),
                      },
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InstantMenuRow<T> extends StatefulWidget {
  const _InstantMenuRow({
    required this.item,
    required this.onSelect,
  });

  final InstantMenuActionItem<T> item;
  final VoidCallback onSelect;

  @override
  State<_InstantMenuRow<T>> createState() => _InstantMenuRowState<T>();
}

class _InstantMenuRowState<T> extends State<_InstantMenuRow<T>> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = context.tokens;
    final TextTheme textTheme = Theme.of(context).textTheme;
    final bool danger = widget.item.isDanger;
    final Color fg = danger ? tokens.semanticOverdue : tokens.textPrimary;
    final Color hoverBg = danger ? tokens.semanticOverdueBg : tokens.bgHover;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onSelect,
        child: Container(
          height: 30,
          padding: EdgeInsets.symmetric(horizontal: tokens.space2),
          decoration: BoxDecoration(
            color: _hovered ? hoverBg : tokens.bgSurface,
            borderRadius: BorderRadius.circular(tokens.radiusMd),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                widget.item.icon,
                size: 14,
                color: danger ? fg : tokens.textSecondary,
              ),
              SizedBox(width: tokens.space2),
              Text(
                widget.item.label,
                style: textTheme.bodyMedium?.copyWith(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CursorMenuLayoutDelegate extends SingleChildLayoutDelegate {
  const _CursorMenuLayoutDelegate({required this.anchor});

  static const double _edgePadding = 8.0;

  final Offset anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints.loose(
      Size(
        math.max(0, constraints.maxWidth - (_edgePadding * 2)),
        math.max(0, constraints.maxHeight - (_edgePadding * 2)),
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    double dx = anchor.dx;
    if (dx + childSize.width > size.width - _edgePadding) {
      dx = anchor.dx - childSize.width;
    }
    dx = dx.clamp(
      _edgePadding,
      math.max(_edgePadding, size.width - childSize.width - _edgePadding),
    );

    double dy = anchor.dy;
    if (dy + childSize.height > size.height - _edgePadding) {
      dy = anchor.dy - childSize.height;
    }
    dy = dy.clamp(
      _edgePadding,
      math.max(_edgePadding, size.height - childSize.height - _edgePadding),
    );

    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(covariant _CursorMenuLayoutDelegate oldDelegate) {
    return oldDelegate.anchor != anchor;
  }
}
