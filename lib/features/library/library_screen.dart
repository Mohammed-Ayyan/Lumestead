import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/errors/user_facing_error.dart';
import '../../core/folders/folder_tree.dart';
import '../../data/providers/composite_storage_provider.dart';
import '../../data/providers/github/github_storage_provider.dart';
import '../../data/providers/google_drive/google_drive_models.dart';
import '../../data/providers/google_drive/google_drive_storage_provider.dart';
import '../../data/providers/storage_provider.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_cards.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_error_banner.dart';
import '../../design_system/components/lumestead_icon_button.dart';
import '../../design_system/components/lumestead_input.dart';
import '../../design_system/components/lumestead_skeleton.dart';
import '../../design_system/components/lumestead_state_view.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_motion.dart';
import '../../design_system/tokens/lumestead_spacing.dart';
import '../../domain/models/media_item.dart';
import '../../platform/file_transfer/file_transfer_adapter.dart';
import '../uploads/upload_queue_controller.dart';
import '../uploads/upload_sheet.dart';
import 'media_actions_helper.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({
    super.key,
    this.favoritesOnlyView = false,
    this.timelineMode = false,
  });

  final bool favoritesOnlyView;
  final bool timelineMode;

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _yearKeys = {};
  int? _activeTimelineYear;
  bool _benchStarted = false;
  String? _benchSummary;
  bool _isDragHovering = false;
  final List<double> _frameTimingsMs = [];
  final List<double> _frameDeltasMs = [];
  Duration? _lastFrameTs;

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(searchQueryProvider);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _maybeStart20kBenchmark(int itemCount) {
    if (!AppConfig.benchmark20kMode || _benchStarted || itemCount < 20000) {
      return;
    }
    _benchStarted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_scrollController.hasClients) return;
      void onTimings(List<FrameTiming> timings) {
        for (final t in timings) {
          _frameTimingsMs.add(t.totalSpan.inMicroseconds / 1000.0);
        }
      }

      var recording = true;
      SchedulerBinding.instance.addTimingsCallback(onTimings);
      SchedulerBinding.instance.addPersistentFrameCallback((ts) {
        if (!recording) return;
        if (_lastFrameTs != null) {
          final delta = (ts - _lastFrameTs!).inMicroseconds / 1000.0;
          if (delta > 0 && delta < 500) {
            _frameDeltasMs.add(delta);
          }
        }
        _lastFrameTs = ts;
      });

      final target = (_scrollController.position.maxScrollExtent * 0.25).clamp(
        4000.0,
        24000.0,
      );
      await _scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 3500),
        curve: Curves.linear,
      );
      recording = false;
      SchedulerBinding.instance.removeTimingsCallback(onTimings);

      final samples = List<double>.from(
        _frameTimingsMs.isNotEmpty ? _frameTimingsMs : _frameDeltasMs,
      )..sort();
      if (samples.isEmpty || !mounted) return;
      double pct(double p) =>
          samples[((samples.length - 1) * p).round().clamp(
            0,
            samples.length - 1,
          )];
      final summary =
          '20K_BENCH source=${_frameTimingsMs.isNotEmpty ? 'FrameTiming' : 'FrameDelta'} '
          'frames=${samples.length} p50=${pct(0.50).toStringAsFixed(2)}ms '
          'p95=${pct(0.95).toStringAsFixed(2)}ms p99=${pct(0.99).toStringAsFixed(2)}ms '
          'max=${samples.last.toStringAsFixed(2)}ms';
      debugPrint('[LUMESTEAD_BENCH_20K] $summary');
      setState(() => _benchSummary = summary);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final simState = kDebugMode
        ? ref.watch(simulatedLibraryStateProvider)
        : SimulatedLibraryState.normal;
    final authState = ref.watch(authControllerProvider);
    final libraryAsync = ref.watch(libraryControllerProvider);
    final layoutMode = ref.watch(galleryLayoutModeProvider);
    final sortOrder = ref.watch(gallerySortOrderProvider);
    final activeFilter = ref.watch(mediaFilterProvider);
    final selectedIds = ref.watch(selectedMediaIdsProvider);
    final canWrite = ref.watch(isActiveRepoWritableProvider);
    final isHostedWeb = ref.watch(hostedPreviewUiEnabledProvider);

    if (kDebugMode && simState != SimulatedLibraryState.normal) {
      return _buildSimulatedState(context, simState);
    }

    if (authState.status == AuthStatus.authorizing &&
        authState.challenge != null) {
      final challenge = authState.challenge!;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Padding(
            padding: const EdgeInsets.all(LumesteadSpacing.lg),
            child: Container(
              padding: const EdgeInsets.all(LumesteadSpacing.lg),
              decoration: BoxDecoration(
                color: theme.colors.surface,
                borderRadius: LumesteadRadius.mdAll,
                border: Border.all(color: theme.colors.accentPrimary),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sign in again to resume sync',
                    style: theme.typography.titleMedium,
                  ),
                  const SizedBox(height: LumesteadSpacing.xs),
                  Text(
                    'Your selected repository and local cache are preserved. Enter this code on GitHub:',
                    style: theme.typography.caption,
                  ),
                  const SizedBox(height: LumesteadSpacing.md),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(LumesteadSpacing.md),
                    decoration: BoxDecoration(
                      color: theme.colors.surfaceRaised,
                      borderRadius: LumesteadRadius.smAll,
                      border: Border.all(color: theme.colors.accentPrimary),
                    ),
                    child: Center(
                      child: Text(
                        challenge.userCode,
                        style: theme.typography.displayHero.copyWith(
                          letterSpacing: 4,
                          color: theme.colors.accentPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: LumesteadSpacing.md),
                  Wrap(
                    spacing: LumesteadSpacing.xs,
                    runSpacing: LumesteadSpacing.xs,
                    children: [
                      LumesteadButton(
                        label: 'Copy code',
                        leadingIcon: LumesteadIcons.check,
                        variant: LumesteadButtonVariant.secondary,
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: challenge.userCode),
                          );
                          ref
                              .read(toastQueueProvider.notifier)
                              .show(
                                'Code ${challenge.userCode} copied',
                                tone: LumesteadToastTone.success,
                              );
                        },
                      ),
                      LumesteadButton(
                        label: 'Open GitHub',
                        leadingIcon: LumesteadIcons.publicGlobe,
                        onPressed: () => launchUrl(
                          challenge.verificationUri,
                          mode: LaunchMode.externalApplication,
                        ),
                      ),
                      LumesteadButton(
                        label: 'Cancel',
                        variant: LumesteadButtonVariant.ghost,
                        onPressed: () => ref
                            .read(authControllerProvider.notifier)
                            .cancelDeviceFlow(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final hasGoogleAccounts = ref.watch(
      googleAccountsProvider.select((list) => list.isNotEmpty),
    );
    if (!hasGoogleAccounts &&
        (authState.status == AuthStatus.reauthRequired ||
            !authState.isAuthenticated)) {
      final appSlug = ref.watch(githubAppSlugProvider);
      final isReauth = authState.status == AuthStatus.reauthRequired;
      final err =
          authState.userError ??
          LumesteadUserError.fromKind(
            isReauth ? LumesteadErrorKind.revoked : LumesteadErrorKind.unknown,
            appSlug: appSlug,
            details: authState.message,
          );
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(LumesteadSpacing.lg),
            child: LumesteadErrorBanner(
              error: err,
              onPrimaryFix: () {
                if (isReauth && !(AppConfig.isHostedPreviewMode && kIsWeb)) {
                  ref
                      .read(authControllerProvider.notifier)
                      .startNativeDeviceFlow();
                } else {
                  context.go('/onboarding');
                }
              },
            ),
          ),
        ),
      );
    }

    return libraryAsync.when(
      loading: () => _buildLoadingSkeleton(context),
      error: (err, _) {
        final isAuthErr = err is GitHubAuthRequiredException;
        final appSlug = ref.watch(githubAppSlugProvider);
        final mapped = LumesteadUserError.fromException(
          err,
          appSlug: appSlug,
          statusCode: err is GitHubStorageException ? err.statusCode : null,
        );
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(LumesteadSpacing.lg),
              child: LumesteadErrorBanner(
                error: mapped,
                onPrimaryFix: () {
                  if (isAuthErr && !(AppConfig.isHostedPreviewMode && kIsWeb)) {
                    ref
                        .read(authControllerProvider.notifier)
                        .startNativeDeviceFlow();
                  } else if (mapped.fixUrl != null) {
                    launchUrl(
                      mapped.fixUrl!,
                      mode: LaunchMode.externalApplication,
                    );
                  } else {
                    ref.read(libraryControllerProvider.notifier).refresh();
                  }
                },
                onSecondaryFix: () =>
                    ref.read(libraryControllerProvider.notifier).refresh(),
              ),
            ),
          ),
        );
      },
      data: (snapshot) {
        if (snapshot == null) {
          return LumesteadStateView(
            kind: LumesteadStateKind.empty,
            title: 'No repository connected',
            message: 'Install Lumestead on at least one GitHub repository to start browsing.',
            primaryActionLabel: 'Choose repository',
            onPrimaryAction: () => context.go('/onboarding'),
          );
        }

        var items = ref.watch(filteredLibraryItemsProvider);
        if (widget.favoritesOnlyView) {
          items = items.where((m) => m.isFavorite).toList(growable: false);
        }
        final folders = ref.watch(folderTreeProvider);
        final selectedFolder = ref.watch(selectedFolderFilterProvider);

        final photoCount = items
            .where((m) => m.mediaType == MediaType.image)
            .length;
        final videoCount = items
            .where((m) => m.mediaType == MediaType.video)
            .length;

        final heading = widget.favoritesOnlyView
            ? 'Favourites'
            : (widget.timelineMode ? 'Timeline' : 'All Memories');
        final effectiveCanWrite =
            canWrite && !snapshot.metadataRequiresNewerReader;
        final uploadState = ref.watch(uploadQueueControllerProvider);

        _maybeStart20kBenchmark(items.length);

        final contentStack = Stack(
          children: [
            CustomScrollView(
              controller: _scrollController,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      theme.isCompact
                          ? LumesteadSpacing.md
                          : LumesteadSpacing.lg,
                      theme.isCompact
                          ? LumesteadSpacing.sm
                          : LumesteadSpacing.md,
                      theme.isCompact
                          ? LumesteadSpacing.md
                          : LumesteadSpacing.lg,
                      LumesteadSpacing.xs,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _HeaderRow(
                          heading: heading,
                          subtitle: snapshot.isFromOfflineCache
                              ? '$photoCount photos · $videoCount videos · Offline cache'
                              : '$photoCount photos · $videoCount videos',
                          repoName: snapshot.repository.name,
                          isHostedWeb: isHostedWeb,
                          isReadOnly: !effectiveCanWrite,
                          onEnableEditing: isHostedWeb
                              ? null
                              : () => context.go('/enable-editing'),
                          layoutMode: layoutMode,
                          sortOrder: sortOrder,
                          canUpload: effectiveCanWrite,
                          pendingUploads: uploadState.pendingCount,
                          onUploadPressed: effectiveCanWrite
                              ? () => showUploadQueueSheet(context, ref)
                              : null,
                          onToggleLayout: () {
                            ref
                                .read(galleryLayoutModeProvider.notifier)
                                .setMode(
                                  layoutMode == GalleryLayoutMode.justified
                                      ? GalleryLayoutMode.uniform
                                      : GalleryLayoutMode.justified,
                                );
                          },
                          onSortChanged: (val) => ref
                              .read(gallerySortOrderProvider.notifier)
                              .setSort(val),
                        ),
                        if (snapshot.metadataRequiresNewerReader ||
                            snapshot.metadataWarnings.isNotEmpty) ...[
                          const SizedBox(height: LumesteadSpacing.sm),
                          Container(
                            padding: const EdgeInsets.all(LumesteadSpacing.sm),
                            decoration: BoxDecoration(
                              color: theme.colors.surfaceRaised,
                              borderRadius: LumesteadRadius.mdAll,
                              border: Border.all(color: theme.colors.warning),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  LumesteadIcons.warning,
                                  size: LumesteadSizes.iconMd,
                                  color: theme.colors.warning,
                                ),
                                const SizedBox(width: LumesteadSpacing.sm),
                                Expanded(
                                  child: Text(
                                    snapshot.metadataRequiresNewerReader
                                        ? 'This repository uses metadata format v${snapshot.minSupportedReader}. Opened read-only to protect your `.lumestead/` album metadata.'
                                        : snapshot.metadataWarnings.join(' · '),
                                    style: theme.typography.caption,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        SizedBox(
                          height: theme.isCompact
                              ? LumesteadSpacing.xs
                              : LumesteadSpacing.sm,
                        ),
                        if (theme.isCompact) ...[
                          LumesteadSearchField(
                            controller: _searchController,
                            focusNode: _searchFocusNode,
                            onChanged: (v) => ref
                                .read(searchQueryProvider.notifier)
                                .setQuery(v),
                            onClear: () => ref
                                .read(searchQueryProvider.notifier)
                                .setQuery(''),
                          ),
                          if (!widget.favoritesOnlyView) ...[
                            const SizedBox(height: LumesteadSpacing.xxs),
                            _FilterStrip(
                              active: activeFilter,
                              compactScrollable: true,
                              onSelect: (f) => ref
                                  .read(mediaFilterProvider.notifier)
                                  .setFilter(f),
                            ),
                          ],
                        ] else
                          Wrap(
                            spacing: LumesteadSpacing.sm,
                            runSpacing: LumesteadSpacing.xs,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                width: 320,
                                child: LumesteadSearchField(
                                  controller: _searchController,
                                  focusNode: _searchFocusNode,
                                  onChanged: (v) => ref
                                      .read(searchQueryProvider.notifier)
                                      .setQuery(v),
                                  onClear: () => ref
                                      .read(searchQueryProvider.notifier)
                                      .setQuery(''),
                                ),
                              ),
                              if (!widget.favoritesOnlyView)
                                _FilterStrip(
                                  active: activeFilter,
                                  onSelect: (f) => ref
                                      .read(mediaFilterProvider.notifier)
                                      .setFilter(f),
                                ),
                            ],
                          ),
                        if (!widget.favoritesOnlyView &&
                            !widget.timelineMode &&
                            ref.watch(googleAccountsProvider).isNotEmpty) ...[
                          const SizedBox(height: LumesteadSpacing.xs),
                          _SourceFilterStrip(
                            googleAccounts: ref.watch(googleAccountsProvider),
                            selectedSource: ref.watch(sourceFilterProvider),
                            onSelect: (src) {
                              ref
                                  .read(sourceFilterProvider.notifier)
                                  .select(src);
                              final notifier = ref.read(
                                selectedRepoOverrideProvider.notifier,
                              );
                              final override = ref.read(
                                selectedRepoOverrideProvider,
                              );
                              final needsUnifiedSwitch =
                                  override == null ||
                                  GoogleDriveStorageProvider.isGoogleDriveRepo(
                                    override,
                                  ) ||
                                  (notifier.explicitSingleSource &&
                                      src != 'github');
                              if (needsUnifiedSwitch &&
                                  (override == null ||
                                      !CompositeStorageProvider.isUnifiedRepo(
                                        override,
                                      ))) {
                                notifier.promoteUnifiedInMemory();
                              }
                            },
                          ),
                        ],
                        if (snapshot.metadataWarnings.isNotEmpty) ...[
                          const SizedBox(height: LumesteadSpacing.xs),
                          Container(
                            padding: const EdgeInsets.all(LumesteadSpacing.sm),
                            decoration: BoxDecoration(
                              color: theme.colors.surfaceRaised,
                              borderRadius: LumesteadRadius.mdAll,
                              border: Border.all(color: theme.colors.warning),
                            ),
                            child: Text(
                              snapshot.metadataWarnings.join(' · '),
                              style: theme.typography.caption,
                            ),
                          ),
                        ],
                        if (!widget.favoritesOnlyView &&
                            !widget.timelineMode &&
                            !theme.isExpanded) ...[
                          const SizedBox(height: LumesteadSpacing.xxs),
                          _LibraryFoldersStrip(
                            folders: folders,
                            selectedFolder: selectedFolder,
                            totalCount: snapshot.items.length,
                            onSelectFolder: (path) => ref
                                .read(selectedFolderFilterProvider.notifier)
                                .select(path),
                            onCreateFolder: () =>
                                MediaActionsHelper.showCreateFolderDialog(
                                  context,
                                  ref,
                                ),
                          ),
                        ] else if (theme.isExpanded &&
                            selectedFolder != null &&
                            !widget.favoritesOnlyView &&
                            !widget.timelineMode) ...[
                          const SizedBox(height: LumesteadSpacing.xs),
                          _ActiveFolderChip(
                            folderPath: selectedFolder,
                            onClear: () => ref
                                .read(selectedFolderFilterProvider.notifier)
                                .select(null),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Builder(
                      builder: (context) {
                        final hasQueryOrFilter =
                            activeFilter != MediaFilterType.all ||
                            _searchController.text.trim().isNotEmpty;
                        final selectedSource = ref.watch(sourceFilterProvider);
                        final sourceHasAny = selectedSource == null
                            ? snapshot.items.isNotEmpty
                            : snapshot.items.any((m) {
                                if (selectedSource == 'github') {
                                  return !m.isGoogleDrive;
                                }
                                if (selectedSource.startsWith('gdrive:')) {
                                  return m.isGoogleDrive &&
                                      m.accountId ==
                                          selectedSource.substring(
                                            'gdrive:'.length,
                                          );
                                }
                                return true;
                              });
                        final isTrulyEmptySource =
                            !widget.favoritesOnlyView &&
                            selectedFolder == null &&
                            !hasQueryOrFilter &&
                            !sourceHasAny;

                        if (isTrulyEmptySource) {
                          return LumesteadStateView(
                            kind: LumesteadStateKind.empty,
                            title: 'No photos or videos yet',
                            message: 'This account or library does not contain any supported photos or videos yet.',
                            primaryActionLabel: 'Refresh library',
                            onPrimaryAction: () => ref
                                .read(libraryControllerProvider.notifier)
                                .refresh(),
                          );
                        }

                        return LumesteadStateView(
                          kind: LumesteadStateKind.empty,
                          title: widget.favoritesOnlyView
                              ? 'No favourites yet'
                              : (selectedFolder != null
                                    ? 'Folder "$selectedFolder" is empty'
                                    : 'No matching memories'),
                          message: widget.favoritesOnlyView
                              ? 'Mark photographs or clips as favourites to curate them here.'
                              : (selectedFolder != null
                                    ? 'This folder has no photos or videos matching the active filters.'
                                    : 'Try clearing your search query or switching media filters.'),
                          primaryActionLabel: selectedFolder != null
                              ? 'Show all folders'
                              : 'Reset filters',
                          onPrimaryAction: () {
                            _searchController.clear();
                            ref.read(searchQueryProvider.notifier).setQuery('');
                            ref
                                .read(selectedFolderFilterProvider.notifier)
                                .select(null);
                            ref
                                .read(mediaFilterProvider.notifier)
                                .setFilter(MediaFilterType.all);
                          },
                        );
                      },
                    ),
                  )
                else
                  ..._buildTimelineSlivers(
                    context: context,
                    repo: snapshot.repository,
                    items: items,
                    layoutMode: layoutMode,
                    selectedIds: selectedIds,
                    canWrite: effectiveCanWrite,
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 96)),
              ],
            ),
            if (_benchSummary != null)
              Positioned(
                top: LumesteadSpacing.sm,
                right: LumesteadSpacing.md,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: LumesteadSpacing.sm,
                    vertical: LumesteadSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colors.surfaceRaised,
                    borderRadius: LumesteadRadius.smAll,
                    border: Border.all(color: theme.colors.accentPrimary),
                  ),
                  child: Text(_benchSummary!, style: theme.typography.caption),
                ),
              ),
            if (selectedIds.isNotEmpty)
              Positioned(
                left: LumesteadSpacing.md,
                right: LumesteadSpacing.md,
                bottom: LumesteadSpacing.md,
                child: Center(
                  child: LumesteadSelectionBar(
                    selectedCount: selectedIds.length,
                    canWrite: effectiveCanWrite,
                    onClear: () =>
                        ref.read(selectedMediaIdsProvider.notifier).clear(),
                    onFavoriteSelected: () async {
                      await ref
                          .read(libraryControllerProvider.notifier)
                          .favoriteIds(selectedIds);
                      ref
                          .read(toastQueueProvider.notifier)
                          .show(
                            'Updated favourites',
                            tone: LumesteadToastTone.success,
                          );
                      ref.read(selectedMediaIdsProvider.notifier).clear();
                    },
                    onAddToAlbum: () => _openAddToAlbumSheet(
                      context,
                      items.where((m) => selectedIds.contains(m.id)).toList(),
                    ),
                    onMoveSelected: () => MediaActionsHelper.showMoveDialog(
                      context,
                      ref,
                      items.where((m) => selectedIds.contains(m.id)).toList(),
                    ),
                    onRenameSelected: () {
                      final sel = items
                          .where((m) => selectedIds.contains(m.id))
                          .toList();
                      if (sel.length == 1) {
                        MediaActionsHelper.showRenameDialog(
                          context,
                          ref,
                          sel.first,
                        );
                      }
                    },
                    onDownloadSelected: () => MediaActionsHelper.downloadItems(
                      context,
                      ref,
                      items.where((m) => selectedIds.contains(m.id)).toList(),
                    ),
                    onShareSelected: () {
                      final sel = items
                          .where((m) => selectedIds.contains(m.id))
                          .toList();
                      if (sel.length == 1) {
                        MediaActionsHelper.shareItem(context, ref, sel.first);
                      }
                    },
                    onDeleteSelected: () => _confirmDelete(
                      context,
                      items.where((m) => selectedIds.contains(m.id)).toList(),
                    ),
                  ),
                ),
              ),
            if (widget.timelineMode && items.isNotEmpty && !theme.isCompact)
              Positioned(
                right: LumesteadSpacing.sm,
                top: 140,
                child: _YearJumpRail(
                  years: items.map((m) => m.capturedAt.year).toSet().toList(),
                  selectedYear: _activeTimelineYear,
                  onSelectYear: (yr) {
                    setState(() => _activeTimelineYear = yr);
                    final key = _yearKeys[yr];
                    final ctx = key?.currentContext;
                    if (ctx != null) {
                      Scrollable.ensureVisible(
                        ctx,
                        duration: LumesteadMotion.effectiveDuration(
                          context,
                          LumesteadMotion.normal,
                        ),
                        curve: LumesteadMotion.standard,
                        alignment: 0.04,
                      );
                    } else {
                      ref
                          .read(toastQueueProvider.notifier)
                          .show('Jumped to $yr');
                    }
                  },
                ),
              ),
            if (_isDragHovering && effectiveCanWrite)
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      color: theme.colors.accentPrimarySubtle,
                      border: Border.all(
                        color: theme.colors.accentPrimary,
                        width: 2,
                      ),
                    ),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: LumesteadSpacing.lg,
                          vertical: LumesteadSpacing.md,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colors.surfaceRaised,
                          borderRadius: LumesteadRadius.mdAll,
                          border: Border.all(color: theme.colors.accentPrimary),
                        ),
                        child: Text(
                          'Drop photos or videos to queue for ${snapshot.repository.name}',
                          style: theme.typography.titleMedium,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );

        final interactive = CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.slash): () {
              _searchFocusNode.requestFocus();
            },
            const SingleActivator(LogicalKeyboardKey.escape): () {
              if (selectedIds.isNotEmpty) {
                ref.read(selectedMediaIdsProvider.notifier).clear();
              }
            },
          },
          child: Focus(autofocus: false, child: contentStack),
        );

        if (!effectiveCanWrite) return interactive;

        return DropTarget(
          onDragEntered: (_) => setState(() => _isDragHovering = true),
          onDragExited: (_) => setState(() => _isDragHovering = false),
          onDragDone: (details) async {
            setState(() => _isDragHovering = false);
            if (details.files.isEmpty) return;
            final candidates = <PickedMediaCandidate>[];
            for (final f in details.files) {
              final len = await f.length();
              candidates.add(
                PickedMediaCandidate(
                  fileName: f.name,
                  sizeBytes: len,
                  localPath: f.path.isEmpty ? null : f.path,
                  readBytes: f.readAsBytes,
                ),
              );
            }
            if (!mounted) return;
            await ref
                .read(uploadQueueControllerProvider.notifier)
                .enqueueCandidates(
                  repo: snapshot.repository,
                  branch: snapshot.branch,
                  candidates: candidates,
                  existingItems: snapshot.items,
                  folderPrefix: 'photos/${DateTime.now().year}',
                );
            if (!context.mounted) return;
            showUploadQueueSheet(context, ref);
          },
          child: interactive,
        );
      },
    );
  }

  List<Widget> _buildTimelineSlivers({
    required BuildContext context,
    required RepositoryDescriptor repo,
    required List<MediaItem> items,
    required GalleryLayoutMode layoutMode,
    required Set<String> selectedIds,
    required bool canWrite,
  }) {
    final theme = LumesteadTheme.of(context);
    final horizontalPad = theme.isCompact
        ? LumesteadSpacing.md
        : LumesteadSpacing.lg;

    // Group items by Month Year
    final groups = <String, List<MediaItem>>{};
    for (final item in items) {
      final key =
          '${_monthName(item.capturedAt.month)} ${item.capturedAt.year}';
      groups.putIfAbsent(key, () => []).add(item);
    }

    final seenYears = <int>{};
    final gridGap = theme.isCompact
        ? LumesteadSpacing.gridGapCompact
        : LumesteadSpacing.gridGapExpanded;

    final slivers = <Widget>[];
    for (final entry in groups.entries) {
      final groupYear = entry.value.first.capturedAt.year;
      final yearAnchorKey = seenYears.add(groupYear)
          ? _yearKeys.putIfAbsent(groupYear, GlobalKey.new)
          : null;

      slivers.add(
        SliverToBoxAdapter(
          child: Padding(
            key: yearAnchorKey,
            padding: EdgeInsets.fromLTRB(
              horizontalPad,
              LumesteadSpacing.md,
              horizontalPad,
              LumesteadSpacing.xs,
            ),
            child: Row(
              children: [
                Text(entry.key, style: theme.typography.titleMedium),
                const SizedBox(width: LumesteadSpacing.xs),
                Text(
                  '· ${entry.value.length}',
                  style: theme.typography.caption,
                ),
              ],
            ),
          ),
        ),
      );

      slivers.add(
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPad),
          sliver: SliverLayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.crossAxisExtent;
              final columns = theme.isCompact
                  ? (layoutMode == GalleryLayoutMode.uniform ? 3 : 2)
                  : (width / 224).floor().clamp(3, 6);

              return SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: gridGap,
                  mainAxisSpacing: gridGap,
                  childAspectRatio: layoutMode == GalleryLayoutMode.uniform
                      ? 1.0
                      : 1.24,
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final item = entry.value[index];
                  return LumesteadMediaTile(
                    item: item,
                    bytesLoader: () => ref.read(
                      mediaBytesProvider((
                        repo: repo,
                        item: item,
                        preferredSize: ThumbnailSize.grid256,
                      )).future,
                    ),
                    isSelected: selectedIds.contains(item.id),
                    selectionMode: selectedIds.isNotEmpty,
                    onOpen: () => context.push('/viewer/${item.id}'),
                    onToggleSelect: () => ref
                        .read(selectedMediaIdsProvider.notifier)
                        .toggle(item.id),
                    onToggleFavorite: canWrite
                        ? () => ref
                              .read(libraryControllerProvider.notifier)
                              .toggleFavorite(item)
                        : null,
                    onSecondaryTap: (pos) =>
                        _showItemContextMenu(context, pos, item, canWrite),
                  );
                }, childCount: entry.value.length),
              );
            },
          ),
        ),
      );
    }
    return slivers;
  }

  void _showItemContextMenu(
    BuildContext context,
    Offset pos,
    MediaItem item,
    bool canWrite,
  ) {
    showLumesteadContextMenu(
      context: context,
      globalPosition: pos,
      title: item.fileName,
      actions: [
        LumesteadContextMenuAction(
          label: 'Open in Viewer',
          icon: LumesteadIcons.fullscreen,
          onTap: () => context.push('/viewer/${item.id}'),
        ),
        LumesteadContextMenuAction(
          label: 'Download Original',
          icon: LumesteadIcons.download,
          onTap: () => MediaActionsHelper.downloadItems(context, ref, [item]),
        ),
        LumesteadContextMenuAction(
          label: 'Share',
          icon: LumesteadIcons.share,
          onTap: () => MediaActionsHelper.shareItem(context, ref, item),
        ),
        if (canWrite)
          LumesteadContextMenuAction(
            label: item.isFavorite ? 'Remove Favourite' : 'Favourite',
            icon: item.isFavorite
                ? LumesteadIcons.favoritesFilled
                : LumesteadIcons.favorites,
            onTap: () => ref
                .read(libraryControllerProvider.notifier)
                .toggleFavorite(item),
          ),
        if (canWrite)
          LumesteadContextMenuAction(
            label: 'Add to Album',
            icon: LumesteadIcons.albums,
            onTap: () => _openAddToAlbumSheet(context, [item]),
          ),
        if (canWrite)
          LumesteadContextMenuAction(
            label: 'Rename',
            icon: LumesteadIcons.edit,
            onTap: () =>
                MediaActionsHelper.showRenameDialog(context, ref, item),
          ),
        if (canWrite)
          LumesteadContextMenuAction(
            label: 'Move to Folder',
            icon: LumesteadIcons.folder,
            onTap: () =>
                MediaActionsHelper.showMoveDialog(context, ref, [item]),
          ),
        LumesteadContextMenuAction(
          label: 'Select Item',
          icon: LumesteadIcons.selectAll,
          onTap: () =>
              ref.read(selectedMediaIdsProvider.notifier).toggle(item.id),
        ),
        if (canWrite)
          LumesteadContextMenuAction(
            label: 'Delete',
            icon: LumesteadIcons.delete,
            isDestructive: true,
            onTap: () => _confirmDelete(context, [item]),
          ),
      ],
    );
  }

  void _openAddToAlbumSheet(BuildContext context, List<MediaItem> targets) {
    final snapshot = ref.read(libraryControllerProvider).value;
    if (snapshot == null) return;
    final curated = snapshot.albums
        .where((a) => a.kind.name == 'curated')
        .toList();

    showLumesteadSheet<void>(
      context: context,
      title: 'Add ${targets.length} item(s) to album',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final album in curated)
            Padding(
              padding: const EdgeInsets.only(bottom: LumesteadSpacing.xs),
              child: LumesteadButton(
                label: album.name,
                leadingIcon: LumesteadIcons.albums,
                variant: LumesteadButtonVariant.secondary,
                expand: true,
                onPressed: () async {
                  Navigator.of(context, rootNavigator: true).pop();
                  await ref
                      .read(libraryControllerProvider.notifier)
                      .addItemsToAlbum(album.id, targets);
                  ref.read(selectedMediaIdsProvider.notifier).clear();
                  if (ref.read(storageProvider) is! GitHubStorageProvider) {
                    ref
                        .read(toastQueueProvider.notifier)
                        .show(
                          'Added to "${album.name}"',
                          tone: LumesteadToastTone.success,
                        );
                  }
                },
              ),
            ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, List<MediaItem> targets) {
    MediaActionsHelper.showDeleteDialog(context, ref, targets);
  }

  Widget _buildLoadingSkeleton(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final pad = theme.isCompact ? LumesteadSpacing.md : LumesteadSpacing.lg;
    final cols = theme.isCompact ? 2 : (theme.isMedium ? 3 : 5);
    return Padding(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LumesteadSkeleton(width: 220, height: 28),
          const SizedBox(height: LumesteadSpacing.xs),
          const LumesteadSkeleton(width: 300, height: 16),
          const SizedBox(height: LumesteadSpacing.lg),
          Expanded(
            child: GridView.builder(
              itemCount: 15,
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: LumesteadSpacing.xs,
                mainAxisSpacing: LumesteadSpacing.xs,
                childAspectRatio: 1.15,
              ),
              itemBuilder: (_, _) => const LumesteadSkeleton(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSimulatedState(
    BuildContext context,
    SimulatedLibraryState simState,
  ) {
    if (simState == SimulatedLibraryState.loading) {
      return _buildLoadingSkeleton(context);
    }

    void reset() => ref
        .read(simulatedLibraryStateProvider.notifier)
        .setStateValue(SimulatedLibraryState.normal);

    return switch (simState) {
      SimulatedLibraryState.empty => LumesteadStateView(
        kind: LumesteadStateKind.empty,
        title: 'This repository has no photos yet',
        message: 'Drag and drop photos or select a folder containing JPEG, PNG, WebP, HEIC, or MP4 files.',
        primaryActionLabel: 'Return to demo library',
        onPrimaryAction: reset,
      ),
      SimulatedLibraryState.error => LumesteadStateView(
        kind: LumesteadStateKind.error,
        title: 'Tree sync failed',
        message: 'GitHub returned an unexpected response while reading the repository tree.',
        primaryActionLabel: 'Retry sync',
        onPrimaryAction: reset,
      ),
      SimulatedLibraryState.offline => LumesteadStateView(
        kind: LumesteadStateKind.offline,
        title: 'You are offline',
        message: 'Showing cached local index metadata only. Full-resolution originals require connectivity.',
        primaryActionLabel: 'Reconnect',
        onPrimaryAction: reset,
      ),
      SimulatedLibraryState.rateLimited => LumesteadStateView(
        kind: LumesteadStateKind.rateLimited,
        title: 'GitHub rate limit reached',
        message: 'Lumestead paused background requests to honour Retry-After headers. Cached browsing remains available.',
        primaryActionLabel: 'Resume library',
        onPrimaryAction: reset,
      ),
      SimulatedLibraryState.conflict => LumesteadStateView(
        kind: LumesteadStateKind.conflict,
        title: 'Concurrent `.lumestead/` update detected',
        message: 'Another client updated this branch while syncing album membership. Review or merge cleanly.',
        primaryActionLabel: 'Merge & continue',
        onPrimaryAction: reset,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.heading,
    required this.subtitle,
    required this.repoName,
    required this.isHostedWeb,
    required this.isReadOnly,
    required this.layoutMode,
    required this.sortOrder,
    required this.onToggleLayout,
    required this.onSortChanged,
    this.onEnableEditing,
    this.canUpload = false,
    this.pendingUploads = 0,
    this.onUploadPressed,
  });

  final String heading;
  final String subtitle;
  final String repoName;
  final bool isHostedWeb;
  final bool isReadOnly;
  final GalleryLayoutMode layoutMode;
  final GallerySortOrder sortOrder;
  final VoidCallback onToggleLayout;
  final ValueChanged<GallerySortOrder> onSortChanged;
  final VoidCallback? onEnableEditing;
  final bool canUpload;
  final int pendingUploads;
  final VoidCallback? onUploadPressed;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final statusBadge = isHostedWeb
        ? Container(
            padding: const EdgeInsets.symmetric(
              horizontal: LumesteadSpacing.xs,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceRaised,
              borderRadius: LumesteadRadius.pillAll,
              border: Border.all(color: colors.hairline),
            ),
            child: Text(
              '$repoName · Read-only preview',
              style: theme.typography.micro.copyWith(
                color: colors.textSecondary,
              ),
            ),
          )
        : !isReadOnly
        ? Container(
            padding: const EdgeInsets.symmetric(
              horizontal: LumesteadSpacing.xs,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: colors.accentPrimarySubtle,
              borderRadius: LumesteadRadius.pillAll,
            ),
            child: Text(
              '$repoName · Editing ON',
              style: theme.typography.micro.copyWith(
                color: colors.accentPrimary,
              ),
            ),
          )
        : Semantics(
            button: true,
            label: 'Tap to enable editing for $repoName',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onEnableEditing,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
                child: Center(
                  widthFactor: 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: LumesteadSpacing.xs,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceRaised,
                      borderRadius: LumesteadRadius.pillAll,
                      border: Border.all(color: colors.hairline),
                    ),
                    child: Text(
                      '$repoName · Read-only · Tap to enable editing',
                      style: theme.typography.micro.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.typography.headlineLarge,
        ),
        const SizedBox(height: 1),
        Wrap(
          spacing: LumesteadSpacing.xs,
          runSpacing: LumesteadSpacing.xxs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(subtitle, style: theme.typography.caption),
            statusBadge,
          ],
        ),
      ],
    );
    final controls = Wrap(
      spacing: LumesteadSpacing.xs,
      runSpacing: LumesteadSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (canUpload && onUploadPressed != null)
          LumesteadButton(
            label: pendingUploads > 0 ? 'Upload ($pendingUploads)' : 'Upload',
            leadingIcon: LumesteadIcons.upload,
            variant: LumesteadButtonVariant.secondary,
            onPressed: onUploadPressed,
          ),
        LumesteadIconButton(
          icon: layoutMode == GalleryLayoutMode.justified
              ? LumesteadIcons.gridUniform
              : LumesteadIcons.gridMasonry,
          tooltip: layoutMode == GalleryLayoutMode.justified
              ? 'Switch to square grid'
              : 'Switch to editorial grid',
          variant: LumesteadIconButtonVariant.tonal,
          onPressed: onToggleLayout,
        ),
        LumesteadDropdown<GallerySortOrder>(
          label: 'Sort library',
          value: sortOrder,
          options: const [
            LumesteadDropdownOption(
              value: GallerySortOrder.newestFirst,
              label: 'Newest first',
            ),
            LumesteadDropdownOption(
              value: GallerySortOrder.oldestFirst,
              label: 'Oldest first',
            ),
            LumesteadDropdownOption(
              value: GallerySortOrder.nameAsc,
              label: 'Filename A–Z',
            ),
            LumesteadDropdownOption(
              value: GallerySortOrder.largestFirst,
              label: 'Largest files',
            ),
          ],
          onChanged: onSortChanged,
        ),
      ],
    );

    if (theme.isCompact) {
      return Wrap(
        spacing: LumesteadSpacing.xs,
        runSpacing: LumesteadSpacing.xs,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [titleBlock, controls],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: titleBlock),
        const SizedBox(width: LumesteadSpacing.md),
        controls,
      ],
    );
  }
}

