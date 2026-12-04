import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_icon_button.dart';
import '../../design_system/components/lumestead_state_view.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';
import '../../domain/models/media_item.dart';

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
  bool _videoPlaying = false;

  @override
  void initState() {
    super.initState();
    _currentId = widget.mediaId;
  }

  @override
  void dispose() {
    _zoomController.dispose();
    super.dispose();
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
        _videoPlaying = false;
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

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => context.pop(),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _stepItem(items, -1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _stepItem(items, 1),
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
                  onDownload: () {
                    ref
                        .read(toastQueueProvider.notifier)
                        .show(
                          'Prepared ${item.fileName} (${item.sizeFormatted})',
                          tone: LumesteadToastTone.info,
                        );
                  },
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
                                    child: _buildStageMedia(context, item),
                                  ),
                                ),
                              ),
                            ),
                            if (!theme.isCompact && hasPrev)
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
                            if (!theme.isCompact && hasNext)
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
                            child: _InspectorContent(item: item),
                          ),
                        ),
                    ],
                  ),
                ),
                if (!theme.isCompact)
                  _FilmstripBar(
                    items: items,
                    currentId: item.id,
                    onSelect: (id) {
                      setState(() {
                        _currentId = id;
                        _videoPlaying = false;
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

  Widget _buildStageMedia(BuildContext context, MediaItem item) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final asset = item.isVideo
        ? item.bundledPosterAssetPath
        : item.bundledAssetPath;

    if (!item.isVideo) {
      return asset == null
          ? const SizedBox.shrink()
          : Image.asset(
              asset,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
            );
    }

    return Padding(
      padding: const EdgeInsets.all(LumesteadSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ClipRRect(
              borderRadius: LumesteadRadius.mdAll,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (asset != null) Image.asset(asset, fit: BoxFit.contain),
                  Container(
                    padding: const EdgeInsets.all(LumesteadSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.overlaySurface,
                      borderRadius: LumesteadRadius.pillAll,
                    ),
                    child: LumesteadIconButton(
                      icon: _videoPlaying
                          ? LumesteadIcons.pause
                          : LumesteadIcons.play,
                      tooltip: _videoPlaying
                          ? 'Pause clip preview'
                          : 'Play clip (${item.codec ?? 'H.264 / MP4'})',
                      variant: LumesteadIconButtonVariant.overlay,
                      onPressed: () {
                        setState(() => _videoPlaying = !_videoPlaying);
                        ref
                            .read(toastQueueProvider.notifier)
                            .show(
                              'Hardware `media_kit` playback attaches in Phase 3; showing ${item.durationFormatted} poster preview.',
                            );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: LumesteadSpacing.sm),
          Text(
            '${item.codec ?? 'H.264 / MP4'} · ${item.durationFormatted} · ${item.width}×${item.height}',
            style: theme.typography.caption,
          ),
        ],
      ),
    );
  }

  void _openCompactInspector(BuildContext context, MediaItem item) {
    showLumesteadSheet<void>(
      context: context,
      title: 'Details & EXIF',
      child: _InspectorContent(item: item),
    );
  }

  void _confirmDelete(BuildContext context, MediaItem item) {
    final theme = LumesteadTheme.of(context);
    showLumesteadDialog<void>(
      context: context,
      title: 'Delete ${item.fileName}?',
      body: Text(
        'Removes `${item.path}` from the current branch. Older Git history commits retain previous blobs.',
        style: theme.typography.bodyMedium,
      ),
      actions: [
        LumesteadButton(
          label: 'Cancel',
          variant: LumesteadButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        LumesteadButton(
          label: 'Delete',
          variant: LumesteadButtonVariant.danger,
          onPressed: () async {
            Navigator.of(context).pop();
            await ref.read(libraryControllerProvider.notifier).deleteByIds({
              item.id,
            });
            if (context.mounted) context.pop();
          },
        ),
      ],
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
  const _InspectorContent({required this.item});

  final MediaItem item;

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
          value: '${item.width} × ${item.height} px',
        ),
        _MetaRow(label: 'Size', value: item.sizeFormatted),
        _MetaRow(label: 'Git Blob SHA-1', value: item.blobSha.substring(0, 12)),
        _MetaRow(
          label: 'Captured',
          value: item.capturedAt.toIso8601String().split('T').first,
        ),
        if (exif != null) ...[
          const SizedBox(height: LumesteadSpacing.md),
          Text('Camera & Exposure', style: theme.typography.titleMedium),
          const SizedBox(height: LumesteadSpacing.sm),
          _MetaRow(label: 'Camera', value: exif.cameraDisplay),
          if (exif.lensModel != null)
            _MetaRow(label: 'Lens', value: exif.lensModel!),
          if (exif.exposureDisplay.isNotEmpty)
            _MetaRow(label: 'Exposure', value: exif.exposureDisplay),
          _MetaRow(
            label: 'Location EXIF',
            value: exif.hasGpsLocation ? 'Present' : 'None / Stripped',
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

class _FilmstripBar extends StatelessWidget {
  const _FilmstripBar({
    required this.items,
    required this.currentId,
    required this.onSelect,
  });

  final List<MediaItem> items;
  final String currentId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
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
          final asset = item.isVideo
              ? item.bundledPosterAssetPath
              : item.bundledAssetPath;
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
                child: asset != null
                    ? Image(
                        image: ResizeImage(AssetImage(asset), width: 120),
                        fit: BoxFit.cover,
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          );
        },
      ),
    );
  }
}
