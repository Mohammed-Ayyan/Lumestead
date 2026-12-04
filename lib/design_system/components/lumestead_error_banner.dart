import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../core/errors/user_facing_error.dart';
import '../icons/lumestead_icons.dart';
import '../theme/lumestead_theme.dart';
import '../tokens/lumestead_spacing.dart';
import 'lumestead_button.dart';

/// Plain-language error panel showing a calm summary, fix action(s), and an
/// expandable "Show details" diagnostic drawer with zero exposed secrets.
class LumesteadErrorBanner extends StatefulWidget {
  const LumesteadErrorBanner({
    super.key,
    required this.error,
    required this.onPrimaryFix,
    this.onSecondaryFix,
    this.isPrimaryLoading = false,
  });

  final LumesteadUserError error;
  final VoidCallback onPrimaryFix;
  final VoidCallback? onSecondaryFix;
  final bool isPrimaryLoading;

  @override
  State<LumesteadErrorBanner> createState() => _LumesteadErrorBannerState();
}

class _LumesteadErrorBannerState extends State<LumesteadErrorBanner> {
  bool _showDetails = false;
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final err = widget.error;
    final accent = switch (err.kind) {
      LumesteadErrorKind.offline ||
      LumesteadErrorKind.rateLimited ||
      LumesteadErrorKind.noInstallations ||
      LumesteadErrorKind.samlSso ||
      LumesteadErrorKind.suspended => colors.warning,
      _ => colors.danger,
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(LumesteadSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: LumesteadRadius.mdAll,
        border: Border.all(color: accent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                LumesteadIcons.warning,
                size: LumesteadSizes.iconMd,
                color: accent,
              ),
              const SizedBox(width: LumesteadSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(err.title, style: theme.typography.titleMedium),
                    const SizedBox(height: LumesteadSpacing.xxs),
                    Text(
                      err.message,
                      style: theme.typography.bodyMedium.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: LumesteadSpacing.md),
          Wrap(
            spacing: LumesteadSpacing.xs,
            runSpacing: LumesteadSpacing.xs,
            children: [
              LumesteadButton(
                label: err.primaryFixLabel,
                isLoading: widget.isPrimaryLoading,
                onPressed: widget.onPrimaryFix,
              ),
              if (err.secondaryFixLabel != null &&
                  widget.onSecondaryFix != null)
                LumesteadButton(
                  label: err.secondaryFixLabel!,
                  variant: LumesteadButtonVariant.secondary,
                  onPressed: widget.onSecondaryFix,
                ),
              if (err.technicalDetails != null)
                LumesteadButton(
                  label: _showDetails ? 'Hide details' : 'Show details',
                  variant: LumesteadButtonVariant.ghost,
                  onPressed: () => setState(() => _showDetails = !_showDetails),
                ),
            ],
          ),
          if (_showDetails && err.technicalDetails != null) ...[
            const SizedBox(height: LumesteadSpacing.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(LumesteadSpacing.sm),
              decoration: BoxDecoration(
                color: colors.surfaceRaised,
                borderRadius: LumesteadRadius.smAll,
                border: Border.all(color: colors.hairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(err.technicalDetails!, style: theme.typography.caption),
                  const SizedBox(height: LumesteadSpacing.xs),
                  LumesteadButton(
                    label: _copied ? 'Copied diagnostics' : 'Copy details',
                    variant: LumesteadButtonVariant.secondary,
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: err.technicalDetails!),
                      );
                      if (mounted) setState(() => _copied = true);
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
