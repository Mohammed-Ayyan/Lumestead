import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../data/providers/storage_provider.dart';
import '../../design_system/components/lumestead_app_shell.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_icon_button.dart';
import '../../design_system/components/lumestead_state_view.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_motion.dart';
import '../../design_system/tokens/lumestead_spacing.dart';

enum _OnboardingStep { intro, connect, repository, limits }

/// Guided first-run setup flow introducing self-owned GitHub photo storage,
/// mock account connection, repository privacy screening, and Git size limits.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  _OnboardingStep _step = _OnboardingStep.intro;
  bool _mockAccountConnected = false;
  bool _isConnecting = false;
  String? _selectedRepoId;

  Future<void> _connectMockGitHub() async {
    setState(() => _isConnecting = true);
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;
    setState(() {
      _isConnecting = false;
      _mockAccountConnected = true;
    });
    ref
        .read(toastQueueProvider.notifier)
        .show(
          'Connected mock GitHub account @studio-lumestead (Device Flow preview)',
          tone: LumesteadToastTone.success,
        );
  }

  Future<void> _selectRepo(RepositoryDescriptor repo) async {
    if (repo.isPublic) {
      final confirmed = await showLumesteadDialog<bool>(
        context: context,
        title: 'Public repository warning',
        body: Text(
          'All photographs, video clips, and embedded EXIF metadata (including GPS coordinates and camera serial details) uploaded to `${repo.fullName}` are world-readable on GitHub.',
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
            // Quiet editorial top bar
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: pad,
                vertical: LumesteadSpacing.sm,
              ),
              child: Row(
                children: [
                  Text(AppConfig.appName, style: theme.typography.displayHero),
                  const Spacer(),
                  LumesteadButton(
                    label: 'Skip to demo',
                    variant: LumesteadButtonVariant.ghost,
                    onPressed: _finishOnboarding,
                  ),
                  const SizedBox(width: LumesteadSpacing.xs),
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
            // Step indicator bar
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
                        onNext: () =>
                            setState(() => _step = _OnboardingStep.connect),
                        onSkip: _finishOnboarding,
                      ),
                      _OnboardingStep.connect => _ConnectView(
                        connected: _mockAccountConnected,
                        isConnecting: _isConnecting,
                        onConnect: _connectMockGitHub,
                        onBack: () =>
                            setState(() => _step = _OnboardingStep.intro),
                        onNext: () =>
                            setState(() => _step = _OnboardingStep.repository),
                      ),
                      _OnboardingStep.repository => _ChooseRepoView(
                        reposAsync: reposAsync,
                        selectedId: selectedId,
                        onSelectRepo: _selectRepo,
                        onBack: () =>
                            setState(() => _step = _OnboardingStep.connect),
                        onNext: () =>
                            setState(() => _step = _OnboardingStep.limits),
                      ),
                      _OnboardingStep.limits => _PrivacyLimitsView(
                        repoLabel: activeRepo?.fullName ?? 'Memories Archive',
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
  const _IntroView({required this.onNext, required this.onSkip});

  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    final copyColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
          'Lumestead turns your own GitHub repositories into a fast, curated photography library—with zero subscription fees, no cloud lock-in, and open JSON sidecar metadata under `.lumestead/`.',
          style: theme.typography.bodyMedium.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: LumesteadSpacing.lg),
        const _FeatureBullet(
          icon: LumesteadIcons.lock,
          title: 'Private by default',
          subtitle: 'Tokens remain in your OS Keychain / Credential Manager and never touch third-party servers.',
        ),
        const SizedBox(height: LumesteadSpacing.sm),
        const _FeatureBullet(
          icon: LumesteadIcons.library,
          title: 'Files stay plain files',
          subtitle: 'Original photos and clips stay cleanly organized in folders you can inspect or clone anytime.',
        ),
        const SizedBox(height: LumesteadSpacing.lg),
        Wrap(
          spacing: LumesteadSpacing.sm,
          runSpacing: LumesteadSpacing.sm,
          children: [
            LumesteadButton(
              label: 'Set up workspace',
              leadingIcon: LumesteadIcons.forward,
              onPressed: onNext,
            ),
            LumesteadButton(
              label: 'Browse 44 sample items',
              variant: LumesteadButtonVariant.secondary,
              onPressed: onSkip,
            ),
          ],
        ),
      ],
    );

    final visualTriptych = _EditorialTriptych();

    if (theme.isExpanded) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: LumesteadSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(flex: 6, child: copyColumn),
            const SizedBox(width: LumesteadSpacing.xxl),
            Expanded(flex: 5, child: visualTriptych),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        visualTriptych,
        const SizedBox(height: LumesteadSpacing.lg),
        copyColumn,
      ],
    );
  }
}

