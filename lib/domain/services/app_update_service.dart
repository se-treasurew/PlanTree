import '../models/app_update_models.dart';

/// Pure-Dart domain service implementing SemVer comparison, GitHub Release
/// parsing, SHA256SUMS parsing, HTTPS host allowlisting, and prompt eligibility.
class AppUpdateService {
  const AppUpdateService();

  static const Duration defaultAutoCheckInterval = Duration(hours: 12);
  static const Duration defaultSnoozeDuration = Duration(hours: 24);

  static const Set<String> _allowedDownloadHosts = <String>{
    'github.com',
    'api.github.com',
    'objects.githubusercontent.com',
    'release-assets.githubusercontent.com',
  };

  static final RegExp _shaLinePattern = RegExp(
    r'^([0-9a-fA-F]{64})\s+\*?(.+)$',
  );

  /// Parses a GitHub `/releases/latest` JSON payload into [AppReleaseInfo].
  /// Returns `null` for drafts, pre-releases, or invalid tag names.
  AppReleaseInfo? parseGitHubReleaseJson(Map<String, Object?> json) {
    if (json['draft'] == true || json['prerelease'] == true) {
      return null;
    }
    final String? rawTag = json['tag_name'] as String?;
    if (rawTag == null || rawTag.trim().isEmpty) {
      return null;
    }
    final SemanticVersion? parsedVersion = SemanticVersion.tryParse(rawTag);
    if (parsedVersion == null) {
      return null;
    }

    final String title = ((json['name'] as String?) ?? '').trim().isNotEmpty
        ? (json['name'] as String).trim()
        : 'PlanTree v$parsedVersion';
    final String notes = ((json['body'] as String?) ?? '').trim();
    final String releaseUrl = ((json['html_url'] as String?) ?? '').trim();
    final DateTime? publishedAt = json['published_at'] is String
        ? DateTime.tryParse(json['published_at'] as String)?.toLocal()
        : null;

    ReleaseAssetInfo? installer;
    ReleaseAssetInfo? portable;
    ReleaseAssetInfo? android;
    ReleaseAssetInfo? checksum;

    final Object? rawAssets = json['assets'];
    if (rawAssets is List<Object?>) {
      for (final Object? entry in rawAssets) {
        if (entry is! Map<Object?, Object?>) continue;
        final String? name = entry['name'] as String?;
        final String? url = entry['browser_download_url'] as String?;
        final num? size = entry['size'] as num?;
        if (name == null || url == null) continue;
        final Uri? uri = Uri.tryParse(url);
        if (uri == null || !isAllowedDownloadUrl(uri)) continue;

        final ReleaseAssetInfo asset = ReleaseAssetInfo(
          name: name.trim(),
          downloadUrl: url.trim(),
          sizeBytes: size?.toInt() ?? 0,
        );
        final String lower = asset.name.toLowerCase();
        if (lower.endsWith('-windows-x64-setup.exe') ||
            (lower.endsWith('.exe') && lower.contains('setup'))) {
          installer = asset;
        } else if (lower.endsWith('-windows-x64-portable.zip') ||
            (lower.endsWith('.zip') && lower.contains('portable'))) {
          portable = asset;
        } else if (lower.endsWith('-android-universal.apk')) {
          android = asset;
        } else if (lower == 'sha256sums.txt') {
          checksum = asset;
        }
      }
    }

    return AppReleaseInfo(
      version: parsedVersion.toString(),
      tagName: rawTag.trim(),
      title: title,
      notes: notes,
      releaseUrl: releaseUrl,
      publishedAt: publishedAt,
      installerAsset: installer,
      portableAsset: portable,
      androidAsset: android,
      checksumAsset: checksum,
    );
  }

