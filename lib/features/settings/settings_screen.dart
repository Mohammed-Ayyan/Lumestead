import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/errors/user_facing_error.dart';
import '../../data/providers/github/connection_diagnostics.dart';
import '../../data/providers/github/github_auth_service.dart';
import '../../data/providers/google_drive/google_drive_models.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_input.dart';
import '../../design_system/components/lumestead_state_view.dart';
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
  bool _showAdvanced = false;
  bool _runningConnectionCheck = false;
  List<ConnectionCheckItem>? _checkItems;

  late final TextEditingController _customClientIdController;
  late final TextEditingController _customSlugController;
  late final TextEditingController _customMgmtClientIdController;
  late final TextEditingController _customMgmtSlugController;

  @override
  void initState() {
    super.initState();
    _customClientIdController = TextEditingController(
      text: ref.read(githubClientIdProvider),
    );
    _customSlugController = TextEditingController(
      text: ref.read(githubAppSlugProvider),
    );
    _customMgmtClientIdController = TextEditingController(
      text: ref.read(managementClientIdProvider),
    );
    _customMgmtSlugController = TextEditingController(
      text: ref.read(managementAppSlugProvider),
    );
  }

  @override
  void dispose() {
    _customClientIdController.dispose();
    _customSlugController.dispose();
    _customMgmtClientIdController.dispose();
    _customMgmtSlugController.dispose();
    super.dispose();
  }

  Future<void> _runConnectionCheck() async {
    setState(() => _runningConnectionCheck = true);
    final activeRepo = ref.read(activeRepositoryProvider);
    final results = await ref
        .read(connectionDiagnosticsServiceProvider)
        .run(selectedRepo: activeRepo);
    if (!mounted) return;
    setState(() {
      _runningConnectionCheck = false;
      _checkItems = results;
    });
  }

  Future<void> _handleCheckFix(ConnectionCheckItem item) async {
    if (item.fixUrl != null) {
      await launchUrl(item.fixUrl!, mode: LaunchMode.externalApplication);
      return;
    }
    switch (item.errorKind) {
      case LumesteadErrorKind.revoked:
        await ref.read(authControllerProvider.notifier).startNativeDeviceFlow();
        if (mounted) context.go('/onboarding');
      case LumesteadErrorKind.repoDeleted:
        await showRepositoryPickerSheet(context, ref);
      default:
        await _runConnectionCheck();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final brightness = ref.watch(brightnessProvider);
    final layoutMode = ref.watch(galleryLayoutModeProvider);
    final activeRepo = ref.watch(activeRepositoryProvider);
    final capabilities = ref.watch(storageProvider).capabilities;
    final authState = ref.watch(authControllerProvider);
    final isPublicDemo = ref.watch(publicDemoModeProvider);
    final writeActivity = ref.watch(writeActivityProvider);
    const isHostedWeb = AppConfig.isHostedPreviewMode && kIsWeb;
    final managementAuth = isHostedWeb
        ? const AuthState.unauthenticated()
        : ref.watch(managementAuthControllerProvider);
    final stripLocationExif = ref.watch(stripLocationExifProvider);
    final commitRepoThumbs = ref.watch(commitRepoThumbsProvider);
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
                    title: isPublicDemo
                        ? 'Public Demo Mode'
                        : 'Signed-in Account',
                    subtitle: isPublicDemo
                        ? 'Browsing public CC0 repository `${AppConfig.demoRepoFullName}` directly from GitHub (zero login, zero proxy traffic).'
                        : authState.isAuthenticated
                        ? '@${authState.accountLogin ?? 'connected'}${authState.accountName != null ? ' (${authState.accountName})' : ''}'
                        : authState.status == AuthStatus.reauthRequired
                        ? 'Session expired or revoked — click Sign in again to keep your repository & cache'
                        : 'Not signed in',
                    trailing: isPublicDemo
                        ? LumesteadButton(
                            label: 'Exit Demo / Sign in',
                            variant: LumesteadButtonVariant.secondary,
                            onPressed: () {
                              ref
                                  .read(publicDemoModeProvider.notifier)
                                  .exitDemo();
                              context.go('/onboarding');
                            },
                          )
                        : authState.isAuthenticated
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
                            label: authState.status == AuthStatus.reauthRequired
                                ? 'Sign in again'
                                : 'Connect GitHub',
                            leadingIcon: LumesteadIcons.repo,
                            onPressed: () => context.go('/onboarding'),
                          ),
                  ),
                  _SettingsTile(
                    title: 'Revoke GitHub App Authorization',
                    subtitle: 'Disconnecting removes local credentials. To revoke access on GitHub itself, open Authorized GitHub Apps.',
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
              if (!isHostedWeb) ...[
                _GoogleDriveAccountsSection(
                  onToast: (msg, {bool isError = false}) => ref
                      .read(toastQueueProvider.notifier)
                      .show(
                        msg,
                        tone: isError
                            ? LumesteadToastTone.danger
                            : LumesteadToastTone.success,
                      ),
                ),
                const SizedBox(height: LumesteadSpacing.lg),
              ],
              _SettingsSection(
                title: 'Editing & Repository Writes',
                children: [
                  if (isHostedWeb)
                    const _SettingsTile(
                      title: 'Hosted Web Preview Is Read-Only',
                      subtitle: 'Uploads, albums, renames, and deletions are disabled on the hosted web app. Install Lumestead on Windows or Android to edit repositories.',
                    )
                  else
                    _SettingsTile(
                      title: managementAuth.isAuthenticated
                          ? 'Editing Enabled (@${managementAuth.accountLogin ?? 'connected'})'
                          : 'Read-Only Browsing Active',
                      subtitle: managementAuth.isAuthenticated
                          ? 'Management Mode session is authorized for uploads, albums, renames, and deletions. Disabling editing keeps read-only browsing intact.'
                          : 'Authorize the separate Lumestead Management GitHub App (Contents: write) to upload photos, curate albums, rename, or delete.',
                      trailing: managementAuth.isAuthenticated
                          ? LumesteadButton(
                              label: 'Disable editing',
                              variant: LumesteadButtonVariant.secondary,
                              onPressed: () async {
                                await ref
                                    .read(
                                      managementAuthControllerProvider.notifier,
                                    )
                                    .disconnect();
                                ref
                                    .read(toastQueueProvider.notifier)
                                    .show(
                                      'Editing disabled. Read-only browsing stays connected.',
                                      tone: LumesteadToastTone.info,
                                    );
                              },
                            )
                          : LumesteadButton(
                              label: 'Enable editing',
                              leadingIcon: LumesteadIcons.edit,
                              onPressed: () => context.go('/enable-editing'),
                            ),
                    ),
                ],
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              if (!isHostedWeb) ...[
                _SettingsSection(
                  title: 'Activity (last 20 changes)',
                  children: [
                    if (writeActivity.isEmpty)
                      const _SettingsTile(
                        title: 'No repository commits yet',
                        subtitle: 'Uploads, renames, deletions, undo restores, favourites, and album edits appear here with direct GitHub commit links.',
                      )
                    else
                      for (final entry in writeActivity)
                        _SettingsTile(
                          title: '${entry.action} · ${entry.summary}',
                          subtitle:
                              '${entry.repoFullName} · ${entry.shortSha} · ${entry.timestamp.toLocal().toString().substring(0, 16)}',
                          trailing: LumesteadButton(
                            label: 'View commit on GitHub',
                            variant: LumesteadButtonVariant.secondary,
                            leadingIcon: LumesteadIcons.publicGlobe,
                            onPressed: () => launchUrl(
                              entry.commitUrl,
                              mode: LaunchMode.externalApplication,
                            ),
                          ),
                        ),
                  ],
                ),
                const SizedBox(height: LumesteadSpacing.lg),
              ],
              _SettingsSection(
                title: 'Connection Check',
                children: [
                  _SettingsTile(
                    title: 'Live Connection Diagnostics',
                    subtitle: 'Checks network, token validity, app installation, visible repositories, selected repository, and rate limit.',
                    trailing: LumesteadButton(
                      label: _checkItems == null ? 'Run Check' : 'Recheck',
                      leadingIcon: LumesteadIcons.refresh,
                      isLoading: _runningConnectionCheck,
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: _runConnectionCheck,
                    ),
                  ),
                  if (_checkItems != null)
                    for (final item in _checkItems!)
                      _ConnectionCheckRow(
                        item: item,
                        onFix: () => _handleCheckFix(item),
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
                    title: 'Connection & Setup Guide',
                    subtitle: 'Review repository access, privacy gates, and Git size guidance.',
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
                    subtitle: commitRepoThumbs
                        ? 'Generates 512px thumbnails in repo for fast multi-device browsing.'
                        : 'Local-only LRU thumbnail cache (default, keeps repository lean).',
                    trailing: LumesteadButton(
                      label: commitRepoThumbs ? 'Repo + Local' : 'Local Only',
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: () =>
                          ref.read(commitRepoThumbsProvider.notifier).toggle(),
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
              _SettingsSection(
                title: 'Advanced',
                children: [
                  _SettingsTile(
                    title: 'Use my own GitHub App (self-hosting)',
                    subtitle: 'Optional developer/self-hoster override for Client ID and App slug.',
                    trailing: LumesteadButton(
                      label: _showAdvanced ? 'Hide' : 'Configure',
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: () =>
                          setState(() => _showAdvanced = !_showAdvanced),
                    ),
                  ),
                  if (_showAdvanced)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LumesteadTextField(
                          controller: _customClientIdController,
                          label: 'Custom GitHub App Client ID',
                          placeholder: 'Iv23li...',
                          helperText: 'Overrides the built-in official Client ID for self-hosted builds (never a secret).',
                          leadingIcon: LumesteadIcons.repo,
                        ),
                        const SizedBox(height: LumesteadSpacing.sm),
                        LumesteadTextField(
                          controller: _customSlugController,
                          label: 'Custom GitHub App Slug',
                          placeholder: 'my-lumestead-app',
                          helperText: 'Matches github.com/apps/<slug> for repository installation links.',
                          leadingIcon: LumesteadIcons.branch,
                        ),
                        if (!isHostedWeb) ...[
                          const SizedBox(height: LumesteadSpacing.sm),
                          LumesteadTextField(
                            controller: _customMgmtClientIdController,
                            label: 'Custom Management App Client ID',
                            placeholder: 'Iv23li...',
                            helperText: 'Optional override for the read/write Management GitHub App (Contents: write).',
                            leadingIcon: LumesteadIcons.edit,
                          ),
                          const SizedBox(height: LumesteadSpacing.sm),
                          LumesteadTextField(
                            controller: _customMgmtSlugController,
                            label: 'Custom Management App Slug',
                            placeholder: 'lumestead-management',
                            helperText: 'Matches github.com/apps/<slug> for Management Mode installation links.',
                            leadingIcon: LumesteadIcons.branch,
                          ),
                        ],
                        const SizedBox(height: LumesteadSpacing.sm),
                        Wrap(
                          spacing: LumesteadSpacing.xs,
                          runSpacing: LumesteadSpacing.xs,
                          children: [
                            LumesteadButton(
                              label: 'Apply custom GitHub App',
                              onPressed: () {
                                ref
                                    .read(githubClientIdProvider.notifier)
                                    .setClientId(
                                      _customClientIdController.text,
                                    );
                                ref
                                    .read(githubAppSlugProvider.notifier)
                                    .setSlug(_customSlugController.text);
                                if (!isHostedWeb) {
                                  ref
                                      .read(managementClientIdProvider.notifier)
                                      .setClientId(
                                        _customMgmtClientIdController.text,
                                      );
                                  ref
                                      .read(managementAppSlugProvider.notifier)
                                      .setSlug(_customMgmtSlugController.text);
                                }
                                ref
                                    .read(toastQueueProvider.notifier)
                                    .show(
                                      'Saved custom GitHub App settings.',
                                      tone: LumesteadToastTone.success,
                                    );
                              },
                            ),
                            LumesteadButton(
                              label: 'Reset to official defaults',
                              variant: LumesteadButtonVariant.secondary,
                              onPressed: () {
                                ref
                                    .read(githubClientIdProvider.notifier)
                                    .resetToOfficial();
                                ref
                                    .read(githubAppSlugProvider.notifier)
                                    .resetToOfficial();
                                if (!isHostedWeb) {
                                  ref
                                      .read(managementClientIdProvider.notifier)
                                      .resetToOfficial();
                                  ref
                                      .read(managementAppSlugProvider.notifier)
                                      .resetToOfficial();
                                  _customMgmtClientIdController.text =
                                      AppConfig.managementClientId;
                                  _customMgmtSlugController.text =
                                      AppConfig.managementAppSlug;
                                }
                                _customClientIdController.text =
                                    AppConfig.githubClientId;
                                _customSlugController.text =
                                    AppConfig.githubAppSlug;
                                ref
                                    .read(toastQueueProvider.notifier)
                                    .show(
                                      'Restored official GitHub App defaults.',
                                      tone: LumesteadToastTone.info,
                                    );
                              },
                            ),
                            LumesteadButton(
                              label: 'Copy self-hosting docs path',
                              variant: LumesteadButtonVariant.ghost,
                              onPressed: () async {
                                await Clipboard.setData(
                                  const ClipboardData(
                                    text: 'docs/dev/SELF_HOSTING.md',
                                  ),
                                );
                                ref
                                    .read(toastQueueProvider.notifier)
                                    .show(
                                      'Copied docs/dev/SELF_HOSTING.md — see repository developer docs.',
                                      tone: LumesteadToastTone.info,
                                    );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                ],
              ),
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

class _ConnectionCheckRow extends StatelessWidget {
  const _ConnectionCheckRow({required this.item, required this.onFix});

  final ConnectionCheckItem item;
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final (IconData icon, Color tint) = switch (item.status) {
      ConnectionCheckStatus.pass => (
        LumesteadIcons.checkCircle,
        colors.accentPrimary,
      ),
      ConnectionCheckStatus.warn => (LumesteadIcons.warning, colors.warning),
      ConnectionCheckStatus.fail => (LumesteadIcons.error, colors.danger),
    };

    return Row(
      children: [
        Icon(icon, size: LumesteadSizes.iconMd, color: tint),
        const SizedBox(width: LumesteadSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.label, style: theme.typography.labelMedium),
              Text(item.detail, style: theme.typography.caption),
            ],
          ),
        ),
        if (item.fixLabel != null) ...[
          const SizedBox(width: LumesteadSpacing.sm),
          LumesteadButton(
            label: item.fixLabel!,
            variant: LumesteadButtonVariant.secondary,
            onPressed: onFix,
          ),
        ],
      ],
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

class _GoogleDriveAccountsSection extends ConsumerStatefulWidget {
  const _GoogleDriveAccountsSection({required this.onToast});

  final void Function(String msg, {bool isError}) onToast;

  @override
  ConsumerState<_GoogleDriveAccountsSection> createState() =>
      _GoogleDriveAccountsSectionState();
}

class _GoogleDriveAccountsSectionState
    extends ConsumerState<_GoogleDriveAccountsSection> {
  bool _connecting = false;

  Future<void> _connect() async {
    setState(() => _connecting = true);
    try {
      final acct = await ref
          .read(googleAccountsProvider.notifier)
          .connectNewAccount();
      if (!mounted) return;
      widget.onToast('Connected Google Drive (${acct.email})');
    } catch (e) {
      if (!mounted) return;
      widget.onToast('$e', isError: true);
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final accounts = ref.watch(googleAccountsProvider);
    final oauthConfigured = ref.watch(googleOAuthServiceProvider).isConfigured;

    return _SettingsSection(
      title: 'Google Drive Accounts (${accounts.length} connected)',
      children: [
        Text(
          'Connect multiple Google accounts to browse, organize, or store files larger than GitHub\'s 100 MB limit. ${DriveQuotaInfo.sharedStorageExplanation}',
          style: theme.typography.caption,
        ),
        const SizedBox(height: LumesteadSpacing.sm),
        if (!oauthConfigured) ...[
          Container(
            padding: const EdgeInsets.all(LumesteadSpacing.sm),
            decoration: BoxDecoration(
              color: colors.surfaceRaised,
              borderRadius: LumesteadRadius.mdAll,
              border: Border.all(color: colors.hairline),
            ),
            child: Text(
              'Google OAuth Client ID is not configured for this build. Provide LUMESTEAD_GOOGLE_WINDOWS_CLIENT_ID / LUMESTEAD_GOOGLE_ANDROID_CLIENT_ID via --dart-define.',
              style: theme.typography.caption,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.sm),
        ],
        Wrap(
          spacing: LumesteadSpacing.xs,
          runSpacing: LumesteadSpacing.xs,
          children: [
            LumesteadButton(
              label: _connecting ? 'Connecting…' : 'Connect Google Account',
              leadingIcon: LumesteadIcons.add,
              isLoading: _connecting,
              onPressed: (_connecting || !oauthConfigured) ? null : _connect,
            ),
          ],
        ),
        for (final acct in accounts) ...[
          const SizedBox(height: LumesteadSpacing.sm),
          Container(
            padding: const EdgeInsets.all(LumesteadSpacing.sm),
            decoration: BoxDecoration(
              color: colors.surfaceRaised,
              borderRadius: LumesteadRadius.mdAll,
              border: Border.all(
                color: acct.needsReauth || acct.isQuotaExhausted
                    ? colors.warning
                    : colors.hairline,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            acct.effectiveName,
                            style: theme.typography.labelMedium,
                          ),
                          Text(acct.email, style: theme.typography.caption),
                        ],
                      ),
                    ),
                    Text(
                      acct.needsReauth
                          ? 'Reconnect needed'
                          : (acct.isQuotaExhausted ? 'Storage full' : 'Synced'),
                      style: theme.typography.caption.copyWith(
                        color: acct.needsReauth || acct.isQuotaExhausted
                            ? colors.warning
                            : colors.accentPrimary,
                      ),
                    ),
                  ],
                ),
                if (acct.quota != null) ...[
                  const SizedBox(height: LumesteadSpacing.xs),
                  Text(
                    '${acct.quota!.summaryLabel} (shared across Drive, Gmail & Photos)',
                    style: theme.typography.caption,
                  ),
                  if (acct.quota!.isApproachingLimit) ...[
                    const SizedBox(height: 2),
                    Text(
                      acct.quota!.isExhausted
                          ? 'Storage limit reached. Choose another account for new uploads.'
                          : 'Approaching Google account storage limit.',
                      style: theme.typography.caption.copyWith(
                        color: colors.warning,
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: LumesteadSpacing.xs),
                Wrap(
                  spacing: LumesteadSpacing.xs,
                  runSpacing: LumesteadSpacing.xs,
                  children: [
                    if (acct.needsReauth)
                      LumesteadButton(
                        label: 'Reconnect',
                        variant: LumesteadButtonVariant.secondary,
                        onPressed: () async {
                          try {
                            await ref
                                .read(googleAccountsProvider.notifier)
                                .reconnectAccount(acct.accountId);
                            widget.onToast('Reconnected ${acct.email}');
                          } catch (e) {
                            widget.onToast('$e', isError: true);
                          }
                        },
                      )
                    else
                      LumesteadButton(
                        label: 'Refresh quota',
                        variant: LumesteadButtonVariant.ghost,
                        onPressed: () async {
                          try {
                            await ref
                                .read(googleDriveStorageProvider)
                                .fetchQuota(acct.accountId);
                            widget.onToast('Refreshed ${acct.email}');
                          } catch (e) {
                            widget.onToast('$e', isError: true);
                          }
                        },
                      ),
                    LumesteadButton(
                      label: 'Disconnect',
                      variant: LumesteadButtonVariant.danger,
                      onPressed: () async {
                        await ref
                            .read(googleAccountsProvider.notifier)
                            .disconnectAccount(acct.accountId);
                        widget.onToast('Disconnected ${acct.email}');
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
