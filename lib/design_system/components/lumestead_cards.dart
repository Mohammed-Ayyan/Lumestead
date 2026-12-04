import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../../domain/models/album.dart';
import '../../domain/models/media_item.dart';
import '../icons/lumestead_icons.dart';
import '../theme/lumestead_theme.dart';
import '../tokens/lumestead_motion.dart';
import '../tokens/lumestead_spacing.dart';
import 'lumestead_button.dart';
import 'lumestead_icon_button.dart';

typedef LumesteadBytesLoader = Future<Uint8List> Function();

/// Loads raw or resized image bytes asynchronously with display-size memory decoding
/// (`ResizeImage`), smooth reveal, and clean fallback for unsupported containers (e.g. HEIC on Web/Win).
class LumesteadAsyncImage extends StatefulWidget {
  const LumesteadAsyncImage({
    super.key,
    required this.cacheKey,
    required this.bytesLoader,
    this.decodeWidthPx,
    this.fit = BoxFit.cover,
    this.fallbackLabel,
    this.fallbackIcon = LumesteadIcons.library,
  });

  final String cacheKey;
  final LumesteadBytesLoader bytesLoader;
  final int? decodeWidthPx;
  final BoxFit fit;
  final String? fallbackLabel;
  final IconData fallbackIcon;

  @override
  State<LumesteadAsyncImage> createState() => _LumesteadAsyncImageState();
}

