/// Installation topology detected at runtime.
enum AppInstallMode {
  /// Installed via Inno Setup (`unins000.exe` present beside `plantree.exe`).
  installed,

  /// Standalone extracted portable folder (no `unins000.exe`, not inside repo).
  portable,

  /// Android package installed through the system package installer.
  android,

  /// Running from a local Flutter source/build directory (`pubspec.yaml` in ancestors).
  development,
}

/// Pure-Dart 3-part semantic version (`MAJOR.MINOR.PATCH`).
class SemanticVersion implements Comparable<SemanticVersion> {
  const SemanticVersion(this.major, this.minor, this.patch);

  final int major;
  final int minor;
  final int patch;

  static final RegExp _pattern = RegExp(
    r'^v?(\d+)\.(\d+)\.(\d+)(?:\+[\w.-]+)?$',
  );

  static SemanticVersion? tryParse(String raw) {
    final Match? match = _pattern.firstMatch(raw.trim());
    if (match == null) {
      return null;
    }
    final int? maj = int.tryParse(match.group(1)!);
    final int? min = int.tryParse(match.group(2)!);
    final int? pat = int.tryParse(match.group(3)!);
    if (maj == null || min == null || pat == null) {
      return null;
    }
    return SemanticVersion(maj, min, pat);
  }

  @override
  int compareTo(SemanticVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  bool operator >(SemanticVersion other) => compareTo(other) > 0;
  bool operator <(SemanticVersion other) => compareTo(other) < 0;
  bool operator >=(SemanticVersion other) => compareTo(other) >= 0;
  bool operator <=(SemanticVersion other) => compareTo(other) <= 0;

  @override
  bool operator ==(Object other) =>
      other is SemanticVersion &&
      major == other.major &&
      minor == other.minor &&
      patch == other.patch;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}

/// Downloadable asset attached to a GitHub Release.
class ReleaseAssetInfo {
  const ReleaseAssetInfo({
    required this.name,
    required this.downloadUrl,
    required this.sizeBytes,
  });

  final String name;
  final String downloadUrl;
  final int sizeBytes;
}

/// Parsed metadata for a published GitHub Release.
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.version,
    required this.tagName,
    required this.title,
    required this.notes,
    required this.releaseUrl,
    this.publishedAt,
    this.installerAsset,
    this.portableAsset,
    this.androidAsset,
    this.checksumAsset,
  });

  final String version;
  final String tagName;
  final String title;
  final String notes;
  final String releaseUrl;
  final DateTime? publishedAt;
  final ReleaseAssetInfo? installerAsset;
  final ReleaseAssetInfo? portableAsset;
  final ReleaseAssetInfo? androidAsset;
  final ReleaseAssetInfo? checksumAsset;
}

/// Locally persisted update preferences (`%APPDATA%\PlanTree\update_prefs.json`).
class AppUpdatePrefs {
  const AppUpdatePrefs({
    this.autoCheckEnabled = true,
    this.skippedVersion,
    this.snoozedUntilMs,
    this.lastCheckedAtMs,
  });

  final bool autoCheckEnabled;
  final String? skippedVersion;
  final int? snoozedUntilMs;
  final int? lastCheckedAtMs;

  static const Object _unset = Object();

  AppUpdatePrefs copyWith({
    bool? autoCheckEnabled,
    Object? skippedVersion = _unset,
    Object? snoozedUntilMs = _unset,
    Object? lastCheckedAtMs = _unset,
  }) {
    return AppUpdatePrefs(
      autoCheckEnabled: autoCheckEnabled ?? this.autoCheckEnabled,
      skippedVersion: identical(skippedVersion, _unset)
          ? this.skippedVersion
          : skippedVersion as String?,
      snoozedUntilMs: identical(snoozedUntilMs, _unset)
          ? this.snoozedUntilMs
          : snoozedUntilMs as int?,
      lastCheckedAtMs: identical(lastCheckedAtMs, _unset)
          ? this.lastCheckedAtMs
          : lastCheckedAtMs as int?,
    );
  }
}

/// Lifecycle phase of the update workflow.
enum AppUpdateStage {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  readyToInstall,
  error,
}

/// Immutable UI state snapshot for auto-check & manual update controls.
class AppUpdateState {
  const AppUpdateState({
    required this.currentVersion,
    required this.installMode,
    this.prefs = const AppUpdatePrefs(),
    this.stage = AppUpdateStage.idle,
    this.latestRelease,
    this.downloadReceivedBytes = 0,
    this.downloadTotalBytes = 0,
    this.errorMessage,
    this.pendingAutoPrompt = false,
  });

  final String currentVersion;
  final AppInstallMode installMode;
  final AppUpdatePrefs prefs;
  final AppUpdateStage stage;
  final AppReleaseInfo? latestRelease;
  final int downloadReceivedBytes;
  final int downloadTotalBytes;
  final String? errorMessage;
  final bool pendingAutoPrompt;

  bool get isBusy =>
      stage == AppUpdateStage.checking ||
      stage == AppUpdateStage.downloading ||
      stage == AppUpdateStage.verifying ||
      stage == AppUpdateStage.readyToInstall;

  /// True when a newer release is known and the user has not skipped it.
  bool get hasUnignoredUpdate {
    final AppReleaseInfo? rel = latestRelease;
    if (rel == null) return false;
    final SemanticVersion? cur = SemanticVersion.tryParse(currentVersion);
    final SemanticVersion? next = SemanticVersion.tryParse(rel.version);
    if (cur == null || next == null || !(next > cur)) return false;
    return prefs.skippedVersion != rel.version;
  }

  /// True when a newer release is known regardless of skip state (for Settings).
  bool get hasNewerRelease {
    final AppReleaseInfo? rel = latestRelease;
    if (rel == null) return false;
    final SemanticVersion? cur = SemanticVersion.tryParse(currentVersion);
    final SemanticVersion? next = SemanticVersion.tryParse(rel.version);
    return cur != null && next != null && next > cur;
  }

  double? get downloadProgress {
    if (downloadTotalBytes <= 0) return null;
    return (downloadReceivedBytes / downloadTotalBytes).clamp(0.0, 1.0);
  }

  static const Object _unset = Object();

  AppUpdateState copyWith({
    String? currentVersion,
    AppInstallMode? installMode,
    AppUpdatePrefs? prefs,
    AppUpdateStage? stage,
    Object? latestRelease = _unset,
    int? downloadReceivedBytes,
    int? downloadTotalBytes,
    Object? errorMessage = _unset,
    bool? pendingAutoPrompt,
  }) {
    return AppUpdateState(
      currentVersion: currentVersion ?? this.currentVersion,
      installMode: installMode ?? this.installMode,
      prefs: prefs ?? this.prefs,
      stage: stage ?? this.stage,
      latestRelease: identical(latestRelease, _unset)
          ? this.latestRelease
          : latestRelease as AppReleaseInfo?,
      downloadReceivedBytes:
          downloadReceivedBytes ?? this.downloadReceivedBytes,
      downloadTotalBytes: downloadTotalBytes ?? this.downloadTotalBytes,
      errorMessage: identical(errorMessage, _unset)
          ? this.errorMessage
          : errorMessage as String?,
      pendingAutoPrompt: pendingAutoPrompt ?? this.pendingAutoPrompt,
    );
  }
}
