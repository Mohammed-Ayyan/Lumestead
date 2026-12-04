import 'package:flutter/widgets.dart';

import '../theme/pixora_theme.dart';
import '../tokens/pixora_motion.dart';
import '../tokens/pixora_spacing.dart';

enum PixoraButtonVariant { primary, secondary, ghost, danger }

enum PixoraControlVisualState {
  normal,
  hover,
  focus,
  pressed,
  disabled,
  loading,
  error,
}

/// Editorial button supporting all seven interactive states, keyboard focus
/// ring, minimum 44 dp hit target, and reduced-motion compliance.
class PixoraButton extends StatefulWidget {
  const PixoraButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = PixoraButtonVariant.primary,
    this.leadingIcon,
    this.isLoading = false,
    this.hasError = false,
    this.expand = false,
    this.forcedState,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final PixoraButtonVariant variant;
  final IconData? leadingIcon;
  final bool isLoading;
  final bool hasError;
  final bool expand;
  final PixoraControlVisualState? forcedState;
  final String? semanticLabel;

  @override
  State<PixoraButton> createState() => _PixoraButtonState();
}

class _PixoraButtonState extends State<PixoraButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  bool get _isDisabled =>
      widget.onPressed == null ||
      widget.forcedState == PixoraControlVisualState.disabled;

  bool get _isLoading =>
      widget.isLoading ||
      widget.forcedState == PixoraControlVisualState.loading;

  bool get _isError =>
      widget.hasError || widget.forcedState == PixoraControlVisualState.error;

  bool get _isFocused =>
      _focused || widget.forcedState == PixoraControlVisualState.focus;

  bool get _isHovered =>
      _hovered || widget.forcedState == PixoraControlVisualState.hover;

  bool get _isPressed =>
      _pressed || widget.forcedState == PixoraControlVisualState.pressed;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    final duration = PixoraMotion.effectiveDuration(context, PixoraMotion.fast);

    Color bg;
    Color fg;
    Color borderColor;

    switch (widget.variant) {
      case PixoraButtonVariant.primary:
        bg = colors.accentPrimary;
        fg = colors.accentPrimaryInk;
        borderColor = colors.accentPrimary;
      case PixoraButtonVariant.secondary:
        bg = colors.surfaceRaised;
        fg = colors.textPrimary;
        borderColor = colors.hairline;
      case PixoraButtonVariant.ghost:
        bg = colors.background.withValues(alpha: 0);
        fg = colors.textPrimary;
        borderColor = colors.background.withValues(alpha: 0);
      case PixoraButtonVariant.danger:
        bg = colors.danger;
        fg = colors.dangerInk;
        borderColor = colors.danger;
    }

    if (_isError) {
      borderColor = colors.danger;
      if (widget.variant == PixoraButtonVariant.secondary ||
          widget.variant == PixoraButtonVariant.ghost) {
        bg = colors.dangerSubtle;
        fg = colors.danger;
      }
    } else if (_isPressed) {
      bg = Color.alphaBlend(fg.withValues(alpha: PixoraOpacity.pressed), bg);
    } else if (_isHovered) {
      bg = Color.alphaBlend(
        fg.withValues(alpha: PixoraOpacity.subtleHover),
        bg,
      );
    }

    final opacity = _isDisabled ? PixoraOpacity.disabled : 1.0;

    return Semantics(
      button: true,
      enabled: !_isDisabled && !_isLoading,
      label: widget.semanticLabel ?? widget.label,
      child: FocusableActionDetector(
        enabled: !_isDisabled && !_isLoading,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        mouseCursor: _isDisabled
            ? SystemMouseCursors.forbidden
            : SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (!_isDisabled && !_isLoading) {
                widget.onPressed?.call();
              }
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: _isDisabled || _isLoading
              ? null
              : (_) => setState(() => _pressed = true),
          onTapUp: _isDisabled || _isLoading
              ? null
              : (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: _isDisabled || _isLoading ? null : widget.onPressed,
          child: Opacity(
            opacity: opacity,
            child: AnimatedContainer(
              duration: duration,
              curve: PixoraMotion.standard,
              constraints: const BoxConstraints(
                minHeight: PixoraSizes.buttonHeight,
                minWidth: PixoraSizes.minTouchTarget,
              ),
              width: widget.expand ? double.infinity : null,
              padding: const EdgeInsets.symmetric(
                horizontal: PixoraSpacing.md,
                vertical: PixoraSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: PixoraRadius.smAll,
                border: Border.all(
                  color: _isFocused ? colors.focusRing : borderColor,
                  width: _isFocused
                      ? PixoraSizes.focusRingWidth
                      : PixoraSizes.borderHairline,
                ),
              ),
              child: Row(
                mainAxisSize: widget.expand
                    ? MainAxisSize.max
                    : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (_isLoading) ...[
                    _TinySpinner(color: fg),
                    const SizedBox(width: PixoraSpacing.xs),
                  ] else if (widget.leadingIcon != null) ...[
                    Icon(
                      widget.leadingIcon,
                      size: PixoraSizes.iconSm,
                      color: fg,
                    ),
                    const SizedBox(width: PixoraSpacing.xs),
                  ],
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.typography.labelMedium.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w600,
                        fontVariations: const [FontVariation('wght', 600)],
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

class _TinySpinner extends StatefulWidget {
  const _TinySpinner({required this.color});
  final Color color;

  @override
  State<_TinySpinner> createState() => _TinySpinnerState();
}

class _TinySpinnerState extends State<_TinySpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 14,
      height: 14,
      child: RotationTransition(
        turns: _controller,
        child: CustomPaint(painter: _ArcSpinnerPainter(color: widget.color)),
      ),
    );
  }
}

class _ArcSpinnerPainter extends CustomPainter {
  const _ArcSpinnerPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Offset.zero & size, 0, 4.4, false, paint);
  }

  @override
  bool shouldRepaint(_ArcSpinnerPainter oldDelegate) =>
      oldDelegate.color != color;
}
