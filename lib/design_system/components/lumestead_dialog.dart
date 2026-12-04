import 'package:flutter/widgets.dart';

import '../icons/lumestead_icons.dart';
import '../theme/lumestead_theme.dart';
import '../tokens/lumestead_motion.dart';
import '../tokens/lumestead_spacing.dart';
import 'lumestead_button.dart';
import 'lumestead_icon_button.dart';

/// Shows an adaptive editorial dialog (centered modal on desktop/tablet,
/// anchored confirmation sheet on compact phones).
Future<T?> showLumesteadDialog<T>({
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
    barrierColor: LumesteadTheme.of(context).colors.scrim,
    transitionDuration: LumesteadMotion.effectiveDuration(
      context,
      LumesteadMotion.normal,
    ),
    pageBuilder: (dialogContext, _, _) {
      return LumesteadDialog(
        title: title,
        body: body,
        actions: actions,
        onClose: () => Navigator.of(dialogContext).pop(),
      );
    },
    transitionBuilder: (context, anim, _, child) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: LumesteadMotion.decelerate,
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
Future<T?> showLumesteadSheet<T>({
  required BuildContext context,
  required String title,
  required Widget child,
}) {
  final theme = LumesteadTheme.of(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close sheet',
    barrierColor: theme.colors.scrim,
    transitionDuration: LumesteadMotion.effectiveDuration(
      context,
      LumesteadMotion.normal,
    ),
    pageBuilder: (sheetContext, _, _) {
      return LumesteadSheet(
        title: title,
        onClose: () => Navigator.of(sheetContext).pop(),
        child: child,
      );
    },
  );
}

class LumesteadDialog extends StatelessWidget {
  const LumesteadDialog({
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
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(LumesteadSpacing.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            padding: const EdgeInsets.all(LumesteadSpacing.lg),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: LumesteadRadius.lgAll,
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
                      LumesteadIconButton(
                        icon: LumesteadIcons.close,
                        tooltip: 'Close',
                        onPressed: onClose,
                      ),
                  ],
                ),
                const SizedBox(height: LumesteadSpacing.sm),
                Flexible(child: SingleChildScrollView(child: body)),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: LumesteadSpacing.lg),
                  Wrap(
                    spacing: LumesteadSpacing.sm,
                    runSpacing: LumesteadSpacing.xs,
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

class LumesteadSheet extends StatelessWidget {
  const LumesteadSheet({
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
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    final alignment = theme.isCompact
        ? Alignment.bottomCenter
        : Alignment.center;
    final radius = theme.isCompact
        ? const BorderRadius.vertical(top: Radius.circular(LumesteadRadius.lg))
        : LumesteadRadius.lgAll;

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
            padding: const EdgeInsets.all(LumesteadSpacing.lg),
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
                      margin: const EdgeInsets.only(
                        bottom: LumesteadSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: colors.hairline,
                        borderRadius: LumesteadRadius.pillAll,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: Text(title, style: theme.typography.titleMedium),
                    ),
                    if (onClose != null)
                      LumesteadIconButton(
                        icon: LumesteadIcons.close,
                        tooltip: 'Close',
                        onPressed: onClose,
                      ),
                  ],
                ),
                const SizedBox(height: LumesteadSpacing.sm),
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
class LumesteadDropdownOption<T> {
  const LumesteadDropdownOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Accessible dropdown selector built cleanly on OverlayPortal.
class LumesteadDropdown<T> extends StatefulWidget {
  const LumesteadDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.label,
  });

  final T value;
  final List<LumesteadDropdownOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? label;

  @override
  State<LumesteadDropdown<T>> createState() => _LumesteadDropdownState<T>();
}

class _LumesteadDropdownState<T> extends State<LumesteadDropdown<T>> {
  final OverlayPortalController _overlayController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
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
                    padding: const EdgeInsets.all(LumesteadSpacing.xxs),
                    decoration: BoxDecoration(
                      color: colors.surfaceRaised,
                      borderRadius: LumesteadRadius.mdAll,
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
                minHeight: LumesteadSizes.minTouchTarget,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: LumesteadSpacing.sm,
                vertical: LumesteadSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: LumesteadRadius.smAll,
                border: Border.all(color: colors.hairline),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected.icon != null) ...[
                    Icon(
                      selected.icon,
                      size: LumesteadSizes.iconSm,
                      color: colors.textSecondary,
                    ),
                    const SizedBox(width: LumesteadSpacing.xs),
                  ],
                  Text(selected.label, style: theme.typography.labelMedium),
                  const SizedBox(width: LumesteadSpacing.xs),
                  Icon(
                    LumesteadIcons.chevronDown,
                    size: LumesteadSizes.iconSm,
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
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: LumesteadSizes.minTouchTarget,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: LumesteadSpacing.sm,
            vertical: LumesteadSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: widget.selected
                ? colors.accentPrimarySubtle
                : (_hovered ? colors.surface : colors.surfaceRaised),
            borderRadius: LumesteadRadius.smAll,
          ),
          child: Row(
            children: [
              if (widget.icon != null) ...[
                Icon(
                  widget.icon,
                  size: LumesteadSizes.iconSm,
                  color: widget.selected
                      ? colors.accentPrimary
                      : colors.textSecondary,
                ),
                const SizedBox(width: LumesteadSpacing.xs),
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
                  LumesteadIcons.check,
                  size: LumesteadSizes.iconSm,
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
class LumesteadContextMenuAction {
  const LumesteadContextMenuAction({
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
Future<void> showLumesteadContextMenu({
  required BuildContext context,
  required Offset globalPosition,
  required String title,
  required List<LumesteadContextMenuAction> actions,
}) {
  final theme = LumesteadTheme.of(context);
  if (theme.isCompact) {
    return showLumesteadSheet(
      context: context,
      title: title,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final action in actions)
            Padding(
              padding: const EdgeInsets.only(bottom: LumesteadSpacing.xs),
              child: LumesteadButton(
                label: action.label,
                leadingIcon: action.icon,
                expand: true,
                variant: action.isDestructive
                    ? LumesteadButtonVariant.danger
                    : LumesteadButtonVariant.secondary,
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
    barrierColor: LumesteadTheme.of(context).colors.scrim
        .withValues(alpha: 0.02),
    transitionDuration: LumesteadMotion.instant,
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
      final colors = LumesteadTheme.of(menuContext).colors;
      return Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 210, maxWidth: 240),
              child: Container(
                padding: const EdgeInsets.all(LumesteadSpacing.xxs),
                decoration: BoxDecoration(
                  color: colors.surfaceRaised,
                  borderRadius: LumesteadRadius.mdAll,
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