class _EditorialTriptych extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Container(
      padding: const EdgeInsets.all(LumesteadSpacing.sm),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: LumesteadRadius.mdAll,
        border: Border.all(color: colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 16 / 10,
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: ClipRRect(
                    borderRadius: LumesteadRadius.gridTileAll,
                    child: Image.asset(
                      'assets/demo/photos/lumestead_demo_002.jpg',
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                    ),
                  ),
                ),
                const SizedBox(width: LumesteadSpacing.gridGapExpanded),
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: LumesteadRadius.gridTileAll,
                          child: Image.asset(
                            'assets/demo/photos/lumestead_demo_005.jpg',
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                          ),
                        ),
                      ),
                      const SizedBox(height: LumesteadSpacing.gridGapExpanded),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: LumesteadRadius.gridTileAll,
                          child: Image.asset(
                            'assets/demo/photos/lumestead_demo_006.jpg',
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: LumesteadSpacing.xs),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: colors.accentPrimary,
                  borderRadius: LumesteadRadius.pillAll,
                ),
              ),
              const SizedBox(width: LumesteadSpacing.xs),
              Expanded(
                child: Text(
                  'Sample demo catalogue · 41 CC0 photographs & 3 public-domain clips',
                  style: theme.typography.caption,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConnectView extends StatelessWidget {
  const _ConnectView({
    required this.connected,
    required this.isConnecting,
    required this.onConnect,
    required this.onBack,
    required this.onNext,
  });

  final bool connected;
  final bool isConnecting;
  final VoidCallback onConnect;
  final VoidCallback onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Connect GitHub', style: theme.typography.displayHero),
          const SizedBox(height: LumesteadSpacing.xs),
          Text(
            'Installed Lumestead apps authenticate directly with GitHub via Device Flow and store expiring credentials (`ghu_` 8-hour token + rotated `ghr_` refresh token) inside native OS secure storage.',
            style: theme.typography.bodyMedium.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          Container(
            padding: const EdgeInsets.all(LumesteadSpacing.lg),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: LumesteadRadius.mdAll,
              border: Border.all(
                color: connected ? colors.accentPrimary : colors.hairline,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      connected
                          ? LumesteadIcons.checkCircle
                          : LumesteadIcons.repo,
                      size: LumesteadSizes.iconLg,
                      color: connected
                          ? colors.accentPrimary
                          : colors.textSecondary,
                    ),
                    const SizedBox(width: LumesteadSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            connected
                                ? 'Signed in as @studio-lumestead'
                                : 'Phase 1 Mock Account Connection',
                            style: theme.typography.titleMedium,
                          ),
                          Text(
                            connected
                                ? 'Least-privilege repo metadata & contents simulation active'
                                : 'Test full navigation and privacy gates using bundled mock repositories.',
                            style: theme.typography.caption,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: LumesteadSpacing.md),
                LumesteadButton(
                  label: connected
                      ? 'Reconnect mock account'
                      : 'Connect mock GitHub account',
                  leadingIcon: LumesteadIcons.branch,
                  isLoading: isConnecting,
                  variant: connected
                      ? LumesteadButtonVariant.secondary
                      : LumesteadButtonVariant.primary,
                  onPressed: onConnect,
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
                label: 'Choose repository',
                leadingIcon: LumesteadIcons.forward,
                onPressed: onNext,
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
    required this.onSelectRepo,
    required this.onBack,
    required this.onNext,
  });

  final AsyncValue<List<RepositoryDescriptor>> reposAsync;
  final String? selectedId;
  final ValueChanged<RepositoryDescriptor> onSelectRepo;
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
            'Select the GitHub repository used for this library. Lumestead never flips a repository public—and always warns you before opening a public repository.',
            style: theme.typography.bodyMedium.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          reposAsync.when(
            loading: () => Padding(
              padding: const EdgeInsets.all(LumesteadSpacing.md),
              child: Text(
                'Loading repositories…',
                style: theme.typography.bodyMedium,
              ),
            ),
            error: (_, _) => const LumesteadStateView(
              kind: LumesteadStateKind.error,
              title: 'Unable to load repositories',
              message: 'Check mock storage provider configuration.',
            ),
            data: (repos) => Column(
              children: [
                for (final repo in repos)
                  Padding(
                    padding: const EdgeInsets.only(bottom: LumesteadSpacing.xs),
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
                onPressed: onNext,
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
            'Selected library: ${friendlyLibraryLabel(repoLabel)} (`$repoLabel`, ${isPublicRepo ? 'Public' : 'Private'}). Review Git limits before importing your archive:',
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
                detail: 'Git blocks pushes above 100 MiB and warns at 50 MiB. Large video clips show size guards pre-upload.',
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
