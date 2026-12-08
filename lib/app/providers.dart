import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import '../core/errors/user_facing_error.dart';
import '../core/folders/folder_tree.dart';
import '../data/local/lumestead_database.dart';
import '../data/providers/github/connection_diagnostics.dart';
import '../data/providers/github/dio_transport.dart';
import '../data/providers/github/github_auth_service.dart';
import '../data/providers/github/github_storage_provider.dart';
import '../data/providers/storage_provider.dart';
import '../design_system/components/lumestead_state_view.dart';
import '../domain/models/album.dart';
import '../domain/models/media_item.dart';
import '../features/library/media_search_service.dart';
import '../platform/file_transfer/file_transfer_adapter.dart';
import '../platform/media_decoder/media_decoder.dart';
import '../platform/media_decoder/pure_dart_media_decoder.dart';
import '../platform/secure_storage/flutter_secure_storage_adapter.dart';
import '../platform/secure_storage/secure_storage_adapter.dart';
import '../platform/video_engine/media_kit_video_engine.dart';
import '../platform/video_engine/video_player_engine.dart';

enum GalleryLayoutMode { uniform, justified }

enum GallerySortOrder { newestFirst, oldestFirst, nameAsc, largestFirst }

enum MediaFilterType { all, photos, videos, favorites }

enum AuthStatus { unauthenticated, authorizing, authenticated, reauthRequired }

@immutable
class AuthState {
  const AuthState({
    required this.status,
    this.accountLogin,
    this.accountName,
    this.challenge,
    this.challengeExpiresAt,
    this.codeRenewedAutomatically = false,
    this.message,
    this.userError,
    this.refreshProbeResult,
  });

  const AuthState.unauthenticated({
    String? message,
    LumesteadUserError? userError,
  }) : this(
         status: AuthStatus.unauthenticated,
         message: message,
         userError: userError,
       );

  final AuthStatus status;
  final String? accountLogin;
  final String? accountName;
  final DeviceCodeChallenge? challenge;
  final DateTime? challengeExpiresAt;
  final bool codeRenewedAutomatically;
  final String? message;
  final LumesteadUserError? userError;
  final String? refreshProbeResult;

  bool get isAuthenticated => status == AuthStatus.authenticated;
}

final secureStorageProvider = Provider<SecureStorageAdapter>((ref) {
  return FlutterSecureStorageAdapter();
});

final localDatabaseProvider = Provider<LumesteadLocalDatabase>((ref) {
  final db = LumesteadLocalDatabase();
  ref.onDispose(() => db.close());
  return db;
});

class HostedBudgetNotifier extends Notifier<HostedBudgetStatus?> {
  @override
  HostedBudgetStatus? build() => null;

  void setBudget(HostedBudgetStatus? budget) => state = budget;

  void applySignal(String status, {String? downloadUrl}) {
    if (status != 'warning' && status != 'exceeded') return;
    final prev = state;
    if (prev != null && prev.status == 'exceeded' && status == 'warning') {
      return;
    }
    state = HostedBudgetStatus(
      status: status,
      usedBytes: prev?.usedBytes ?? 0,
      limitBytes: prev?.limitBytes ?? 0,
      ratio: status == 'exceeded' ? 1.0 : (prev?.ratio ?? 0.8),
      month: prev?.month ?? '',
      downloadUrl:
          downloadUrl ?? prev?.downloadUrl ?? AppConfig.releasesDownloadUrl,
    );
  }
}

final hostedBudgetProvider =
    NotifierProvider<HostedBudgetNotifier, HostedBudgetStatus?>(
      HostedBudgetNotifier.new,
    );

final hostedPreviewUiEnabledProvider = Provider<bool>(
  (ref) => AppConfig.isHostedPreviewMode && kIsWeb,
);

class PublicDemoModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void enterDemo() {
    if (!ref.read(hostedPreviewUiEnabledProvider)) return;
    state = true;
    ref.read(selectedRepoOverrideProvider.notifier).clear();
    ref.read(onboardingCompletedProvider.notifier).complete();
  }

  void exitDemo() {
    if (!state) return;
    state = false;
    ref.read(selectedRepoOverrideProvider.notifier).clear();
  }
}

final publicDemoModeProvider = NotifierProvider<PublicDemoModeNotifier, bool>(
  PublicDemoModeNotifier.new,
);

final githubTransportProvider = Provider<GitHubHttpTransport>((ref) {
  final isPublicDemo = ref.watch(publicDemoModeProvider);
  return DioGitHubHttpTransport(
    withCredentials: AppConfig.isHostedPreviewMode && kIsWeb && !isPublicDemo,
  );
});

Future<void> _trySetPref(Ref ref, String key, String value) async {
  try {
    await ref.read(localDatabaseProvider).setPref(key, value);
  } catch (_) {
    // Headless unit/widget tests without path_provider skip DB persistence.
  }
}

Future<void> _tryDeletePref(Ref ref, String key) async {
  try {
    await ref.read(localDatabaseProvider).deletePref(key);
  } catch (_) {}
}

class GithubClientIdNotifier extends Notifier<String> {
  @override
  String build() => AppConfig.githubClientId;

  void setClientId(String id) {
    final trimmed = id.trim();
    state = trimmed;
    _trySetPref(ref, 'pref.custom_client_id', trimmed);
  }

  void hydrate(String id) {
    if (id.trim().isNotEmpty) state = id.trim();
  }

  void resetToOfficial() {
    state = AppConfig.githubClientId;
    _tryDeletePref(ref, 'pref.custom_client_id');
  }
}

final githubClientIdProvider = NotifierProvider<GithubClientIdNotifier, String>(
  GithubClientIdNotifier.new,
);

class GithubAppSlugNotifier extends Notifier<String> {
  @override
  String build() => AppConfig.githubAppSlug;

  void setSlug(String slug) {
    final trimmed = slug.trim();
    state = trimmed.isEmpty ? AppConfig.githubAppSlug : trimmed;
    _trySetPref(ref, 'pref.custom_app_slug', trimmed);
  }

  void hydrate(String slug) {
    if (slug.trim().isNotEmpty) state = slug.trim();
  }

  void resetToOfficial() {
    state = AppConfig.githubAppSlug;
    _tryDeletePref(ref, 'pref.custom_app_slug');
  }
}

final githubAppSlugProvider = NotifierProvider<GithubAppSlugNotifier, String>(
  GithubAppSlugNotifier.new,
);

class ManagementClientIdNotifier extends Notifier<String> {
  @override
  String build() => AppConfig.managementClientId;

  void setClientId(String id) {
    final trimmed = id.trim();
    state = trimmed;
    _trySetPref(ref, 'pref.custom_mgmt_client_id', trimmed);
  }

  void hydrate(String id) {
    if (id.trim().isNotEmpty) state = id.trim();
  }

  void resetToOfficial() {
    state = AppConfig.managementClientId;
    _tryDeletePref(ref, 'pref.custom_mgmt_client_id');
  }
}

final managementClientIdProvider =
    NotifierProvider<ManagementClientIdNotifier, String>(
      ManagementClientIdNotifier.new,
    );

class ManagementAppSlugNotifier extends Notifier<String> {
  @override
  String build() => AppConfig.managementAppSlug;