  /// Builds an [AppReleaseInfo] from the `Location` target of
  /// `https://github.com/<owner>/<repo>/releases/latest` (e.g.
  /// `https://github.com/<owner>/<repo>/releases/tag/v2.0.1`) when the
  /// unauthenticated GitHub REST API hits its per-IP rate limit.
  AppReleaseInfo? parseLatestReleaseRedirect({
    required Uri redirectTarget,
    required String githubOwner,
    required String githubRepo,
  }) {
    if (redirectTarget.scheme.toLowerCase() != 'https' ||
        redirectTarget.host.toLowerCase() != 'github.com') {
      return null;
    }
    final List<String> segments = redirectTarget.pathSegments
        .where((String segment) => segment.isNotEmpty)
        .toList();
    if (segments.length != 5 ||
        segments[0].toLowerCase() != githubOwner.toLowerCase() ||
        segments[1].toLowerCase() != githubRepo.toLowerCase() ||
        segments[2].toLowerCase() != 'releases' ||
        segments[3].toLowerCase() != 'tag') {
      return null;
    }

    final String rawTag = segments[4].trim();
    final SemanticVersion? parsedVersion = SemanticVersion.tryParse(rawTag);
    if (parsedVersion == null) {
      return null;
    }

    final String version = parsedVersion.toString();
    final String encodedTag = Uri.encodeComponent(rawTag);
    final String downloadPrefix =
        'https://github.com/$githubOwner/$githubRepo/releases/download/$encodedTag';
    final String installerName = 'PlanTree-v$version-windows-x64-setup.exe';
    final String portableName = 'PlanTree-v$version-windows-x64-portable.zip';
    final String androidName = 'PlanTree-v$version-android-universal.apk';
    const String checksumName = 'SHA256SUMS.txt';

    return AppReleaseInfo(
      version: version,
      tagName: rawTag,
      title: 'PlanTree v$version',
      notes: '当前通过 GitHub 发布页备用通道检测到新版本，可点击右上角「发布页」查看完整更新日志。',
      releaseUrl:
          'https://github.com/$githubOwner/$githubRepo/releases/tag/$encodedTag',
      installerAsset: ReleaseAssetInfo(
        name: installerName,
        downloadUrl: '$downloadPrefix/$installerName',
        sizeBytes: 0,
      ),
      portableAsset: ReleaseAssetInfo(
        name: portableName,
        downloadUrl: '$downloadPrefix/$portableName',
        sizeBytes: 0,
      ),
      androidAsset: ReleaseAssetInfo(
        name: androidName,
        downloadUrl: '$downloadPrefix/$androidName',
        sizeBytes: 0,
      ),
      checksumAsset: ReleaseAssetInfo(
        name: checksumName,
        downloadUrl: '$downloadPrefix/$checksumName',
        sizeBytes: 0,
      ),
    );
  }

  /// Parses standard `SHA256SUMS.txt` lines (`<64-hex>  <filename>`).
  Map<String, String> parseSha256Sums(String content) {
    final Map<String, String> result = <String, String>{};
    for (final String rawLine in content.split(RegExp(r'\r?\n'))) {
      final String line = rawLine.trim();
      if (line.isEmpty) continue;
      final Match? match = _shaLinePattern.firstMatch(line);
      if (match == null) continue;
      final String digest = match.group(1)!.toLowerCase();
      final String fileName = match.group(2)!.trim();
      if (fileName.isNotEmpty) {
        result[fileName] = digest;
      }
    }
    return result;
  }

  /// Returns true strictly when [release] has a higher SemVer than [currentVersion].
  bool isUpdateAvailable(String currentVersion, AppReleaseInfo release) {
    final SemanticVersion? current = SemanticVersion.tryParse(currentVersion);
    final SemanticVersion? candidate = SemanticVersion.tryParse(
      release.version,
    );
    if (current == null || candidate == null) {
      return false;
    }
    return candidate > current;
  }

  /// Returns true when automatic background checking is enabled and the throttle
  /// window since [prefs.lastCheckedAtMs] has elapsed.
  bool shouldRunAutoCheck({
    required AppUpdatePrefs prefs,
    required DateTime now,
    Duration minInterval = defaultAutoCheckInterval,
  }) {
    if (!prefs.autoCheckEnabled) {
      return false;
    }
    final int? lastMs = prefs.lastCheckedAtMs;
    if (lastMs == null) {
      return true;
    }
    final int elapsedMs = now.toUtc().millisecondsSinceEpoch - lastMs;
    return elapsedMs >= minInterval.inMilliseconds;
  }

  /// Returns true when an automatic check should actively prompt the user with
  /// the update dialog (respecting autoCheck toggle, skipped version, and snooze).
  bool shouldShowAutoPrompt({
    required AppUpdatePrefs prefs,
    required String currentVersion,
    required AppReleaseInfo release,
    required DateTime now,
  }) {
    if (!prefs.autoCheckEnabled) {
      return false;
    }
    if (!isUpdateAvailable(currentVersion, release)) {
      return false;
    }
    if (prefs.skippedVersion != null &&
        prefs.skippedVersion!.trim() == release.version) {
      return false;
    }
    final int? snoozedUntilMs = prefs.snoozedUntilMs;
    if (snoozedUntilMs != null &&
        now.toUtc().millisecondsSinceEpoch < snoozedUntilMs) {
      return false;
    }
    return true;
  }

  /// Selects the release asset matching [mode], returning `null` for dev mode.
  ReleaseAssetInfo? selectAssetForMode(
    AppReleaseInfo release,
    AppInstallMode mode,
  ) {
    return switch (mode) {
      AppInstallMode.installed => release.installerAsset,
      AppInstallMode.portable => release.portableAsset,
      AppInstallMode.android => release.androidAsset,
      AppInstallMode.development => null,
    };
  }

  /// Enforces HTTPS and an explicit GitHub host allowlist on every request and
  /// redirect hop.
  bool isAllowedDownloadUrl(Uri uri) {
    if (uri.scheme.toLowerCase() != 'https') {
      return false;
    }
    final String host = uri.host.toLowerCase();
    return _allowedDownloadHosts.contains(host);
  }
}
