import 'package:flutter/widgets.dart';

import '../../data/providers/github/github_auth_service.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';

/// Friendly 80% monthly proxy-budget notice shown in Hosted Web Preview mode.
class HostedBudgetWarningBanner extends StatelessWidget {
  const HostedBudgetWarningBanner({
    super.key,
    required this.budget,
    required this.onDownloadApp,
    this.onTryDemo,
  });

  final HostedBudgetStatus budget;
  final VoidCallback onDownloadApp;
  final VoidCallback? onTryDemo;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final pct = (budget.ratio * 100).clamp(80, 100).round();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(LumesteadSpacing.md),
      decoration: BoxDecoration(
        color: colors.accentSecondarySubtle,
        borderRadius: LumesteadRadius.mdAll,
        border: Border.all(color: colors.accentSecondary),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            LumesteadIcons.info,
            size: LumesteadSizes.iconMd,
            color: colors.accentSecondary,
          ),
          const SizedBox(width: LumesteadSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hosted preview proxy notice ($pct% used this month)',
                  style: theme.typography.titleMedium,
                ),
                const SizedBox(height: LumesteadSpacing.xxs),
                Text(
                  'Signed-in web preview traffic is approaching this month’s free proxy limit. Download the Windows or Android app for direct, unthrottled GitHub browsing.',
                  style: theme.typography.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: LumesteadSpacing.sm),
                Wrap(
                  spacing: LumesteadSpacing.sm,
                  runSpacing: LumesteadSpacing.xs,
                  children: [
                    LumesteadButton(
                      label: 'Download the app',
                      leadingIcon: LumesteadIcons.download,
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: onDownloadApp,
                    ),
                    if (onTryDemo != null)
                      LumesteadButton(
                        label: 'Try the demo',
                        leadingIcon: LumesteadIcons.publicGlobe,
                        variant: LumesteadButtonVariant.ghost,
                        onPressed: onTryDemo,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Hard-stop screen/card when monthly proxy bandwidth reaches 100%.
class HostedLimitReachedView extends StatelessWidget {
  const HostedLimitReachedView({
    super.key,
    required this.onDownloadApp,
    this.onTryDemo,
    this.onSignOut,
  });

  final VoidCallback onDownloadApp;
  final VoidCallback? onTryDemo;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(LumesteadSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: LumesteadRadius.lgAll,
        border: Border.all(color: colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            LumesteadIcons.download,
            size: LumesteadSizes.iconLg,
            color: colors.accentPrimary,
          ),
          const SizedBox(height: LumesteadSpacing.md),
          Text(
            'Demo limit reached this month. Download the app',
            style: theme.typography.headlineLarge,
          ),
          const SizedBox(height: LumesteadSpacing.xs),
          Text(
            'The shared read-only preview proxy has reached its monthly bandwidth cap. Install the Windows or Android app to talk directly to GitHub with zero proxy limits—or browse the public CC0 demo repository straight in your browser.',
            style: theme.typography.bodyMedium.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          Wrap(
            spacing: LumesteadSpacing.sm,
            runSpacing: LumesteadSpacing.sm,
            children: [
              LumesteadButton(
                label: 'Download Windows & Android App',
                leadingIcon: LumesteadIcons.download,
                onPressed: onDownloadApp,
              ),
              if (onTryDemo != null)
                LumesteadButton(
                  label: 'Try the demo (no login)',
                  leadingIcon: LumesteadIcons.publicGlobe,
                  variant: LumesteadButtonVariant.secondary,
                  onPressed: onTryDemo,
                ),
              if (onSignOut != null)
                LumesteadButton(
                  label: 'Sign out',
                  variant: LumesteadButtonVariant.ghost,
                  onPressed: onSignOut,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
