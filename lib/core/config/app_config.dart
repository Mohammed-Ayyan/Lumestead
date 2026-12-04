/// Centralised provisional branding, bundle identifiers, and environment config.
///
/// Rule A3: All brand strings, package/bundle IDs, and URLs live in this single
/// configuration file so renaming before public release touches one place.
class AppConfig {
  const AppConfig._();

  static const String appName = String.fromEnvironment(
    'PIXORA_APP_NAME',
    defaultValue: 'PIXORA',
  );

  static const String tagline = 'Your memories. Your storage. Your rules.';

  static const String bundleId = String.fromEnvironment(
    'PIXORA_BUNDLE_ID',
    defaultValue: 'app.pixora.client',
  );

  static const String githubClientId = String.fromEnvironment(
    'PIXORA_GITHUB_CLIENT_ID',
    defaultValue: '',
  );

  static const String authBrokerUrl = String.fromEnvironment(
    'PIXORA_GITHUB_AUTH_BROKER_URL',
    defaultValue: '',
  );

  static const bool isHostedPreviewMode = bool.fromEnvironment(
    'PIXORA_HOSTED_PREVIEW',
    defaultValue: false,
  );

  static const bool benchmark20kMode = bool.fromEnvironment(
    'PIXORA_BENCHMARK_20K',
    defaultValue: false,
  );

  static const int maxUploadFileBytes = 100 * 1024 * 1024; // 100 MiB Git limit
  static const int warnUploadFileBytes = 50 * 1024 * 1024; // 50 MiB Git warning
  static const int massDeleteConfirmThreshold = 25;
}
