import 'dart:convert';
import 'dart:io';

import '../../domain/models/desktop_note_snapshot.dart';

/// Persisted local desktop geometry, view mode, and opacity for the Desktop Note.
///
/// Kept outside SQLite `app_settings` because pixel coordinates, layout width,
/// and opacity belong to the local Windows display environment rather than
/// cross-device synced user preferences.
class DesktopNoteWindowState {
  const DesktopNoteWindowState({
    this.x = 0,
    this.y = 0,
    this.width = defaultSingleWidth,
    this.height = 440,
    this.hasPosition = false,
    this.opacityPercent = 100,
    this.viewMode = DesktopNoteViewMode.list,
    this.singleWidth = defaultSingleWidth,
    this.splitWidth = defaultSplitWidth,
  });

  static const int minWidth = 260;
  static const int maxWidth = 860;
  static const int minHeight = 280;
  static const int maxHeight = 960;
  static const int minSplitWidth = 520;
  static const int splitCollapseThresholdWidth = 480;
  static const int defaultSingleWidth = 320;
  static const int defaultSplitWidth = 600;

  static const List<int> opacitySteps = <int>[100, 92, 84];

  final int x;
  final int y;
  final int width;
  final int height;
  final bool hasPosition;
  final int opacityPercent;
  final DesktopNoteViewMode viewMode;
  final int singleWidth;
  final int splitWidth;

  int nextOpacityPercent() {
    final int idx = opacitySteps.indexOf(opacityPercent);
    if (idx < 0) {
      return opacitySteps.first;
    }
    return opacitySteps[(idx + 1) % opacitySteps.length];
  }

  DesktopNoteWindowState copyWith({
    int? x,
    int? y,
    int? width,
    int? height,
    bool? hasPosition,
    int? opacityPercent,
    DesktopNoteViewMode? viewMode,
    int? singleWidth,
    int? splitWidth,
  }) {
    return DesktopNoteWindowState(
      x: x ?? this.x,
      y: y ?? this.y,
      width: (width ?? this.width).clamp(minWidth, maxWidth),
      height: (height ?? this.height).clamp(minHeight, maxHeight),
      hasPosition: hasPosition ?? this.hasPosition,
      opacityPercent: (opacityPercent ?? this.opacityPercent).clamp(70, 100),
      viewMode: viewMode ?? this.viewMode,
      singleWidth: (singleWidth ?? this.singleWidth).clamp(minWidth, 560),
      splitWidth: (splitWidth ?? this.splitWidth).clamp(minSplitWidth, maxWidth),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'hasPosition': hasPosition,
        'opacityPercent': opacityPercent,
        'viewMode': viewMode.wireValue,
        'singleWidth': singleWidth,
        'splitWidth': splitWidth,
      };

  factory DesktopNoteWindowState.fromJson(Map<String, Object?> raw) {
    final int width =
        ((raw['width'] as num?)?.toInt() ?? defaultSingleWidth)
            .clamp(minWidth, maxWidth);
    final int height =
        ((raw['height'] as num?)?.toInt() ?? 440).clamp(minHeight, maxHeight);
    final int opacity =
        ((raw['opacityPercent'] as num?)?.toInt() ?? 100).clamp(70, 100);
    final DesktopNoteViewMode mode = DesktopNoteViewMode.fromWireValue(
      raw['viewMode'] as String?,
    );
    final int singleWidth =
        ((raw['singleWidth'] as num?)?.toInt() ??
                (mode == DesktopNoteViewMode.split
                    ? defaultSingleWidth
                    : width))
            .clamp(minWidth, 560);
    final int splitWidth =
        ((raw['splitWidth'] as num?)?.toInt() ??
                (mode == DesktopNoteViewMode.split ? width : defaultSplitWidth))
            .clamp(minSplitWidth, maxWidth);
    return DesktopNoteWindowState(
      x: (raw['x'] as num?)?.toInt() ?? 0,
      y: (raw['y'] as num?)?.toInt() ?? 0,
      width: width,
      height: height,
      hasPosition: (raw['hasPosition'] as bool?) ?? false,
      opacityPercent: opacity,
      viewMode: mode,
      singleWidth: singleWidth,
      splitWidth: splitWidth,
    );
  }
}

abstract class DesktopNoteBoundsStore {
  Future<DesktopNoteWindowState> load();

  Future<void> save(DesktopNoteWindowState state);
}

class InMemoryDesktopNoteBoundsStore implements DesktopNoteBoundsStore {
  InMemoryDesktopNoteBoundsStore([
    this._state = const DesktopNoteWindowState(),
  ]);

  DesktopNoteWindowState _state;

  @override
  Future<DesktopNoteWindowState> load() async => _state;

  @override
  Future<void> save(DesktopNoteWindowState state) async {
    _state = state;
  }
}

class FileDesktopNoteBoundsStore implements DesktopNoteBoundsStore {
  FileDesktopNoteBoundsStore({this.filePathOverride});

  final String? filePathOverride;

  File _resolveFile() {
    if (filePathOverride != null) {
      return File(filePathOverride!);
    }
    final String? appData = Platform.environment['APPDATA'];
    final String baseDir = (appData != null && appData.isNotEmpty)
        ? '$appData\\PlanTree'
        : Directory.systemTemp.path;
    return File('$baseDir\\desktop_note_window.json');
  }

  @override
  Future<DesktopNoteWindowState> load() async {
    try {
      final File file = _resolveFile();
      if (!await file.exists()) {
        return const DesktopNoteWindowState();
      }
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, Object?>) {
        return DesktopNoteWindowState.fromJson(decoded);
      }
    } catch (_) {
      // Ignore corrupt local window layout file and fall back to defaults.
    }
    return const DesktopNoteWindowState();
  }

  @override
  Future<void> save(DesktopNoteWindowState state) async {
    try {
      final File file = _resolveFile();
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(state.toJson()));
    } catch (_) {
      // Non-fatal: failing to save geometry should never disrupt tasks.
    }
  }
}
