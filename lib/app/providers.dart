import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../data/local/lumestead_database.dart';
import '../data/providers/github/dio_transport.dart';
import '../data/providers/github/github_auth_service.dart';
import '../data/providers/github/github_storage_provider.dart';
import '../data/providers/storage_provider.dart';
import '../design_system/components/lumestead_state_view.dart';
import '../domain/models/album.dart';
import '../domain/models/media_item.dart';
import '../platform/secure_storage/flutter_secure_storage_adapter.dart';
import '../platform/secure_storage/secure_storage_adapter.dart';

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
    this.message,
  });

  const AuthState.unauthenticated({String? message})
    : this(status: AuthStatus.unauthenticated, message: message);

  final AuthStatus status;
  final String? accountLogin;
  final String? accountName;
  final DeviceCodeChallenge? challenge;
  final String? message;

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

final githubTransportProvider = Provider<GitHubHttpTransport>((ref) {
  return DioGitHubHttpTransport(
    withCredentials: AppConfig.isHostedPreviewMode && kIsWeb,
  );
});

class GithubClientIdNotifier extends Notifier<String> {
  @override
  String build() => AppConfig.githubClientId;

  void setClientId(String id) => state = id.trim();
}

final githubClientIdProvider = NotifierProvider<GithubClientIdNotifier, String>(
  GithubClientIdNotifier.new,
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

  @override
  AuthState build() {
    ref.onDispose(() => _pollTimer?.cancel());
    if (AppConfig.isHostedPreviewMode && kIsWeb) {
      Future.microtask(restoreHostedSession);
    } else {
      Future.microtask(restoreNativeSession);
    }
    return const AuthState.unauthenticated();
  }

  SingleFlightTokenCoordinator _coordinator() {
    return ref
        .read(githubAuthServiceProvider)
        .createCoordinator(clientId: ref.read(githubClientIdProvider));
  }

  Future<void> restoreNativeSession() async {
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
      ref.read(onboardingCompletedProvider.notifier).complete();
    } on GitHubAuthException catch (e) {
      if (!ref.mounted) return;
      state = AuthState(status: AuthStatus.reauthRequired, message: e.message);
    } catch (_) {
      if (!ref.mounted) return;
      // Network offline: check if an existing stored session exists so cached DB browse still works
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
    final authed = await ref
        .read(githubAuthServiceProvider)
        .checkHostedSession(AppConfig.authBrokerUrl);
    if (!ref.mounted) return;
    if (authed) {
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

  Future<void> startNativeDeviceFlow() async {
    _pollTimer?.cancel();
    final clientId = ref.read(githubClientIdProvider);
    final authService = ref.read(githubAuthServiceProvider);
    try {
      final challenge = await authService.startDeviceFlow(clientId: clientId);
      if (!ref.mounted) return;
      state = AuthState(status: AuthStatus.authorizing, challenge: challenge);
      _scheduleNextPoll(clientId, challenge, challenge.intervalSeconds);
    } catch (e) {
      if (!ref.mounted) return;
      state = AuthState.unauthenticated(message: e.toString());
    }
  }

  void _scheduleNextPoll(
    String clientId,
    DeviceCodeChallenge challenge,
    int intervalSeconds,
  ) {
    _pollTimer?.cancel();
    _pollTimer = Timer(Duration(seconds: intervalSeconds), () async {
      if (!ref.mounted || state.status != AuthStatus.authorizing) return;
      final authService = ref.read(githubAuthServiceProvider);
      final res = await authService.pollDeviceToken(
        clientId: clientId,
        deviceCode: challenge.deviceCode,
      );
      if (!ref.mounted || state.status != AuthStatus.authorizing) return;

      switch (res.status) {
        case DevicePollStatus.pending:
          _scheduleNextPoll(clientId, challenge, intervalSeconds);
        case DevicePollStatus.slowDown:
          _scheduleNextPoll(clientId, challenge, intervalSeconds + 5);
        case DevicePollStatus.authorized:
          final tokens = res.tokens!;
          await _coordinator().saveSession(tokens);
          final profile = await authService.fetchCurrentUser(
            tokens.accessToken,
          );
          if (!ref.mounted) return;
          state = AuthState(
            status: AuthStatus.authenticated,
            accountLogin: profile.login,
            accountName: profile.name,
          );
        case DevicePollStatus.expired:
        case DevicePollStatus.accessDenied:
        case DevicePollStatus.error:
          state = AuthState.unauthenticated(message: res.errorMessage);
      }
    });
  }

  void cancelDeviceFlow() {
    _pollTimer?.cancel();
    state = const AuthState.unauthenticated();
  }

  void markReauthRequired([String? message]) {
    _pollTimer?.cancel();
    _coordinator().clearSession();
    state = AuthState(
      status: AuthStatus.reauthRequired,
      message:
          message ?? 'Session expired or revoked on GitHub. Sign in again.',
    );
    ref.read(onboardingCompletedProvider.notifier).reset();
  }

  Future<void> disconnect() async {
    _pollTimer?.cancel();
    if (AppConfig.isHostedPreviewMode && kIsWeb) {
      await ref
          .read(githubAuthServiceProvider)
          .logoutHostedSession(AppConfig.authBrokerUrl);
    } else {
      await _coordinator().clearSession();
    }
    await ref.read(localDatabaseProvider).clearAllCache();
    ref.read(selectedRepoOverrideProvider.notifier).clear();
    ref.read(onboardingCompletedProvider.notifier).reset();
    state = const AuthState.unauthenticated();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

/// Root StorageProvider injection point: real [GitHubStorageProvider].
final storageProvider = Provider<StorageProvider>((ref) {
  return GitHubStorageProvider(
    transport: ref.watch(githubTransportProvider),
    tokenProvider: () =>
        ref.read(authControllerProvider.notifier).getAccessToken(),
    // Phase 2 uses the Read-Only GitHub App across all platforms; Phase 3 introduces Management App writes.
    readOnlyPreview: true,
    hostedBrokerUrl: AppConfig.isHostedPreviewMode && kIsWeb
        ? AppConfig.authBrokerUrl
        : '',
    localDb: ref.watch(localDatabaseProvider),
    onAuthInvalidated: () =>
        ref.read(authControllerProvider.notifier).markReauthRequired(),
  );
});

/// First-run onboarding completion flag.
class OnboardingCompletedNotifier extends Notifier<bool> {
  OnboardingCompletedNotifier([this.initialCompleted = false]);

  final bool initialCompleted;

  @override
  bool build() => initialCompleted;

  void complete() => state = true;
  void reset() => state = false;
}

final onboardingCompletedProvider =
    NotifierProvider<OnboardingCompletedNotifier, bool>(
      OnboardingCompletedNotifier.new,
    );

/// Strip location EXIF on upload (privacy-by-default per Rule A6.4).
class StripLocationExifNotifier extends Notifier<bool> {
  @override
  bool build() => true;

  void setEnabled(bool enabled) => state = enabled;
  void toggle() => state = !state;
}

final stripLocationExifProvider =
    NotifierProvider<StripLocationExifNotifier, bool>(
      StripLocationExifNotifier.new,
    );

class BrightnessNotifier extends Notifier<Brightness> {
  @override
  Brightness build() => Brightness.dark;

  void toggle() {
    state = state == Brightness.dark ? Brightness.light : Brightness.dark;
  }

  void setBrightness(Brightness value) => state = value;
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

  void select(String? branch) => state = branch;
}

final selectedBranchOverrideProvider =
    NotifierProvider<SelectedBranchNotifier, String?>(
      SelectedBranchNotifier.new,
    );

class MediaRootPathNotifier extends Notifier<String> {
  @override
  String build() => '';

  void select(String path) => state = path;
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

final repositoriesProvider = FutureProvider<List<RepositoryDescriptor>>((
  ref,
) async {
  final auth = ref.watch(authControllerProvider);
  if (!auth.isAuthenticated) return const [];
  return ref.watch(storageProvider).listRepositories();
});

class SelectedRepoNotifier extends Notifier<RepositoryDescriptor?> {
  @override
  RepositoryDescriptor? build() => null;

  void select(RepositoryDescriptor repo) {
    state = repo;
    ref.read(selectedBranchOverrideProvider.notifier).select(null);
    ref.read(mediaRootPathProvider.notifier).select('');
  }

  void clear() => state = null;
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
    for (final item in snapshot.items.where((m) => ids.contains(m.id))) {
      if (!item.isFavorite) {
        await provider.setFavorite(
          repo: snapshot.repository,
          branch: snapshot.branch,
          item: item,
          isFavorite: true,
        );
      }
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
    final album = await ref
        .read(storageProvider)
        .createAlbum(
          repo: snapshot.repository,
          branch: snapshot.branch,
          name: name,
          description: description,
          initialItems: initial,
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
    await ref
        .read(storageProvider)
        .addToAlbum(
          repo: snapshot.repository,
          branch: snapshot.branch,
          albumId: albumId,
          items: items,
        );
    if (!ref.mounted) return;
    await refresh();
  }

  Future<void> deleteByIds(Set<String> ids) async {
    final snapshot = state.value;
    if (snapshot == null) return;
    final targets = snapshot.items
        .where((m) => ids.contains(m.id))
        .toList(growable: false);
    await ref
        .read(storageProvider)
        .deleteItems(
          repo: snapshot.repository,
          branch: snapshot.branch,
          items: targets,
        );
    if (!ref.mounted) return;
    final remaining = snapshot.items
        .where((m) => !ids.contains(m.id))
        .toList(growable: false);
    state = AsyncData(
      LibrarySnapshot(
        repository: snapshot.repository,
        branch: snapshot.branch,
        items: remaining,
        albums: snapshot.albums,
        syncedAt: snapshot.syncedAt,
        hasLumesteadFolder: snapshot.hasLumesteadFolder,
      ),
    );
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

final mediaBytesProvider = FutureProvider.family<Uint8List, MediaBytesRequest>((
  ref,
  req,
) {
  return ref
      .watch(storageProvider)
      .fetchMediaBytes(
        repo: req.repo,
        item: req.item,
        preferredSize: req.preferredSize,
      );
});

/// Available folder paths derived from the active library snapshot.
final availableFoldersProvider = Provider<List<String>>((ref) {
  final snapshot = ref.watch(libraryControllerProvider).value;
  if (snapshot == null) return const [];
  final dirs = <String>{};
  for (final item in snapshot.items) {
    final parts = item.path.split('/');
    if (parts.length > 1) {
      dirs.add(parts.first);
      if (parts.length > 2) {
        dirs.add('${parts[0]}/${parts[1]}');
      }
    }
  }
  final list = dirs.toList()..sort();
  return list;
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

final filteredLibraryItemsProvider = Provider<List<MediaItem>>((ref) {
  final snapshot = ref.watch(libraryControllerProvider).value;
  if (snapshot == null) return const [];
  final filter = ref.watch(mediaFilterProvider);
  final sort = ref.watch(gallerySortOrderProvider);
  final query = ref.watch(searchQueryProvider).trim().toLowerCase();

  final list = snapshot.items.where((item) {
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

    if (query.isNotEmpty) {
      final hay = [
        item.title,
        item.fileName,
        item.path,
        item.exif?.cameraDisplay ?? '',
        item.exif?.lensModel ?? '',
        '${item.capturedAt.year}',
      ].join(' ').toLowerCase();
      if (!hay.contains(query)) return false;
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

class ToastNotifier extends Notifier<List<LumesteadToastData>> {
  @override
  List<LumesteadToastData> build() => const [];

  void show(
    String message, {
    LumesteadToastTone tone = LumesteadToastTone.info,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final toast = LumesteadToastData(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      message: message,
      tone: tone,
      actionLabel: actionLabel,
      onAction: onAction,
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
