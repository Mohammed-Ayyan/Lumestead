import 'package:flutter/widgets.dart';

import '../theme/lumestead_theme.dart';
import '../tokens/lumestead_motion.dart';
import '../tokens/lumestead_spacing.dart';

enum LumesteadButtonVariant { primary, secondary, ghost, danger }

enum LumesteadControlVisualState {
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
class LumesteadButton extends StatefulWidget {
  const LumesteadButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = LumesteadButtonVariant.primary,
    this.leadingIcon,
    this.isLoading = false,
    this.hasError = false,
    this.expand = false,
    this.forcedState,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final LumesteadButtonVariant variant;
  final IconData? leadingIcon;
  final bool isLoading;
  final bool hasError;
  final bool expand;
  final LumesteadControlVisualState? forcedState;
  final String? semanticLabel;

  @override
  State<LumesteadButton> createState() => _LumesteadButtonState();
}

class _LumesteadButtonState extends State<LumesteadButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  bool get _isDisabled =>
      widget.onPressed == null ||
      widget.forcedState == LumesteadControlVisualState.disabled;

  bool get _isLoading =>
      widget.isLoading ||
      widget.forcedState == LumesteadControlVisualState.loading;

  bool get _isError =>
      widget.hasError ||
      widget.forcedState == LumesteadControlVisualState.error;

  bool get _isFocused =>
      _focused || widget.forcedState == LumesteadControlVisualState.focus;

  bool get _isHovered =>
      _hovered || widget.forcedState == LumesteadControlVisualState.hover;

  bool get _isPressed =>
      _pressed || widget.forcedState == LumesteadControlVisualState.pressed;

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
    Color borderColor;

    switch (widget.variant) {
      case LumesteadButtonVariant.primary:
        bg = colors.accentPrimary;
        fg = colors.accentPrimaryInk;
        borderColor = colors.accentPrimary;
      case LumesteadButtonVariant.secondary:
        bg = colors.surfaceRaised;
        fg = colors.textPrimary;
        borderColor = colors.hairline;
      case LumesteadButtonVariant.ghost:
        bg = colors.background.withValues(alpha: 0);
        fg = colors.textPrimary;
        borderColor = colors.background.withValues(alpha: 0);
      case LumesteadButtonVariant.danger:
        bg = colors.danger;
        fg = colors.dangerInk;
        borderColor = colors.danger;
    }

    if (_isError) {
      borderColor = colors.danger;
      if (widget.variant == LumesteadButtonVariant.secondary ||
          widget.variant == LumesteadButtonVariant.ghost) {
        bg = colors.dangerSubtle;
        fg = colors.danger;
      }
    } else if (_isPressed) {
      bg = Color.alphaBlend(fg.withValues(alpha: LumesteadOpacity.pressed), bg);
    } else if (_isHovered) {
      bg = Color.alphaBlend(
        fg.withValues(alpha: LumesteadOpacity.subtleHover),
        bg,
      );
    }

    final opacity = _isDisabled ? LumesteadOpacity.disabled : 1.0;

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
              curve: LumesteadMotion.standard,
              constraints: const BoxConstraints(
                minHeight: LumesteadSizes.buttonHeight,
                minWidth: LumesteadSizes.minTouchTarget,
              ),
              width: widget.expand ? double.infinity : null,
              padding: const EdgeInsets.symmetric(
                horizontal: LumesteadSpacing.md,
                vertical: LumesteadSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: LumesteadRadius.smAll,
                border: Border.all(
                  color: _isFocused ? colors.focusRing : borderColor,
                  width: _isFocused
                      ? LumesteadSizes.focusRingWidth
                      : LumesteadSizes.borderHairline,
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
                    const SizedBox(width: LumesteadSpacing.xs),
                  ] else if (widget.leadingIcon != null) ...[
                    Icon(
                      widget.leadingIcon,
                      size: LumesteadSizes.iconSm,
                      color: fg,
                    ),
                    const SizedBox(width: LumesteadSpacing.xs),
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
