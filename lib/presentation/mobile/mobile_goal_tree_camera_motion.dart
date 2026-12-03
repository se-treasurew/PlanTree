part of 'mobile_goal_tree_graph_scene.dart';

extension _TreeSceneCameraMotion on MobileGoalTreeSceneState {
  void _handleCanvasTap(Offset position, {required bool detailed}) {
    if (_drag.session != null) return;
    if (!detailed) {
      final TreeGraphNodeLayout? hit = _treeOverviewTapHit(
        layout: widget.layout,
        viewport: viewport,
        pointer: position,
        touchTargetMin: context.tokens.touchTargetMin,
      );
      if (hit != null) {
        _lastBlankTapAt = null;
        widget.onFocusTask(hit.node.task.id);
        _animateToPose(viewport.computeFocusTarget(treeNodeBounds(hit)));
        return;
      }
    }
    final DateTime now = DateTime.now();
    final DateTime? prevAt = _lastBlankTapAt;
    final Offset? prevPos = _lastBlankTapPos;
    if (prevAt != null &&
        prevPos != null &&
        now.difference(prevAt) <= const Duration(milliseconds: 300) &&
        (prevPos - position).distance <= 36) {
      _lastBlankTapAt = null;
      _lastBlankTapPos = null;
      _animateToPose(viewport.computeDoubleTapTarget(position));
      return;
    }
    _lastBlankTapAt = now;
    _lastBlankTapPos = position;
  }

  void _animateToPose(ViewportPose? target) {
    if (target == null) return;
    _stopCameraMotion();
    _animFrom = (scale: viewport.scale, translation: viewport.translation);
    _animTo = target;
    unawaited(_cameraAnim.forward(from: 0));
  }

  void _stopCameraMotion() {
    if (_cameraAnim.isAnimating) _cameraAnim.stop();
    _animFrom = null;
    _animTo = null;
    if (_flingTicker.isActive) _flingTicker.stop();
    _flingVelocity = Offset.zero;
    _lastFlingElapsed = null;
  }

  void _tickCameraAnim() {
    final ViewportPose? from = _animFrom;
    final ViewportPose? to = _animTo;
    if (from == null || to == null) return;
    final double t = Curves.easeOutCubic.transform(_cameraAnim.value);
    viewport.setPose(
      lerpDouble(from.scale, to.scale, t)!,
      Offset.lerp(from.translation, to.translation, t)!,
    );
  }

  void _startFling(Offset velocity) {
    _stopCameraMotion();
    _flingVelocity = Offset(
      velocity.dx.clamp(-2400.0, 2400.0),
      velocity.dy.clamp(-2400.0, 2400.0),
    );
    _lastFlingElapsed = null;
    _flingTicker.start();
  }

  void _tickFling(Duration elapsed) {
    final Duration? prev = _lastFlingElapsed;
    _lastFlingElapsed = elapsed;
    if (prev == null) return;
    final double dt = ((elapsed - prev).inMicroseconds / 1e6).clamp(0.0, 0.05);
    if (dt == 0) return;
    final bool moved = viewport.panBy(_flingVelocity * dt);
    _flingVelocity = _flingVelocity * math.pow(0.02, dt).toDouble();
    if (!moved || _flingVelocity.distance < 24) _stopCameraMotion();
  }

  Widget _positionedCard(TreeGraphNodeLayout node, _TreeDragSession? drag) {
    final TaskItem task = node.node.task;
    final String id = task.id;
    final Offset origin = viewport.viewportFromScene(Offset(node.x, node.y));
    final bool isSource = identical(drag?.source, node);
    final bool isHovered = identical(drag?.target, node);
    final bool isEligible =
        drag != null && !isSource && drag.isEligibleTarget(node);
    final bool isDimmed = drag != null && !isSource && !isEligible && !isHovered;
    return Positioned(
      key: ValueKey<String>('mobile_graph_pos_$id'),
      left: origin.dx,
      top: origin.dy,
      width: node.width * viewport.scale,
      height: node.height * viewport.scale,
      child: FittedBox(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: node.width,
          height: node.height,
          child: MobileGoalTreeGraphNode(
            layout: node,
            today: widget.today,
            focused: id == widget.focusedTaskId,
            onToggleCollapse: () => widget.onToggleCollapse(id),
            onChooseParent: () => widget.onChooseParent(task),
            onAddChild: task.granularity == Granularity.day
                ? null
                : () => widget.onAddChild(task),
            onDragStart: (Offset global) => _startDrag(node, global),
            onDragMove: _moveDrag,
            onDragEnd: _finishDrag,
            isDragSource: isSource,
            isDragEligible: isEligible,
            isDragHovered: isHovered,
            isDragDimmed: isDimmed,
          ),
        ),
      ),
    );
  }
}

class _ZoomHintBanner extends StatelessWidget {
  const _ZoomHintBanner({required this.tokens});

  final AppTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 10,
      left: 12,
      right: 12,
      child: IgnorePointer(
        child: Center(
          child: DecoratedBox(
            key: const ValueKey<String>('mobile_tree_zoom_hint'),
            decoration: BoxDecoration(
              color: tokens.bgSurface,
              borderRadius: BorderRadius.circular(tokens.radiusMd),
              border: Border.all(
                color: tokens.borderSubtle,
                width: tokens.borderWidth,
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: tokens.space3,
                vertical: tokens.space1,
              ),
              child: Text(
                '双指放大或点击节点聚焦',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