  void setSlug(String slug) {
    final trimmed = slug.trim();
    state = trimmed.isEmpty ? AppConfig.managementAppSlug : trimmed;
    _trySetPref(ref, 'pref.custom_mgmt_app_slug', trimmed);
  }

  void hydrate(String slug) {
    if (slug.trim().isNotEmpty) state = slug.trim();
  }

  void resetToOfficial() {
    state = AppConfig.managementAppSlug;
    _tryDeletePref(ref, 'pref.custom_mgmt_app_slug');
  }
}

final managementAppSlugProvider =
    NotifierProvider<ManagementAppSlugNotifier, String>(
      ManagementAppSlugNotifier.new,
    );

final githubAuthServiceProvider = Provider<GitHubAuthService>((ref) {
  return GitHubAuthService(
    transport: ref.watch(githubTransportProvider),
    storage: ref.watch(secureStorageProvider),
    clientIdProvider: () => ref.read(githubClientIdProvider),
  );
});

class AuthController extends Notifier<AuthState> {
  Timer? _pollTimer;
  int _autoRenewCount = 0;

  @protected
  String get coordinatorStorageKey =>
      SingleFlightTokenCoordinator.defaultStorageKey;

  @protected
  String get activeClientId => ref.read(githubClientIdProvider);

  @protected
  String get activeAppSlug => ref.read(githubAppSlugProvider);

  @protected
  bool get isPrimarySession => true;

  @override
  AuthState build() {
    ref.onDispose(() => _pollTimer?.cancel());
    if (AppConfig.isHostedPreviewMode && kIsWeb) {
      if (isPrimarySession) Future.microtask(restoreHostedSession);
    } else {
      Future.microtask(restoreNativeSession);
    }
    return const AuthState.unauthenticated();
  }

  SingleFlightTokenCoordinator _coordinator() {
    return ref
        .read(githubAuthServiceProvider)
        .createCoordinator(
          clientId: activeClientId,
          storageKey: coordinatorStorageKey,
        );
  }

  Future<void> _hydratePersistedPrefs() async {
    try {
      final db = ref.read(localDatabaseProvider);
      final customId = await db.getPref('pref.custom_client_id');
      final customSlug = await db.getPref('pref.custom_app_slug');
      final customMgmtId = await db.getPref('pref.custom_mgmt_client_id');
      final customMgmtSlug = await db.getPref('pref.custom_mgmt_app_slug');
      final repoJson = await db.getPref('pref.selected_repo');
      final branchName = await db.getPref('pref.selected_branch');
      final mediaRoot = await db.getPref('pref.media_root');
      final onboardedStr = await db.getPref('pref.onboarding_completed');
      final stripExifStr = await db.getPref('pref.strip_exif');
      final commitThumbsStr = await db.getPref('pref.commit_repo_thumbs');
      final brightnessStr = await db.getPref('pref.brightness');
      if (!ref.mounted) return;

      if (customId != null && customId.isNotEmpty) {
        ref.read(githubClientIdProvider.notifier).hydrate(customId);
      }
      if (customSlug != null && customSlug.isNotEmpty) {
        ref.read(githubAppSlugProvider.notifier).hydrate(customSlug);
      }
      if (customMgmtId != null && customMgmtId.isNotEmpty) {
        ref.read(managementClientIdProvider.notifier).hydrate(customMgmtId);
      }
      if (customMgmtSlug != null && customMgmtSlug.isNotEmpty) {
        ref.read(managementAppSlugProvider.notifier).hydrate(customMgmtSlug);
      }
      if (repoJson != null && repoJson.isNotEmpty) {
        final decoded = jsonDecode(repoJson) as Map<String, dynamic>;
        ref
            .read(selectedRepoOverrideProvider.notifier)
            .hydrate(RepositoryDescriptor.fromJson(decoded));
      }
      final activityJson = await db.getPref('pref.write_activity_v1');
      if (activityJson != null && activityJson.isNotEmpty) {
        ref.read(writeActivityProvider.notifier).hydrateFromJson(activityJson);
      }
      if (branchName != null && branchName.isNotEmpty) {
        ref.read(selectedBranchOverrideProvider.notifier).hydrate(branchName);
      }
      if (mediaRoot != null && mediaRoot.isNotEmpty) {
        ref.read(mediaRootPathProvider.notifier).hydrate(mediaRoot);
      }
      if (onboardedStr == 'true') {
        ref.read(onboardingCompletedProvider.notifier).hydrate(true);
      }
      if (stripExifStr != null) {
        ref
            .read(stripLocationExifProvider.notifier)
            .hydrate(stripExifStr == 'true');
      }
      if (commitThumbsStr != null) {
        ref
            .read(commitRepoThumbsProvider.notifier)
            .hydrate(commitThumbsStr == 'true');
      }
      if (brightnessStr == 'light') {
        ref.read(brightnessProvider.notifier).hydrate(Brightness.light);
      } else if (brightnessStr == 'dark') {
        ref.read(brightnessProvider.notifier).hydrate(Brightness.dark);
      }
    } catch (_) {
      // No-op in headless widget tests without platform SQLite paths.
    }
  }

  Future<void> restoreNativeSession() async {
    if (isPrimarySession) {
      await _hydratePersistedPrefs();
      if (!ref.mounted) return;
    }
    try {
      final session = await _coordinator().getValidSession();
      if (!ref.mounted) return;
      if (session == null) {
        state = const AuthState.unauthenticated();
        return;
      }
      final profile = await ref
          .read(githubAuthServiceProvider)
          .fetchCurrentUser(session.accessToken);
      if (!ref.mounted) return;
      state = AuthState(
        status: AuthStatus.authenticated,
        accountLogin: profile.login,
        accountName: profile.name,
      );
      if (isPrimarySession && ref.read(selectedRepoOverrideProvider) != null) {
        ref.read(onboardingCompletedProvider.notifier).complete();
      }
    } on GitHubAuthException catch (e) {
      if (!ref.mounted) return;
      state = AuthState(
        status: AuthStatus.reauthRequired,
        message: e.message,
        userError: LumesteadUserError.fromException(e, appSlug: activeAppSlug),
      );
    } catch (_) {
      if (!ref.mounted) return;
      final raw = await _coordinator().getStoredSessionRaw();
      if (!ref.mounted) return;
      if (raw != null) {
        state = const AuthState(
          status: AuthStatus.authenticated,
          accountLogin: 'offline-session',
        );
      }
    }
  }

  Future<void> restoreHostedSession() async {
    if (!(AppConfig.isHostedPreviewMode && kIsWeb)) return;
    final result = await ref
        .read(githubAuthServiceProvider)
        .checkHostedSessionDetailed(AppConfig.authBrokerUrl);
    if (!ref.mounted) return;
    if (result.budget != null) {
      ref.read(hostedBudgetProvider.notifier).setBudget(result.budget);
    }
    if (result.authenticated) {
      ref.read(publicDemoModeProvider.notifier).exitDemo();
      state = const AuthState(
        status: AuthStatus.authenticated,
        accountLogin: 'web-preview',
      );
      ref.read(onboardingCompletedProvider.notifier).complete();
    } else {
      state = const AuthState.unauthenticated();
    }
  }

