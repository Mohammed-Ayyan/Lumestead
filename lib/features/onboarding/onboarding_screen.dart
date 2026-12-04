import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../data/providers/storage_provider.dart';
import '../../design_system/components/lumestead_app_shell.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_icon_button.dart';
import '../../design_system/components/lumestead_input.dart';
import '../../design_system/components/lumestead_state_view.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_motion.dart';
import '../../design_system/tokens/lumestead_spacing.dart';

enum _OnboardingStep { intro, connect, repository, limits }

/// Guided first-run setup flow introducing self-owned GitHub photo storage,
/// live GitHub authentication (Device Flow / hosted OAuth), repository privacy
/// screening, and Git size limits.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  _OnboardingStep _step = _OnboardingStep.intro;
  String? _selectedRepoId;
  late final TextEditingController _clientIdController;

  @override
  void initState() {
    super.initState();
    _clientIdController = TextEditingController(
      text: ref.read(githubClientIdProvider),
    );
  }

  @override
  void dispose() {
    _clientIdController.dispose();
    super.dispose();
  }

  Future<void> _startSignIn() async {
    const isHostedWeb = AppConfig.isHostedPreviewMode && kIsWeb;
    if (isHostedWeb) {
      if (AppConfig.authBrokerUrl.trim().isEmpty) {
        ref
            .read(toastQueueProvider.notifier)
            .show(
              'LUMESTEAD_GITHUB_AUTH_BROKER_URL is not configured for hosted web login.',
              tone: LumesteadToastTone.danger,
            );
        return;
      }
      final broker = AppConfig.authBrokerUrl.replaceFirst(RegExp(r'/+$'), '');
      final next = Uri.encodeQueryComponent(Uri.base.origin);
      final uri = Uri.parse('$broker/auth/login?next=$next');
      await launchUrl(uri, webOnlyWindowName: '_self');
      return;
    }

    final clientId = _clientIdController.text.trim();
    if (clientId.isEmpty) {
      ref
          .read(toastQueueProvider.notifier)
          .show(
            'Enter your GitHub App Client ID (or pass --dart-define=LUMESTEAD_GITHUB_CLIENT_ID=...).',
            tone: LumesteadToastTone.warning,
          );
      return;
    }
    ref.read(githubClientIdProvider.notifier).setClientId(clientId);
    await ref.read(authControllerProvider.notifier).startNativeDeviceFlow();
  }

  Future<void> _selectRepo(RepositoryDescriptor repo) async {
    if (repo.isPublic) {
      final confirmed = await showLumesteadDialog<bool>(
        context: context,
        title: 'Public repository warning',
        body: Text(
          'All photographs, video clips, and embedded EXIF metadata (including GPS coordinates and camera serial details) in `${repo.fullName}` are world-readable on GitHub.',
          style: LumesteadTheme.of(context).typography.bodyMedium,
        ),
        actions: [
          LumesteadButton(
            label: 'Cancel',
            variant: LumesteadButtonVariant.secondary,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          LumesteadButton(
            label: 'I understand the risks',
            variant: LumesteadButtonVariant.danger,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      );
      if (confirmed != true || !mounted) return;
    }

    ref.read(selectedRepoOverrideProvider.notifier).select(repo);
    setState(() => _selectedRepoId = repo.id);
  }

  Future<void> _openAppInstallationPage() async {
    final slug = AppConfig.githubAppSlug.trim();
    final url = slug.isEmpty
        ? Uri.parse('https://github.com/settings/installations')
        : Uri.parse('https://github.com/apps/$slug/installations/new');
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  void _finishOnboarding() {
    ref.read(onboardingCompletedProvider.notifier).complete();
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final isDark = theme.isDark;
    final brightness = ref.watch(brightnessProvider);
    final authState = ref.watch(authControllerProvider);
    final reposAsync = ref.watch(repositoriesProvider);
    final activeRepo = ref.watch(activeRepositoryProvider);
    final stripGps = ref.watch(stripLocationExifProvider);
    final selectedId = _selectedRepoId ?? activeRepo?.id;

    final pad = theme.isCompact ? LumesteadSpacing.md : LumesteadSpacing.xl;

    return ColoredBox(
      color: colors.background,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: pad,
                vertical: LumesteadSpacing.sm,
              ),
              child: Row(
                children: [
                  Text(AppConfig.appName, style: theme.typography.displayHero),
                  const Spacer(),
                  if (authState.isAuthenticated)
                    Padding(
                      padding: const EdgeInsets.only(
                        right: LumesteadSpacing.xs,
                      ),
                      child: Text(
                        '@${authState.accountLogin ?? 'connected'}',
                        style: theme.typography.labelMedium.copyWith(
                          color: colors.accentPrimary,
                        ),
                      ),
                    ),
                  LumesteadIconButton(
                    icon: brightness == Brightness.dark
                        ? LumesteadIcons.lightMode
                        : LumesteadIcons.darkMode,
                    tooltip: isDark
                        ? 'Switch to light theme'
                        : 'Switch to dark theme',
                    onPressed: () =>
                        ref.read(brightnessProvider.notifier).toggle(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: _StepProgressBar(currentStep: _step),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(pad),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: switch (_step) {
                      _OnboardingStep.intro => _IntroView(
                        isReauthRequired:
                            authState.status == AuthStatus.reauthRequired,
                        authMessage: authState.message,
                        onNext: () =>
                            setState(() => _step = _OnboardingStep.connect),
                      ),
                      _OnboardingStep.connect => _ConnectView(
                        authState: authState,
                        clientIdController: _clientIdController,
                        onStartSignIn: _startSignIn,
                        onCancelDeviceFlow: () => ref
                            .read(authControllerProvider.notifier)
                            .cancelDeviceFlow(),
                        onCopyCode: (code) async {
                          await Clipboard.setData(ClipboardData(text: code));
                          ref
                              .read(toastQueueProvider.notifier)
                              .show(
                                'Device code $code copied to clipboard',
                                tone: LumesteadToastTone.success,
                              );
                        },
                        onOpenDeviceUrl: (uri) => launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        ),
                        onBack: () =>
                            setState(() => _step = _OnboardingStep.intro),
                        onNext: () =>
                            setState(() => _step = _OnboardingStep.repository),
                      ),
                      _OnboardingStep.repository => _ChooseRepoView(
                        reposAsync: reposAsync,
                        selectedId: selectedId,
                        activeRepo: activeRepo,
                        onSelectRepo: _selectRepo,
                        onOpenInstallations: _openAppInstallationPage,
                        onRefreshRepos: () =>
                            ref.invalidate(repositoriesProvider),
                        onBack: () =>
                            setState(() => _step = _OnboardingStep.connect),
                        onNext: () =>
                            setState(() => _step = _OnboardingStep.limits),
                      ),
                      _OnboardingStep.limits => _PrivacyLimitsView(
                        repoLabel:
                            activeRepo?.fullName ?? 'Selected repository',
                        isPublicRepo: activeRepo?.isPublic ?? false,
                        stripGps: stripGps,
                        onToggleStripGps: () => ref
                            .read(stripLocationExifProvider.notifier)
                            .toggle(),
                        onBack: () =>
                            setState(() => _step = _OnboardingStep.repository),
                        onFinish: _finishOnboarding,
                      ),
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepProgressBar extends StatelessWidget {
  const _StepProgressBar({required this.currentStep});

  final _OnboardingStep currentStep;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    const steps = [
      (_OnboardingStep.intro, '01', 'Overview'),
      (_OnboardingStep.connect, '02', 'Connect'),
      (_OnboardingStep.repository, '03', 'Library'),
      (_OnboardingStep.limits, '04', 'Privacy & Limits'),
    ];

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 960),
      child: Row(
        children: [
          for (final entry in steps) ...[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: LumesteadMotion.effectiveDuration(
                      context,
                      LumesteadMotion.fast,
                    ),
                    height: 3,
                    decoration: BoxDecoration(
                      color: entry.$1.index <= currentStep.index
                          ? colors.accentPrimary
                          : colors.hairline,
                      borderRadius: LumesteadRadius.pillAll,
                    ),
                  ),
                  const SizedBox(height: LumesteadSpacing.xxs),
                  Text(
                    theme.isCompact ? entry.$2 : '${entry.$2} · ${entry.$3}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.typography.micro.copyWith(
                      color: entry.$1 == currentStep
                          ? colors.accentPrimary
                          : colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (entry.$1 != _OnboardingStep.limits)
              const SizedBox(width: LumesteadSpacing.xs),
          ],
        ],
      ),
    );
  }
}

class _IntroView extends StatelessWidget {
  const _IntroView({
    required this.isReauthRequired,
    required this.authMessage,
    required this.onNext,
  });

  final bool isReauthRequired;
  final String? authMessage;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    final copyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isReauthRequired) ...[
          Container(
            padding: const EdgeInsets.all(LumesteadSpacing.md),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: LumesteadRadius.mdAll,
              border: Border.all(color: colors.warning),
            ),
            child: Row(
              children: [
                Icon(
                  LumesteadIcons.warning,
                  size: LumesteadSizes.iconMd,
                  color: colors.warning,
                ),
                const SizedBox(width: LumesteadSpacing.sm),
                Expanded(
                  child: Text(
                    authMessage ?? 'GitHub access expired or was revoked. Sign in again to resume syncing.',
                    style: theme.typography.caption,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: LumesteadSpacing.md),
        ],
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: LumesteadSpacing.sm,
            vertical: LumesteadSpacing.xxs,
          ),
          decoration: BoxDecoration(
            color: colors.accentPrimarySubtle,
            borderRadius: LumesteadRadius.pillAll,
          ),
          child: Text(
            'OPEN-SOURCE · GITHUB-BACKED',
            style: theme.typography.micro.copyWith(color: colors.accentPrimary),
          ),
        ),
        const SizedBox(height: LumesteadSpacing.md),
        Text(
          'Your memories. Your storage. Your rules.',
          style: theme.typography.displayHero,
        ),
        const SizedBox(height: LumesteadSpacing.md),
        Text(
          'Lumestead turns your own GitHub repositories into a fast, curated photography library—with zero subscription fees, no third-party media servers, and open JSON sidecar metadata under `.lumestead/`.',
          style: theme.typography.bodyMedium.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: LumesteadSpacing.lg),
        const _FeatureBullet(
          icon: LumesteadIcons.lock,
          title: 'Private by default',
          subtitle: 'Tokens remain in your OS Keychain / Credential Manager and never touch Lumestead servers.',
        ),
        const SizedBox(height: LumesteadSpacing.sm),
        const _FeatureBullet(
          icon: LumesteadIcons.library,
          title: 'Files stay plain files',
          subtitle: 'Original photos and clips stay cleanly organized in folders you can inspect or clone anytime.',
        ),
        const SizedBox(height: LumesteadSpacing.lg),
        LumesteadButton(
          label: isReauthRequired ? 'Reconnect GitHub' : 'Connect GitHub',
          leadingIcon: LumesteadIcons.forward,
          onPressed: onNext,
        ),
      ],
    );

    const visualOverview = _EditorialStorageOverview();

    if (theme.isExpanded) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: LumesteadSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(flex: 6, child: copyColumn),
            const SizedBox(width: LumesteadSpacing.xxl),
            const Expanded(flex: 5, child: visualOverview),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        visualOverview,
        const SizedBox(height: LumesteadSpacing.lg),
        copyColumn,
      ],
    );
  }
}

class _EditorialStorageOverview extends StatelessWidget {
  const _EditorialStorageOverview();

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Container(
      padding: const EdgeInsets.all(LumesteadSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: LumesteadRadius.mdAll,
        border: Border.all(color: colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                LumesteadIcons.repo,
                size: LumesteadSizes.iconMd,
                color: colors.accentPrimary,
              ),
              const SizedBox(width: LumesteadSpacing.xs),
              Text(
                'Repository Architecture',
                style: theme.typography.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: LumesteadSpacing.md),
          const _ArchLine(
            icon: LumesteadIcons.folder,
            label: '2026/kyoto-autumn/',
            note: 'Plain originals & nested folders',
          ),
          const SizedBox(height: LumesteadSpacing.sm),
          const _ArchLine(
            icon: LumesteadIcons.albums,
            label: '.lumestead/albums/*.json',
            note: 'Portable curated & smart albums',
          ),
          const SizedBox(height: LumesteadSpacing.sm),
          const _ArchLine(
            icon: LumesteadIcons.shield,
            label: 'Local Drift SQLite Index',
            note: 'ETag-cached metadata · zero stored blobs',
          ),
        ],
      ),
    );
  }
}