class _LumesteadAsyncImageState extends State<LumesteadAsyncImage> {
  Future<Uint8List>? _future;
  Uint8List? _resolved;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _startLoad();
  }

  @override
  void didUpdateWidget(LumesteadAsyncImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cacheKey != widget.cacheKey) {
      _resolved = null;
      _error = null;
      _startLoad();
    }
  }

  void _startLoad() {
    final fut = widget.bytesLoader();
    _future = fut;
    fut
        .then((bytes) {
          if (!mounted || _future != fut) return;
          setState(() => _resolved = bytes);
        })
        .catchError((Object err) {
          if (!mounted || _future != fut) return;
          setState(() => _error = err);
        });
  }

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    if (_error != null || (_resolved != null && _resolved!.isEmpty)) {
      return _buildFallback(context);
    }

    final bytes = _resolved;
    if (bytes == null) {
      return Container(color: colors.surfaceRaised);
    }

    final ImageProvider provider = widget.decodeWidthPx != null
        ? ResizeImage(MemoryImage(bytes), width: widget.decodeWidthPx)
        : MemoryImage(bytes);

    return Image(
      image: provider,
      fit: widget.fit,
      filterQuality: widget.decodeWidthPx == null
          ? FilterQuality.high
          : FilterQuality.medium,
      frameBuilder: (context, child, frame, wasSync) {
        if (wasSync) return child;
        return AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: LumesteadMotion.effectiveDuration(
            context,
            LumesteadMotion.normal,
          ),
          curve: LumesteadMotion.decelerate,
          child: child,
        );
      },
      errorBuilder: (_, _, _) => _buildFallback(context),
    );
  }

  Widget _buildFallback(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Container(
      color: colors.surfaceRaised,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              widget.fallbackIcon,
              size: LumesteadSizes.iconMd,
              color: colors.textSecondary,
            ),
            if (widget.fallbackLabel != null &&
                widget.fallbackLabel!.isNotEmpty) ...[
              const SizedBox(height: LumesteadSpacing.xxs),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: LumesteadSpacing.xs,
                ),
                child: Text(
                  widget.fallbackLabel!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.micro.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Editorial photo/video tile supporting hover actions, multi-select state,
/// keyboard focus highlight, video duration badge, and display-size decoding.
class LumesteadMediaTile extends StatefulWidget {
  const LumesteadMediaTile({
    super.key,
    required this.item,
    required this.onOpen,
    this.bytesLoader,
    this.onToggleFavorite,
    this.onToggleSelect,
    this.onSecondaryTap,
    this.isSelected = false,
    this.selectionMode = false,
    this.decodeWidthPx = 420,
  });

  final MediaItem item;
  final VoidCallback onOpen;
  final LumesteadBytesLoader? bytesLoader;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onToggleSelect;
  final ValueChanged<Offset>? onSecondaryTap;
  final bool isSelected;
  final bool selectionMode;
  final int decodeWidthPx;

  @override
  State<LumesteadMediaTile> createState() => _LumesteadMediaTileState();
}

class _LumesteadMediaTileState extends State<LumesteadMediaTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final duration = LumesteadMotion.effectiveDuration(
      context,
      LumesteadMotion.fast,
    );
    final ext = widget.item.fileName.split('.').last.toUpperCase();

    return Semantics(
      button: true,
      selected: widget.isSelected,
      label:
          '${widget.item.isVideo ? 'Video' : 'Photo'}: ${widget.item.title}${widget.item.isFavorite ? ', favourited' : ''}',
      child: FocusableActionDetector(
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (widget.selectionMode && widget.onToggleSelect != null) {
                widget.onToggleSelect!();
              } else {
                widget.onOpen();
              }
              return null;
            },
          ),
        },
        child: GestureDetector(
          onTap: () {
            if (widget.selectionMode && widget.onToggleSelect != null) {
              widget.onToggleSelect!();
            } else {
              widget.onOpen();
            }
          },
          onLongPress: widget.onToggleSelect,
          onSecondaryTapUp: widget.onSecondaryTap == null
              ? null
              : (d) => widget.onSecondaryTap!(d.globalPosition),
          child: AnimatedContainer(
            duration: duration,
            curve: LumesteadMotion.standard,
            padding: EdgeInsets.all(widget.isSelected ? 3 : 0),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? colors.accentPrimarySubtle
                  : colors.surface,
              borderRadius: LumesteadRadius.gridTileAll,
              border: Border.all(
                color: _focused
                    ? colors.focusRing
                    : (widget.isSelected
                          ? colors.accentPrimary
                          : (_hovered
                                ? colors.hairline
                                : colors.background.withValues(alpha: 0))),
                width: _focused || widget.isSelected
                    ? LumesteadSizes.focusRingWidth
                    : LumesteadSizes.borderHairline,
              ),
            ),
            child: ClipRRect(
              borderRadius: LumesteadRadius.gridTileAll,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(color: colors.surfaceRaised),
                  if (widget.bytesLoader != null && !widget.item.isVideo)
                    LumesteadAsyncImage(
                      cacheKey:
                          '${widget.item.blobSha}_${widget.decodeWidthPx}',
                      bytesLoader: widget.bytesLoader!,
                      decodeWidthPx: widget.decodeWidthPx,
                      fallbackLabel: ext,
                      fallbackIcon: LumesteadIcons.camera,
                    )
                  else if (widget.item.isVideo)
                    Container(
                      color: colors.surfaceRaised,
                      child: Center(
                        child: Icon(
                          LumesteadIcons.film,
                          size: LumesteadSizes.iconLg,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  // Subtle edge scrim only for hover, video, or selection contrast
                  if (widget.item.isVideo ||
                      _hovered ||
                      widget.item.isFavorite ||
                      widget.isSelected)
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              colors.overlaySurface.withValues(
                                alpha: _hovered ? 0.36 : 0.16,
                              ),
                              colors.background.withValues(alpha: 0),
                              colors.overlaySurface.withValues(
                                alpha: _hovered
                                    ? 0.56
                                    : (widget.item.isVideo ? 0.36 : 0.14),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  // Subtle center play badge on hovered video items
                  if (widget.item.isVideo && _hovered && !widget.selectionMode)
                    Center(
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: colors.overlaySurface,
                          borderRadius: LumesteadRadius.pillAll,
                          border: Border.all(
                            color: colors.overlayInk.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Icon(
                          LumesteadIcons.play,
                          size: LumesteadSizes.iconMd,
                          color: colors.overlayInk,
                        ),
                      ),
                    ),
                  // Top-left selection indicator (invisible 48x48 target)
                  if (widget.selectionMode || _hovered || widget.isSelected)
                    Positioned(
                      top: 0,
                      left: 0,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onToggleSelect,
                        child: SizedBox(
                          width: LumesteadSizes.minTouchTarget,
                          height: LumesteadSizes.minTouchTarget,
                          child: Center(
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: widget.isSelected
                                    ? colors.accentPrimary
                                    : colors.overlaySurface,
                                borderRadius: LumesteadRadius.pillAll,
                                border: Border.all(
                                  color: widget.isSelected
                                      ? colors.accentPrimary
                                      : colors.overlayInk,
                                  width: 1.5,
                                ),
                              ),
                              child: widget.isSelected
                                  ? Icon(
                                      LumesteadIcons.check,
                                      size: 13,
                                      color: colors.accentPrimaryInk,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Top-right quiet favourite indicator (48x48 hit box, clean glyph at rest)
                  if ((_hovered || widget.item.isFavorite) &&
                      widget.onToggleFavorite != null)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Semantics(
                        button: true,
                        label: widget.item.isFavorite
                            ? 'Remove from favourites'
                            : 'Favourite',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: widget.onToggleFavorite,
                          child: SizedBox(
                            width: LumesteadSizes.minTouchTarget,
                            height: LumesteadSizes.minTouchTarget,
                            child: Center(
                              child: AnimatedContainer(
                                duration: duration,
                                width: _hovered ? 28 : 22,
                                height: _hovered ? 28 : 22,
                                decoration: BoxDecoration(
                                  color: _hovered
                                      ? colors.overlaySurface
                                      : (widget.item.isFavorite
                                            ? colors.overlaySurface.withValues(
                                                alpha: 0.62,
                                              )
                                            : colors.background.withValues(
                                                alpha: 0,
                                              )),
                                  borderRadius: LumesteadRadius.pillAll,
                                ),
                                child: Icon(
                                  widget.item.isFavorite
                                      ? LumesteadIcons.favoritesFilled
                                      : LumesteadIcons.favorites,
                                  size: _hovered ? 16 : 13,
                                  color: widget.item.isFavorite
                                      ? colors.accentSecondary
                                      : colors.overlayInk,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Bottom-left quiet caption on hover
                  if (_hovered && !widget.selectionMode)
                    Positioned(
                      left: LumesteadSpacing.xs,
                      right: widget.item.isVideo ? 68 : LumesteadSpacing.xs,
                      bottom: LumesteadSpacing.xs,
                      child: Text(
                        widget.item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.micro.copyWith(
                          color: colors.overlayInk,
                        ),
                      ),
                    ),
                  // Bottom-right video duration pill
                  if (widget.item.isVideo)
                    Positioned(
                      bottom: LumesteadSpacing.xs,
                      right: LumesteadSpacing.xs,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.overlaySurface,
                          borderRadius: LumesteadRadius.pillAll,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LumesteadIcons.play,
                              size: 11,
                              color: colors.overlayInk,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              widget.item.durationFormatted,
                              style: theme.typography.micro.copyWith(
                                color: colors.overlayInk,
                              ),
                            ),
                          ],
                        ),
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

/// Editorial album card with cover preview, kind badge, and item count.
class LumesteadAlbumCard extends StatefulWidget {
  const LumesteadAlbumCard({
    super.key,
    required this.album,
    required this.itemCount,
    required this.coverItem,
    required this.onTap,
    this.coverBytesLoader,
  });

  final Album album;
  final int itemCount;
  final MediaItem? coverItem;
  final VoidCallback onTap;
  final LumesteadBytesLoader? coverBytesLoader;

  @override
  State<LumesteadAlbumCard> createState() => _LumesteadAlbumCardState();
}

class _LumesteadAlbumCardState extends State<LumesteadAlbumCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final cover = widget.coverItem;

    return Semantics(
      button: true,
      label: 'Album ${widget.album.name}, ${widget.itemCount} items',
      child: FocusableActionDetector(
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AnimatedContainer(
                  duration: LumesteadMotion.effectiveDuration(
                    context,
                    LumesteadMotion.fast,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceRaised,
                    borderRadius: LumesteadRadius.mdAll,
                    border: Border.all(
                      color: _focused
                          ? colors.focusRing
                          : (_hovered ? colors.textSecondary : colors.hairline),
                      width: _focused
                          ? LumesteadSizes.focusRingWidth
                          : LumesteadSizes.borderHairline,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: LumesteadRadius.mdAll,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (cover != null &&
                            !cover.isVideo &&
                            widget.coverBytesLoader != null)
                          LumesteadAsyncImage(
                            cacheKey: '${cover.blobSha}_480',
                            bytesLoader: widget.coverBytesLoader!,
                            decodeWidthPx: 480,
                            fallbackIcon: LumesteadIcons.albums,
                          )
                        else
                          Center(
                            child: Icon(
                              LumesteadIcons.albums,
                              size: LumesteadSizes.iconXl,
                              color: colors.textSecondary,
                            ),
                          ),
                        if (widget.album.kind != AlbumKind.curated)
                          Positioned(
                            top: LumesteadSpacing.xs,
                            left: LumesteadSpacing.xs,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: LumesteadSpacing.xs,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colors.overlaySurface,
                                borderRadius: LumesteadRadius.pillAll,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    widget.album.kind == AlbumKind.smart
                                        ? LumesteadIcons.smartAlbum
                                        : LumesteadIcons.folder,
                                    size: 12,
                                    color: colors.overlayInk,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    widget.album.kind == AlbumKind.smart
                                        ? 'SMART'
                                        : 'FOLDER',
                                    style: theme.typography.micro.copyWith(
                                      color: colors.overlayInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: LumesteadSpacing.xs),
              Text(
                widget.album.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.typography.titleMedium,
              ),
              Text(
                '${widget.itemCount} ${widget.itemCount == 1 ? 'item' : 'items'}',
                style: theme.typography.caption,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Contextual multi-selection bar docked at the bottom when items are selected.
class LumesteadSelectionBar extends StatelessWidget {
  const LumesteadSelectionBar({
    super.key,
    required this.selectedCount,
    required this.onClear,
    required this.onFavoriteSelected,
    required this.onAddToAlbum,
    required this.onDeleteSelected,
    required this.canWrite,
    this.onMoveSelected,
    this.onRenameSelected,
    this.onDownloadSelected,
    this.onShareSelected,
  });

  final int selectedCount;
  final VoidCallback onClear;
  final VoidCallback onFavoriteSelected;
  final VoidCallback onAddToAlbum;
  final VoidCallback onDeleteSelected;
  final bool canWrite;
  final VoidCallback? onMoveSelected;
  final VoidCallback? onRenameSelected;
  final VoidCallback? onDownloadSelected;
  final VoidCallback? onShareSelected;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LumesteadSpacing.md,
        vertical: LumesteadSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        borderRadius: LumesteadRadius.lgAll,
        border: Border.all(color: colors.hairline),
      ),
      child: Wrap(
        spacing: LumesteadSpacing.sm,
        runSpacing: LumesteadSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('$selectedCount selected', style: theme.typography.titleMedium),
          LumesteadButton(
            label: 'Favourite',
            leadingIcon: LumesteadIcons.favorites,
            variant: LumesteadButtonVariant.secondary,
            onPressed: canWrite ? onFavoriteSelected : null,
          ),
          LumesteadButton(
            label: 'Add to album',
            leadingIcon: LumesteadIcons.albums,
            variant: LumesteadButtonVariant.secondary,
            onPressed: canWrite ? onAddToAlbum : null,
          ),
          if (onMoveSelected != null)
            LumesteadButton(
              label: 'Move',
              leadingIcon: LumesteadIcons.folder,
              variant: LumesteadButtonVariant.secondary,
              onPressed: canWrite ? onMoveSelected : null,
            ),
          if (onRenameSelected != null && selectedCount == 1)
            LumesteadButton(
              label: 'Rename',
              leadingIcon: LumesteadIcons.edit,
              variant: LumesteadButtonVariant.secondary,
              onPressed: canWrite ? onRenameSelected : null,
            ),
          if (onDownloadSelected != null)
            LumesteadButton(
              label: 'Download',
              leadingIcon: LumesteadIcons.download,
              variant: LumesteadButtonVariant.secondary,
              onPressed: onDownloadSelected,
            ),
          if (onShareSelected != null && selectedCount == 1)
            LumesteadButton(
              label: 'Share',
              leadingIcon: LumesteadIcons.share,
              variant: LumesteadButtonVariant.secondary,
              onPressed: onShareSelected,
            ),
          LumesteadButton(
            label: 'Delete',
            leadingIcon: LumesteadIcons.delete,
            variant: LumesteadButtonVariant.danger,
            onPressed: canWrite ? onDeleteSelected : null,
          ),
          LumesteadIconButton(
            icon: LumesteadIcons.close,
            tooltip: 'Clear selection',
            onPressed: onClear,
          ),
        ],
      ),
    );
  }
}

/// Upload queue row displaying file metadata, progress bar, and retry/cancel.
class LumesteadUploadRow extends StatelessWidget {
  const LumesteadUploadRow({
    super.key,
    required this.fileName,
    required this.sizeLabel,
    required this.statusLabel,
    required this.progress,
    this.isError = false,
    this.isDuplicate = false,
    this.onRetry,
    this.onCancel,
  });

  final String fileName;
  final String sizeLabel;
  final String statusLabel;
  final double progress;
  final bool isError;
  final bool isDuplicate;
  final VoidCallback? onRetry;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final barColor = isError
        ? colors.danger
        : (isDuplicate ? colors.accentSecondary : colors.accentPrimary);

    return Container(
      padding: const EdgeInsets.all(LumesteadSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: LumesteadRadius.mdAll,
        border: Border.all(color: isError ? colors.danger : colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.typography.labelMedium,
                    ),
                    Text(
                      '$sizeLabel · $statusLabel',
                      style: theme.typography.caption.copyWith(
                        color: isError ? colors.danger : colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (isError && onRetry != null)
                LumesteadIconButton(
                  icon: LumesteadIcons.refresh,
                  tooltip: 'Retry upload',
                  onPressed: onRetry,
                ),
              if (onCancel != null)
                LumesteadIconButton(
                  icon: LumesteadIcons.close,
                  tooltip: 'Cancel upload',
                  onPressed: onCancel,
                ),
            ],
          ),
          const SizedBox(height: LumesteadSpacing.xs),
          ClipRRect(
            borderRadius: LumesteadRadius.pillAll,
            child: Container(
              height: 4,
              color: colors.surfaceRaised,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress.clamp(0.0, 1.0),
                  child: Container(color: barColor),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