  Future<String?> getAccessToken() async {
    if (AppConfig.isHostedPreviewMode && kIsWeb) return null;
    try {
      final session = await _coordinator().getValidSession();
      return session?.accessToken;
    } on GitHubAuthException catch (e) {
      markReauthRequired(e.message);
      return null;
    }
  }

  Future<void> startNativeDeviceFlow({bool renewed = false}) async {
    _pollTimer?.cancel();
    if (!renewed) _autoRenewCount = 0;
    final clientId = activeClientId;
    final slug = activeAppSlug;
    final authService = ref.read(githubAuthServiceProvider);
    try {
      final challenge = await authService.startDeviceFlow(clientId: clientId);
      if (!ref.mounted) return;
      final expiresAt = DateTime.now().toUtc().add(
        Duration(seconds: challenge.expiresInSeconds),
      );
      state = AuthState(
        status: AuthStatus.authorizing,
        challenge: challenge,
        challengeExpiresAt: expiresAt,
        codeRenewedAutomatically: renewed,
      );
      _scheduleNextPoll(
        clientId,
        challenge,
        expiresAt,
        challenge.intervalSeconds,
      );
    } catch (e) {
      if (!ref.mounted) return;
      state = AuthState.unauthenticated(
        message: e.toString(),
        userError: LumesteadUserError.fromException(e, appSlug: slug),
      );
    }
  }

  void _scheduleNextPoll(
    String clientId,
    DeviceCodeChallenge challenge,
    DateTime expiresAt,
    int intervalSeconds,
  ) {
    _pollTimer?.cancel();
    _pollTimer = Timer(Duration(seconds: intervalSeconds), () async {
      if (!ref.mounted || state.status != AuthStatus.authorizing) return;
      if (DateTime.now().toUtc().isAfter(expiresAt)) {
        await _handleExpiredCode();
        return;
      }
      final authService = ref.read(githubAuthServiceProvider);
      final slug = activeAppSlug;
      final res = await authService.pollDeviceToken(
        clientId: clientId,
        deviceCode: challenge.deviceCode,
      );
      if (!ref.mounted || state.status != AuthStatus.authorizing) return;

      switch (res.status) {
        case DevicePollStatus.pending:
          _scheduleNextPoll(clientId, challenge, expiresAt, intervalSeconds);
        case DevicePollStatus.slowDown:
          _scheduleNextPoll(
            clientId,
            challenge,
            expiresAt,
            intervalSeconds + 5,
          );
        case DevicePollStatus.authorized:
          var tokens = res.tokens!;
          await _coordinator().saveSession(tokens);
          String? probeOutcome;
          if (tokens.refreshToken != null && tokens.refreshToken!.isNotEmpty) {
            try {
              final rotated = await authService.refreshTokens(
                clientId: clientId,
                refreshToken: tokens.refreshToken!,
              );
              tokens = rotated;
              await _coordinator().saveSession(rotated);
              probeOutcome = 'supported';
              await _trySetPref(ref, 'pref.refresh_probe_outcome', 'supported');
            } catch (e) {
              probeOutcome = 'unsupported';
              await _trySetPref(
                ref,
                'pref.refresh_probe_outcome',
                'unsupported: ${LumesteadUserError.fromException(e).kind.name}',
              );
            }
          }
          final profile = await authService.fetchCurrentUser(
            tokens.accessToken,
          );
          if (!ref.mounted) return;
          state = AuthState(
            status: AuthStatus.authenticated,
            accountLogin: profile.login,
            accountName: profile.name,
            refreshProbeResult: probeOutcome,
          );
        case DevicePollStatus.expired:
          await _handleExpiredCode();
        case DevicePollStatus.accessDenied:
          state = AuthState.unauthenticated(
            message: res.errorMessage,
            userError: LumesteadUserError.fromKind(
              LumesteadErrorKind.denied,
              appSlug: slug,
              details: res.errorMessage,
            ),
          );
        case DevicePollStatus.error:
          state = AuthState.unauthenticated(
            message: res.errorMessage,
            userError: LumesteadUserError.fromException(
              res.errorMessage ?? 'Sign-in error',
              appSlug: slug,
            ),
          );
      }
    });
  }

  Future<void> _handleExpiredCode() async {
    final slug = activeAppSlug;
    if (_autoRenewCount < 3) {
      _autoRenewCount++;
      await startNativeDeviceFlow(renewed: true);
      return;
    }
    state = AuthState.unauthenticated(
      message: 'Device code expired.',
      userError: LumesteadUserError.fromKind(
        LumesteadErrorKind.codeExpired,
        appSlug: slug,
      ),
    );
  }

  void cancelDeviceFlow() {
    _pollTimer?.cancel();
    state = const AuthState.unauthenticated();
  }

  /// Preserves selected repository and local Drift cache so one-click
  /// "Sign in again" resumes smoothly without re-downloading indexes.
  void markReauthRequired([String? message]) {
    _pollTimer?.cancel();
    _coordinator().clearSession();
    final slug = activeAppSlug;
    state = AuthState(
      status: AuthStatus.reauthRequired,
      message:
          message ?? 'Session expired or revoked on GitHub. Sign in again.',
      userError: LumesteadUserError.fromKind(
        LumesteadErrorKind.revoked,
        appSlug: slug,
        details: message,
      ),
    );
  }

  Future<void> disconnect() async {
    _pollTimer?.cancel();
    ref.read(publicDemoModeProvider.notifier).exitDemo();
    if (AppConfig.isHostedPreviewMode && kIsWeb) {
      await ref
          .read(githubAuthServiceProvider)
          .logoutHostedSession(AppConfig.authBrokerUrl);
    } else {
      await _coordinator().clearSession();
    }
    try {
      final db = ref.read(localDatabaseProvider);
      await db.clearAllCache();
      await db.deletePref('pref.selected_repo');
      await db.deletePref('pref.selected_branch');
      await db.deletePref('pref.media_root');
      await db.deletePref('pref.onboarding_completed');
    } catch (_) {}
    ref.read(selectedRepoOverrideProvider.notifier).clear();
    ref.read(onboardingCompletedProvider.notifier).reset();
    state = const AuthState.unauthenticated();
  }
}

/// Separate auth controller for Phase 3 Management Mode (`Contents: write`).
///
/// Strictly disabled on Hosted Web Preview (`AppConfig.isHostedPreviewMode && kIsWeb`).
/// Disabling editing clears ONLY the management session key, preserving read-only
/// browsing, selected repository, and cached index.
class ManagementAuthController extends AuthController {
  @override
  String get coordinatorStorageKey =>
      SingleFlightTokenCoordinator.managementStorageKey;

  @override
  String get activeClientId => ref.read(managementClientIdProvider);

  @override
  String get activeAppSlug => ref.read(managementAppSlugProvider);

  @override
  bool get isPrimarySession => false;

