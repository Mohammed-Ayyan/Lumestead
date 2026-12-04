import 'package:flutter/widgets.dart';

import '../icons/pixora_icons.dart';
import '../theme/pixora_theme.dart';
import '../tokens/pixora_motion.dart';
import '../tokens/pixora_spacing.dart';
import 'pixora_button.dart';
import 'pixora_icon_button.dart';

/// Shows an adaptive editorial dialog (centered modal on desktop/tablet,
/// anchored confirmation sheet on compact phones).
Future<T?> showPixoraDialog<T>({
  required BuildContext context,
  required String title,
  required Widget body,
  List<Widget> actions = const [],
  bool barrierDismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierLabel: 'Dismiss dialog',
    barrierColor: PixoraTheme.of(context).colors.scrim,
    transitionDuration: PixoraMotion.effectiveDuration(
      context,
      PixoraMotion.normal,
    ),
    pageBuilder: (dialogContext, _, _) {
      return PixoraDialog(
        title: title,
        body: body,
        actions: actions,
        onClose: () => Navigator.of(dialogContext).pop(),
      );
    },
    transitionBuilder: (context, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: PixoraMotion.decelerate,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.97, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Shows a responsive modal sheet (bottom sheet on compact, centered sheet on desktop).
Future<T?> showPixoraSheet<T>({
  required BuildContext context,
  required String title,
  required Widget child,
}) {
  final theme = PixoraTheme.of(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close sheet',
    barrierColor: theme.colors.scrim,
    transitionDuration: PixoraMotion.effectiveDuration(
      context,
      PixoraMotion.normal,
    ),
    pageBuilder: (sheetContext, _, _) {
      return PixoraSheet(
        title: title,
        onClose: () => Navigator.of(sheetContext).pop(),
        child: child,
      );
    },
  );
}

class PixoraDialog extends StatelessWidget {
  const PixoraDialog({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.onClose,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(PixoraSpacing.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            padding: const EdgeInsets.all(PixoraSpacing.lg),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: PixoraRadius.lgAll,
              border: Border.all(color: colors.hairline),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(title, style: theme.typography.titleMedium),
                    ),
                    if (onClose != null)
                      PixoraIconButton(
                        icon: PixoraIcons.close,
                        tooltip: 'Close',
                        onPressed: onClose,
                      ),
                  ],
                ),
                const SizedBox(height: PixoraSpacing.sm),
                Flexible(child: SingleChildScrollView(child: body)),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: PixoraSpacing.lg),
                  Wrap(
                    spacing: PixoraSpacing.sm,
                    runSpacing: PixoraSpacing.xs,
                    alignment: WrapAlignment.end,
                    children: actions,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PixoraSheet extends StatelessWidget {
  const PixoraSheet({
    super.key,
    required this.title,
    required this.child,
    this.onClose,
  });

  final String title;
  final Widget child;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;

    final alignment = theme.isCompact
        ? Alignment.bottomCenter
        : Alignment.center;
    final radius = theme.isCompact
        ? const BorderRadius.vertical(top: Radius.circular(PixoraRadius.lg))
        : PixoraRadius.lgAll;

    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: theme.isCompact ? double.infinity : 520,
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SafeArea(
          top: false,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(PixoraSpacing.lg),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: radius,
              border: Border.all(color: colors.hairline),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (theme.isCompact)
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: PixoraSpacing.sm),
                      decoration: BoxDecoration(
                        color: colors.hairline,
                        borderRadius: PixoraRadius.pillAll,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: Text(title, style: theme.typography.titleMedium),
                    ),
                    if (onClose != null)
                      PixoraIconButton(
                        icon: PixoraIcons.close,
                        tooltip: 'Close',
                        onPressed: onClose,
                      ),
                  ],
                ),
                const SizedBox(height: PixoraSpacing.sm),
                Flexible(child: SingleChildScrollView(child: child)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

@immutable
class PixoraDropdownOption<T> {
  const PixoraDropdownOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Accessible dropdown selector built cleanly on OverlayPortal.
class PixoraDropdown<T> extends StatefulWidget {
  const PixoraDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.label,
  });

  final T value;
  final List<PixoraDropdownOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? label;

  @override
  State<PixoraDropdown<T>> createState() => _PixoraDropdownState<T>();
}

class _PixoraDropdownState<T> extends State<PixoraDropdown<T>> {
  final OverlayPortalController _overlayController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    final selected = widget.options.firstWhere(
      (o) => o.value == widget.value,
      orElse: () => widget.options.first,
    );

    return CompositedTransformTarget(
      link: _layerLink,
      child: OverlayPortal(
        controller: _overlayController,
        overlayChildBuilder: (overlayContext) {
          return Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _overlayController.hide,
                ),
              ),
              CompositedTransformFollower(
                link: _layerLink,
                targetAnchor: Alignment.bottomLeft,
                followerAnchor: Alignment.topLeft,
                offset: const Offset(0, 6),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 180,
                    maxWidth: 260,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(PixoraSpacing.xxs),
                    decoration: BoxDecoration(
                      color: colors.surfaceRaised,
                      borderRadius: PixoraRadius.mdAll,
                      border: Border.all(color: colors.hairline),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final option in widget.options)
                          _MenuOptionRow(
                            label: option.label,
                            icon: option.icon,
                            selected: option.value == widget.value,
                            onTap: () {
                              _overlayController.hide();
                              widget.onChanged(option.value);
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
        child: Semantics(
          button: true,
          label: widget.label ?? selected.label,
          child: GestureDetector(
            onTap: _overlayController.toggle,
            child: Container(
              constraints: const BoxConstraints(
                minHeight: PixoraSizes.minTouchTarget,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: PixoraSpacing.sm,
                vertical: PixoraSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: PixoraRadius.smAll,
                border: Border.all(color: colors.hairline),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected.icon != null) ...[
                    Icon(
                      selected.icon,
                      size: PixoraSizes.iconSm,
                      color: colors.textSecondary,
                    ),
                    const SizedBox(width: PixoraSpacing.xs),
                  ],
                  Text(selected.label, style: theme.typography.labelMedium),
                  const SizedBox(width: PixoraSpacing.xs),
                  Icon(
                    PixoraIcons.chevronDown,
                    size: PixoraSizes.iconSm,
                    color: colors.textSecondary,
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

class _MenuOptionRow extends StatefulWidget {
  const _MenuOptionRow({
    required this.label,
    this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_MenuOptionRow> createState() => _MenuOptionRowState();
}

class _MenuOptionRowState extends State<_MenuOptionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: PixoraSizes.minTouchTarget,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: PixoraSpacing.sm,
            vertical: PixoraSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? colors.accentPrimarySubtle
                : (_hovered ? colors.surface : colors.surfaceRaised),
            borderRadius: PixoraRadius.smAll,
          ),
          child: Row(
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: PixoraSizes.iconSm,
                  color: widget.selected
                      ? colors.accentPrimary
                      : colors.textSecondary,
                ),
                const SizedBox(width: PixoraSpacing.xs),
              ],
              Expanded(
                child: Text(
                  widget.label,
                  style: theme.typography.labelMedium.copyWith(
                    color: widget.selected
                        ? colors.accentPrimary
                        : colors.textPrimary,
                  ),
                ),
              ),
              if (widget.selected)
                Icon(
                  PixoraIcons.check,
                  size: PixoraSizes.iconSm,
                  color: colors.accentPrimary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

@immutable
class PixoraContextMenuAction {
  const PixoraContextMenuAction({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isDestructive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool isDestructive;
}

/// Shows an anchored desktop context menu or mobile action sheet.
Future<void> showPixoraContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required String title,
  required List<PixoraContextMenuAction> actions,
}) {
  final theme = PixoraTheme.of(context);
  if (theme.isCompact) {
    return showPixoraSheet(
      context: context,
      title: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final action in actions)
            Padding(
              padding: const EdgeInsets.only(bottom: PixoraSpacing.xs),
              child: PixoraButton(
                label: action.label,
                leadingIcon: action.icon,
                expand: true,
                variant: action.isDestructive
                    ? PixoraButtonVariant.danger
                    : PixoraButtonVariant.secondary,
                onPressed: () {
                  Navigator.of(context).pop();
                  action.onTap();
                },
              ),
            ),
        ],
      ),
    );
  }

  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close context menu',
    barrierColor: PixoraTheme.of(context).colors.scrim.withValues(alpha: 0.02),
    transitionDuration: PixoraMotion.instant,
    pageBuilder: (menuContext, _, _) {
      final size = MediaQuery.sizeOf(menuContext);
      final left = globalPosition.dx.clamp(
        16.0,
        (size.width - 240).clamp(16.0, size.width),
      );
      final top = globalPosition.dy.clamp(
        16.0,
        (size.height - 280).clamp(16.0, size.height),
      );
      final colors = PixoraTheme.of(menuContext).colors;
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 210, maxWidth: 240),
              child: Container(
                padding: const EdgeInsets.all(PixoraSpacing.xxs),
                decoration: BoxDecoration(
                  color: colors.surfaceRaised,
                  borderRadius: PixoraRadius.mdAll,
                  border: Border.all(color: colors.hairline),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final action in actions)
                      _MenuOptionRow(
                        label: action.label,
                        icon: action.icon,
                        selected: false,
                        onTap: () {
                          Navigator.of(menuContext).pop();
                          action.onTap();
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}