class _FilterStrip extends StatelessWidget {
  const _FilterStrip({
    required this.active,
    required this.onSelect,
    this.compactScrollable = false,
  });

  final MediaFilterType active;
  final ValueChanged<MediaFilterType> onSelect;
  final bool compactScrollable;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    const labels = {
      MediaFilterType.all: 'All',
      MediaFilterType.photos: 'Photos',
      MediaFilterType.videos: 'Videos',
      MediaFilterType.favorites: 'Favourites',
    };

    final chips = [
      for (final entry in labels.entries)
        Semantics(
          button: true,
          selected: active == entry.key,
          label: 'Filter: ${entry.value}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelect(entry.key),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: LumesteadSizes.minTouchTarget,
                minHeight: LumesteadSizes.minTouchTarget,
              ),
              child: Center(
                widthFactor: 1,
                child: AnimatedContainer(
                  duration: LumesteadMotion.effectiveDuration(
                    context,
                    LumesteadMotion.fast,
                  ),
                  height: LumesteadSizes.compactChipHeight,
                  padding: const EdgeInsets.symmetric(
                    horizontal: LumesteadSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: active == entry.key
                        ? colors.accentPrimarySubtle
                        : colors.surface,
                    borderRadius: LumesteadRadius.pillAll,
                    border: Border.all(
                      color: active == entry.key
                          ? colors.accentPrimary
                          : colors.hairline,
                    ),
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      entry.value,
                      style: theme.typography.labelMedium.copyWith(
                        color: active == entry.key
                            ? colors.accentPrimary
                            : colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ];

    if (compactScrollable) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < chips.length; i++) ...[
              chips[i],
              if (i < chips.length - 1)
                const SizedBox(width: LumesteadSpacing.xxs),
            ],
          ],
        ),
      );
    }

    return Wrap(
      spacing: LumesteadSpacing.xxs,
      runSpacing: LumesteadSpacing.xxs,
      children: chips,
    );
  }
}