  @override
  Future<void> disconnect() async {
    _pollTimer?.cancel();
    await _coordinator().clearSession();
    state = const AuthState.unauthenticated();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

final managementAuthControllerProvider =
    NotifierProvider<ManagementAuthController, AuthState>(
      ManagementAuthController.new,
    );

/// Root StorageProvider injection point: real [GitHubStorageProvider].
final storageProvider = Provider<StorageProvider>((ref) {
  const isHosted = AppConfig.isHostedPreviewMode && kIsWeb;
  final isPublicDemo = isHosted && ref.watch(publicDemoModeProvider);
  final mgmtAuth = isHosted
      ? const AuthState.unauthenticated()
      : ref.watch(managementAuthControllerProvider);
  final useManagement = !isHosted && mgmtAuth.isAuthenticated;

  return GitHubStorageProvider(
    transport: ref.watch(githubTransportProvider),
    tokenProvider: () => useManagement
        ? ref.read(managementAuthControllerProvider.notifier).getAccessToken()
        : ref.read(authControllerProvider.notifier).getAccessToken(),
    // Preserve hosted web read-only enforcement; native editing requires Management Mode session.
    readOnlyPreview: isHosted || !useManagement,
    hostedBrokerUrl: (isHosted && !isPublicDemo) ? AppConfig.authBrokerUrl : '',
    isPublicDemo: isPublicDemo,
    localDb: ref.watch(localDatabaseProvider),
    onBudgetSignal: (isHosted && !isPublicDemo)
        ? (status, {downloadUrl}) => ref
              .read(hostedBudgetProvider.notifier)
              .applySignal(status, downloadUrl: downloadUrl)
        : null,
    onAuthInvalidated: () {
      if (isPublicDemo) return;
      if (useManagement) {
        ref
            .read(managementAuthControllerProvider.notifier)
            .markReauthRequired();
      } else {
        ref.read(authControllerProvider.notifier).markReauthRequired();
      }
    },
  );
});

/// First-run onboarding completion flag.
class OnboardingCompletedNotifier extends Notifier<bool> {
  OnboardingCompletedNotifier([this.initialCompleted = false]);

  final bool initialCompleted;

  @override
  bool build() => initialCompleted;

  void complete() {
    state = true;
    _trySetPref(ref, 'pref.onboarding_completed', 'true');
  }

  void hydrate(bool completed) => state = completed;

  void reset() {
    state = false;
    _trySetPref(ref, 'pref.onboarding_completed', 'false');
  }
}

final onboardingCompletedProvider =
    NotifierProvider<OnboardingCompletedNotifier, bool>(
      OnboardingCompletedNotifier.new,
    );

/// Strip location EXIF on upload (privacy-by-default per Rule A6.4).
class StripLocationExifNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void setEnabled(bool enabled) {
    state = enabled;
    _trySetPref(ref, 'pref.strip_exif', '$enabled');
  }

  void hydrate(bool enabled) => state = enabled;

  void toggle() => setEnabled(!state);
}

final stripLocationExifProvider =
    NotifierProvider<StripLocationExifNotifier, bool>(
      StripLocationExifNotifier.new,
    );

class CommitRepoThumbsNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => setEnabled(!state);

  void setEnabled(bool value) {
    state = value;
    _trySetPref(ref, 'pref.commit_repo_thumbs', value.toString());
  }

  void hydrate(bool value) => state = value;
}

final commitRepoThumbsProvider =
    NotifierProvider<CommitRepoThumbsNotifier, bool>(
      CommitRepoThumbsNotifier.new,
    );

final fileTransferAdapterProvider = Provider<FileTransferAdapter>((ref) {
  return const PlatformFileTransferAdapter();
});

final mediaDecoderProvider = Provider<MediaDecoderAdapter>((ref) {
  return const PureDartMediaDecoder();
});

final videoPlayerEngineFactoryProvider = Provider<VideoPlayerEngine Function()>(
  (ref) => MediaKitVideoEngine.new,
);

class BrightnessNotifier extends Notifier<Brightness> {
  @override
  Brightness build() => Brightness.dark;

  void toggle() {
    setBrightness(
      state == Brightness.dark ? Brightness.light : Brightness.dark,
    );
  }

  void setBrightness(Brightness value) {
    state = value;
    _trySetPref(
      ref,
      'pref.brightness',
      value == Brightness.light ? 'light' : 'dark',
    );
  }

  void hydrate(Brightness value) => state = value;
}

final brightnessProvider = NotifierProvider<BrightnessNotifier, Brightness>(
  BrightnessNotifier.new,
);

class GalleryLayoutNotifier extends Notifier<GalleryLayoutMode> {
  @override
  GalleryLayoutMode build() => GalleryLayoutMode.justified;

  void setMode(GalleryLayoutMode mode) => state = mode;
}

final galleryLayoutModeProvider =
    NotifierProvider<GalleryLayoutNotifier, GalleryLayoutMode>(
      GalleryLayoutNotifier.new,
    );

class GallerySortNotifier extends Notifier<GallerySortOrder> {
  @override
  GallerySortOrder build() => GallerySortOrder.newestFirst;

  void setSort(GallerySortOrder order) => state = order;
}

final gallerySortOrderProvider =
    NotifierProvider<GallerySortNotifier, GallerySortOrder>(
      GallerySortNotifier.new,
    );

class MediaFilterNotifier extends Notifier<MediaFilterType> {
  @override
  MediaFilterType build() => MediaFilterType.all;

  void setFilter(MediaFilterType filter) => state = filter;
}

final mediaFilterProvider =
    NotifierProvider<MediaFilterNotifier, MediaFilterType>(
      MediaFilterNotifier.new,
    );

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String value) => state = value;
}

final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(
  SearchQueryNotifier.new,
);

class SelectedBranchNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? branch) {
    state = branch;
    if (branch == null) {
      _tryDeletePref(ref, 'pref.selected_branch');
    } else {
      _trySetPref(ref, 'pref.selected_branch', branch);
    }
  }

  void hydrate(String? branch) => state = branch;
}

final selectedBranchOverrideProvider =
    NotifierProvider<SelectedBranchNotifier, String?>(
      SelectedBranchNotifier.new,
    );

class MediaRootPathNotifier extends Notifier<String> {
  @override
  String build() => '';

  void select(String path) {
    state = path;
    _trySetPref(ref, 'pref.media_root', path);
  }

  void hydrate(String path) => state = path;
}

final mediaRootPathProvider = NotifierProvider<MediaRootPathNotifier, String>(
  MediaRootPathNotifier.new,
);

class SelectionNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void toggle(String id) {
    final next = Set<String>.from(state);
    if (!next.add(id)) {
      next.remove(id);
    }
    state = Set.unmodifiable(next);
  }

  void selectAll(Iterable<String> ids) {
    state = Set.unmodifiable(ids);
  }

  void clear() => state = const {};
}

final selectedMediaIdsProvider =
    NotifierProvider<SelectionNotifier, Set<String>>(SelectionNotifier.new);

enum SimulatedLibraryState {
  normal,
  loading,
  empty,
  error,
  offline,
  rateLimited,
  conflict,
}

class SimulatedLibraryStateNotifier extends Notifier<SimulatedLibraryState> {
  @override
  SimulatedLibraryState build() => SimulatedLibraryState.normal;

  void setStateValue(SimulatedLibraryState value) => state = value;
}

