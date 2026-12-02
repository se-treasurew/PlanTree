/// Single source of truth for application version and GitHub Releases metadata.
class AppVersion {
  const AppVersion._();

  /// Fallback version kept in sync with `pubspec.yaml` (verified by unit test).
  static const String defaultVersion = '2.0.2';

  /// Active semantic version injected via `--dart-define=PLANTREE_VERSION=...`
  /// during packaged builds, falling back to [defaultVersion] otherwise.
  static const String current = String.fromEnvironment(
    'PLANTREE_VERSION',
    defaultValue: defaultVersion,
  );

  static const String githubOwner = 'se-treasurew';
  static const String githubRepo = 'PlanTree';

  static final Uri latestReleaseApiUri = Uri.https(
    'api.github.com',
    '/repos/$githubOwner/$githubRepo/releases/latest',
  );

  static final Uri latestReleaseWebUri = Uri.https(
    'github.com',
    '/$githubOwner/$githubRepo/releases/latest',
  );

  static const String releasesPageUrl =
      'https://github.com/$githubOwner/$githubRepo/releases';
}
