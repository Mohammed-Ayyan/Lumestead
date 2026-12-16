import 'package:flutter/foundation.dart';

/// Centralised provisional branding, bundle identifiers, and environment config.
///
/// Rule A3: All brand strings, package/bundle IDs, and URLs live in this single
/// configuration file so renaming before public release touches one place.
class AppConfig {
  const AppConfig._();

  static const String appName = String.fromEnvironment(
    'LUMESTEAD_APP_NAME',
    defaultValue: 'Lumestead',
  );

  static const String tagline = 'Your memories. Your storage. Your rules.';

  static const String bundleId = String.fromEnvironment(
    'LUMESTEAD_BUNDLE_ID',
    defaultValue: 'app.lumestead.client',
  );

  static const String githubClientId = String.fromEnvironment(
    'LUMESTEAD_GITHUB_CLIENT_ID',
    defaultValue: '',
  );

  /// Must match the GitHub App owning [githubClientId] (single source of truth
  /// supplied via `--dart-define-from-file=env/flutter.official.json`).
  static const String githubAppSlug = String.fromEnvironment(
    'LUMESTEAD_GITHUB_APP_SLUG',
    defaultValue: 'lumestead-read-only-0ebc',
  );

  static const String managementClientId = String.fromEnvironment(
    'LUMESTEAD_MANAGEMENT_CLIENT_ID',
    defaultValue: '',
  );

  static const String managementAppSlug = String.fromEnvironment(
    'LUMESTEAD_MANAGEMENT_APP_SLUG',
    defaultValue: 'lumestead-management',
  );

  static const String _rawAuthBrokerUrl = String.fromEnvironment(
    'LUMESTEAD_GITHUB_AUTH_BROKER_URL',
    defaultValue: '',
  );

  /// Hosted Web Preview proxy base URL. Always empty on native builds
  /// (Windows, Android) so native clients never contact any Lumestead server.
  static String get authBrokerUrl =>
      (kIsWeb && isHostedPreviewMode) ? _rawAuthBrokerUrl : '';

  static const bool isHostedPreviewMode = bool.fromEnvironment(
    'LUMESTEAD_HOSTED_PREVIEW',
    defaultValue: false,
  );

  static const String demoRepoFullName = String.fromEnvironment(
    'LUMESTEAD_DEMO_REPO',
    defaultValue: 'lumestead/lumestead-demo-photos',
  );

  static const String demoRepoBranch = String.fromEnvironment(
    'LUMESTEAD_DEMO_BRANCH',
    defaultValue: 'main',
  );

  static const String releasesDownloadUrl = String.fromEnvironment(
    'LUMESTEAD_DOWNLOAD_URL',
    defaultValue: 'https://github.com/lumestead/lumestead/releases',
  );

  static const bool benchmark20kMode = bool.fromEnvironment(
    'LUMESTEAD_BENCHMARK_20K',
    defaultValue: false,
  );

  /// Dev safety rail (`--dart-define=LUMESTEAD_TEST_WRITES_ONLY=true`):
  /// blocks writes to any repository not named `lumestead-test-*`.
  /// Always `false` in official release builds.
  static const bool testWritesOnly = bool.fromEnvironment(
    'LUMESTEAD_TEST_WRITES_ONLY',
    defaultValue: false,
  );

  static const int maxUploadFileBytes = 100 * 1024 * 1024; // 100 MiB Git limit
  static const int warnUploadFileBytes = 50 * 1024 * 1024; // 50 MiB Git warning
  static const int githubSafeLimitBytes =
      95 * 1024 * 1024; // 95 MiB safety threshold
  static const int massDeleteConfirmThreshold = 25;

  // Google Drive OAuth Client IDs (supplied via --dart-define; never embed secrets).
  static const String googleWindowsClientId = String.fromEnvironment(
    'LUMESTEAD_GOOGLE_WINDOWS_CLIENT_ID',
    defaultValue: '',
  );
  static const String googleWindowsClientSecret = String.fromEnvironment(
    'LUMESTEAD_GOOGLE_WINDOWS_CLIENT_SECRET',
    defaultValue: '',
  );
  static const String googleAndroidClientId = String.fromEnvironment(
    'LUMESTEAD_GOOGLE_ANDROID_CLIENT_ID',
    defaultValue: '',
  );
  static const String googleAndroidRedirectScheme = String.fromEnvironment(
    'LUMESTEAD_GOOGLE_ANDROID_REDIRECT_SCHEME',
    defaultValue: 'app.lumestead.client',
  );

  static const List<String> googleDriveScopes = [
    'openid',
    'email',
    'profile',
    'https://www.googleapis.com/auth/drive',
  ];
}