final simulatedLibraryStateProvider =
    NotifierProvider<SimulatedLibraryStateNotifier, SimulatedLibraryState>(
      SimulatedLibraryStateNotifier.new,
    );

final installationInspectionProvider = FutureProvider<InstallationInspection>((
  ref,
) async {
  final auth = ref.watch(authControllerProvider);
  if (!auth.isAuthenticated) {
    return const InstallationInspection(
      repositories: [],
      activeInstallationCount: 0,
    );
  }
  final provider = ref.watch(storageProvider);
  if (provider is GitHubStorageProvider) {
    return provider.inspectInstallations();
  }
  final repos = await provider.listRepositories();
  return InstallationInspection(
    repositories: repos,
    activeInstallationCount: repos.isEmpty ? 0 : 1,
  );
});

final managementInstallationInspectionProvider =
    FutureProvider<InstallationInspection>((ref) async {
      if (AppConfig.isHostedPreviewMode && kIsWeb) {
        return const InstallationInspection(
          repositories: [],
          activeInstallationCount: 0,
        );
      }
      final mgmtAuth = ref.watch(managementAuthControllerProvider);
      if (!mgmtAuth.isAuthenticated) {
        return const InstallationInspection(
          repositories: [],
          activeInstallationCount: 0,
        );
      }
      final provider = GitHubStorageProvider(
        transport: ref.watch(githubTransportProvider),
        tokenProvider: () => ref
            .read(managementAuthControllerProvider.notifier)
            .getAccessToken(),
        readOnlyPreview: false,
        hostedBrokerUrl: '',
        localDb: ref.watch(localDatabaseProvider),
      );
      return provider.inspectInstallations(requireWritePermission: true);
    });

/// Per-repository writability check combining Management session and repo scope.
final isActiveRepoWritableProvider = Provider<bool>((ref) {
  const isHosted = AppConfig.isHostedPreviewMode && kIsWeb;
  if (isHosted) return false;
  final storage = ref.watch(storageProvider);
  if (!storage.capabilities.canWrite) return false;
  if (storage is! GitHubStorageProvider) return true;
  final activeRepo = ref.watch(activeRepositoryProvider);
  final mgmtInspection = ref
      .watch(managementInstallationInspectionProvider)
      .value;
  if (mgmtInspection != null) {
    if (mgmtInspection.hasSuspendedOnly ||
        mgmtInspection.hasUnacceptedWritePermission ||
        mgmtInspection.repositories.isEmpty) {
      return false;
    }
    if (activeRepo != null) {
      return mgmtInspection.repositories.any(
        (r) => r.fullName == activeRepo.fullName,
      );
    }
  }
  return true;
});

final repositoriesProvider = FutureProvider<List<RepositoryDescriptor>>((
  ref,
) async {
  const isHosted = AppConfig.isHostedPreviewMode && kIsWeb;
  final isPublicDemo = isHosted && ref.watch(publicDemoModeProvider);
  if (isPublicDemo) {
    return ref.watch(storageProvider).listRepositories();
  }
  final auth = ref.watch(authControllerProvider);
  if (!auth.isAuthenticated) return const [];
  return ref.watch(storageProvider).listRepositories();
});

final connectionDiagnosticsServiceProvider =
    Provider<ConnectionDiagnosticsService>((ref) {
      return ConnectionDiagnosticsService(
        transport: ref.watch(githubTransportProvider),
        tokenProvider: () =>
            ref.read(authControllerProvider.notifier).getAccessToken(),
        storageProvider: ref.watch(storageProvider),
        hostedBrokerUrl: AppConfig.isHostedPreviewMode && kIsWeb
            ? AppConfig.authBrokerUrl
            : '',
        appSlug: ref.watch(githubAppSlugProvider),
      );
    });

class SelectedRepoNotifier extends Notifier<RepositoryDescriptor?> {
  @override
  RepositoryDescriptor? build() => null;

  void select(RepositoryDescriptor repo) {
    state = repo;
    _trySetPref(ref, 'pref.selected_repo', jsonEncode(repo.toJson()));
    ref.read(selectedBranchOverrideProvider.notifier).select(null);
    ref.read(mediaRootPathProvider.notifier).select('');
    ref.read(selectedFolderFilterProvider.notifier).select(null);
  }

  void hydrate(RepositoryDescriptor repo) => state = repo;

  void clear() {
    state = null;
    _tryDeletePref(ref, 'pref.selected_repo');
  }
}

final selectedRepoOverrideProvider =
    NotifierProvider<SelectedRepoNotifier, RepositoryDescriptor?>(
      SelectedRepoNotifier.new,
    );

final activeRepositoryProvider = Provider<RepositoryDescriptor?>((ref) {
  final override = ref.watch(selectedRepoOverrideProvider);
  if (override != null) return override;
  final repos = ref.watch(repositoriesProvider).value;
  if (repos == null || repos.isEmpty) return null;
  return repos.first;
});

final branchesProvider = FutureProvider<List<BranchDescriptor>>((ref) async {
  final repo = ref.watch(activeRepositoryProvider);
  if (repo == null) return const [];
  return ref.watch(storageProvider).listBranches(repo);
});

class LibraryController extends AsyncNotifier<LibrarySnapshot?> {
  @override
  Future<LibrarySnapshot?> build() async {
    final override = ref.watch(selectedRepoOverrideProvider);
    final RepositoryDescriptor? repo;
    if (override != null) {
      repo = override;
    } else {
      final repos = await ref.watch(repositoriesProvider.future);
      if (!ref.mounted) return null;
      repo = repos.firstOrNull;
    }
    if (repo == null) return null;

    final provider = ref.watch(storageProvider);
    final branches = await provider.listBranches(repo);
    if (!ref.mounted || branches.isEmpty) return null;
    final branchName = ref.watch(selectedBranchOverrideProvider);
    final targetBranch = branchName != null
        ? branches.firstWhere(
            (b) => b.name == branchName,
            orElse: () => branches.first,
          )
        : branches.firstWhere((b) => b.isDefault, orElse: () => branches.first);
    final rootFolder = ref.watch(mediaRootPathProvider);
    return provider.loadLibrary(
      repo: repo,
      branch: targetBranch,
      mediaRootPath: rootFolder,
    );
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(build);
  }

  void _recordCommitWrite({
    required StorageProvider provider,
    required RepositoryDescriptor repo,
    required String action,
    required String summary,
    String? explicitCommitSha,
    bool showCommitToast = true,
  }) {
    final sha =
        explicitCommitSha ??
        (provider is GitHubStorageProvider ? provider.lastCommitSha : null);
    if (sha == null || sha.isEmpty) return;
    ref
        .read(writeActivityProvider.notifier)
        .recordCommit(
          action: action,
          summary: summary,
          repoFullName: repo.fullName,
          commitSha: sha,
          showToast: showCommitToast,
        );
  }

