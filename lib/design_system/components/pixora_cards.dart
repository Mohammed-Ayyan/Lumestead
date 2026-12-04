import 'package:flutter/widgets.dart';

import '../../domain/models/album.dart';
import '../../domain/models/media_item.dart';
import '../icons/pixora_icons.dart';
import '../theme/pixora_theme.dart';
import '../tokens/pixora_motion.dart';
import '../tokens/pixora_spacing.dart';
import 'pixora_button.dart';
import 'pixora_icon_button.dart';

/// Editorial photo/video tile supporting hover actions, multi-select state,
/// keyboard focus highlight, video duration badge, and display-size decoding.
class PixoraMediaTile extends StatefulWidget {
  const PixoraMediaTile({
    super.key,
    required this.item,
    required this.onOpen,
    this.onToggleFavorite,
    this.onToggleSelect,
    this.onSecondaryTap,
    this.isSelected = false,
    this.selectionMode = false,
    this.decodeWidthPx = 420,
  });

  final MediaItem item;
  final VoidCallback onOpen;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onToggleSelect;
  final ValueChanged<Offset>? onSecondaryTap;
  final bool isSelected;
  final bool selectionMode;
  final int decodeWidthPx;

  @override
  State<PixoraMediaTile> createState() => _PixoraMediaTileState();
}

