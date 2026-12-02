import 'dart:io';

import 'package:flutter/foundation.dart';

/// Identity of the local data and Windows integrations for one app process.
class AppEnvironment {
  const AppEnvironment._(this.profile);

  static const String _define = String.fromEnvironment(
    'PLANTREE_ENV',
    defaultValue: 'prod',
  );
  static final RegExp _profilePattern = RegExp(
    r'^(?:prod|dev|dev-[a-z0-9_-]{1,32})$',
  );

  factory AppEnvironment.current() => AppEnvironment.resolve(
    isReleaseBuild: kReleaseMode,
    configuredEnvironment: _define,
    nativeProfile: Platform.isWindows
        ? Platform.environment['PLANTREE_EFFECTIVE_PROFILE']
        : null,
  );

  factory AppEnvironment.resolve({
    required bool isReleaseBuild,
    String configuredEnvironment = 'prod',
    String? nativeProfile,
  }) {
    if (configuredEnvironment != 'prod' && configuredEnvironment != 'dev') {
      throw const FormatException('PLANTREE_ENV must be prod or dev.');
    }
    // Only enter the isolated sandbox when explicitly requested via
    // --dart-define=PLANTREE_ENV=dev or a Windows --dev-instance launch flag.
    final bool needsSandbox = configuredEnvironment == 'dev';
    if (nativeProfile != null) {
      if (!_profilePattern.hasMatch(nativeProfile)) {
        throw const FormatException('Invalid Windows PlanTree profile.');
      }
      if (nativeProfile == 'prod' && needsSandbox) {
        throw StateError(
          'The PlanTree sandbox needs a matching Windows runner.',
        );
      }
      return AppEnvironment._(nativeProfile);
    }
    return AppEnvironment._(needsSandbox ? 'dev' : 'prod');
  }

  final String profile;

  bool get isSandbox => profile != 'prod';

  /// Loopback HTTP (127.0.0.1 / localhost / ::1) never leaves this device and
  /// stays available regardless of whether data sandbox isolation is enabled.
  bool get allowInsecureLocal => true;

  String get databaseName => switch (profile) {
    'prod' => 'plantree',
    'dev' => 'plantree_dev',
    _ => 'plantree_dev_${profile.substring(4)}',
  };

  /// Production stores keep their V1 paths, including their existing fallbacks.
  File? sandboxPreferenceFile(String name, {Directory? baseDirectory}) {
    if (!isSandbox) {
      return null;
    }
    final String base =
        baseDirectory?.path ??
        _nonEmptyEnvironment('APPDATA') ??
        _nonEmptyEnvironment('USERPROFILE') ??
        Directory.systemTemp.path;
    final String folder = profile == 'dev'
        ? 'PlanTree-Dev'
        : 'PlanTree-Dev-${profile.substring(4)}';
    final String separator = Platform.pathSeparator;
    return File('$base$separator$folder$separator$name');
  }

  static String? _nonEmptyEnvironment(String key) {
    final String? value = Platform.environment[key];
    return value == null || value.isEmpty ? null : value;
  }
}
