import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../data/providers/storage_provider.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_cards.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_icon_button.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';
import '../../domain/models/media_item.dart';
import '../../platform/video_engine/video_player_engine.dart';
import '../library/media_actions_helper.dart';

class ViewerScreen extends ConsumerStatefulWidget {
  const ViewerScreen({super.key, required this.mediaId});

  final String mediaId;

  @override
  ConsumerState<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends ConsumerState<ViewerScreen> {
  final TransformationController _zoomController = TransformationController();
  late String _currentId;
  bool _showInspector = false;
  bool _chromeVisible = true;
  bool _videoFullscreen = false;
  bool _videoMuted = true;
  double _videoSpeed = 1.0;
  VideoPlayerEngine? _videoEngine;
  String? _loadedVideoId;
  final Set<String> _enrichedIds = {};

  static const List<double> _speedOptions = [0.5, 1.0, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    _currentId = widget.mediaId;
  }

  @override
  void dispose() {
    final engine = _videoEngine;
    _videoEngine = null;
    if (engine != null) {
      unawaited(engine.dispose());
    }
    _zoomController.dispose();
    super.dispose();
  }

  void _stopPlayback() {
    final engine = _videoEngine;
    _videoEngine = null;
    _loadedVideoId = null;
    _videoFullscreen = false;
    if (engine != null) {
      unawaited(engine.dispose());
    }
  }

  void _ensureVideoEngine(RepositoryDescriptor repo, MediaItem item) {
    if (!item.isVideo) return;
    if (_loadedVideoId == item.id && _videoEngine != null) return;

    final prev = _videoEngine;
    if (prev != null) {
      unawaited(prev.dispose());
    }
    final engine = ref.read(videoPlayerEngineFactoryProvider)();
    _videoEngine = engine;
    _loadedVideoId = item.id;
    _videoSpeed = 1.0;

    unawaited(() async {
      await engine.setMuted(_videoMuted);
      await engine.setSpeed(_videoSpeed);
      final storage = ref.read(storageProvider);
      try {
        final remoteSrc = await storage.resolveVideoPlaybackSource(
          repo: repo,
          item: item,
        );
        if (!mounted || _loadedVideoId != item.id) return;
        if (remoteSrc != null) {
          await engine.openSource(
            uri: remoteSrc.uri.toString(),
            headers: remoteSrc.headers,
            codecHint: item.codec ?? item.fileName.split('.').last,
          );
          return;
        }
        final bytes = await storage.fetchMediaBytes(repo: repo, item: item);
        if (!mounted || _loadedVideoId != item.id) return;
        await engine.openBytes(
          bytes: bytes,
          codecHint: item.codec ?? item.fileName.split('.').last,
        );
      } catch (e) {
        if (!mounted || _loadedVideoId != item.id) return;
        engine.state.value = engine.state.value.copyWith(
          status: VideoPlaybackStatus.unsupported,
          errorMessage:
              'Could not stream ${item.codec ?? 'video'}: $e. Download the original file to watch offline.',
        );
      }
    }());
  }

  void _togglePlayback() {
    final engine = _videoEngine;
    if (engine == null) return;
    if (engine.state.value.status == VideoPlaybackStatus.playing) {
      unawaited(engine.pause());
    } else {
      unawaited(engine.play());
    }
  }

  void _cycleSpeed() {
    final idx = _speedOptions.indexOf(_videoSpeed);
    final next = _speedOptions[(idx + 1) % _speedOptions.length];
    setState(() => _videoSpeed = next);
    unawaited(_videoEngine?.setSpeed(next));
  }

  void _toggleMute() {
    final nextMuted = !_videoMuted;
    setState(() => _videoMuted = nextMuted);
    unawaited(_videoEngine?.setMuted(nextMuted));
  }

  void _resetZoom() {
    _zoomController.value = Matrix4.identity();
  }

  void _stepItem(List<MediaItem> items, int delta) {
    final idx = items.indexWhere((m) => m.id == _currentId);
    if (idx == -1) return;
    final nextIdx = idx + delta;
    if (nextIdx >= 0 && nextIdx < items.length) {
      setState(() {
        _currentId = items[nextIdx].id;
        _stopPlayback();
        _resetZoom();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final snapshot = ref.watch(libraryControllerProvider).value;
    final items = ref.watch(filteredLibraryItemsProvider);
    final canWrite = ref.watch(storageProvider).capabilities.canWrite;

    if (snapshot == null || items.isEmpty) {
      return ColoredBox(
        color: colors.background,
        child: Center(
          child: LumesteadButton(
            label: 'Back to library',
            onPressed: () => context.pop(),
          ),
        ),
      );
    }

    final currentIndex = items.indexWhere((m) => m.id == _currentId);
    final item = currentIndex == -1 ? items.first : items[currentIndex];
    final hasPrev = currentIndex > 0;
    final hasNext = currentIndex >= 0 && currentIndex < items.length - 1;
    if (item.isVideo) {
      _ensureVideoEngine(snapshot.repository, item);
    }

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_videoFullscreen) {
            setState(() => _videoFullscreen = false);
          } else {
            context.pop();
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _stepItem(items, -1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _stepItem(items, 1),
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (item.isVideo) _togglePlayback();
        },
        const SingleActivator(LogicalKeyboardKey.keyI): () {
          if (theme.isCompact) {
            _openCompactInspector(context, item);
          } else {
            setState(() => _showInspector = !_showInspector);
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyF): () {
          if (canWrite) {
            ref.read(libraryControllerProvider.notifier).toggleFavorite(item);
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: ColoredBox(
          color: colors.background,
          child: SafeArea(
            child: Column(
              children: [
                if (!_videoFullscreen && (_chromeVisible || _showInspector))
                  _ViewerTopBar(
                    item: item,
                    indexLabel: '${currentIndex + 1} / ${items.length}',
                    canWrite: canWrite,
                    inspectorOpen: _showInspector,
                    onBack: () => context.pop(),
                    onToggleFavorite: canWrite
                        ? () => ref
                              .read(libraryControllerProvider.notifier)
                              .toggleFavorite(item)
                        : null,
                    onToggleInspector: () {
                      if (theme.isCompact) {
                        _openCompactInspector(context, item);
                      } else {
                        setState(() => _showInspector = !_showInspector);
                      }
                    },
                    onDownload: () =>
                        MediaActionsHelper.downloadItems(context, ref, [item]),
                    onShare: () =>
                        MediaActionsHelper.shareItem(context, ref, item),
                    onRename: canWrite
                        ? () => MediaActionsHelper.showRenameDialog(
                            context,
                            ref,
                            item,
                          )
                        : null,
                    onMove: canWrite
                        ? () => MediaActionsHelper.showMoveDialog(
                            context,
                            ref,
                            [item],
                          )
                        : null,
                    onDelete: canWrite
                        ? () => _confirmDelete(context, item)
                        : null,
                  ),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: GestureDetector(
                                onTap: () => setState(
                                  () => _chromeVisible = !_chromeVisible,
                                ),
                                onDoubleTap: _resetZoom,
                                onHorizontalDragEnd: (details) {
                                  final vx = details.primaryVelocity ?? 0;
                                  if (vx < -300 && hasNext) {
                                    _stepItem(items, 1);
                                  } else if (vx > 300 && hasPrev) {
                                    _stepItem(items, -1);
                                  }
                                },
                                child: InteractiveViewer(
                                  transformationController: _zoomController,
                                  minScale: 1.0,
                                  maxScale: 5.0,
                                  child: Center(
                                    child: _buildStageMedia(
                                      context,
                                      snapshot.repository,
                                      item,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (_chromeVisible && !theme.isCompact && hasPrev)
                              Positioned(
                                left: LumesteadSpacing.md,
                                top: 0,
                                bottom: 0,
                                child: Center(
                                  child: LumesteadIconButton(
                                    icon: LumesteadIcons.chevronLeft,
                                    tooltip: 'Previous (Left arrow)',
                                    variant: LumesteadIconButtonVariant.overlay,
                                    onPressed: () => _stepItem(items, -1),
                                  ),
                                ),
                              ),
                            if (_chromeVisible && !theme.isCompact && hasNext)
                              Positioned(
                                right: LumesteadSpacing.md,
                                top: 0,
                                bottom: 0,
                                child: Center(
                                  child: LumesteadIconButton(
                                    icon: LumesteadIcons.chevronRight,
                                    tooltip: 'Next (Right arrow)',
                                    variant: LumesteadIconButtonVariant.overlay,
                                    onPressed: () => _stepItem(items, 1),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_showInspector && !theme.isCompact)
                        Container(
                          width: LumesteadSizes.inspectorPanelWidth,
                          decoration: BoxDecoration(
                            color: colors.surface,
                            border: Border(
                              left: BorderSide(color: colors.hairline),
                            ),
                          ),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(LumesteadSpacing.lg),
                            child: _InspectorContent(
                              item: item,
                              canWrite: canWrite,
                              onDownload: () =>
                                  MediaActionsHelper.downloadItems(
                                    context,
                                    ref,
                                    [item],
                                  ),
                              onShare: () => MediaActionsHelper.shareItem(
                                context,
                                ref,
                                item,
                              ),
                              onRename: canWrite
                                  ? () => MediaActionsHelper.showRenameDialog(
                                      context,
                                      ref,
                                      item,
                                    )
                                  : null,
                              onMove: canWrite
                                  ? () => MediaActionsHelper.showMoveDialog(
                                      context,
                                      ref,
                                      [item],
                                    )
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if ((_chromeVisible || _videoFullscreen) && item.isVideo)
                  _buildVideoControlBar(context, item),
                if (!_videoFullscreen && _chromeVisible && !theme.isCompact)
                  _FilmstripBar(
                    repo: snapshot.repository,
                    items: items,
                    currentId: item.id,
                    onSelect: (id) {
                      setState(() {
                        _currentId = id;
                        _stopPlayback();
                        _resetZoom();
                      });
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStageMedia(
    BuildContext context,
    RepositoryDescriptor repo,
    MediaItem item,
  ) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final ext = item.fileName.split('.').last.toUpperCase();

    if (!item.isVideo) {
      return LumesteadAsyncImage(
        cacheKey: '${item.blobSha}_orig',
        bytesLoader: () async {
          final bytes = await ref.read(
            mediaBytesProvider((repo: repo, item: item, preferredSize: null))
                .future,
          );
          if (mounted &&
              !_enrichedIds.contains(item.id) &&
              (item.exif == null || (item.width == 0 && item.height == 0))) {
            _enrichedIds.add(item.id);
            unawaited(
              ref
                  .read(libraryControllerProvider.notifier)
                  .enrichMetadataFromBytes(item, bytes),
            );
          }
          return bytes;
        },
        fit: BoxFit.contain,
        fallbackLabel: ext == 'HEIC' || ext == 'HEIF'
            ? '$ext preview requires OS native codec'
            : ext,
        fallbackIcon: LumesteadIcons.camera,
      );
    }

    final engine = _videoEngine;
    return Padding(
      padding: EdgeInsets.all(
        _videoFullscreen
            ? 0
            : (theme.isCompact ? LumesteadSpacing.md : LumesteadSpacing.lg),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: _videoFullscreen ? double.infinity : 880,
        ),
        child: ClipRRect(
          borderRadius: _videoFullscreen
              ? BorderRadius.zero
              : LumesteadRadius.mdAll,
          child: AspectRatio(
            aspectRatio: item.aspectRatio > 0 ? item.aspectRatio : 16 / 9,
            child: Container(
              color: colors.surfaceRaised,
              child: engine == null
                  ? const SizedBox.shrink()
                  : ValueListenableBuilder<VideoPlaybackState>(
                      valueListenable: engine.state,
                      builder: (context, vState, _) {
                        if (vState.status == VideoPlaybackStatus.unsupported ||
                            vState.status == VideoPlaybackStatus.error) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(
                                LumesteadSpacing.lg,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LumesteadIcons.film,
                                    size: LumesteadSizes.iconXl,
                                    color: colors.textSecondary,
                                  ),
                                  const SizedBox(height: LumesteadSpacing.sm),
                                  Text(
                                    '${item.fileName} (${item.codec ?? ext})',
                                    style: theme.typography.titleMedium,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: LumesteadSpacing.xs),
                                  Text(
                                    vState.errorMessage ??
                                        'This video codec (${item.codec ?? ext}) is not supported for inline playback here.',
                                    style: theme.typography.caption,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: LumesteadSpacing.md),
                                  LumesteadButton(
                                    label: 'Download original',
                                    leadingIcon: LumesteadIcons.download,
                                    variant: LumesteadButtonVariant.secondary,
                                    onPressed: () =>
                                        MediaActionsHelper.downloadItems(
                                          context,
                                          ref,
                                          [item],
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        final isPlaying =
                            vState.status == VideoPlaybackStatus.playing;
                        return Stack(
                          fit: StackFit.expand,
                          alignment: Alignment.center,
                          children: [
                            engine.buildSurface(fit: BoxFit.contain),
                            if (vState.status == VideoPlaybackStatus.loading)
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: LumesteadSpacing.md,
                                    vertical: LumesteadSpacing.xs,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.overlaySurface,
                                    borderRadius: LumesteadRadius.pillAll,
                                  ),
                                  child: Text(
                                    'Loading ${item.codec ?? ext}…',
                                    style: theme.typography.caption.copyWith(
                                      color: colors.overlayInk,
                                    ),
                                  ),
                                ),
                              ),
                            Positioned(
                              bottom: LumesteadSpacing.md,
                              child: Container(
                                padding: const EdgeInsets.all(
                                  LumesteadSpacing.xs,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.overlaySurface,
                                  borderRadius: LumesteadRadius.pillAll,
                                  border: Border.all(
                                    color: colors.overlayInk.withValues(
                                      alpha: 0.25,
                                    ),
                                  ),
                                ),
                                child: LumesteadIconButton(
                                  icon: isPlaying
                                      ? LumesteadIcons.pause
                                      : LumesteadIcons.play,
                                  tooltip: isPlaying
                                      ? 'Pause clip preview'
                                      : 'Play clip (${item.codec ?? 'H.264 / MP4'})',
                                  variant: LumesteadIconButtonVariant.overlay,
                                  onPressed: _togglePlayback,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoControlBar(BuildContext context, MediaItem item) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final engine = _videoEngine;
    if (engine == null) return const SizedBox.shrink();

    String formatDuration(Duration d) {
      final sec = d.inSeconds.clamp(0, 86400);
      final m = sec ~/ 60;
      final r = sec % 60;
      return '$m:${r.toString().padLeft(2, '0')}';
    }

    return ValueListenableBuilder<VideoPlaybackState>(
      valueListenable: engine.state,
      builder: (context, vState, _) {
        final isPlaying = vState.status == VideoPlaybackStatus.playing;
        final totalDur = vState.duration > Duration.zero
            ? vState.duration
            : Duration(milliseconds: item.durationMs ?? 7000);
        final totalMs = totalDur.inMilliseconds.clamp(1, 86400000);
        final posMs = vState.position.inMilliseconds.clamp(0, totalMs);
        final progress = posMs / totalMs;
        final resW = vState.width > 0 ? vState.width : item.width;
        final resH = vState.height > 0 ? vState.height : item.height;

        return Padding(
          padding: EdgeInsets.fromLTRB(
            theme.isCompact ? LumesteadSpacing.md : LumesteadSpacing.lg,
            0,
            theme.isCompact ? LumesteadSpacing.md : LumesteadSpacing.lg,
            LumesteadSpacing.xs,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: LumesteadSpacing.sm,
                vertical: LumesteadSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: LumesteadRadius.mdAll,
                border: Border.all(color: colors.hairline),
              ),
              child: Row(
                children: [
                  LumesteadIconButton(
                    icon: isPlaying
                        ? LumesteadIcons.pause
                        : LumesteadIcons.play,
                    tooltip: isPlaying ? 'Pause' : 'Play preview',
                    onPressed: _togglePlayback,
                  ),
                  const SizedBox(width: LumesteadSpacing.xs),
                  Text(
                    '${formatDuration(Duration(milliseconds: posMs))} / ${formatDuration(totalDur)}',
                    style: theme.typography.caption,
                  ),
                  const SizedBox(width: LumesteadSpacing.sm),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        void seekAt(Offset localPos) {
                          final ratio = (localPos.dx / constraints.maxWidth)
                              .clamp(0.0, 1.0);
                          unawaited(
                            engine.seek(
                              Duration(milliseconds: (ratio * totalMs).round()),
                            ),
                          );
                        }

                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => seekAt(d.localPosition),
                          onHorizontalDragUpdate: (d) =>
                              seekAt(d.localPosition),
                          child: SizedBox(
                            height: LumesteadSizes.minTouchTarget,
                            child: Center(
                              child: Container(
                                height: 4,
                                decoration: BoxDecoration(
                                  color: colors.surfaceRaised,
                                  borderRadius: LumesteadRadius.pillAll,
                                ),
                                alignment: Alignment.centerLeft,
                                child: FractionallySizedBox(
                                  widthFactor: progress.clamp(0.02, 1.0),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: colors.accentPrimary,
                                      borderRadius: LumesteadRadius.pillAll,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: LumesteadSpacing.xs),
                  if (!theme.isCompact) ...[
                    Text(
                      '${item.codec ?? 'H.264'} · $resW×$resH',
                      style: theme.typography.caption,
                    ),
                    const SizedBox(width: LumesteadSpacing.xs),
                  ],
                  LumesteadButton(
                    label: '${_videoSpeed == 1.0 ? '1' : _videoSpeed}×',
                    variant: LumesteadButtonVariant.ghost,
                    onPressed: _cycleSpeed,
                  ),
                  LumesteadIconButton(
                    icon: _videoMuted
                        ? LumesteadIcons.volumeMuted
                        : LumesteadIcons.volume,
                    tooltip: _videoMuted ? 'Unmute audio' : 'Mute audio',
                    onPressed: _toggleMute,
                  ),
                  LumesteadIconButton(
                    icon: _videoFullscreen
                        ? LumesteadIcons.fullscreenExit
                        : LumesteadIcons.fullscreen,
                    tooltip: _videoFullscreen
                        ? 'Exit fullscreen'
                        : 'Fullscreen video',
                    onPressed: () =>
                        setState(() => _videoFullscreen = !_videoFullscreen),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _openCompactInspector(BuildContext context, MediaItem item) {
    final canWrite = ref.read(storageProvider).capabilities.canWrite;
    showLumesteadSheet<void>(
      context: context,
      title: 'Details & EXIF',
      child: _InspectorContent(
        item: item,
        canWrite: canWrite,
        onDownload: () =>
            MediaActionsHelper.downloadItems(context, ref, [item]),
        onShare: () => MediaActionsHelper.shareItem(context, ref, item),
        onRename: canWrite
            ? () => MediaActionsHelper.showRenameDialog(context, ref, item)
            : null,
        onMove: canWrite
            ? () => MediaActionsHelper.showMoveDialog(context, ref, [item])
            : null,
      ),
    );
  }

  void _confirmDelete(BuildContext context, MediaItem item) {
    MediaActionsHelper.showDeleteDialog(
      context,
      ref,
      [item],
      onDeleted: () {
        if (context.mounted) context.pop();
      },
    );
  }
}

class _ViewerTopBar extends StatelessWidget {
  const _ViewerTopBar({
    required this.item,
    required this.indexLabel,
    required this.canWrite,
    required this.inspectorOpen,
    required this.onBack,
    required this.onToggleFavorite,
    required this.onToggleInspector,
    required this.onDownload,
    required this.onShare,
    this.onRename,
    this.onMove,
    required this.onDelete,
  });

  final MediaItem item;
  final String indexLabel;
  final bool canWrite;
  final bool inspectorOpen;
  final VoidCallback onBack;
  final VoidCallback? onToggleFavorite;
  final VoidCallback onToggleInspector;
  final VoidCallback onDownload;
  final VoidCallback onShare;
  final VoidCallback? onRename;
  final VoidCallback? onMove;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Container(
      height: LumesteadSizes.topToolbarHeight,
      padding: const EdgeInsets.symmetric(horizontal: LumesteadSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.hairline)),
      ),
      child: Row(
        children: [
          LumesteadIconButton(
            icon: LumesteadIcons.back,
            tooltip: 'Back (Esc)',
            onPressed: onBack,
          ),
          const SizedBox(width: LumesteadSpacing.xs),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.titleMedium,
                ),
                Text(
                  '$indexLabel · ${item.width}×${item.height} · ${item.sizeFormatted}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.caption,
                ),
              ],
            ),
          ),
          LumesteadIconButton(
            icon: item.isFavorite
                ? LumesteadIcons.favoritesFilled
                : LumesteadIcons.favorites,
            tooltip: 'Favourite (F)',
            isActive: item.isFavorite,
            activeColor: colors.accentSecondary,
            onPressed: onToggleFavorite,
          ),
          LumesteadIconButton(
            icon: LumesteadIcons.download,
            tooltip: 'Download original',
            onPressed: onDownload,
          ),
          LumesteadIconButton(
            icon: LumesteadIcons.share,
            tooltip: 'Share',
            onPressed: onShare,
          ),
          if (!theme.isCompact && onRename != null)
            LumesteadIconButton(
              icon: LumesteadIcons.edit,
              tooltip: 'Rename',
              onPressed: onRename,
            ),
          if (!theme.isCompact && onMove != null)
            LumesteadIconButton(
              icon: LumesteadIcons.folder,
              tooltip: 'Move to folder',
              onPressed: onMove,
            ),
          LumesteadIconButton(
            icon: LumesteadIcons.info,
            tooltip: 'Info & EXIF (I)',
            isActive: inspectorOpen,
            onPressed: onToggleInspector,
          ),
          if (onDelete != null)
            LumesteadIconButton(
              icon: LumesteadIcons.delete,
              tooltip: 'Delete',
              onPressed: onDelete,
            ),
        ],
      ),
    );
  }
}

class _InspectorContent extends StatelessWidget {
  const _InspectorContent({
    required this.item,
    this.canWrite = false,
    this.onDownload,
    this.onShare,
    this.onRename,
    this.onMove,
  });

  final MediaItem item;
  final bool canWrite;
  final VoidCallback? onDownload;
  final VoidCallback? onShare;
  final VoidCallback? onRename;
  final VoidCallback? onMove;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final exif = item.exif;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('File & Repository', style: theme.typography.titleMedium),
        const SizedBox(height: LumesteadSpacing.sm),
        _MetaRow(label: 'Filename', value: item.fileName),
        _MetaRow(label: 'Path', value: item.path),
        _MetaRow(
          label: 'Dimensions',
          value: item.width > 0 && item.height > 0
              ? '${item.width} × ${item.height} px'
              : 'Unprobed (load original)',
        ),
        _MetaRow(label: 'Size', value: item.sizeFormatted),
        _MetaRow(label: 'Git Blob SHA-1', value: item.blobSha.substring(0, 12)),
        _MetaRow(
          label: 'Captured',
          value: item.capturedAt.toIso8601String().split('T').first,
        ),
        const SizedBox(height: LumesteadSpacing.md),
        Text('Camera & Exposure', style: theme.typography.titleMedium),
        const SizedBox(height: LumesteadSpacing.sm),
        if (exif != null) ...[
          _MetaRow(label: 'Camera', value: exif.cameraDisplay),
          if (exif.lensModel != null)
            _MetaRow(label: 'Lens', value: exif.lensModel!),
          if (exif.exposureDisplay.isNotEmpty)
            _MetaRow(label: 'Exposure', value: exif.exposureDisplay),
          _MetaRow(
            label: 'Location EXIF',
            value: exif.hasGpsLocation ? 'Present' : 'None / Stripped',
          ),
        ] else
          Text(
            'Camera & EXIF tags unavailable or stripped.',
            style: theme.typography.caption,
          ),
        const SizedBox(height: LumesteadSpacing.md),
        Text('Storage Provider', style: theme.typography.titleMedium),
        const SizedBox(height: LumesteadSpacing.sm),
        _MetaRow(
          label: 'Provider',
          value: item.isGoogleDrive ? 'Google Drive' : 'GitHub',
        ),
        if (item.accountLabel != null)
          _MetaRow(label: 'Account', value: item.accountLabel!),
        if (item.webViewUrl != null) ...[
          const SizedBox(height: LumesteadSpacing.xs),
          LumesteadButton(
            label: item.isGoogleDrive
                ? 'Open original in Drive'
                : 'Open on GitHub',
            leadingIcon: LumesteadIcons.publicGlobe,
            variant: LumesteadButtonVariant.secondary,
            onPressed: () => launchUrl(
              Uri.parse(item.webViewUrl!),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ],
        if (item.license != null) ...[
          const SizedBox(height: LumesteadSpacing.md),
          Text('Attribution', style: theme.typography.titleMedium),
          const SizedBox(height: LumesteadSpacing.sm),
          _MetaRow(label: 'Licence', value: item.license!),
          if (item.author != null)
            _MetaRow(label: 'Author', value: item.author!),
        ],
        if (onDownload != null ||
            onShare != null ||
            (canWrite && (onRename != null || onMove != null))) ...[
          const SizedBox(height: LumesteadSpacing.md),
          Text('Actions', style: theme.typography.titleMedium),
          const SizedBox(height: LumesteadSpacing.xs),
          Wrap(
            spacing: LumesteadSpacing.xs,
            runSpacing: LumesteadSpacing.xs,
            children: [
              if (onDownload != null)
                LumesteadButton(
                  label: 'Download',
                  leadingIcon: LumesteadIcons.download,
                  variant: LumesteadButtonVariant.secondary,
                  onPressed: onDownload,
                ),
              if (onShare != null)
                LumesteadButton(
                  label: 'Share',
                  leadingIcon: LumesteadIcons.share,
                  variant: LumesteadButtonVariant.secondary,
                  onPressed: onShare,
                ),
              if (canWrite && onRename != null)
                LumesteadButton(
                  label: 'Rename',
                  leadingIcon: LumesteadIcons.edit,
                  variant: LumesteadButtonVariant.secondary,
                  onPressed: onRename,
                ),
              if (canWrite && onMove != null)
                LumesteadButton(
                  label: 'Move',
                  leadingIcon: LumesteadIcons.folder,
                  variant: LumesteadButtonVariant.secondary,
                  onPressed: onMove,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: LumesteadSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(label, style: theme.typography.caption),
          ),
          Expanded(child: Text(value, style: theme.typography.bodyMedium)),
        ],
      ),
    );
  }
}

class _FilmstripBar extends ConsumerWidget {
  const _FilmstripBar({
    required this.repo,
    required this.items,
    required this.currentId,
    required this.onSelect,
  });

  final RepositoryDescriptor repo;
  final List<MediaItem> items;
  final String currentId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = LumesteadTheme.of(context).colors;
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(
        horizontal: LumesteadSpacing.md,
        vertical: LumesteadSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.hairline)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: LumesteadSpacing.xs),
        itemBuilder: (context, index) {
          final item = items[index];
          final active = item.id == currentId;
          return GestureDetector(
            onTap: () => onSelect(item.id),
            child: Container(
              width: 52,
              decoration: BoxDecoration(
                borderRadius: LumesteadRadius.xsAll,
                border: Border.all(
                  color: active ? colors.accentPrimary : colors.hairline,
                  width: active ? 2 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: LumesteadRadius.xsAll,
                child: item.isVideo
                    ? Container(
                        color: colors.surfaceRaised,
                        child: Icon(
                          LumesteadIcons.film,
                          size: LumesteadSizes.iconSm,
                          color: colors.textSecondary,
                        ),
                      )
                    : LumesteadAsyncImage(
                        cacheKey: '${item.blobSha}_120',
                        bytesLoader: () => ref.read(
                          mediaBytesProvider((
                            repo: repo,
                            item: item,
                            preferredSize: ThumbnailSize.grid256,
                          )).future,
                        ),
                        decodeWidthPx: 120,
                        fallbackIcon: LumesteadIcons.camera,
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}