  Future<void> toggleFavorite(MediaItem item) async {
    final snapshot = state.value;
    if (snapshot == null) return;
    final provider = ref.read(storageProvider);
    final nextFav = !item.isFavorite;
    await provider.setFavorite(
      repo: snapshot.repository,
      branch: snapshot.branch,
      item: item,
      isFavorite: nextFav,
    );
    _recordCommitWrite(
      provider: provider,
      repo: snapshot.repository,
      action: 'Favourite',
      summary: nextFav
          ? 'Favourited ${item.fileName}'
          : 'Unfavourited ${item.fileName}',
    );
    if (!ref.mounted) return;
    final updated = [
      for (final m in snapshot.items)
        if (m.id == item.id) m.copyWith(isFavorite: nextFav) else m,
    ];
    state = AsyncData(
      LibrarySnapshot(
        repository: snapshot.repository,
        branch: snapshot.branch,
        items: updated,
        albums: snapshot.albums,
        syncedAt: snapshot.syncedAt,
        hasLumesteadFolder: snapshot.hasLumesteadFolder,
      ),
    );
  }

  Future<void> favoriteIds(Set<String> ids) async {
    final snapshot = state.value;
    if (snapshot == null) return;
    final provider = ref.read(storageProvider);
    var count = 0;
    for (final item in snapshot.items.where((m) => ids.contains(m.id))) {
      if (!item.isFavorite) {
        await provider.setFavorite(
          repo: snapshot.repository,
          branch: snapshot.branch,
          item: item,
          isFavorite: true,
        );
        count++;
      }
    }
    if (count > 0) {
      _recordCommitWrite(
        provider: provider,
        repo: snapshot.repository,
        action: 'Favourite',
        summary: 'Favourited $count item(s)',
      );
    }
    if (!ref.mounted) return;
    final updated = [
      for (final m in snapshot.items)
        if (ids.contains(m.id)) m.copyWith(isFavorite: true) else m,
    ];
    state = AsyncData(
      LibrarySnapshot(
        repository: snapshot.repository,
        branch: snapshot.branch,
        items: updated,
        albums: snapshot.albums,
        syncedAt: snapshot.syncedAt,
        hasLumesteadFolder: snapshot.hasLumesteadFolder,
      ),
    );
  }

  Future<Album?> createAlbum(
    String name, {
    String description = '',
    List<MediaItem> initial = const [],
  }) async {
    final snapshot = state.value;
    if (snapshot == null) return null;
    final provider = ref.read(storageProvider);
    final album = await provider.createAlbum(
      repo: snapshot.repository,
      branch: snapshot.branch,
      name: name,
      description: description,
      initialItems: initial,
    );
    _recordCommitWrite(
      provider: provider,
      repo: snapshot.repository,
      action: 'Album',
      summary: 'Created album "$name"',
    );
    if (!ref.mounted) return null;
    state = AsyncData(
      LibrarySnapshot(
        repository: snapshot.repository,
        branch: snapshot.branch,
        items: snapshot.items,
        albums: [album, ...snapshot.albums],
        syncedAt: snapshot.syncedAt,
        hasLumesteadFolder: snapshot.hasLumesteadFolder,
      ),
    );
    return album;
  }

  Future<void> addItemsToAlbum(String albumId, List<MediaItem> items) async {
    final snapshot = state.value;
    if (snapshot == null) return;
    final provider = ref.read(storageProvider);
    await provider.addToAlbum(
      repo: snapshot.repository,
      branch: snapshot.branch,
      albumId: albumId,
      items: items,
    );
    _recordCommitWrite(
      provider: provider,
      repo: snapshot.repository,
      action: 'Album',
      summary: 'Added ${items.length} item(s) to album',
    );
    if (!ref.mounted) return;
    await refresh();
  }

  Future<LibrarySnapshot> _applySnapshotUpdate(
    LibrarySnapshot base, {
    List<MediaItem>? items,
    List<Album>? nonFolderAlbums,
    List<String>? placeholderFolders,
  }) async {
    final nextItems = items ?? base.items;
    final nextPlaceholders = placeholderFolders ?? base.placeholderFolders;
    final baseNonFolder =
        nonFolderAlbums ??
        base.albums
            .where((a) => a.kind != AlbumKind.folder)
            .toList(growable: false);
    final nextFolders = deriveFolderTree(
      mediaPaths: nextItems.map((m) => m.path),
      placeholderFolderPaths: nextPlaceholders,
    );
    final updated = LibrarySnapshot(
      repository: base.repository,
      branch: base.branch,
      items: nextItems,
      albums: [...baseNonFolder, ...buildFolderAlbums(nextFolders)],
      syncedAt: DateTime.now().toUtc(),
      hasLumesteadFolder: base.hasLumesteadFolder,
      isFromOfflineCache: base.isFromOfflineCache,
      metadataRequiresNewerReader: base.metadataRequiresNewerReader,
      minSupportedReader: base.minSupportedReader,
      metadataWarnings: base.metadataWarnings,
      placeholderFolders: nextPlaceholders,
    );
    if (ref.mounted) {
      state = AsyncData(updated);
      try {
        final mediaRoot = ref.read(mediaRootPathProvider);
        final cacheKey =
            '${base.repository.fullName}@${base.branch.name}:$mediaRoot';
        await ref
            .read(localDatabaseProvider)
            .saveLibrarySnapshot(
              cacheKey: cacheKey,
              etag: '',
              snapshot: updated,
            );
      } catch (_) {}
    }
    return updated;
  }

  Future<MediaItem?> renameItem(MediaItem item, String newFileName) async {
    final snapshot = state.value;
    if (snapshot == null) return null;
    final provider = ref.read(storageProvider);
    final updatedItem = await provider.renameItem(
      repo: snapshot.repository,
      branch: snapshot.branch,
      item: item,
      newFileName: newFileName,
    );
    _recordCommitWrite(
      provider: provider,
      repo: snapshot.repository,
      action: 'Rename',
      summary: 'Renamed ${item.fileName} -> ${updatedItem.fileName}',
    );
    if (!ref.mounted) return updatedItem;
    final updated = [
      for (final m in snapshot.items)
        if (m.id == item.id) updatedItem else m,
    ];
    await _applySnapshotUpdate(snapshot, items: updated);
    return updatedItem;
  }

  Future<({List<MediaItem> movedItems, String? commitSha})>
  moveItemsWithReceipt(
    Map<MediaItem, String> destinationPathsByItem, {
    String action = 'Move',
    String? summary,
    bool showCommitToast = false,
  }) async {
    final snapshot = state.value;
    if (snapshot == null || destinationPathsByItem.isEmpty) {
      return (movedItems: const <MediaItem>[], commitSha: null);
    }
    final provider = ref.read(storageProvider);
    final movedList = await provider.moveItems(
      repo: snapshot.repository,
      branch: snapshot.branch,
      destinationPathsByItem: destinationPathsByItem,
    );
    final commitSha = provider is GitHubStorageProvider
        ? provider.lastCommitSha
        : null;
    _recordCommitWrite(
      provider: provider,
      repo: snapshot.repository,
      action: action,
      summary: summary ?? 'Moved ${movedList.length} item(s)',
      explicitCommitSha: commitSha,
      showCommitToast: showCommitToast,
    );
    if (!ref.mounted) {
      return (movedItems: movedList, commitSha: commitSha);
    }
    final byId = {for (final m in movedList) m.id: m};
    final updated = [for (final m in snapshot.items) byId[m.id] ?? m];
    await _applySnapshotUpdate(snapshot, items: updated);
    return (movedItems: movedList, commitSha: commitSha);
  }

