import 'package:flutter/widgets.dart';

import '../icons/lumestead_icons.dart';
import '../theme/lumestead_theme.dart';
import '../tokens/lumestead_motion.dart';
import '../tokens/lumestead_spacing.dart';
import 'lumestead_button.dart';

enum LumesteadStateKind { empty, error, offline, rateLimited, conflict }

/// Unified editorial state view for empty libraries, network failures, offline
/// mode, GitHub rate-limiting, and `.lumestead/` merge conflicts.
class LumesteadStateView extends StatelessWidget {
  const LumesteadStateView({
    super.key,
    required this.kind,
    required this.title,
    required this.message,
    this.primaryActionLabel,
    this.onPrimaryAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final LumesteadStateKind kind;
  final String title;
  final String message;
  final String? primaryActionLabel;
  final VoidCallback? onPrimaryAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    final (IconData icon, Color tint, Color bgTint) = switch (kind) {
      LumesteadStateKind.empty => (
        LumesteadIcons.library,
        colors.accentPrimary,
        colors.accentPrimarySubtle,
      ),
      LumesteadStateKind.error => (
        LumesteadIcons.error,
        colors.danger,
        colors.dangerSubtle,
      ),
      LumesteadStateKind.offline => (
        LumesteadIcons.offline,
        colors.warning,
        colors.surfaceRaised,
      ),
      LumesteadStateKind.rateLimited => (
        LumesteadIcons.warning,
        colors.warning,
        colors.surfaceRaised,
      ),
      LumesteadStateKind.conflict => (
        LumesteadIcons.branch,
        colors.accentSecondary,
        colors.accentSecondarySubtle,
      ),
    };

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(LumesteadSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: bgTint,
                  borderRadius: LumesteadRadius.lgAll,
                  border: Border.all(color: colors.hairline),
                ),
                child: Icon(icon, size: LumesteadSizes.iconXl, color: tint),
              ),
              const SizedBox(height: LumesteadSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.typography.headlineLarge,
              ),
              const SizedBox(height: LumesteadSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.typography.bodyMedium.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              if (primaryActionLabel != null ||
                  secondaryActionLabel != null) ...[
                const SizedBox(height: LumesteadSpacing.lg),
                Wrap(
                  spacing: LumesteadSpacing.sm,
                  runSpacing: LumesteadSpacing.xs,
                  alignment: WrapAlignment.center,
                  children: [
                    if (primaryActionLabel != null && onPrimaryAction != null)
                      LumesteadButton(
                        label: primaryActionLabel!,
                        onPressed: onPrimaryAction,
                      ),
                    if (secondaryActionLabel != null &&
                        onSecondaryAction != null)
                      LumesteadButton(
                        label: secondaryActionLabel!,
                        variant: LumesteadButtonVariant.secondary,
                        onPressed: onSecondaryAction,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum LumesteadToastTone { info, success, warning, danger }

@immutable
class LumesteadToastData {
  const LumesteadToastData({
    required this.id,
    required this.message,
    this.tone = LumesteadToastTone.info,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final String id;
  final String message;
  final LumesteadToastTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
}

/// Non-intrusive toast notification banner.
class LumesteadToastBanner extends StatelessWidget {
  const LumesteadToastBanner({
    super.key,
    required this.toast,
    required this.onDismiss,
  });

  final LumesteadToastData toast;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    final accent = switch (toast.tone) {
      LumesteadToastTone.info => colors.accentSecondary,
      LumesteadToastTone.success => colors.accentPrimary,
      LumesteadToastTone.warning => colors.warning,
      LumesteadToastTone.danger => colors.danger,
    };

    return AnimatedSize(
      duration: LumesteadMotion.effectiveDuration(
        context,
        LumesteadMotion.fast,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: LumesteadSpacing.md,
            vertical: LumesteadSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: colors.surfaceRaised,
            borderRadius: LumesteadRadius.mdAll,
            border: Border.all(color: accent.withValues(alpha: 0.55)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: LumesteadRadius.pillAll,
                ),
              ),
              const SizedBox(width: LumesteadSpacing.sm),
              Expanded(
                child: Text(toast.message, style: theme.typography.bodyMedium),
              ),
              if (toast.actionLabel != null && toast.onAction != null) ...[
                const SizedBox(width: LumesteadSpacing.xs),
                GestureDetector(
                  onTap: toast.onAction,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: LumesteadSpacing.xs,
                      vertical: LumesteadSpacing.xxs,
                    ),
                    child: Text(
                      toast.actionLabel!,
                      style: theme.typography.labelMedium.copyWith(
                        color: accent,
                      ),
                    ),
                  ),
                ),
              ],
              if (toast.secondaryActionLabel != null &&
                  toast.onSecondaryAction != null) ...[
                const SizedBox(width: LumesteadSpacing.xs),
                GestureDetector(
                  onTap: toast.onSecondaryAction,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: LumesteadSpacing.xs,
                      vertical: LumesteadSpacing.xxs,
                    ),
                    child: Text(
                      toast.secondaryActionLabel!,
                      style: theme.typography.labelMedium.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: LumesteadSpacing.xxs),
              Semantics(
                button: true,
                label: 'Dismiss notification',
                child: GestureDetector(
                  onTap: onDismiss,
                  child: Padding(
                    padding: const EdgeInsets.all(LumesteadSpacing.xxs),
                    child: Icon(
                      LumesteadIcons.close,
                      size: LumesteadSizes.iconSm,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