class _YearJumpRail extends StatelessWidget {
  const _YearJumpRail({
    required this.years,
    required this.onSelectYear,
    this.selectedYear,
  });

  final List<int> years;
  final int? selectedYear;
  final ValueChanged<int> onSelectYear;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LumesteadSpacing.xxs,
        vertical: LumesteadSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.92),
        borderRadius: LumesteadRadius.pillAll,
        border: Border.all(color: colors.hairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final y in years)
            Semantics(
              button: true,
              selected: y == selectedYear,
              label: 'Jump to year $y',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelectYear(y),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: LumesteadSizes.minTouchTarget,
                    minHeight: LumesteadSizes.minTouchTarget,
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: y == selectedYear
                            ? colors.accentPrimarySubtle
                            : colors.background.withValues(alpha: 0),
                        borderRadius: LumesteadRadius.pillAll,
                      ),
                      child: Text(
                        '$y',
                        style: theme.typography.micro.copyWith(
                          color: y == selectedYear
                              ? colors.accentPrimary
                              : colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

String _monthName(int month) {
  const names = [
    '',
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return names[month.clamp(1, 12)];
}

class _LibraryFoldersStrip extends StatelessWidget {
  const _LibraryFoldersStrip({
    required this.folders,
    required this.selectedFolder,
    required this.totalCount,
    required this.onSelectFolder,
    required this.onCreateFolder,
  });

  final List<FolderNode> folders;
  final String? selectedFolder;
  final int totalCount;
  final ValueChanged<String?> onSelectFolder;
  final VoidCallback onCreateFolder;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('Folders', style: theme.typography.labelMedium),
            const Spacer(),
            LumesteadButton(
              label: 'New folder',
              leadingIcon: LumesteadIcons.add,
              variant: LumesteadButtonVariant.secondary,
              onPressed: onCreateFolder,
            ),
          ],
        ),
        const SizedBox(height: LumesteadSpacing.xxs),
        if (folders.isEmpty)
          Semantics(
            button: true,
            label: 'No folders yet. Create one.',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onCreateFolder,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: LumesteadSizes.minTouchTarget,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: LumesteadSpacing.sm,
                      vertical: LumesteadSpacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: LumesteadRadius.pillAll,
                      border: Border.all(color: colors.hairline),
                    ),
                    child: Text(
                      'No folders yet. Create one.',
                      style: theme.typography.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FolderChip(
                  label: 'All ($totalCount)',
                  selected: selectedFolder == null,
                  onTap: () => onSelectFolder(null),
                ),
                for (final f in folders) ...[
                  const SizedBox(width: LumesteadSpacing.xxs),
                  _FolderChip(
                    label: '${f.path} (${f.recursiveMediaCount})',
                    selected: selectedFolder == f.path,
                    onTap: () => onSelectFolder(
                      selectedFolder == f.path ? null : f.path,
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _FolderChip extends StatelessWidget {
  const _FolderChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Folder $label',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: LumesteadSizes.minTouchTarget,
            minHeight: LumesteadSizes.minTouchTarget,
          ),
          child: Center(
            widthFactor: 1,
            child: Container(
              height: LumesteadSizes.compactChipHeight,
              padding: const EdgeInsets.symmetric(
                horizontal: LumesteadSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: selected ? colors.accentPrimarySubtle : colors.surface,
                borderRadius: LumesteadRadius.pillAll,
                border: Border.all(
                  color: selected ? colors.accentPrimary : colors.hairline,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LumesteadIcons.folder,
                    size: 14,
                    color: selected
                        ? colors.accentPrimary
                        : colors.textSecondary,
                  ),
                  const SizedBox(width: LumesteadSpacing.xxs),
                  Text(
                    label,
                    style: theme.typography.labelMedium.copyWith(
                      color: selected
                          ? colors.accentPrimary
                          : colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveFolderChip extends StatelessWidget {
  const _ActiveFolderChip({required this.folderPath, required this.onClear});

  final String folderPath;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Semantics(
      button: true,
      label: 'Clear folder filter $folderPath',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onClear,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: LumesteadSizes.minTouchTarget,
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: LumesteadSpacing.sm,
                vertical: LumesteadSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: colors.accentPrimarySubtle,
                borderRadius: LumesteadRadius.pillAll,
                border: Border.all(color: colors.accentPrimary),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LumesteadIcons.folder,
                    size: 14,
                    color: colors.accentPrimary,
                  ),
                  const SizedBox(width: LumesteadSpacing.xxs),
                  Text(
                    'Folder: $folderPath ×',
                    style: theme.typography.labelMedium.copyWith(
                      color: colors.accentPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SourceFilterStrip extends StatelessWidget {
  const _SourceFilterStrip({
    required this.googleAccounts,
    required this.selectedSource,
    required this.onSelect,
  });

  final List<GoogleAccountDescriptor> googleAccounts;
  final String? selectedSource;
  final void Function(String? sourceKey) onSelect;

  @override
  Widget build(BuildContext context) {
    final chips = <(String?, String)>[
      (null, 'All Sources'),
      ('github', 'GitHub'),
      for (final acct in googleAccounts)
        (
          GoogleDriveStorageProvider.repoIdForAccount(acct.accountId),
          'Drive · ${acct.email}',
        ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (key, label) in chips) ...[
            _FolderChip(
              label: label,
              selected: selectedSource == key,
              onTap: () => onSelect(key),
            ),
            const SizedBox(width: LumesteadSpacing.xs),
          ],
        ],
      ),
    );
  }
}
