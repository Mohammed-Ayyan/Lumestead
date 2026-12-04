import 'package:flutter/widgets.dart';

import '../theme/lumestead_theme.dart';
import '../tokens/lumestead_motion.dart';
import '../tokens/lumestead_spacing.dart';
import 'lumestead_button.dart';

enum LumesteadIconButtonVariant { standard, tonal, overlay }

/// Accessible icon button guaranteeing >= 44×44 dp touch target, tooltip text,
/// and all seven interactive states.
class LumesteadIconButton extends StatefulWidget {
  const LumesteadIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.variant = LumesteadIconButtonVariant.standard,
    this.isActive = false,
    this.activeColor,
    this.forcedState,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final LumesteadIconButtonVariant variant;
  final bool isActive;
  final Color? activeColor;
  final LumesteadControlVisualState? forcedState;

  @override
  State<LumesteadIconButton> createState() => _LumesteadIconButtonState();
}

class _LumesteadIconButtonState extends State<LumesteadIconButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  bool get _isDisabled =>
      widget.onPressed == null ||
      widget.forcedState == LumesteadControlVisualState.disabled;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final duration = LumesteadMotion.effectiveDuration(
      context,
      LumesteadMotion.fast,
    );

    Color bg;
    Color fg;
    switch (widget.variant) {
      case LumesteadIconButtonVariant.standard:
        bg = colors.background.withValues(alpha: 0);
        fg = widget.isActive
            ? (widget.activeColor ?? colors.accentPrimary)
            : colors.textPrimary;
      case LumesteadIconButtonVariant.tonal:
        bg = widget.isActive
            ? colors.accentPrimarySubtle
            : colors.surfaceRaised;
        fg = widget.isActive
            ? (widget.activeColor ?? colors.accentPrimary)
            : colors.textPrimary;
      case LumesteadIconButtonVariant.overlay:
        bg = colors.overlaySurface;
        fg = widget.isActive
            ? (widget.activeColor ?? colors.accentPrimary)
            : colors.overlayInk;
    }

    final isHovered =
        _hovered || widget.forcedState == LumesteadControlVisualState.hover;
    final isFocused =
        _focused || widget.forcedState == LumesteadControlVisualState.focus;
    final isPressed =
        _pressed || widget.forcedState == LumesteadControlVisualState.pressed;
    final isError = widget.forcedState == LumesteadControlVisualState.error;

    if (isPressed) {
      bg = Color.alphaBlend(fg.withValues(alpha: LumesteadOpacity.pressed), bg);
    } else if (isHovered) {
      bg = Color.alphaBlend(
        fg.withValues(alpha: LumesteadOpacity.subtleHover),
        bg,
      );
    }

    return RawTooltip(
      semanticsTooltip: widget.tooltip,
      hoverDelay: const Duration(milliseconds: 450),
      tooltipBuilder: (tooltipContext, animation) {
        return FadeTransition(
          opacity: animation,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: LumesteadSpacing.sm,
              vertical: LumesteadSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceRaised,
              borderRadius: LumesteadRadius.smAll,
              border: Border.all(color: colors.hairline),
            ),
            child: Text(
              widget.tooltip,
              style: theme.typography.caption.copyWith(
                color: colors.textPrimary,
              ),
            ),
          ),
        );
      },
      child: Semantics(
        button: true,
        enabled: !_isDisabled,
        label: widget.tooltip,
        child: FocusableActionDetector(
          enabled: !_isDisabled,
          onShowHoverHighlight: (v) => setState(() => _hovered = v),
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          mouseCursor: _isDisabled
              ? SystemMouseCursors.forbidden
              : SystemMouseCursors.click,
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                if (!_isDisabled) widget.onPressed?.call();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: _isDisabled
                ? null
                : (_) => setState(() => _pressed = true),
            onTapUp: _isDisabled
                ? null
                : (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            onTap: _isDisabled ? null : widget.onPressed,
            child: Opacity(
              opacity: _isDisabled ? LumesteadOpacity.disabled : 1.0,
              child: AnimatedContainer(
                duration: duration,
                curve: LumesteadMotion.standard,
                width: LumesteadSizes.minTouchTarget,
                height: LumesteadSizes.minTouchTarget,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: LumesteadRadius.smAll,
                  border: Border.all(
                    color: isError
                        ? colors.danger
                        : (isFocused
                              ? colors.focusRing
                              : colors.background.withValues(alpha: 0)),
                    width: isFocused || isError
                        ? LumesteadSizes.focusRingWidth
                        : LumesteadSizes.borderHairline,
                  ),
                ),
                child: Center(
                  child: Icon(
                    widget.icon,
                    size: LumesteadSizes.iconMd,
                    color: isError ? colors.danger : fg,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