class _ArchLine extends StatelessWidget {
  const _ArchLine({
    required this.icon,
    required this.label,
    required this.note,
  });

  final IconData icon;
  final String label;
  final String note;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Container(
      padding: const EdgeInsets.all(LumesteadSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surfaceRaised,
        borderRadius: LumesteadRadius.smAll,
        border: Border.all(color: colors.hairline),
      ),
      child: Row(
        children: [
          Icon(icon, size: LumesteadSizes.iconMd, color: colors.accentPrimary),
          const SizedBox(width: LumesteadSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.typography.labelMedium),
                Text(note, style: theme.typography.caption),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConnectView extends StatelessWidget {
  const _ConnectView({
    required this.authState,
    required this.clientIdController,
    required this.onStartSignIn,
    required this.onCancelDeviceFlow,
    required this.onCopyCode,
    required this.onOpenDeviceUrl,
    required this.onBack,
    required this.onNext,
  });

  final AuthState authState;
  final TextEditingController clientIdController;
  final VoidCallback onStartSignIn;
  final VoidCallback onCancelDeviceFlow;
  final ValueChanged<String> onCopyCode;
  final ValueChanged<Uri> onOpenDeviceUrl;
  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    const isHostedWeb = AppConfig.isHostedPreviewMode && kIsWeb;
    final challenge = authState.challenge;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Connect GitHub', style: theme.typography.displayHero),
          const SizedBox(height: LumesteadSpacing.xs),
          Text(
            isHostedWeb
                ? 'Hosted Preview signs you in via OAuth PKCE with an HttpOnly session cookie scoped strictly to read-only repository access.'
                : 'Native Lumestead apps authenticate directly with GitHub via Device Flow and store expiring tokens inside OS secure storage.',
            style: theme.typography.bodyMedium.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          if (!isHostedWeb && !authState.isAuthenticated) ...[
            LumesteadTextField(
              controller: clientIdController,
              label: 'GitHub App Client ID',
              placeholder: 'Iv23li...',
              helperText: 'Provided automatically when built with --dart-define-from-file, or paste your own self-hosted GitHub App Client ID.',
              leadingIcon: LumesteadIcons.repo,
              enabled: authState.status != AuthStatus.authorizing,
            ),
            const SizedBox(height: LumesteadSpacing.md),
          ],
          if (authState.message != null &&
              authState.status != AuthStatus.authenticated) ...[
            Container(
              padding: const EdgeInsets.all(LumesteadSpacing.md),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: LumesteadRadius.mdAll,
                border: Border.all(color: colors.danger),
              ),
              child: Row(
                children: [
                  Icon(
                    LumesteadIcons.error,
                    size: LumesteadSizes.iconMd,
                    color: colors.danger,
                  ),
                  const SizedBox(width: LumesteadSpacing.sm),
                  Expanded(
                    child: Text(
                      authState.message!,
                      style: theme.typography.caption,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: LumesteadSpacing.md),
          ],
          Container(
            padding: const EdgeInsets.all(LumesteadSpacing.lg),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: LumesteadRadius.mdAll,
              border: Border.all(
                color: authState.isAuthenticated
                    ? colors.accentPrimary
                    : colors.hairline,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (authState.isAuthenticated) ...[
                  Row(
                    children: [
                      Icon(
                        LumesteadIcons.checkCircle,
                        size: LumesteadSizes.iconLg,
                        color: colors.accentPrimary,
                      ),
                      const SizedBox(width: LumesteadSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Signed in as @${authState.accountLogin ?? 'connected'}',
                              style: theme.typography.titleMedium,
                            ),
                            Text(
                              'GitHub App authorization active · read-only repository discovery ready',
                              style: theme.typography.caption,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ] else if (authState.status == AuthStatus.authorizing &&
                    challenge != null) ...[
                  Text(
                    'Enter this code on GitHub',
                    style: theme.typography.titleMedium,
                  ),
                  const SizedBox(height: LumesteadSpacing.xs),
                  Text(
                    'Waiting for GitHub Device Flow confirmation. Never share this code with anyone else.',
                    style: theme.typography.caption,
                  ),
                  const SizedBox(height: LumesteadSpacing.md),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: LumesteadSpacing.md,
                      vertical: LumesteadSpacing.md,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceRaised,
                      borderRadius: LumesteadRadius.smAll,
                      border: Border.all(color: colors.accentPrimary),
                    ),
                    child: Text(
                      challenge.userCode,
                      style: theme.typography.displayHero.copyWith(
                        letterSpacing: 3,
                        color: colors.accentPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: LumesteadSpacing.md),
                  Wrap(
                    spacing: LumesteadSpacing.sm,
                    runSpacing: LumesteadSpacing.sm,
                    children: [
                      LumesteadButton(
                        label: 'Copy code',
                        leadingIcon: LumesteadIcons.check,
                        variant: LumesteadButtonVariant.secondary,
                        onPressed: () => onCopyCode(challenge.userCode),
                      ),
                      LumesteadButton(
                        label: 'Open github.com/login/device',
                        leadingIcon: LumesteadIcons.publicGlobe,
                        onPressed: () =>
                            onOpenDeviceUrl(challenge.verificationUri),
                      ),
                      LumesteadButton(
                        label: 'Cancel',
                        variant: LumesteadButtonVariant.ghost,
                        onPressed: onCancelDeviceFlow,
                      ),
                    ],
                  ),
                ] else ...[
                  Row(
                    children: [
                      Icon(
                        LumesteadIcons.repo,
                        size: LumesteadSizes.iconLg,
                        color: colors.textSecondary,
                      ),
                      const SizedBox(width: LumesteadSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Sign in with GitHub',
                              style: theme.typography.titleMedium,
                            ),
                            Text(
                              isHostedWeb
                                  ? 'Redirects to GitHub OAuth and returns to this preview.'
                                  : 'Generates a one-time 8-character device verification code.',
                              style: theme.typography.caption,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: LumesteadSpacing.md),
                  LumesteadButton(
                    label: isHostedWeb
                        ? 'Continue with GitHub'
                        : 'Start GitHub Device Sign-In',
                    leadingIcon: LumesteadIcons.branch,
                    onPressed: onStartSignIn,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          Wrap(
            spacing: LumesteadSpacing.sm,
            runSpacing: LumesteadSpacing.sm,
            children: [
              LumesteadButton(
                label: 'Back',
                variant: LumesteadButtonVariant.secondary,
                onPressed: onBack,
              ),
              LumesteadButton(
                label: 'Choose repository',
                leadingIcon: LumesteadIcons.forward,
                onPressed: authState.isAuthenticated ? onNext : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChooseRepoView extends StatelessWidget {
  const _ChooseRepoView({
    required this.reposAsync,
    required this.selectedId,
    required this.activeRepo,
    required this.onSelectRepo,
    required this.onOpenInstallations,
    required this.onRefreshRepos,
    required this.onBack,
    required this.onNext,
  });

  final AsyncValue<List<RepositoryDescriptor>> reposAsync;
  final String? selectedId;
  final RepositoryDescriptor? activeRepo;
  final ValueChanged<RepositoryDescriptor> onSelectRepo;
  final VoidCallback onOpenInstallations;
  final VoidCallback onRefreshRepos;
  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 660),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Choose a repository', style: theme.typography.displayHero),
          const SizedBox(height: LumesteadSpacing.xs),
          Text(
            'Only repositories where you installed the Lumestead GitHub App appear below. Lumestead never flips a repository public—and always requires explicit acknowledgement for public repositories.',
            style: theme.typography.bodyMedium.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.md),
          Wrap(
            spacing: LumesteadSpacing.sm,
            runSpacing: LumesteadSpacing.sm,
            children: [
              LumesteadButton(
                label: 'Install on repositories',
                leadingIcon: LumesteadIcons.publicGlobe,
                variant: LumesteadButtonVariant.secondary,
                onPressed: onOpenInstallations,
              ),
              LumesteadButton(
                label: 'Refresh list',
                leadingIcon: LumesteadIcons.refresh,
                variant: LumesteadButtonVariant.secondary,
                onPressed: onRefreshRepos,
              ),
            ],
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          reposAsync.when(
            loading: () => Padding(
              padding: const EdgeInsets.all(LumesteadSpacing.md),
              child: Text(
                'Loading installed repositories…',
                style: theme.typography.bodyMedium,
              ),
            ),
            error: (err, _) => LumesteadStateView(
              kind: LumesteadStateKind.error,
              title: 'Unable to load installations',
              message: err.toString(),
              primaryActionLabel: 'Retry',
              onPrimaryAction: onRefreshRepos,
            ),
            data: (repos) => repos.isEmpty
                ? LumesteadStateView(
                    kind: LumesteadStateKind.empty,
                    title: 'No repositories installed yet',
                    message: 'Install the Lumestead GitHub App on at least one photo repository on GitHub, then click Refresh list.',
                    primaryActionLabel: 'Install on GitHub',
                    onPrimaryAction: onOpenInstallations,
                  )
                : Column(
                    children: [
                      for (final repo in repos)
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: LumesteadSpacing.xs,
                          ),
                          child: _RepoOptionTile(
                            repo: repo,
                            selected: repo.id == selectedId,
                            onTap: () => onSelectRepo(repo),
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          Wrap(
            spacing: LumesteadSpacing.sm,
            runSpacing: LumesteadSpacing.sm,
            children: [
              LumesteadButton(
                label: 'Back',
                variant: LumesteadButtonVariant.secondary,
                onPressed: onBack,
              ),
              LumesteadButton(
                label: 'Review privacy & limits',
                leadingIcon: LumesteadIcons.forward,
                onPressed: activeRepo != null ? onNext : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RepoOptionTile extends StatelessWidget {
  const _RepoOptionTile({
    required this.repo,
    required this.selected,
    required this.onTap,
  });

  final RepositoryDescriptor repo;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final title = friendlyLibraryLabel(repo.fullName);

    return Semantics(
      button: true,
      selected: selected,
      label:
          '$title (${repo.fullName}), ${repo.isPublic ? 'Public repository' : 'Private repository'}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
            minHeight: LumesteadSizes.minTouchTarget,
          ),
          padding: const EdgeInsets.all(LumesteadSpacing.md),
          decoration: BoxDecoration(
            color: selected ? colors.accentPrimarySubtle : colors.surface,
            borderRadius: LumesteadRadius.mdAll,
            border: Border.all(
              color: selected ? colors.accentPrimary : colors.hairline,
              width: selected
                  ? LumesteadSizes.focusRingWidth
                  : LumesteadSizes.borderHairline,
            ),
          ),
          child: Row(
            children: [
              Icon(
                repo.isPublic
                    ? LumesteadIcons.publicGlobe
                    : LumesteadIcons.lock,
                size: LumesteadSizes.iconMd,
                color: repo.isPublic ? colors.warning : colors.accentPrimary,
              ),
              const SizedBox(width: LumesteadSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.typography.titleMedium),
                    Text(
                      '${repo.fullName} · ${repo.isPublic ? 'PUBLIC (warning required)' : 'Private'} · ${(repo.approxSizeBytes / (1024 * 1024)).round()} MB',
                      style: theme.typography.caption,
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  LumesteadIcons.checkCircle,
                  size: LumesteadSizes.iconMd,
                  color: colors.accentPrimary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrivacyLimitsView extends StatelessWidget {
  const _PrivacyLimitsView({
    required this.repoLabel,
    required this.isPublicRepo,
    required this.stripGps,
    required this.onToggleStripGps,
    required this.onBack,
    required this.onFinish,
  });

  final String repoLabel;
  final bool isPublicRepo;
  final bool stripGps;
  final VoidCallback onToggleStripGps;
  final VoidCallback onBack;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Privacy & storage boundaries',
            style: theme.typography.displayHero,
          ),
          const SizedBox(height: LumesteadSpacing.xs),
          Text(
            'Selected library: ${friendlyLibraryLabel(repoLabel)} (`$repoLabel`, ${isPublicRepo ? 'Public' : 'Private'}). Review Git limits before browsing your library:',
            style: theme.typography.bodyMedium.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          const Wrap(
            spacing: LumesteadSpacing.sm,
            runSpacing: LumesteadSpacing.sm,
            children: [
              _LimitCard(
                title: '100 MiB per file',
                detail: 'Git blocks files above 100 MiB and warns at 50 MiB. Large video clips show size guards.',
              ),
              _LimitCard(
                title: '1–5 GB per repository',
                detail: 'Split archives cleanly by year or album once a repository approaches 1–5 GB so sync stays fast.',
              ),
            ],
          ),
          const SizedBox(height: LumesteadSpacing.md),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Strip GPS location EXIF on upload',
                        style: theme.typography.titleMedium,
                      ),
                      Text(
                        'On by default. Keeps coordinates off Git history while preserving camera & lens metadata.',
                        style: theme.typography.caption,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: LumesteadSpacing.sm),
                LumesteadButton(
                  label: stripGps ? 'On' : 'Off',
                  variant: stripGps
                      ? LumesteadButtonVariant.primary
                      : LumesteadButtonVariant.secondary,
                  onPressed: onToggleStripGps,
                ),
              ],
            ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          Wrap(
            spacing: LumesteadSpacing.sm,
            runSpacing: LumesteadSpacing.sm,
            children: [
              LumesteadButton(
                label: 'Back',
                variant: LumesteadButtonVariant.secondary,
                onPressed: onBack,
              ),
              LumesteadButton(
                label: 'Open my library',
                leadingIcon: LumesteadIcons.check,
                onPressed: onFinish,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LimitCard extends StatelessWidget {
  const _LimitCard({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 260, maxWidth: 320),
      child: Container(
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
            const SizedBox(height: LumesteadSpacing.xxs),
            Text(detail, style: theme.typography.caption),
          ],
        ),
      ),
    );
  }
}

class _FeatureBullet extends StatelessWidget {
  const _FeatureBullet({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: LumesteadSizes.iconMd, color: colors.accentPrimary),
        const SizedBox(width: LumesteadSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.typography.labelMedium),
              Text(subtitle, style: theme.typography.caption),
            ],
          ),
        ),
      ],
    );
  }
}
