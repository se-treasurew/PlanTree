part of 'preview_canvas.dart';

/// Keep the camera stable when filters, layout or the visible month change.
extension _PrepareCanvas on _PreviewCanvasState {
  void _prepare(Size size, double scale) {
    final active = controller;
    final free = active is WorkspaceTreeController && active.layout.active
        ? active.layout
        : null;
    final board = active is WorkspaceTreeController
        ? active.layout.board
        : null;
    final lanes = active is WorkspaceTreeController && active.timeLanes;
    final useRows = !lanes && size.width < 600 && controller.compactPhone;
    final compact = free == null && useRows;
    final changedAxis = controller.orientation != _axis || compact != _compact;
    // A taller toolbar or selection panel must not reset the user's zoom.
    final resized = _size.width != size.width || _scale != scale;
    final shorter = size.height < _size.height;
    if (resized) free?.cancel();
    final switching =
        controller is WorkspaceTreeController &&
        (_view != controller.perspective || _board?.key != board?.key);
    // A history stream may add rows one frame after the filter changed.
    // Keep a full view fitted, but leave a manually zoomed view alone.
    final refit =
        lanes &&
        free == null &&
        !switching &&
        _tree != null &&
        (_frameLayout != null || framing.containsDiagram(_camera.value));
    _size = size;
    final passiveUpdate =
        controller is WorkspaceTreeController &&
        _view == controller.perspective &&
        _request == controller.focusRequest &&
        _tree != controller.projection &&
        controller.selected == null &&
        !changedAxis &&
        !resized;
    final changed =
        changedAxis ||
        _board != board ||
        _tree != controller.projection ||
        resized ||
        _folded.length != controller.folded.length ||
        !_folded.containsAll(controller.folded);
    if (changed) {
      _axis = controller.orientation;
      _scale = scale;
      _tree = controller.projection;
      _view = controller.perspective;
      _folded = Set.of(controller.folded);
      _compact = compact;
      if (lanes) active.layout.updateTimeViewport(size.width, scale);
      if (resized && !switching && _request >= 0) {
        controller.cameras.clear();
      }
      final base = const CanvasLayoutService().automatic(
        _tree!,
        _folded,
        _axis!,
        scale: free == null ? scale : 1,
        compactWidth: useRows || (lanes && free == null) ? size.width : null,
        timeLanes: lanes,
      );
      final previous = _frameLayout;
      final current = _frameLayout = free?.frame(base, scale);
      _layout = current?.layout ?? base;
      if (refit) controller.cameras.remove(_view);
      final sameBoard = board != null && _board?.key == board.key;
      _board = board;
      if (sameBoard &&
          previous != null &&
          current != null &&
          !resized &&
          _request == controller.focusRequest) {
        // The left-most card can cross the world origin. Hold every other
        // card at its original screen position, including at fractional zoom.
        _camera.value = _camera.value.clone()
          ..translateByDouble(
            previous.originX - current.originX,
            previous.originY - current.originY,
            0,
            1,
          );
        if (viewport.hasVisibleNode(_camera.value)) return;
      }
    }
    if (passiveUpdate && !refit && viewport.hasVisibleNode(_camera.value)) {
      return;
    }
    if (changed ||
        _request != controller.focusRequest ||
        (shorter && !viewport.hasVisibleNode(_camera.value))) {
      final requested = _request != active.focusRequest;
      _request = active.focusRequest;
      // Collapse all is a one-time overview, even on a short landscape phone.
      // Subsequent pans and zooms must survive updates and view switches.
      if (requested &&
          active is WorkspaceTreeController &&
          active.overviewRequested &&
          free == null) {
        _frame(all: true);
        return;
      }
      // Search prioritizes reading a single result over the overview.
      final search =
          lanes && requested && active.editor.searchRequest == _request;
      final saved = switching && controller.selected == null
          ? controller.cameras[_view]
          : null;
      if (saved != null && viewport.hasVisibleNode(saved)) {
        _camera.value = saved.clone();
      } else {
        _frame(useSaved: !search);
      }
    }
  }
}