  Future<List<MediaItem>> moveItems(
    Map<MediaItem, String> destinationPathsByItem,
  ) async {
    final result = await moveItemsWithReceipt(
      destinationPathsByItem,
      showCommitToast: true,
    );
    return result.movedItems;
  }

  Future<({String folderPath, String? commitSha})?> createFolder(
    String folderPath,
  ) async {
    final snapshot = state.value;
    if (snapshot == null) return null;
    final provider = ref.read(storageProvider);
    final commitSha = await provider.createFolder(
      repo: snapshot.repository,
      branch: snapshot.branch,
      folderPath: folderPath,
    );
    final clean = folderPath.trim().replaceFirst(RegExp(r'^/+|/+$'), '');
    _recordCommitWrite(
      provider: provider,
      repo: snapshot.repository,
      action: 'New folder',
      summary: 'Created folder $clean',
      explicitCommitSha: commitSha.isNotEmpty ? commitSha : null,
      showCommitToast: true,
    );
    if (!ref.mounted) {
      return (
        folderPath: clean,
        commitSha: commitSha.isNotEmpty ? commitSha : null,
      );
    }
    final nextPlaceholders = {...snapshot.placeholderFolders, clean}.toList()
      ..sort();
    await _applySnapshotUpdate(snapshot, placeholderFolders: nextPlaceholders);
    return (
      folderPath: clean,
      commitSha: commitSha.isNotEmpty ? commitSha : null,
    );
  }

  Future<DeleteCommitReceipt?> deleteByIds(Set<String> ids) async {
    final snapshot = state.value;
    if (snapshot == null) return null;
    final targets = snapshot.items
        .where((m) => ids.contains(m.id))
        .toList(growable: false);
    if (targets.isEmpty) return null;
    final provider = ref.read(storageProvider);
    final receipt = await provider.deleteItems(
      repo: snapshot.repository,
      branch: snapshot.branch,
      items: targets,
    );
    _recordCommitWrite(
      provider: provider,
      repo: snapshot.repository,
      action: 'Delete',
      summary: 'Deleted ${targets.length} item(s)',
      explicitCommitSha: receipt.commitSha,
      showCommitToast:
          false, // Delete toast combines Undo + View commit on GitHub.
    );
    if (!ref.mounted) return receipt;
    final remaining = snapshot.items
        .where((m) => !ids.contains(m.id))
        .toList(growable: false);
    await _applySnapshotUpdate(snapshot, items: remaining);
    return receipt;
  }

  Future<void> undoDelete(DeleteCommitReceipt receipt) async {
    final snapshot = state.value;
    if (snapshot == null || receipt.deletedItems.isEmpty) return;
    final provider = ref.read(storageProvider);
    await provider.undoDeleteCommit(
      repo: snapshot.repository,
      branch: snapshot.branch,
      receipt: receipt,
    );
    _recordCommitWrite(
      provider: provider,
      repo: snapshot.repository,
      action: 'Undo',
      summary: 'Restored ${receipt.deletedItems.length} item(s)',
    );
    if (!ref.mounted) return;
    await refresh();
  }

  /// Lazily extracts image dimensions & EXIF metadata on detail open off the
  /// UI isolate and caches the enriched fields into Drift (`cached_media` + `media_fts`).
  Future<void> enrichMetadataFromBytes(MediaItem item, Uint8List bytes) async {
    if (item.isVideo) return;
    if (item.exif != null && item.width > 0 && item.height > 0) return;

    final decoder = ref.read(mediaDecoderProvider);
    if (decoder is! PureDartMediaDecoder) return;
    final meta = await decoder.extractMetadata(bytes, item.fileName);
    if (!ref.mounted) return;

    final hasNewDims =
        (item.width == 0 && meta.width > 0) ||
        (item.height == 0 && meta.height > 0);
    if (!hasNewDims && meta.exif == null && meta.capturedAt == null) return;

    final enriched = item.copyWith(
      width: meta.width > 0 ? meta.width : item.width,
      height: meta.height > 0 ? meta.height : item.height,
      capturedAt: meta.capturedAt ?? item.capturedAt,
      exif: meta.exif ?? item.exif,
    );

    final snapshot = state.value;
    if (snapshot == null) return;
    final updated = [
      for (final m in snapshot.items)
        if (m.id == item.id) enriched else m,
    ];
    state = AsyncData(
      LibrarySnapshot(
        repository: snapshot.repository,
        branch: snapshot.branch,
        items: updated,
        albums: snapshot.albums,
        syncedAt: snapshot.syncedAt,
        hasLumesteadFolder: snapshot.hasLumesteadFolder,
        isFromOfflineCache: snapshot.isFromOfflineCache,
        metadataRequiresNewerReader: snapshot.metadataRequiresNewerReader,
        minSupportedReader: snapshot.minSupportedReader,
        metadataWarnings: snapshot.metadataWarnings,
      ),
    );

    try {
      final mediaRoot = ref.read(mediaRootPathProvider);
      final cacheKey =
          '${snapshot.repository.fullName}@${snapshot.branch.name}:$mediaRoot';
      final db = ref.read(localDatabaseProvider);
      await db.updateMediaItemMetadata(
        cacheKey,
        enriched,
        albumNames: ParsedMediaQuery.albumNamesForItem(
          enriched,
          snapshot.albums,
        ),
      );
    } catch (_) {
      // No-op in headless widget tests without file-backed SQLite.
    }
  }
}

final libraryControllerProvider =
    AsyncNotifierProvider<LibraryController, LibrarySnapshot?>(
      LibraryController.new,
    );

/// Asynchronous media byte loader wired directly to [StorageProvider].
typedef MediaBytesRequest = ({
  RepositoryDescriptor repo,
  MediaItem item,
  ThumbnailSize? preferredSize,
});

final mediaBytesProvider = FutureProvider.autoDispose
    .family<Uint8List, MediaBytesRequest>((ref, req) {
      return ref
          .watch(storageProvider)
          .fetchMediaBytes(
            repo: req.repo,
            item: req.item,
            preferredSize: req.preferredSize,
          );
    });

class SelectedFolderFilterNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? folderPath) => state = folderPath;
}

final selectedFolderFilterProvider =
    NotifierProvider<SelectedFolderFilterNotifier, String?>(
      SelectedFolderFilterNotifier.new,
    );

/// Complete folder tree derived from media paths and `.gitkeep` placeholders.
final folderTreeProvider = Provider<List<FolderNode>>((ref) {
  final snapshot = ref.watch(libraryControllerProvider).value;
  if (snapshot == null) return const [];
  final albumPlaceholders = snapshot.albums
      .where((a) => a.kind == AlbumKind.folder && a.folderPrefix != null)
      .map((a) => a.folderPrefix!.replaceFirst(RegExp(r'^/+|/+$'), ''));
  return deriveFolderTree(
    mediaPaths: snapshot.items.map((m) => m.path),
    placeholderFolderPaths: [
      ...snapshot.placeholderFolders,
      ...albumPlaceholders,
    ],
  );
});

/// Available folder paths derived from the active library snapshot.
final availableFoldersProvider = Provider<List<String>>((ref) {
  return [for (final f in ref.watch(folderTreeProvider)) f.path];
});