class _PixoraMediaTileState extends State<PixoraMediaTile> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    final duration = PixoraMotion.effectiveDuration(context, PixoraMotion.fast);

    final assetPath = widget.item.isVideo
        ? widget.item.bundledPosterAssetPath
        : widget.item.bundledAssetPath;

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
            curve: PixoraMotion.standard,
            padding: EdgeInsets.all(widget.isSelected ? 4 : 0),
            decoration: BoxDecoration(
              color: widget.isSelected
                  ? colors.accentPrimarySubtle
                  : colors.surface,
              borderRadius: PixoraRadius.smAll,
              border: Border.all(
                color: _focused
                    ? colors.focusRing
                    : (widget.isSelected
                          ? colors.accentPrimary
                          : colors.hairline),
                width: _focused || widget.isSelected
                    ? PixoraSizes.focusRingWidth
                    : PixoraSizes.borderHairline,
              ),
            ),
            child: ClipRRect(
              borderRadius: PixoraRadius.xsAll,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(color: colors.surfaceRaised),
                  if (assetPath != null)
                    Image(
                      image: ResizeImage(
                        AssetImage(assetPath),
                        width: widget.decodeWidthPx,
                      ),
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                      frameBuilder: (context, child, frame, wasSync) {
                        if (wasSync) return child;
                        return AnimatedOpacity(
                          opacity: frame == null ? 0 : 1,
                          duration: PixoraMotion.effectiveDuration(
                            context,
                            PixoraMotion.normal,
                          ),
                          curve: PixoraMotion.decelerate,
                          child: child,
                        );
                      },
                      errorBuilder: (_, _, _) => Center(
                        child: Icon(
                          PixoraIcons.error,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  // Subtle bottom scrim only when badges or hover chrome show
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
                              colors.overlaySurface.withValues(alpha: 0.25),
                              colors.background.withValues(alpha: 0),
                              colors.overlaySurface.withValues(alpha: 0.45),
                            ],
                          ),
                        ),
                      ),
                    ),
                  // Top-left selection indicator
                  if (widget.selectionMode || _hovered || widget.isSelected)
                    Positioned(
                      top: 0,
                      left: 0,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onToggleSelect,
                        child: SizedBox(
                          width: PixoraSizes.minTouchTarget,
                          height: PixoraSizes.minTouchTarget,
                          child: Center(
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: widget.isSelected
                                    ? colors.accentPrimary
                                    : colors.overlaySurface,
                                borderRadius: PixoraRadius.pillAll,
                                border: Border.all(
                                  color: widget.isSelected
                                      ? colors.accentPrimary
                                      : colors.overlayInk,
                                  width: 1.5,
                                ),
                              ),
                              child: widget.isSelected
                                  ? Icon(
                                      PixoraIcons.check,
                                      size: 14,
                                      color: colors.accentPrimaryInk,
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Top-right quick favourite action
                  if ((_hovered || widget.item.isFavorite) &&
                      widget.onToggleFavorite != null)
                    Positioned(
                      top: 2,
                      right: 2,
                      child: PixoraIconButton(
                        icon: widget.item.isFavorite
                            ? PixoraIcons.favoritesFilled
                            : PixoraIcons.favorites,
                        tooltip: widget.item.isFavorite
                            ? 'Remove from favourites'
                            : 'Favourite',
                        variant: PixoraIconButtonVariant.overlay,
                        isActive: widget.item.isFavorite,
                        activeColor: colors.accentSecondary,
                        onPressed: widget.onToggleFavorite,
                      ),
                    ),
                  // Bottom-right video duration pill
                  if (widget.item.isVideo)
                    Positioned(
                      bottom: PixoraSpacing.xs,
                      right: PixoraSpacing.xs,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: PixoraSpacing.xs,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.overlaySurface,
                          borderRadius: PixoraRadius.pillAll,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              PixoraIcons.play,
                              size: 13,
                              color: colors.overlayInk,
                            ),
                            const SizedBox(width: 2),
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
class PixoraAlbumCard extends StatefulWidget {
  const PixoraAlbumCard({
    super.key,
    required this.album,
    required this.itemCount,
    required this.coverItem,
    required this.onTap,
  });

  final Album album;
  final int itemCount;
  final MediaItem? coverItem;
  final VoidCallback onTap;

  @override
  State<PixoraAlbumCard> createState() => _PixoraAlbumCardState();
}

class _PixoraAlbumCardState extends State<PixoraAlbumCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    final coverPath = widget.coverItem?.isVideo == true
        ? widget.coverItem?.bundledPosterAssetPath
        : widget.coverItem?.bundledAssetPath;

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
                  duration: PixoraMotion.effectiveDuration(
                    context,
                    PixoraMotion.fast,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceRaised,
                    borderRadius: PixoraRadius.mdAll,
                    border: Border.all(
                      color: _focused
                          ? colors.focusRing
                          : (_hovered ? colors.textSecondary : colors.hairline),
                      width: _focused
                          ? PixoraSizes.focusRingWidth
                          : PixoraSizes.borderHairline,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: PixoraRadius.mdAll,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (coverPath != null)
                          Image(
                            image: ResizeImage(
                              AssetImage(coverPath),
                              width: 480,
                            ),
                            fit: BoxFit.cover,
                          )
                        else
                          Center(
                            child: Icon(
                              PixoraIcons.albums,
                              size: PixoraSizes.iconXl,
                              color: colors.textSecondary,
                            ),
                          ),
                        if (widget.album.kind != AlbumKind.curated)
                          Positioned(
                            top: PixoraSpacing.xs,
                            left: PixoraSpacing.xs,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: PixoraSpacing.xs,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colors.overlaySurface,
                                borderRadius: PixoraRadius.pillAll,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    widget.album.kind == AlbumKind.smart
                                        ? PixoraIcons.smartAlbum
                                        : PixoraIcons.folder,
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
              const SizedBox(height: PixoraSpacing.xs),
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
class PixoraSelectionBar extends StatelessWidget {
  const PixoraSelectionBar({
    super.key,
    required this.selectedCount,
    required this.onClear,
    required this.onFavoriteSelected,
    required this.onAddToAlbum,
    required this.onDeleteSelected,
    required this.canWrite,
  });

  final int selectedCount;
  final VoidCallback onClear;
  final VoidCallback onFavoriteSelected;
  final VoidCallback onAddToAlbum;
  final VoidCallback onDeleteSelected;
  final bool canWrite;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: PixoraSpacing.md,
        vertical: PixoraSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        borderRadius: PixoraRadius.lgAll,
        border: Border.all(color: colors.hairline),
      ),
      child: Wrap(
        spacing: PixoraSpacing.sm,
        runSpacing: PixoraSpacing.xs,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('$selectedCount selected', style: theme.typography.titleMedium),
          PixoraButton(
            label: 'Favourite',
            leadingIcon: PixoraIcons.favorites,
            variant: PixoraButtonVariant.secondary,
            onPressed: canWrite ? onFavoriteSelected : null,
          ),
          PixoraButton(
            label: 'Add to album',
            leadingIcon: PixoraIcons.albums,
            variant: PixoraButtonVariant.secondary,
            onPressed: canWrite ? onAddToAlbum : null,
          ),
          PixoraButton(
            label: 'Delete',
            leadingIcon: PixoraIcons.delete,
            variant: PixoraButtonVariant.danger,
            onPressed: canWrite ? onDeleteSelected : null,
          ),
          PixoraIconButton(
            icon: PixoraIcons.close,
            tooltip: 'Clear selection',
            onPressed: onClear,
          ),
        ],
      ),
    );
  }
}

/// Upload queue row displaying file metadata, progress bar, and retry/cancel.
class PixoraUploadRow extends StatelessWidget {
  const PixoraUploadRow({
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
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    final barColor = isError
        ? colors.danger
        : (isDuplicate ? colors.accentSecondary : colors.accentPrimary);

    return Container(
      padding: const EdgeInsets.all(PixoraSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: PixoraRadius.mdAll,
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
                PixoraIconButton(
                  icon: PixoraIcons.refresh,
                  tooltip: 'Retry upload',
                  onPressed: onRetry,
                ),
              if (onCancel != null)
                PixoraIconButton(
                  icon: PixoraIcons.close,
                  tooltip: 'Cancel upload',
                  onPressed: onCancel,
                ),
            ],
          ),
          const SizedBox(height: PixoraSpacing.xs),
          ClipRRect(
            borderRadius: PixoraRadius.pillAll,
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
