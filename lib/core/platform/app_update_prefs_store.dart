import 'dart:convert';
import 'dart:io';

import '../../domain/models/app_update_models.dart';

/// Persistence contract for locally stored update preferences.
abstract class AppUpdatePrefsStore {
  Future<AppUpdatePrefs> load();

  Future<void> save(AppUpdatePrefs prefs);
}

/// Pure in-memory store used in automated tests and non-desktop environments.
class InMemoryAppUpdatePrefsStore implements AppUpdatePrefsStore {
  InMemoryAppUpdatePrefsStore([this._prefs = const AppUpdatePrefs()]);

  AppUpdatePrefs _prefs;

  @override
  Future<AppUpdatePrefs> load() async => _prefs;

  @override
  Future<void> save(AppUpdatePrefs prefs) async {
    _prefs = prefs;
  }
}

/// JSON file store saving update preferences under `%APPDATA%\PlanTree\`.
class FileAppUpdatePrefsStore implements AppUpdatePrefsStore {
  FileAppUpdatePrefsStore({File? file}) : _file = file ?? _defaultFile();

  final File _file;

  static File _defaultFile() {
    final String base = Platform.environment['APPDATA'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.systemTemp.path;
    return File(
      '$base${Platform.pathSeparator}PlanTree${Platform.pathSeparator}update_prefs.json',
    );
  }

  @override
  Future<AppUpdatePrefs> load() async {
    try {
      if (!await _file.exists()) {
        return const AppUpdatePrefs();
      }
      final Object? decoded = jsonDecode(await _file.readAsString());
      if (decoded is! Map<Object?, Object?>) {
        return const AppUpdatePrefs();
      }
      final Object? rawAuto = decoded['autoCheckEnabled'];
      final Object? rawSkipped = decoded['skippedVersion'];
      final Object? rawSnoozed = decoded['snoozedUntilMs'];
      final Object? rawLast = decoded['lastCheckedAtMs'];
      return AppUpdatePrefs(
        autoCheckEnabled: rawAuto is bool ? rawAuto : true,
        skippedVersion:
            rawSkipped is String && rawSkipped.trim().isNotEmpty
                ? rawSkipped.trim()
                : null,
        snoozedUntilMs: rawSnoozed is num ? rawSnoozed.toInt() : null,
        lastCheckedAtMs: rawLast is num ? rawLast.toInt() : null,
      );
    } catch (_) {
      return const AppUpdatePrefs();
    }
  }

  @override
  Future<void> save(AppUpdatePrefs prefs) async {
    try {
      final Directory parent = _file.parent;
      if (!await parent.exists()) {
        await parent.create(recursive: true);
      }
      final String payload = jsonEncode(<String, Object?>{
        'autoCheckEnabled': prefs.autoCheckEnabled,
        'skippedVersion': prefs.skippedVersion,
        'snoozedUntilMs': prefs.snoozedUntilMs,
        'lastCheckedAtMs': prefs.lastCheckedAtMs,
      });
      await _file.writeAsString(payload, flush: true);
    } catch (_) {
      // Non-fatal local preference persistence error.
    }
  }
}
