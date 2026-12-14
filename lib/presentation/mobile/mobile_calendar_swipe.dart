import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_tokens.dart';
import '../../domain/models/granularity.dart';
import '../providers/day_view_providers.dart';
import 'mobile_calendar_swipe_motion.dart';
import 'mobile_period_navigation.dart';

enum _SwipePhase { idle, settling, transition }

/// Moves within the current granularity with finger-follow drag, rebound,
/// and directional previous/next period transitions.
class MobileCalendarSwipe extends ConsumerStatefulWidget {
  const MobileCalendarSwipe({
    super.key,
    required this.granularity,
    required this.date,
    required this.enabled,
    required this.child,
  });

  final Granularity granularity;
  final DateTime date;
  final bool enabled;
  final Widget child;

  @override
  ConsumerState<MobileCalendarSwipe> createState() =>
      _MobileCalendarSwipeState();
}

class _MobileCalendarSwipeState extends ConsumerState<MobileCalendarSwipe>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this)
    ..addListener(_onTick)
    ..addStatusListener(_onAnimationStatus);

  _SwipePhase _phase = _SwipePhase.idle;
  double _dragDistance = 0;
  double _visualOffset = 0;
  double _settleStart = 0;
  Widget? _outgoing;
  int _direction = 1;
  double _outgoingStart = 0;
  int? _swipeDirection;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MobileCalendarSwipe oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Updating the active day inside a week/month must not animate a page turn.
    if (widget.granularity.periodKeyForDate(oldWidget.date) ==
        widget.granularity.periodKeyForDate(widget.date)) {
      return;
    }
    _beginTransition(oldWidget);
  }

  void _beginTransition(MobileCalendarSwipe oldWidget) {
    _controller.stop();
    final int direction =
        _swipeDirection ?? (widget.date.isAfter(oldWidget.date) ? 1 : -1);
    _swipeDirection = null;
    if (MediaQuery.disableAnimationsOf(context)) {
      _phase = _SwipePhase.idle;
      _outgoing = null;
      _visualOffset = 0;
      _dragDistance = 0;
      return;
    }
    _phase = _SwipePhase.transition;
    _direction = direction;
    _outgoing = oldWidget.child;
    _outgoingStart = _visualOffset;
    _visualOffset = 0;
    _dragDistance = 0;
    _controller.duration = context.tokens.motionNormal;
    _controller.forward(from: 0);
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    setState(() {
      _phase = _SwipePhase.idle;
      _outgoing = null;
      _visualOffset = 0;
      _dragDistance = 0;
    });
  }

  void _onDragStart(DragStartDetails details) {
    _controller.stop();
    _phase = _SwipePhase.idle;
    _dragDistance = _visualOffset;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _dragDistance += details.delta.dx;
    setState(() {
      _visualOffset = MobileCalendarSwipeMotion.followOffset(_dragDistance);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    final bool shouldSwitch = MobileCalendarSwipeMotion.shouldSwitch(
      _dragDistance,
      details.primaryVelocity ?? 0,
    );
    if (!shouldSwitch || _dragDistance == 0) {
      _startSettle();
      return;
    }
    _swipeDirection = MobileCalendarSwipeMotion.periodDirection(_dragDistance);
    shiftMobileSelectedDate(
      ref.read(selectedDateProvider.notifier),
      widget.granularity,
      _swipeDirection!,
    );
  }

  void _startSettle() {
    if (MediaQuery.disableAnimationsOf(context)) {
      setState(() {
        _phase = _SwipePhase.idle;
        _visualOffset = 0;
        _dragDistance = 0;
      });
      return;
    }
    _settleStart = _visualOffset;
    _phase = _SwipePhase.settling;
    _controller.duration = context.tokens.motionFast;
    _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.enabled && _phase != _SwipePhase.transition;
    return GestureDetector(
      key: const ValueKey<String>('mobile_calendar_swipe_area'),
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: enabled ? _onDragStart : null,
      onHorizontalDragUpdate: enabled ? _onDragUpdate : null,
      onHorizontalDragEnd: enabled ? _onDragEnd : null,
      onHorizontalDragCancel: enabled ? _startSettle : null,
      child: ClipRect(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = constraints.maxWidth;
            if (_phase == _SwipePhase.transition && _outgoing != null) {
              final double t = Curves.easeOutCubic.transform(_controller.value);
              final double outOffset =
                  lerpDouble(_outgoingStart, -_direction * width, t) ?? 0;
              final double inOffset =
                  lerpDouble(_direction * width, 0.0, t) ?? 0;
              return Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Transform.translate(
                    offset: Offset(outOffset, 0),
                    child: IgnorePointer(
                      child: ExcludeSemantics(child: _outgoing!),
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(inOffset, 0),
                    child: widget.child,
                  ),
                ],
              );
            }
            final double offset = _phase == _SwipePhase.settling
                ? lerpDouble(
                        _settleStart,
                        0.0,
                        Curves.easeOutCubic.transform(_controller.value),
                      ) ??
                      0
                : _visualOffset;
            return Transform.translate(
              offset: Offset(offset, 0),
              child: widget.child,
            );
          },
        ),
      ),
    );
  }
}
