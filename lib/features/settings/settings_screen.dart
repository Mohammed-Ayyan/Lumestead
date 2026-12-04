import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../data/providers/github/github_auth_service.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';
import '../repositories/repositories_sheet.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _commitRepoThumbs = false;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final brightness = ref.watch(brightnessProvider);
    final layoutMode = ref.watch(galleryLayoutModeProvider);
    final activeRepo = ref.watch(activeRepositoryProvider);
    final capabilities = ref.watch(storageProvider).capabilities;
    final authState = ref.watch(authControllerProvider);
    final stripLocationExif = ref.watch(stripLocationExifProvider);
    final pad = theme.isCompact ? LumesteadSpacing.md : LumesteadSpacing.lg;

    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Settings', style: theme.typography.headlineLarge),
              const SizedBox(height: 4),
              Text(
                '${AppConfig.appName} · ${AppConfig.tagline}',
                style: theme.typography.caption,
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              _SettingsSection(
                title: 'GitHub Account & Connection',
                children: [
                  _SettingsTile(
                    title: 'Signed-in Account',
                    subtitle: authState.isAuthenticated
                        ? '@${authState.accountLogin ?? 'connected'}${authState.accountName != null ? ' (${authState.accountName})' : ''}'
                        : authState.status == AuthStatus.reauthRequired
                        ? 'Session expired or revoked — reconnect required'
                        : 'Not signed in',
                    trailing: authState.isAuthenticated
                        ? LumesteadButton(
                            label: 'Disconnect',
                            variant: LumesteadButtonVariant.danger,
                            onPressed: () async {
                              await ref
                                  .read(authControllerProvider.notifier)
                                  .disconnect();
                              if (context.mounted) context.go('/onboarding');
                            },
                          )
                        : LumesteadButton(
                            label: 'Connect GitHub',
                            leadingIcon: LumesteadIcons.repo,
                            onPressed: () => context.go('/onboarding'),
                          ),
                  ),
                  _SettingsTile(
                    title: 'Revoke GitHub App Authorization',
                    subtitle: 'Disconnecting removes local credentials. To revoke OAuth access on GitHub itself, open Authorized GitHub Apps.',
                    trailing: LumesteadButton(
                      label: 'GitHub Connections',
                      variant: LumesteadButtonVariant.secondary,
                      leadingIcon: LumesteadIcons.publicGlobe,
                      onPressed: () => launchUrl(
                        Uri.parse(GitHubAuthService.connectionsRevokeUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              _SettingsSection(
                title: 'Storage & Privacy',
                children: [
                  _SettingsTile(
                    title: 'Active Repository',
                    subtitle: activeRepo == null
                        ? 'None selected'
                        : '${activeRepo.fullName} (${activeRepo.isPublic ? 'Public' : 'Private'})',
                    trailing: LumesteadButton(
                      label: 'Switch',
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: () => showRepositoryPickerSheet(context, ref),
                    ),
                  ),
                  _SettingsTile(
                    title: 'Setup & Storage Limits Guide',
                    subtitle: 'Review repository privacy gates, Device Flow connection, and 100 MiB Git boundaries.',
                    trailing: LumesteadButton(
                      label: 'Open setup',
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: () => context.go('/onboarding'),
                    ),
                  ),
                  _SettingsTile(
                    title: 'Storage Provider',
                    subtitle: capabilities.isReadOnlyPreview
                        ? '${capabilities.providerLabel} · Read-only preview mode'
                        : '${capabilities.providerLabel} · 100 MiB per-file Git limit · 1–5 GB recommended repo size',
                  ),
                  _SettingsTile(
                    title: 'Strip GPS Location EXIF on Upload',
                    subtitle: 'Recommended on by default to prevent accidental location disclosure.',
                    trailing: LumesteadButton(
                      label: stripLocationExif ? 'Enabled' : 'Disabled',
                      variant: stripLocationExif
                          ? LumesteadButtonVariant.primary
                          : LumesteadButtonVariant.secondary,
                      onPressed: () =>
                          ref.read(stripLocationExifProvider.notifier).toggle(),
                    ),
                  ),
                  _SettingsTile(
                    title: 'Commit `.lumestead/thumbs/` (Opt-In)',
                    subtitle: _commitRepoThumbs
                        ? 'Generates 512px WebP thumbnails in repo for fast multi-device browsing.'
                        : 'Local-only LRU thumbnail cache (default, keeps repository lean).',
                    trailing: LumesteadButton(
                      label: _commitRepoThumbs ? 'Repo + Local' : 'Local Only',
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: () => setState(
                        () => _commitRepoThumbs = !_commitRepoThumbs,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              _SettingsSection(
                title: 'Appearance & Gallery',
                children: [
                  _SettingsTile(
                    title: 'Theme Mode',
                    subtitle: brightness == Brightness.dark
                        ? 'Studio Dark (#17191B)'
                        : 'Gallery Light (#F4F3EF)',
                    trailing: LumesteadButton(
                      label: brightness == Brightness.dark
                          ? 'Switch to Light'
                          : 'Switch to Dark',
                      leadingIcon: brightness == Brightness.dark
                          ? LumesteadIcons.lightMode
                          : LumesteadIcons.darkMode,
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: () =>
                          ref.read(brightnessProvider.notifier).toggle(),
                    ),
                  ),
                  _SettingsTile(
                    title: 'Gallery Grid Style',
                    subtitle: layoutMode == GalleryLayoutMode.justified
                        ? 'Editorial justified cards'
                        : 'Uniform square grid',
                    trailing: LumesteadButton(
                      label: layoutMode == GalleryLayoutMode.justified
                          ? 'Editorial'
                          : 'Uniform',
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: () {
                        ref
                            .read(galleryLayoutModeProvider.notifier)
                            .setMode(
                              layoutMode == GalleryLayoutMode.justified
                                  ? GalleryLayoutMode.uniform
                                  : GalleryLayoutMode.justified,
                            );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              if (kDebugMode) ...[
                const SizedBox(height: LumesteadSpacing.lg),
                _SettingsSection(
                  title: 'Design System Showcase (Debug Build)',
                  children: [
                    _SettingsTile(
                      title: 'Component Catalogue & State Simulators',
                      subtitle: 'Inspect tokens, WCAG contrast badges, and simulated loading/error/rate-limit states.',
                      trailing: LumesteadButton(
                        label: 'Open catalogue',
                        leadingIcon: LumesteadIcons.palette,
                        onPressed: () => context.go('/catalogue'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: LumesteadSpacing.lg),
              Container(
                padding: const EdgeInsets.all(LumesteadSpacing.md),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: LumesteadRadius.mdAll,
                  border: Border.all(color: colors.hairline),
                ),
                child: Row(
                  children: [
                    Icon(
                      LumesteadIcons.shield,
                      size: LumesteadSizes.iconMd,
                      color: colors.accentPrimary,
                    ),
                    const SizedBox(width: LumesteadSpacing.sm),
                    Expanded(
                      child: Text(
                        'Telemetry is off by default. Media and tokens never leave your device except to your configured GitHub repository.',
                        style: theme.typography.caption,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LumesteadSpacing.xxl),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Container(
      padding: const EdgeInsets.all(LumesteadSpacing.md),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: LumesteadRadius.mdAll,
        border: Border.all(color: colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.typography.titleMedium),
          const SizedBox(height: LumesteadSpacing.sm),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Container(
                height: LumesteadSizes.borderHairline,
                margin: const EdgeInsets.symmetric(
                  vertical: LumesteadSpacing.sm,
                ),
                color: colors.hairline,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.typography.labelMedium),
              const SizedBox(height: 2),
              Text(subtitle, style: theme.typography.caption),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: LumesteadSpacing.md),
          trailing!,
        ],
      ],
    );
  }
}
