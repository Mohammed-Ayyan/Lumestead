import 'package:flutter/widgets.dart';

import '../icons/pixora_icons.dart';
import '../theme/pixora_theme.dart';
import '../tokens/pixora_motion.dart';
import '../tokens/pixora_spacing.dart';
import 'pixora_button.dart';

enum PixoraStateKind { empty, error, offline, rateLimited, conflict }

/// Unified editorial state view for empty libraries, network failures, offline
/// mode, GitHub rate-limiting, and `.pixora/` merge conflicts.
class PixoraStateView extends StatelessWidget {
  const PixoraStateView({
    super.key,
    required this.kind,
    required this.title,
    required this.message,
    this.primaryActionLabel,
    this.onPrimaryAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
  });

  final PixoraStateKind kind;
  final String title;
  final String message;
  final String? primaryActionLabel;
  final VoidCallback? onPrimaryAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;

    final (IconData icon, Color tint, Color bgTint) = switch (kind) {
      PixoraStateKind.empty => (
        PixoraIcons.library,
        colors.accentPrimary,
        colors.accentPrimarySubtle,
      ),
      PixoraStateKind.error => (
        PixoraIcons.error,
        colors.danger,
        colors.dangerSubtle,
      ),
      PixoraStateKind.offline => (
        PixoraIcons.offline,
        colors.warning,
        colors.surfaceRaised,
      ),
      PixoraStateKind.rateLimited => (
        PixoraIcons.warning,
        colors.warning,
        colors.surfaceRaised,
      ),
      PixoraStateKind.conflict => (
        PixoraIcons.branch,
        colors.accentSecondary,
        colors.accentSecondarySubtle,
      ),
    };

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(PixoraSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: bgTint,
                  borderRadius: PixoraRadius.lgAll,
                  border: Border.all(color: colors.hairline),
                ),
                child: Icon(icon, size: PixoraSizes.iconXl, color: tint),
              ),
              const SizedBox(height: PixoraSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.typography.headlineLarge,
              ),
              const SizedBox(height: PixoraSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.typography.bodyMedium.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              if (primaryActionLabel != null ||
                  secondaryActionLabel != null) ...[
                const SizedBox(height: PixoraSpacing.lg),
                Wrap(
                  spacing: PixoraSpacing.sm,
                  runSpacing: PixoraSpacing.xs,
                  alignment: WrapAlignment.center,
                  children: [
                    if (primaryActionLabel != null && onPrimaryAction != null)
                      PixoraButton(
                        label: primaryActionLabel!,
                        onPressed: onPrimaryAction,
                      ),
                    if (secondaryActionLabel != null &&
                        onSecondaryAction != null)
                      PixoraButton(
                        label: secondaryActionLabel!,
                        variant: PixoraButtonVariant.secondary,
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

enum PixoraToastTone { info, success, warning, danger }

@immutable
class PixoraToastData {
  const PixoraToastData({
    required this.id,
    required this.message,
    this.tone = PixoraToastTone.info,
    this.actionLabel,
    this.onAction,
  });

  final String id;
  final String message;
  final PixoraToastTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
}

/// Non-intrusive toast notification banner.
class PixoraToastBanner extends StatelessWidget {
  const PixoraToastBanner({
    super.key,
    required this.toast,
    required this.onDismiss,
  });

  final PixoraToastData toast;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;

    final accent = switch (toast.tone) {
      PixoraToastTone.info => colors.accentSecondary,
      PixoraToastTone.success => colors.accentPrimary,
      PixoraToastTone.warning => colors.warning,
      PixoraToastTone.danger => colors.danger,
    };

    return AnimatedSize(
      duration: PixoraMotion.effectiveDuration(context, PixoraMotion.fast),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: PixoraSpacing.md,
            vertical: PixoraSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: colors.surfaceRaised,
            borderRadius: PixoraRadius.mdAll,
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
                  borderRadius: PixoraRadius.pillAll,
                ),
              ),
              const SizedBox(width: PixoraSpacing.sm),
              Expanded(
                child: Text(toast.message, style: theme.typography.bodyMedium),
              ),
              if (toast.actionLabel != null && toast.onAction != null) ...[
                const SizedBox(width: PixoraSpacing.xs),
                GestureDetector(
                  onTap: toast.onAction,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PixoraSpacing.xs,
                      vertical: PixoraSpacing.xxs,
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
              const SizedBox(width: PixoraSpacing.xxs),
              Semantics(
                button: true,
                label: 'Dismiss notification',
                child: GestureDetector(
                  onTap: onDismiss,
                  child: Padding(
                    padding: const EdgeInsets.all(PixoraSpacing.xxs),
                    child: Icon(
                      PixoraIcons.close,
                      size: PixoraSizes.iconSm,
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
