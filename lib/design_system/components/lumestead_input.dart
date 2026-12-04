import 'package:flutter/widgets.dart';

import '../icons/lumestead_icons.dart';
import '../theme/lumestead_theme.dart';
import '../tokens/lumestead_motion.dart';
import '../tokens/lumestead_spacing.dart';
import 'lumestead_button.dart';

/// Widgets-layer text field with label, helper/error message, focus ring, and
/// optional leading/trailing widgets.
class LumesteadTextField extends StatefulWidget {
  const LumesteadTextField({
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
  final LumesteadControlVisualState? forcedState;

  @override
  State<LumesteadTextField> createState() => _LumesteadTextFieldState();
}

class _LumesteadTextFieldState extends State<LumesteadTextField> {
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
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final duration = LumesteadMotion.effectiveDuration(
      context,
      LumesteadMotion.fast,
    );

    final isDisabled =
        !widget.enabled ||
        widget.forcedState == LumesteadControlVisualState.disabled;
    final hasError =
        (widget.errorText != null && widget.errorText!.isNotEmpty) ||
        widget.forcedState == LumesteadControlVisualState.error;
    final isFocused =
        _focused || widget.forcedState == LumesteadControlVisualState.focus;
    final isHovered =
        _hovered || widget.forcedState == LumesteadControlVisualState.hover;

    final borderColor = hasError
        ? colors.danger
        : (isFocused
              ? colors.focusRing
              : (isHovered ? colors.textSecondary : colors.hairline));

    return Opacity(
      opacity: isDisabled ? LumesteadOpacity.disabled : 1.0,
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
            const SizedBox(height: LumesteadSpacing.xxs),
          ],
          MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: GestureDetector(
              onTap: isDisabled ? null : () => _focusNode.requestFocus(),
              child: AnimatedContainer(
                duration: duration,
                curve: LumesteadMotion.standard,
                constraints: const BoxConstraints(
                  minHeight: LumesteadSizes.inputHeight,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: LumesteadSpacing.sm,
                  vertical: LumesteadSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: LumesteadRadius.smAll,
                  border: Border.all(
                    color: borderColor,
                    width: isFocused || hasError
                        ? LumesteadSizes.focusRingWidth
                        : LumesteadSizes.borderHairline,
                  ),
                ),
                child: Row(
                  children: [
                    if (widget.leadingIcon != null) ...[
                      Icon(
                        widget.leadingIcon,
                        size: LumesteadSizes.iconSm,
                        color: colors.textSecondary,
                      ),
                      const SizedBox(width: LumesteadSpacing.xs),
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
                      const SizedBox(width: LumesteadSpacing.xs),
                      widget.trailing!,
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (hasError) ...[
            const SizedBox(height: LumesteadSpacing.xxs),
            Text(
              widget.errorText ?? 'Check this value and try again.',
              style: theme.typography.caption.copyWith(color: colors.danger),
            ),
          ] else if (widget.helperText != null) ...[
            const SizedBox(height: LumesteadSpacing.xxs),
            Text(widget.helperText!, style: theme.typography.caption),
          ],
        ],
      ),
    );
  }
}

/// Editorial pill search bar with clear action and optional keyboard shortcut badge.
class LumesteadSearchField extends StatelessWidget {
  const LumesteadSearchField({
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
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return LumesteadTextField(
          controller: controller,
          focusNode: focusNode,
          placeholder: placeholder,
          leadingIcon: LumesteadIcons.search,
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
                      padding: const EdgeInsets.all(LumesteadSpacing.xxs),
                      child: Icon(
                        LumesteadIcons.close,
                        size: LumesteadSizes.iconSm,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                )
              : (shortcutHint != null && !theme.isCompact
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: LumesteadSpacing.xs,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceRaised,
                          borderRadius: LumesteadRadius.xsAll,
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
