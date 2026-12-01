import 'dart:convert';
import 'dart:io';

import '../../domain/services/day_pane_layout_service.dart';

/// Persistence contract for user-resized Day View 3-pane widths.
abstract class DayPaneLayoutStore {
  Future<DayPaneLayoutPrefs> load();

  Future<void> save(DayPaneLayoutPrefs prefs);
}

/// Pure in-memory store used in widget tests and non-desktop environments.
class InMemoryDayPaneLayoutStore implements DayPaneLayoutStore {
  InMemoryDayPaneLayoutStore([
    this._prefs = const DayPaneLayoutPrefs(),
  ]);

  DayPaneLayoutPrefs _prefs;

  @override
  Future<DayPaneLayoutPrefs> load() async => _prefs;

  @override
  Future<void> save(DayPaneLayoutPrefs prefs) async {
    _prefs = prefs;
  }
}

/// JSON file store saving Day View pane proportions under `%APPDATA%\PlanTree\`.
class FileDayPaneLayoutStore implements DayPaneLayoutStore {
  FileDayPaneLayoutStore({File? file}) : _file = file ?? _defaultFile();

  final File _file;

  static File _defaultFile() {
    final String base = Platform.environment['APPDATA'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.systemTemp.path;
    return File(
      '$base${Platform.pathSeparator}PlanTree${Platform.pathSeparator}day_pane_layout.json',
    );
  }

  @override
  Future<DayPaneLayoutPrefs> load() async {
    try {
      if (!await _file.exists()) {
        return const DayPaneLayoutPrefs();
      }
      final Object? decoded = jsonDecode(await _file.readAsString());
      if (decoded is! Map<Object?, Object?>) {
        return const DayPaneLayoutPrefs();
      }
      final num? rawSidebar = decoded['sidebarWidth'] as num?;
      final num? rawFraction = decoded['timelineFraction'] as num?;
      return DayPaneLayoutPrefs(
        sidebarWidth: rawSidebar == null
            ? DayPaneLayoutPrefs.defaultSidebarWidth
            : rawSidebar.toDouble().clamp(180.0, 380.0),
        timelineFraction: rawFraction == null
            ? DayPaneLayoutPrefs.defaultTimelineFraction
            : rawFraction.toDouble().clamp(0.15, 0.85),
      );
    } catch (_) {
      return const DayPaneLayoutPrefs();
    }
  }

  @override
  Future<void> save(DayPaneLayoutPrefs prefs) async {
    try {
      final Directory parent = _file.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      final String payload = jsonEncode(<String, Object>{
        'sidebarWidth': prefs.sidebarWidth,
        'timelineFraction': prefs.timelineFraction,
      });
      await _file.writeAsString(payload, flush: true);
    } catch (_) {
      // Non-fatal UI geometry persistence failure.
    }
  }
}