List<MediaItem> resolveAlbumItems(Album album, List<MediaItem> allItems) {
  switch (album.kind) {
    case AlbumKind.curated:
      final set = album.memberBlobShas.toSet();
      return allItems.where((m) => set.contains(m.blobSha)).toList();
    case AlbumKind.folder:
      final prefix = album.folderPrefix ?? '';
      return allItems.where((m) => m.path.startsWith(prefix)).toList();
    case AlbumKind.smart:
      final q = album.smartQuery;
      if (q == null) return const [];
      return allItems.where(q.matches).toList();
  }
}

final ftsSearchIdsProvider = FutureProvider<Set<String>?>((ref) async {
  final snapshot = ref.watch(libraryControllerProvider).value;
  final rawQuery = ref.watch(searchQueryProvider).trim();
  if (snapshot == null || rawQuery.isEmpty) return null;
  final mediaRoot = ref.watch(mediaRootPathProvider);
  final cacheKey =
      '${snapshot.repository.fullName}@${snapshot.branch.name}:$mediaRoot';
  try {
    final db = ref.read(localDatabaseProvider);
    final ids = await db.searchMediaIds(cacheKey: cacheKey, rawQuery: rawQuery);
    // If local DB has not yet indexed rows (e.g. hermetic test storage in widget tests),
    // return null to fall back smoothly to synchronous parsed query matching.
    if (ids.isEmpty) {
      final allIndexed = await db.searchMediaIds(
        cacheKey: cacheKey,
        rawQuery: '',
      );
      if (allIndexed.isEmpty) return null;
    }
    return ids;
  } catch (_) {
    return null;
  }
});

final filteredLibraryItemsProvider = Provider<List<MediaItem>>((ref) {
  final snapshot = ref.watch(libraryControllerProvider).value;
  if (snapshot == null) return const [];
  final filter = ref.watch(mediaFilterProvider);
  final selectedFolder = ref.watch(selectedFolderFilterProvider);
  final sort = ref.watch(gallerySortOrderProvider);
  final rawQuery = ref.watch(searchQueryProvider).trim();
  final parsedQuery = ParsedMediaQuery.parse(rawQuery);
  final ftsIds = rawQuery.isEmpty
      ? null
      : ref.watch(ftsSearchIdsProvider).value;

  final list = snapshot.items.where((item) {
    if (selectedFolder != null && selectedFolder.isNotEmpty) {
      if (!item.path.startsWith('$selectedFolder/')) return false;
    }
    switch (filter) {
      case MediaFilterType.all:
        break;
      case MediaFilterType.photos:
        if (item.mediaType != MediaType.image) return false;
      case MediaFilterType.videos:
        if (item.mediaType != MediaType.video) return false;
      case MediaFilterType.favorites:
        if (!item.isFavorite) return false;
    }

    if (!parsedQuery.isEmpty) {
      if (ftsIds != null && !ftsIds.contains(item.id)) return false;
      if (ftsIds == null) {
        final albumNames = ParsedMediaQuery.albumNamesForItem(
          item,
          snapshot.albums,
        );
        if (!parsedQuery.matches(item, albumNames)) return false;
      }
    }
    return true;
  }).toList();

  switch (sort) {
    case GallerySortOrder.newestFirst:
      list.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
    case GallerySortOrder.oldestFirst:
      list.sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
    case GallerySortOrder.nameAsc:
      list.sort((a, b) => a.fileName.compareTo(b.fileName));
    case GallerySortOrder.largestFirst:
      list.sort((a, b) => b.sizeBytes.compareTo(a.sizeBytes));
  }
  return list;
});

@immutable
class WriteActivityEntry {
  const WriteActivityEntry({
    required this.action,
    required this.summary,
    required this.repoFullName,
    required this.commitSha,
    required this.timestamp,
  });

  final String action;
  final String summary;
  final String repoFullName;
  final String commitSha;
  final DateTime timestamp;

  Uri get commitUrl =>
      Uri.parse('https://github.com/$repoFullName/commit/$commitSha');

  String get shortSha =>
      commitSha.length > 7 ? commitSha.substring(0, 7) : commitSha;

  Map<String, dynamic> toJson() => {
    'action': action,
    'summary': summary,
    'repoFullName': repoFullName,
    'commitSha': commitSha,
    'timestamp': timestamp.toUtc().toIso8601String(),
  };

  factory WriteActivityEntry.fromJson(Map<String, dynamic> json) {
    return WriteActivityEntry(
      action: json['action'] as String? ?? 'Edit',
      summary: json['summary'] as String? ?? '',
      repoFullName: json['repoFullName'] as String? ?? '',
      commitSha: json['commitSha'] as String? ?? '',
      timestamp:
          DateTime.tryParse(json['timestamp'] as String? ?? '')?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }
}

class WriteActivityNotifier extends Notifier<List<WriteActivityEntry>> {
  static const int maxEntries = 20;

  @override
  List<WriteActivityEntry> build() => const [];

  void hydrateFromJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final entries = decoded
            .whereType<Map<String, dynamic>>()
            .map(WriteActivityEntry.fromJson)
            .take(maxEntries)
            .toList(growable: false);
        state = entries;
      }
    } catch (_) {}
  }

  void recordCommit({
    required String action,
    required String summary,
    required String repoFullName,
    required String commitSha,
    bool showToast = true,
  }) {
    final entry = WriteActivityEntry(
      action: action,
      summary: summary,
      repoFullName: repoFullName,
      commitSha: commitSha,
      timestamp: DateTime.now().toUtc(),
    );
    final next = [entry, ...state].take(maxEntries).toList(growable: false);
    state = next;
    _trySetPref(
      ref,
      'pref.write_activity_v1',
      jsonEncode([for (final e in next) e.toJson()]),
    );
    if (showToast) {
      ref
          .read(toastQueueProvider.notifier)
          .show(
            summary,
            tone: LumesteadToastTone.success,
            actionLabel: 'View commit on GitHub',
            onAction: () => launchUrl(
              entry.commitUrl,
              mode: LaunchMode.externalApplication,
            ),
          );
    }
  }
}

final writeActivityProvider =
    NotifierProvider<WriteActivityNotifier, List<WriteActivityEntry>>(
      WriteActivityNotifier.new,
    );

class ToastNotifier extends Notifier<List<LumesteadToastData>> {
  @override
  List<LumesteadToastData> build() => const [];

  void show(
    String message, {
    LumesteadToastTone tone = LumesteadToastTone.info,
    String? actionLabel,
    VoidCallback? onAction,
    String? secondaryActionLabel,
    VoidCallback? onSecondaryAction,
  }) {
    final toast = LumesteadToastData(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      message: message,
      tone: tone,
      actionLabel: actionLabel,
      onAction: onAction,
      secondaryActionLabel: secondaryActionLabel,
      onSecondaryAction: onSecondaryAction,
    );
    state = [...state.take(2), toast];
  }

  void dismiss(String id) {
    state = state.where((t) => t.id != id).toList(growable: false);
  }
}

final toastQueueProvider =
    NotifierProvider<ToastNotifier, List<LumesteadToastData>>(
      ToastNotifier.new,
    );
