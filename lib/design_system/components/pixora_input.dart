import 'package:flutter/widgets.dart';

import '../icons/pixora_icons.dart';
import '../theme/pixora_theme.dart';
import '../tokens/pixora_motion.dart';
import '../tokens/pixora_spacing.dart';
import 'pixora_button.dart';

/// Widgets-layer text field with label, helper/error message, focus ring, and
/// optional leading/trailing widgets.
class PixoraTextField extends StatefulWidget {
  const PixoraTextField({
    super.key,
    required this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.helperText,
    this.errorText,
    this.leadingIcon,
    this.trailing,
    this.enabled = true,
    this.readOnly = false,
    this.onChanged,
    this.onSubmitted,
    this.forcedState,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? helperText;
  final String? errorText;
  final IconData? leadingIcon;
  final Widget? trailing;
  final bool enabled;
  final bool readOnly;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final PixoraControlVisualState? forcedState;

  @override
  State<PixoraTextField> createState() => _PixoraTextFieldState();
}

class _PixoraTextFieldState extends State<PixoraTextField> {
  late final FocusNode _internalFocusNode = FocusNode();
  bool _focused = false;
  bool _hovered = false;

  FocusNode get _focusNode => widget.focusNode ?? _internalFocusNode;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _internalFocusNode.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (mounted) setState(() => _focused = _focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    final duration = PixoraMotion.effectiveDuration(context, PixoraMotion.fast);

    final isDisabled =
        !widget.enabled ||
        widget.forcedState == PixoraControlVisualState.disabled;
    final hasError =
        (widget.errorText != null && widget.errorText!.isNotEmpty) ||
        widget.forcedState == PixoraControlVisualState.error;
    final isFocused =
        _focused || widget.forcedState == PixoraControlVisualState.focus;
    final isHovered =
        _hovered || widget.forcedState == PixoraControlVisualState.hover;

    final borderColor = hasError
        ? colors.danger
        : (isFocused
              ? colors.focusRing
              : (isHovered ? colors.textSecondary : colors.hairline));

    return Opacity(
      opacity: isDisabled ? PixoraOpacity.disabled : 1.0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.label != null) ...[
            Text(
              widget.label!,
              style: theme.typography.labelMedium.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: PixoraSpacing.xxs),
          ],
          MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              onTap: isDisabled ? null : () => _focusNode.requestFocus(),
              child: AnimatedContainer(
                duration: duration,
                curve: PixoraMotion.standard,
                constraints: const BoxConstraints(
                  minHeight: PixoraSizes.inputHeight,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: PixoraSpacing.sm,
                  vertical: PixoraSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: PixoraRadius.smAll,
                  border: Border.all(
                    color: borderColor,
                    width: isFocused || hasError
                        ? PixoraSizes.focusRingWidth
                        : PixoraSizes.borderHairline,
                  ),
                ),
                child: Row(
                  children: [
                    if (widget.leadingIcon != null) ...[
                      Icon(
                        widget.leadingIcon,
                        size: PixoraSizes.iconSm,
                        color: colors.textSecondary,
                      ),
                      const SizedBox(width: PixoraSpacing.xs),
                    ],
                    Expanded(
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          if (widget.placeholder != null)
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: widget.controller,
                              builder: (_, val, _) {
                                if (val.text.isNotEmpty) {
                                  return const SizedBox.shrink();
                                }
                                return Text(
                                  widget.placeholder!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.typography.bodyMedium.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                );
                              },
                            ),
                          EditableText(
                            controller: widget.controller,
                            focusNode: _focusNode,
                            style: theme.typography.bodyMedium,
                            cursorColor: colors.accentPrimary,
                            backgroundCursorColor: colors.surfaceRaised,
                            selectionColor: colors.accentSecondarySubtle,
                            readOnly: widget.readOnly || isDisabled,
                            onChanged: widget.onChanged,
                            onSubmitted: widget.onSubmitted,
                          ),
                        ],
                      ),
                    ),
                    if (widget.trailing != null) ...[
                      const SizedBox(width: PixoraSpacing.xs),
                      widget.trailing!,
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: PixoraSpacing.xxs),
            Text(
              widget.errorText ?? 'Check this value and try again.',
              style: theme.typography.caption.copyWith(color: colors.danger),
            ),
          ] else if (widget.helperText != null) ...[
            const SizedBox(height: PixoraSpacing.xxs),
            Text(widget.helperText!, style: theme.typography.caption),
          ],
        ],
      ),
    );
  }
}

/// Editorial pill search bar with clear action and optional keyboard shortcut badge.
class PixoraSearchField extends StatelessWidget {
  const PixoraSearchField({
    super.key,
    required this.controller,
    this.focusNode,
    this.placeholder = 'Search photos, cameras, albums, dates…',
    this.shortcutHint = '/',
    this.onChanged,
    this.onSubmitted,
    this.onClear,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String placeholder;
  final String? shortcutHint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return PixoraTextField(
          controller: controller,
          focusNode: focusNode,
          placeholder: placeholder,
          leadingIcon: PixoraIcons.search,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          trailing: value.text.isNotEmpty
              ? Semantics(
                  button: true,
                  label: 'Clear search',
                  child: GestureDetector(
                    onTap: () {
                      controller.clear();
                      onClear?.call();
                    },
                    child: Container(
                      padding: const EdgeInsets.all(PixoraSpacing.xxs),
                      child: Icon(
                        PixoraIcons.close,
                        size: PixoraSizes.iconSm,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                )
              : (shortcutHint != null && !theme.isCompact
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: PixoraSpacing.xs,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceRaised,
                          borderRadius: PixoraRadius.xsAll,
                          border: Border.all(color: colors.hairline),
                        ),
                        child: Text(
                          shortcutHint!,
                          style: theme.typography.micro,
                        ),
                      )
                    : null),
        );
      },
    );
  }
}
