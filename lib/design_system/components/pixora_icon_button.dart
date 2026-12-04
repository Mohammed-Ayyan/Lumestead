import 'package:flutter/widgets.dart';

import '../theme/pixora_theme.dart';
import '../tokens/pixora_motion.dart';
import '../tokens/pixora_spacing.dart';
import 'pixora_button.dart';

enum PixoraIconButtonVariant { standard, tonal, overlay }

/// Accessible icon button guaranteeing >= 44×44 dp touch target, tooltip text,
/// and all seven interactive states.
class PixoraIconButton extends StatefulWidget {
  const PixoraIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.variant = PixoraIconButtonVariant.standard,
    this.isActive = false,
    this.activeColor,
    this.forcedState,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final PixoraIconButtonVariant variant;
  final bool isActive;
  final Color? activeColor;
  final PixoraControlVisualState? forcedState;

  @override
  State<PixoraIconButton> createState() => _PixoraIconButtonState();
}

class _PixoraIconButtonState extends State<PixoraIconButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  bool get _isDisabled =>
      widget.onPressed == null ||
      widget.forcedState == PixoraControlVisualState.disabled;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    final duration = PixoraMotion.effectiveDuration(context, PixoraMotion.fast);

    Color bg;
    Color fg;
    switch (widget.variant) {
      case PixoraIconButtonVariant.standard:
        bg = colors.background.withValues(alpha: 0);
        fg = widget.isActive
            ? (widget.activeColor ?? colors.accentPrimary)
            : colors.textPrimary;
      case PixoraIconButtonVariant.tonal:
        bg = widget.isActive
            ? colors.accentPrimarySubtle
            : colors.surfaceRaised;
        fg = widget.isActive
            ? (widget.activeColor ?? colors.accentPrimary)
            : colors.textPrimary;
      case PixoraIconButtonVariant.overlay:
        bg = colors.overlaySurface;
        fg = widget.isActive
            ? (widget.activeColor ?? colors.accentPrimary)
            : colors.overlayInk;
    }

    final isHovered =
        _hovered || widget.forcedState == PixoraControlVisualState.hover;
    final isFocused =
        _focused || widget.forcedState == PixoraControlVisualState.focus;
    final isPressed =
        _pressed || widget.forcedState == PixoraControlVisualState.pressed;
    final isError = widget.forcedState == PixoraControlVisualState.error;

    if (isPressed) {
      bg = Color.alphaBlend(fg.withValues(alpha: PixoraOpacity.pressed), bg);
    } else if (isHovered) {
      bg = Color.alphaBlend(
        fg.withValues(alpha: PixoraOpacity.subtleHover),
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
              horizontal: PixoraSpacing.sm,
              vertical: PixoraSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: colors.surfaceRaised,
              borderRadius: PixoraRadius.smAll,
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
              opacity: _isDisabled ? PixoraOpacity.disabled : 1.0,
              child: AnimatedContainer(
                duration: duration,
                curve: PixoraMotion.standard,
                width: PixoraSizes.minTouchTarget,
                height: PixoraSizes.minTouchTarget,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: PixoraRadius.smAll,
                  border: Border.all(
                    color: isError
                        ? colors.danger
                        : (isFocused
                              ? colors.focusRing
                              : colors.background.withValues(alpha: 0)),
                    width: isFocused || isError
                        ? PixoraSizes.focusRingWidth
                        : PixoraSizes.borderHairline,
                  ),
                ),
                child: Center(
                  child: Icon(
                    widget.icon,
                    size: PixoraSizes.iconMd,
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
