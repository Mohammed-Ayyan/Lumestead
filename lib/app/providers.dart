import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config/app_config.dart';
import '../data/providers/fake_storage_provider.dart';
import '../data/providers/storage_provider.dart';
import '../design_system/components/lumestead_state_view.dart';
import '../domain/models/album.dart';
import '../domain/models/media_item.dart';

enum GalleryLayoutMode { uniform, justified }

enum GallerySortOrder { newestFirst, oldestFirst, nameAsc, largestFirst }

enum MediaFilterType { all, photos, videos, favorites }

/// Root StorageProvider injection point. Swapped to `GitHubStorageProvider` in Phase 2.
final storageProvider = Provider<StorageProvider>((ref) {
  return FakeStorageProvider(
    readOnlyPreview: AppConfig.isHostedPreviewMode && kIsWeb,
    benchmark20k: AppConfig.benchmark20kMode,
  );
});

/// First-run onboarding completion flag (defaults to false for first impression,
/// bypassed automatically in 20k profile benchmark runs).
class OnboardingCompletedNotifier extends Notifier<bool> {
  OnboardingCompletedNotifier([this.initialCompleted = false]);

  final bool initialCompleted;

  @override
  bool build() => AppConfig.benchmark20kMode || initialCompleted;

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

/// Theme brightness state (defaults to Studio Dark).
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

/// Selected item IDs for multi-selection operations.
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

/// Simulated / live state preview override for testing empty, loading, error,
/// offline, rate-limited, and conflict states (Phase 1 QA & Component Catalogue).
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

/// Active repository and library snapshot.
final repositoriesProvider = FutureProvider<List<RepositoryDescriptor>>((
  ref,
) async {
  return ref.watch(storageProvider).listRepositories();
});

class SelectedRepoNotifier extends Notifier<RepositoryDescriptor?> {
  @override
  RepositoryDescriptor? build() => null;

  void select(RepositoryDescriptor repo) => state = repo;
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
    if (!ref.mounted) return null;
    final defaultBranch = branches.firstWhere(
      (b) => b.isDefault,
      orElse: () => branches.first,
    );
    return provider.loadLibrary(repo: repo, branch: defaultBranch);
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

/// Resolves members of any album (curated, folder-based, or smart query).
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

/// Filtered & sorted library items matching active search, filter, and sort.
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

/// Toast notifications queue.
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
