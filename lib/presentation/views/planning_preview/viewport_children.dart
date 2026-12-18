import 'package:material_ui/material_ui.dart';

/// Owned by one widget build, not by the controller. A camera tick only
/// replaces the positions of retained children. Drop everything outside the
/// current padded viewport, including when the zoom detail changes.
class ViewportChildren {
  Object? _detail;
  var _previous = <String, Widget>{};
  var _current = <String, Widget>{};

  void begin(Object detail) {
    _previous = _detail == detail ? _current : {};
    _current = {};
    _detail = detail;
  }

  Widget keep(String id, Widget Function() build) =>
      _current[id] = _previous.remove(id) ?? build();
}
