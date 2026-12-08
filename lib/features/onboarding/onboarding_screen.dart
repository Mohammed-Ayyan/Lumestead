import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/errors/user_facing_error.dart';
import '../../data/providers/github/github_auth_service.dart';
import '../../data/providers/github/github_storage_provider.dart';
import '../../data/providers/storage_provider.dart';
import '../../design_system/components/lumestead_app_shell.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_error_banner.dart';
import '../../design_system/components/lumestead_icon_button.dart';
import '../../design_system/components/lumestead_state_view.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_motion.dart';
import '../../design_system/tokens/lumestead_spacing.dart';
import 'connect_flow_state.dart';
import 'hosted_demo_widgets.dart';

/// Guided, resumable onboarding & GitHub connection flow driven by real state
/// (token present? active installation/repos? repository selected?).
///
/// End users never see Client IDs, env files, tokens, or terminal steps.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({
    super.key,
    this.initialStepOverride,
    this.mode = ConnectAppMode.readOnly,
  });

  final ConnectStep? initialStepOverride;
  final ConnectAppMode mode;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  bool _userInitiatedSignIn = false;
  bool _showSignupHelp = false;
  bool _waitingForGithubInstall = false;
  bool _showAccessDetails = false;
  bool _stepBackToAccount = false;
  bool _stepReviewDoneReady = false;
  String? _selectedRepoId;

  Timer? _countdownTimer;
  Timer? _installPollTimer;
  int _installPollAttempt = 0;
  DateTime? _lastFocusCheckAt;
  AppLifecycleListener? _lifecycleListener;

  bool get _isManagement => widget.mode == ConnectAppMode.management;

  AuthController get _authNotifier => _isManagement
      ? ref.read(managementAuthControllerProvider.notifier)
      : ref.read(authControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: _handleWindowRegainedFocus,
      onShow: _handleWindowRegainedFocus,
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed) {
          _handleWindowRegainedFocus();
        }
      },
    );
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final auth = _isManagement
          ? ref.read(managementAuthControllerProvider)
          : ref.read(authControllerProvider);
      if (auth.status == AuthStatus.authorizing &&
          auth.challengeExpiresAt != null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _installPollTimer?.cancel();
    _lifecycleListener?.dispose();
    super.dispose();
  }

  void _invalidateActiveInspections({bool resetBackoff = false}) {
    if (resetBackoff) _installPollAttempt = 0;
    if (_isManagement) {
      ref.invalidate(managementInstallationInspectionProvider);
    } else {
      ref.invalidate(installationInspectionProvider);
    }
    ref.invalidate(repositoriesProvider);
  }

  void _handleWindowRegainedFocus() {
    if (!mounted) return;
    final now = DateTime.now();
    if (_lastFocusCheckAt != null &&
        now.difference(_lastFocusCheckAt!) <
            const Duration(milliseconds: 400)) {
      return;
    }
    final auth = _isManagement
        ? ref.read(managementAuthControllerProvider)
        : ref.read(authControllerProvider);
    if (!auth.isAuthenticated) return;
    final inspection = _isManagement
        ? ref.read(managementInstallationInspectionProvider).value
        : ref.read(installationInspectionProvider).value;
    // Immediately re-check on window regain focus whenever still awaiting repositories.
    if (_waitingForGithubInstall ||
        inspection == null ||
        inspection.repositories.isEmpty) {
      _lastFocusCheckAt = now;
      _invalidateActiveInspections(resetBackoff: true);
    }
  }

  void _scheduleInstallPoll() {
    _installPollTimer?.cancel();
    if (!_waitingForGithubInstall) return;
    final delay = ConnectFlowResolver.installPollDelay(_installPollAttempt++);
    _installPollTimer = Timer(delay, () {
      if (!mounted || !_waitingForGithubInstall) return;
      final auth = _isManagement
          ? ref.read(managementAuthControllerProvider)
          : ref.read(authControllerProvider);
      if (!auth.isAuthenticated) return;
      _invalidateActiveInspections();
      _scheduleInstallPoll();
    });
  }

  void _stopInstallPolling() {
    _installPollTimer?.cancel();
    if (_waitingForGithubInstall && mounted) {
      setState(() => _waitingForGithubInstall = false);
    }
  }

  Future<void> _startSignIn() async {
    setState(() {
      _userInitiatedSignIn = true;
      _stepBackToAccount = false;
    });

    const isHostedWeb = AppConfig.isHostedPreviewMode && kIsWeb;
    if (isHostedWeb) {
      if (_isManagement) {
        ref
            .read(toastQueueProvider.notifier)
            .show(
              'Hosted web preview is permanently read-only.',
              tone: LumesteadToastTone.info,
            );
        return;
      }
      if (AppConfig.authBrokerUrl.trim().isEmpty) {
        ref
            .read(toastQueueProvider.notifier)
            .show(
              'Hosted preview login broker is not configured.',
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

    final clientId = _isManagement
        ? ref.read(managementClientIdProvider).trim()
        : ref.read(githubClientIdProvider).trim();
    if (clientId.isEmpty) {
      return; // Renders developer-facing missingClientId error
    }
    await _authNotifier.startNativeDeviceFlow();
  }

  Future<void> _openGithubUrl(Uri url) async {
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  void _startPublicDemo() {
    ref.read(publicDemoModeProvider.notifier).enterDemo();
    if (mounted) context.go('/');
  }

  Future<void> _openAppDownload([String? url]) async {
    final target = (url != null && url.trim().isNotEmpty)
        ? url.trim()
        : AppConfig.releasesDownloadUrl;
    await _openGithubUrl(Uri.parse(target));
  }

  Future<void> _openInstallPermissions() async {
    final slug = _isManagement
        ? ref.read(managementAppSlugProvider)
        : ref.read(githubAppSlugProvider);
    final url = ConnectFlowResolver.buildInstallAppUri(slug);
    setState(() {
      _waitingForGithubInstall = true;
      _installPollAttempt = 0;
    });
    _scheduleInstallPoll();
    await _openGithubUrl(url);
  }

  Future<void> _openCreatePrivateRepo() async {
    final url = ConnectFlowResolver.buildCreatePrivateRepoUri();
    setState(() {
      _waitingForGithubInstall = true;
      _installPollAttempt = 0;
    });
    _scheduleInstallPoll();
    await _openGithubUrl(url);
  }

  Future<void> _selectRepo(RepositoryDescriptor repo) async {
    if (repo.isPublic) {
      final confirmed = await showLumesteadDialog<bool>(
        context: context,
        title: 'Public repository warning',
        body: Text(
          'All photographs, video clips, and embedded EXIF metadata (including GPS coordinates and camera details) in `${repo.fullName}` are world-readable on GitHub.',
          style: LumesteadTheme.of(context).typography.bodyMedium,
        ),
        actions: [
          LumesteadButton(
            label: 'Cancel',
            variant: LumesteadButtonVariant.secondary,
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pop(false),
          ),
          LumesteadButton(
            label: 'I understand the risks',
            variant: LumesteadButtonVariant.danger,
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pop(true),
          ),
        ],
      );
      if (confirmed != true || !mounted) return;
    }

    ref.read(selectedRepoOverrideProvider.notifier).select(repo);
    setState(() {
      _selectedRepoId = repo.id;
      _stepReviewDoneReady = true;
    });
  }

  void _finishOnboarding() {
    _stopInstallPolling();
    if (!_isManagement) {
      ref.read(onboardingCompletedProvider.notifier).complete();
    }
    context.go(_isManagement ? '/settings' : '/');
  }

  ConnectStep _effectiveStep({
    required AuthState auth,
    required InstallationInspection? inspection,
    required RepositoryDescriptor? activeRepo,
    required bool onboarded,
  }) {
    if (widget.initialStepOverride != null && !_userInitiatedSignIn) {
      return widget.initialStepOverride!;
    }
    if (!_isManagement && !auth.isAuthenticated && _stepBackToAccount) {
      return ConnectStep.account;
    }
    final resolved = ConnectFlowResolver.resolveStep(
      auth: auth,
      inspection: inspection,
      selectedRepo: _stepReviewDoneReady
          ? activeRepo
          : ref.watch(selectedRepoOverrideProvider),
      hasCompletedOnboarding: onboarded,
      userInitiatedSignIn: _userInitiatedSignIn,
      mode: widget.mode,
      targetRepo: _isManagement ? activeRepo : null,
    );
    return resolved;
  }

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final isDark = theme.isDark;
    final brightness = ref.watch(brightnessProvider);
    final authState = _isManagement
        ? ref.watch(managementAuthControllerProvider)
        : ref.watch(authControllerProvider);
    final clientId = _isManagement
        ? ref.watch(managementClientIdProvider)
        : ref.watch(githubClientIdProvider);
    final appSlug = _isManagement
        ? ref.watch(managementAppSlugProvider)
        : ref.watch(githubAppSlugProvider);
    final inspectionAsync = _isManagement
        ? ref.watch(managementInstallationInspectionProvider)
        : ref.watch(installationInspectionProvider);
    final inspection = inspectionAsync.value;
    final selectedOverride = ref.watch(selectedRepoOverrideProvider);
    final activeRepo = ref.watch(activeRepositoryProvider);
    final onboarded = ref.watch(onboardingCompletedProvider);
    final isHostedPreview =
        !_isManagement && ref.watch(hostedPreviewUiEnabledProvider);
    final hostedBudget = isHostedPreview
        ? ref.watch(hostedBudgetProvider)
        : null;

    final mgmtTargetReady =
        !_isManagement ||
        activeRepo == null ||
        (inspection?.repositories.any(
              (r) => r.fullName == activeRepo.fullName,
            ) ??
            false);
    if (inspection != null &&
        inspection.repositories.isNotEmpty &&
        mgmtTargetReady &&
        _waitingForGithubInstall) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _stopInstallPolling(),
      );
    }

    final step = _effectiveStep(
      auth: authState,
      inspection: inspection,
      activeRepo: activeRepo,
      onboarded: onboarded,
    );

    final checklist = ConnectChecklistStatus.from(
      currentStep: step,
      auth: authState,
      inspection: inspection,
      selectedRepo: selectedOverride ?? activeRepo,
    );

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
                  if (_isManagement)
                    Padding(
                      padding: const EdgeInsets.only(
                        right: LumesteadSpacing.xs,
                      ),
                      child: LumesteadIconButton(
                        icon: LumesteadIcons.back,
                        tooltip: 'Back to settings',
                        onPressed: () {
                          _stopInstallPolling();
                          context.go('/settings');
                        },
                      ),
                    ),
                  Text(
                    _isManagement
                        ? '${AppConfig.appName} · Editing'
                        : AppConfig.appName,
                    style: theme.typography.displayHero,
                  ),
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
              child: _ChecklistHeader(currentStep: step, status: checklist),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(pad),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: switch (step) {
                      ConnectStep.account => _AccountWelcomeView(
                        showSignupHelp: _showSignupHelp,
                        onToggleSignupHelp: () =>
                            setState(() => _showSignupHelp = !_showSignupHelp),
                        onOpenSignup: () => _openGithubUrl(
                          Uri.parse('https://github.com/signup'),
                        ),
                        onContinueToSignIn: _startSignIn,
                        isHostedPreview: isHostedPreview,
                        hostedBudget: hostedBudget,
                        onTryDemo: _startPublicDemo,
                        onOpenDownload: () =>
                            _openAppDownload(hostedBudget?.downloadUrl),
                      ),
                      ConnectStep.signIn => _SignInStepView(
                        authState: authState,
                        isManagement: _isManagement,
                        clientIdMissing:
                            clientId.trim().isEmpty &&
                            !(AppConfig.isHostedPreviewMode && kIsWeb),
                        appSlug: appSlug,
                        onStartSignIn: _startSignIn,
                        onOpenDeviceUrl: (uri) {
                          if (ConnectFlowResolver.isOfficialDeviceVerificationUri(
                            uri,
                          )) {
                            _openGithubUrl(uri);
                          }
                        },
                        onCopyCode: (code) async {
                          await Clipboard.setData(ClipboardData(text: code));
                          ref
                              .read(toastQueueProvider.notifier)
                              .show(
                                'Code $code copied to clipboard',
                                tone: LumesteadToastTone.success,
                              );
                        },
                        onCancel: () {
                          _authNotifier.cancelDeviceFlow();
                          if (_isManagement) {
                            context.go('/settings');
                            return;
                          }
                          setState(() {
                            _userInitiatedSignIn = false;
                            _stepBackToAccount = true;
                          });
                        },
                        onOpenAdvancedSettings: () => context.go('/settings'),
                      ),
                      ConnectStep.allowAccess => _AllowAccessStepView(
                        inspectionAsync: inspectionAsync,
                        mode: widget.mode,
                        targetRepo: _isManagement ? activeRepo : null,
                        appSlug: appSlug,
                        accountLogin: authState.accountLogin,
                        storage: ref.watch(storageProvider),
                        waitingForGithub: _waitingForGithubInstall,
                        showDetails: _showAccessDetails,
                        onToggleDetails: () => setState(
                          () => _showAccessDetails = !_showAccessDetails,
                        ),
                        onOpenPermissions: _openInstallPermissions,
                        onCreatePrivateRepo: _openCreatePrivateRepo,
                        onRefreshNow: () =>
                            _invalidateActiveInspections(resetBackoff: true),
                        onOpenFixUrl: _openGithubUrl,
                        onSignOut: () => _authNotifier.disconnect(),
                      ),
                      ConnectStep.chooseRepository => _ChooseRepositoryStepView(
                        repos: inspection?.repositories ?? const [],
                        selectedId: _selectedRepoId ?? selectedOverride?.id,
                        selectedRepo: selectedOverride,
                        hasSsoPartial: inspection?.hasSsoPartial ?? false,
                        onSelectRepo: _selectRepo,
                        onCreatePrivateRepo: _openCreatePrivateRepo,
                        onChangeAllowedRepos: _openInstallPermissions,
                        onAuthorizeSso: () => _openGithubUrl(
                          Uri.parse('https://github.com/settings/connections'),
                        ),
                        onContinue: () =>
                            setState(() => _stepReviewDoneReady = true),
                      ),
                      ConnectStep.done => _DoneStepView(
                        repo: selectedOverride ?? activeRepo,
                        isManagement: _isManagement,
                        onOpenInstallations: () => _openGithubUrl(
                          Uri.parse(
                            'https://github.com/settings/installations',
                          ),
                        ),
                        onChangeRepo: () => setState(() {
                          _stepReviewDoneReady = false;
                          ref
                              .read(selectedRepoOverrideProvider.notifier)
                              .clear();
                        }),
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

class _ChecklistHeader extends StatelessWidget {
  const _ChecklistHeader({required this.currentStep, required this.status});

  final ConnectStep currentStep;
  final ConnectChecklistStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final steps = [
      (
        'GitHub account',
        status.accountDone,
        currentStep == ConnectStep.account,
      ),
      ('Sign in', status.signInDone, currentStep == ConnectStep.signIn),
      (
        'Allow access',
        status.allowAccessDone,
        currentStep == ConnectStep.allowAccess,
      ),
      (
        'Choose repository',
        status.chooseRepoDone,
        currentStep == ConnectStep.chooseRepository ||
            currentStep == ConnectStep.done,
      ),
    ];

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 960),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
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
                      color: (steps[i].$2 || steps[i].$3)
                          ? colors.accentPrimary
                          : colors.hairline,
                      borderRadius: LumesteadRadius.pillAll,
                    ),
                  ),
                  const SizedBox(height: LumesteadSpacing.xxs),
                  Row(
                    children: [
                      if (steps[i].$2) ...[
                        Icon(
                          LumesteadIcons.checkCircle,
                          size: 12,
                          color: colors.accentPrimary,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          steps[i].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.typography.micro.copyWith(
                            color: (steps[i].$2 || steps[i].$3)
                                ? colors.accentPrimary
                                : colors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (i < steps.length - 1)
              const SizedBox(width: LumesteadSpacing.xs),
          ],
        ],
      ),
    );
  }
}

class _AccountWelcomeView extends StatelessWidget {
  const _AccountWelcomeView({
    required this.showSignupHelp,
    required this.onToggleSignupHelp,
    required this.onOpenSignup,
    required this.onContinueToSignIn,
    this.isHostedPreview = false,
    this.hostedBudget,
    this.onTryDemo,
    this.onOpenDownload,
  });

  final bool showSignupHelp;
  final VoidCallback onToggleSignupHelp;
  final VoidCallback onOpenSignup;
  final VoidCallback onContinueToSignIn;
  final bool isHostedPreview;
  final HostedBudgetStatus? hostedBudget;
  final VoidCallback? onTryDemo;
  final VoidCallback? onOpenDownload;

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
            'PRIVATE · YOUR OWN STORAGE',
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
          'Lumestead connects directly to your GitHub repositories to organize and browse your photos and videos—with no cloud subscriptions and no third-party media servers.',
          style: theme.typography.bodyMedium.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: LumesteadSpacing.lg),
        const _FeatureBullet(
          icon: LumesteadIcons.lock,
          title: 'Private by default',
          subtitle: 'Your sign-in lives inside your computer’s secure credential store and talks straight to GitHub.',
        ),
        const SizedBox(height: LumesteadSpacing.sm),
        const _FeatureBullet(
          icon: LumesteadIcons.library,
          title: 'Plain files you own forever',
          subtitle: 'Your photos stay untouched in folders inside repositories you control.',
        ),
        const SizedBox(height: LumesteadSpacing.lg),
        if (isHostedPreview && hostedBudget != null && hostedBudget!.isExceeded)
          HostedLimitReachedView(
            onDownloadApp: onOpenDownload ?? () {},
            onTryDemo: onTryDemo,
          )
        else ...[
          if (isHostedPreview &&
              hostedBudget != null &&
              hostedBudget!.isWarning) ...[
            HostedBudgetWarningBanner(
              budget: hostedBudget!,
              onDownloadApp: onOpenDownload ?? () {},
              onTryDemo: onTryDemo,
            ),
            const SizedBox(height: LumesteadSpacing.md),
          ],
          Wrap(
            spacing: LumesteadSpacing.sm,
            runSpacing: LumesteadSpacing.sm,
            children: [
              if (isHostedPreview && onTryDemo != null)
                LumesteadButton(
                  label: 'Try the demo',
                  leadingIcon: LumesteadIcons.publicGlobe,
                  onPressed: onTryDemo,
                ),
              LumesteadButton(
                label: 'Sign in with GitHub',
                leadingIcon: LumesteadIcons.forward,
                variant: isHostedPreview
                    ? LumesteadButtonVariant.secondary
                    : LumesteadButtonVariant.primary,
                onPressed: onContinueToSignIn,
              ),
              LumesteadButton(
                label: "I don't have a GitHub account",
                variant: isHostedPreview
                    ? LumesteadButtonVariant.ghost
                    : LumesteadButtonVariant.secondary,
                onPressed: onToggleSignupHelp,
              ),
            ],
          ),
        ],
        if (showSignupHelp) ...[
          const SizedBox(height: LumesteadSpacing.md),
          Container(
            padding: const EdgeInsets.all(LumesteadSpacing.md),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: LumesteadRadius.mdAll,
              border: Border.all(color: colors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Create a free GitHub account in 1 minute',
                  style: theme.typography.titleMedium,
                ),
                const SizedBox(height: LumesteadSpacing.xxs),
                Text(
                  '1. Click Open GitHub Signup below and complete the email verification.\n'
                  '2. Return to this window and click Sign in with GitHub.',
                  style: theme.typography.caption,
                ),
                const SizedBox(height: LumesteadSpacing.sm),
                Wrap(
                  spacing: LumesteadSpacing.sm,
                  runSpacing: LumesteadSpacing.sm,
                  children: [
                    LumesteadButton(
                      label: 'Open GitHub Signup',
                      leadingIcon: LumesteadIcons.publicGlobe,
                      onPressed: onOpenSignup,
                    ),
                    LumesteadButton(
                      label: 'I created my account — Sign in',
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: onContinueToSignIn,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );

    const overview = _EditorialStorageOverview();
    if (theme.isExpanded) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: LumesteadSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(flex: 6, child: copyColumn),
            const SizedBox(width: LumesteadSpacing.xxl),
            const Expanded(flex: 5, child: overview),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        overview,
        const SizedBox(height: LumesteadSpacing.lg),
        copyColumn,
      ],
    );
  }
}

class _SignInStepView extends StatelessWidget {
  const _SignInStepView({
    required this.authState,
    this.isManagement = false,
    required this.clientIdMissing,
    required this.appSlug,
    required this.onStartSignIn,
    required this.onOpenDeviceUrl,
    required this.onCopyCode,
    required this.onCancel,
    required this.onOpenAdvancedSettings,
  });

  final AuthState authState;
  final bool isManagement;
  final bool clientIdMissing;
  final String appSlug;
  final VoidCallback onStartSignIn;
  final ValueChanged<Uri> onOpenDeviceUrl;
  final ValueChanged<String> onCopyCode;
  final VoidCallback onCancel;
  final VoidCallback onOpenAdvancedSettings;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    const isHostedWeb = AppConfig.isHostedPreviewMode && kIsWeb;
    final challenge = authState.challenge;

    if (clientIdMissing) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: LumesteadErrorBanner(
          error: LumesteadUserError.fromKind(
            LumesteadErrorKind.missingClientId,
            appSlug: appSlug,
          ),
          onPrimaryFix: onOpenAdvancedSettings,
        ),
      );
    }

    String countdownLabel = '';
    if (authState.challengeExpiresAt != null) {
      final rem = authState.challengeExpiresAt!.difference(
        DateTime.now().toUtc(),
      );
      final totalSecs = rem.inSeconds < 0 ? 0 : rem.inSeconds;
      final mins = (totalSecs ~/ 60).toString().padLeft(2, '0');
      final secs = (totalSecs % 60).toString().padLeft(2, '0');
      countdownLabel = '$mins:$secs remaining';
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isManagement ? 'Enable repository editing' : 'Sign in with GitHub',
            style: theme.typography.displayHero,
          ),
          const SizedBox(height: LumesteadSpacing.xs),
          Text(
            isHostedWeb
                ? 'Continue to GitHub in your browser to open a read-only preview session.'
                : isManagement
                ? 'Authorize the Lumestead Management GitHub App to grant read & write Contents permission for uploads, albums, renames, and deletions.'
                : 'Copy your one-time verification code below, open GitHub, and enter the code to connect.',
            style: theme.typography.bodyMedium.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          if (authState.userError != null) ...[
            LumesteadErrorBanner(
              error: authState.userError!,
              onPrimaryFix: onStartSignIn,
            ),
            const SizedBox(height: LumesteadSpacing.md),
          ],
          Container(
            padding: const EdgeInsets.all(LumesteadSpacing.lg),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: LumesteadRadius.mdAll,
              border: Border.all(
                color: authState.status == AuthStatus.authorizing
                    ? colors.accentPrimary
                    : colors.hairline,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (authState.status == AuthStatus.authorizing &&
                    challenge != null) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          authState.codeRenewedAutomatically
                              ? 'Previous code expired — here is your new code'
                              : 'Enter this code on GitHub',
                          style: theme.typography.titleMedium,
                        ),
                      ),
                      if (countdownLabel.isNotEmpty)
                        Text(countdownLabel, style: theme.typography.caption),
                    ],
                  ),
                  const SizedBox(height: LumesteadSpacing.md),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: LumesteadSpacing.md,
                      vertical: LumesteadSpacing.lg,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceRaised,
                      borderRadius: LumesteadRadius.smAll,
                      border: Border.all(color: colors.accentPrimary),
                    ),
                    child: Center(
                      child: Text(
                        challenge.userCode,
                        style: theme.typography.displayHero.copyWith(
                          letterSpacing: 4,
                          color: colors.accentPrimary,
                        ),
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
                        label: 'Open GitHub',
                        leadingIcon: LumesteadIcons.publicGlobe,
                        onPressed: () =>
                            onOpenDeviceUrl(challenge.verificationUri),
                      ),
                      LumesteadButton(
                        label: 'Cancel',
                        variant: LumesteadButtonVariant.ghost,
                        onPressed: onCancel,
                      ),
                    ],
                  ),
                  const SizedBox(height: LumesteadSpacing.sm),
                  Text(
                    'Checking automatically every few seconds…',
                    style: theme.typography.caption,
                  ),
                ] else ...[
                  LumesteadButton(
                    label: isHostedWeb
                        ? 'Continue with GitHub'
                        : 'Get verification code',
                    leadingIcon: LumesteadIcons.branch,
                    onPressed: onStartSignIn,
                  ),
                  const SizedBox(height: LumesteadSpacing.sm),
                  LumesteadButton(
                    label: 'Back',
                    variant: LumesteadButtonVariant.ghost,
                    onPressed: onCancel,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AllowAccessStepView extends StatelessWidget {
  const _AllowAccessStepView({
    required this.inspectionAsync,
    required this.mode,
    this.targetRepo,
    required this.appSlug,
    required this.accountLogin,
    required this.storage,
    required this.waitingForGithub,
    required this.showDetails,
    required this.onToggleDetails,
    required this.onOpenPermissions,
    required this.onCreatePrivateRepo,
    required this.onRefreshNow,
    required this.onOpenFixUrl,
    required this.onSignOut,
  });

  final AsyncValue<InstallationInspection> inspectionAsync;
  final ConnectAppMode mode;
  final RepositoryDescriptor? targetRepo;
  final String appSlug;
  final String? accountLogin;
  final StorageProvider storage;
  final bool waitingForGithub;
  final bool showDetails;
  final VoidCallback onToggleDetails;
  final VoidCallback onOpenPermissions;
  final VoidCallback onCreatePrivateRepo;
  final VoidCallback onRefreshNow;
  final ValueChanged<Uri> onOpenFixUrl;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final previousOrCurrent = inspectionAsync.value;
    final isRefreshing =
        inspectionAsync.isLoading || inspectionAsync.isRefreshing;

    Widget buildActionRow() {
      return Wrap(
        spacing: LumesteadSpacing.sm,
        runSpacing: LumesteadSpacing.sm,
        children: [
          LumesteadButton(
            label: 'Choose repositories on GitHub',
            leadingIcon: LumesteadIcons.publicGlobe,
            onPressed: onOpenPermissions,
          ),
          LumesteadButton(
            label: 'Create a private repository for photos',
            leadingIcon: LumesteadIcons.add,
            variant: LumesteadButtonVariant.secondary,
            onPressed: onCreatePrivateRepo,
          ),
          LumesteadButton(
            label: 'Check again',
            leadingIcon: LumesteadIcons.refresh,
            variant: LumesteadButtonVariant.secondary,
            onPressed: onRefreshNow,
          ),
          LumesteadButton(
            label: showDetails ? 'Hide details' : 'Show details',
            leadingIcon: LumesteadIcons.info,
            variant: LumesteadButtonVariant.ghost,
            onPressed: onToggleDetails,
          ),
        ],
      );
    }

    Widget buildDetailsCard() {
      if (!showDetails) return const SizedBox.shrink();
      final err = inspectionAsync.error;
      final useStorageTelemetry =
          mode == ConnectAppMode.readOnly && storage is GitHubStorageProvider;
      final telemetry = useStorageTelemetry
          ? (storage as GitHubStorageProvider).lastInspectionTelemetry.value
          : null;
      final installationsCount =
          telemetry?.installationsFound ??
          previousOrCurrent?.rawInstallationCount ??
          0;
      final reposCount =
          telemetry?.repositoriesFound ??
          previousOrCurrent?.repositories.length ??
          0;
      final statusCode =
          telemetry?.statusCode ??
          previousOrCurrent?.lastHttpStatus ??
          (err is GitHubStorageException ? err.statusCode : null);
      final statusLabel = statusCode != null
          ? '$statusCode'
          : (isRefreshing ? 'Checking…' : '—');

      return Padding(
        padding: const EdgeInsets.only(top: LumesteadSpacing.md),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(LumesteadSpacing.md),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: LumesteadRadius.mdAll,
            border: Border.all(color: colors.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'GitHub access details',
                style: theme.typography.titleMedium,
              ),
              const SizedBox(height: LumesteadSpacing.xs),
              Text(
                'Signed in as: @${(accountLogin ?? '').isEmpty ? 'unknown' : accountLogin}\n'
                'App: ${AppConfig.appName} ($appSlug)\n'
                'Installations found: $installationsCount\n'
                'Repositories found: $reposCount\n'
                'Last HTTP status: $statusLabel',
                style: theme.typography.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget buildMainContent() {
      if (inspectionAsync.hasError && !isRefreshing) {
        final mapped = LumesteadUserError.fromException(
          inspectionAsync.error!,
          appSlug: appSlug,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LumesteadErrorBanner(
              error: mapped,
              onPrimaryFix: mapped.fixUrl != null
                  ? () => onOpenFixUrl(mapped.fixUrl!)
                  : onRefreshNow,
              onSecondaryFix: onRefreshNow,
            ),
            const SizedBox(height: LumesteadSpacing.md),
            buildActionRow(),
          ],
        );
      }

      // Initial check with zero prior data yet -> show calm status + manual actions immediately.
      if (previousOrCurrent == null) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const LumesteadStateView(
              kind: LumesteadStateKind.empty,
              title: 'Checking your GitHub access…',
              message: 'Looking for repositories shared with Lumestead.',
            ),
            const SizedBox(height: LumesteadSpacing.md),
            buildActionRow(),
          ],
        );
      }

      // Preserve existing data cleanly during background refresh polls instead of wiping back to loading.
      final installErr = ConnectFlowResolver.evaluateInstallationError(
        previousOrCurrent,
        appSlug: appSlug,
        mode: mode,
        targetRepo: targetRepo,
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (waitingForGithub || isRefreshing) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(LumesteadSpacing.md),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: LumesteadRadius.mdAll,
                border: Border.all(color: colors.accentPrimary),
              ),
              child: Row(
                children: [
                  Icon(
                    LumesteadIcons.refresh,
                    size: LumesteadSizes.iconMd,
                    color: colors.accentPrimary,
                  ),
                  const SizedBox(width: LumesteadSpacing.sm),
                  Expanded(
                    child: Text(
                      waitingForGithub
                          ? 'Waiting for you on GitHub… Lumestead checks automatically and refreshes as soon as you return to this window.'
                          : 'Checking your GitHub access…',
                      style: theme.typography.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: LumesteadSpacing.md),
          ],
          if (installErr != null && !waitingForGithub && !isRefreshing) ...[
            LumesteadErrorBanner(
              error: installErr,
              onPrimaryFix:
                  installErr.kind == LumesteadErrorKind.noInstallations
                  ? onOpenPermissions
                  : () {
                      if (installErr.fixUrl != null) {
                        onOpenFixUrl(installErr.fixUrl!);
                      } else {
                        onRefreshNow();
                      }
                    },
            ),
            const SizedBox(height: LumesteadSpacing.md),
          ],
          buildActionRow(),
        ],
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Allow access to photos', style: theme.typography.displayHero),
          const SizedBox(height: LumesteadSpacing.xs),
          Text(
            'Choose which GitHub repositories Lumestead can open. You can grant access to a single private photo repository and revoke it anytime.',
            style: theme.typography.bodyMedium.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          buildMainContent(),
          if (storage is GitHubStorageProvider)
            ValueListenableBuilder<InspectionTelemetry?>(
              valueListenable:
                  (storage as GitHubStorageProvider).lastInspectionTelemetry,
              builder: (_, _, _) => buildDetailsCard(),
            )
          else
            buildDetailsCard(),
          const SizedBox(height: LumesteadSpacing.lg),
          LumesteadButton(
            label: 'Use a different GitHub account',
            variant: LumesteadButtonVariant.ghost,
            onPressed: onSignOut,
          ),
        ],
      ),
    );
  }
}

class _ChooseRepositoryStepView extends StatelessWidget {
  const _ChooseRepositoryStepView({
    required this.repos,
    required this.selectedId,
    required this.selectedRepo,
    required this.hasSsoPartial,
    required this.onSelectRepo,
    required this.onCreatePrivateRepo,
    required this.onChangeAllowedRepos,
    required this.onAuthorizeSso,
    required this.onContinue,
  });

  final List<RepositoryDescriptor> repos;
  final String? selectedId;
  final RepositoryDescriptor? selectedRepo;
  final bool hasSsoPartial;
  final ValueChanged<RepositoryDescriptor> onSelectRepo;
  final VoidCallback onCreatePrivateRepo;
  final VoidCallback onChangeAllowedRepos;
  final VoidCallback onAuthorizeSso;
  final VoidCallback onContinue;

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
            'Select which photo repository Lumestead should open. Private repositories keep your photos and camera details visible only to you.',
            style: theme.typography.bodyMedium.copyWith(
              color: colors.textSecondary,
            ),
          ),
          if (hasSsoPartial) ...[
            const SizedBox(height: LumesteadSpacing.md),
            LumesteadErrorBanner(
              error: LumesteadUserError.fromKind(LumesteadErrorKind.samlSso),
              onPrimaryFix: onAuthorizeSso,
              onSecondaryFix: onChangeAllowedRepos,
            ),
          ],
          const SizedBox(height: LumesteadSpacing.lg),
          for (final repo in repos)
            Padding(
              padding: const EdgeInsets.only(bottom: LumesteadSpacing.xs),
              child: _RepoOptionTile(
                repo: repo,
                selected: repo.id == selectedId,
                onTap: () => onSelectRepo(repo),
              ),
            ),
          const SizedBox(height: LumesteadSpacing.md),
          Wrap(
            spacing: LumesteadSpacing.sm,
            runSpacing: LumesteadSpacing.sm,
            children: [
              LumesteadButton(
                label: 'Create a private repository for photos',
                leadingIcon: LumesteadIcons.add,
                variant: LumesteadButtonVariant.secondary,
                onPressed: onCreatePrivateRepo,
              ),
              LumesteadButton(
                label: 'Add other repositories on GitHub',
                variant: LumesteadButtonVariant.ghost,
                onPressed: onChangeAllowedRepos,
              ),
            ],
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          LumesteadButton(
            label: 'Continue',
            leadingIcon: LumesteadIcons.forward,
            onPressed: selectedRepo != null ? onContinue : null,
          ),
        ],
      ),
    );
  }
}

class _DoneStepView extends StatelessWidget {
  const _DoneStepView({
    required this.repo,
    this.isManagement = false,
    required this.onOpenInstallations,
    required this.onChangeRepo,
    required this.onFinish,
  });

  final RepositoryDescriptor? repo;
  final bool isManagement;
  final VoidCallback onOpenInstallations;
  final VoidCallback onChangeRepo;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final repoName = repo?.fullName ?? 'your repository';

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isManagement ? 'Editing enabled' : 'You are all set',
            style: theme.typography.displayHero,
          ),
          const SizedBox(height: LumesteadSpacing.xs),
          Text(
            isManagement
                ? 'Lumestead can now upload, organize, rename, and delete photos in ${friendlyLibraryLabel(repoName)} ($repoName).'
                : 'Lumestead is connected to ${friendlyLibraryLabel(repoName)} ($repoName).',
            style: theme.typography.bodyMedium.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.lg),
          Container(
            padding: const EdgeInsets.all(LumesteadSpacing.md),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: LumesteadRadius.mdAll,
              border: Border.all(color: colors.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'What Lumestead can access',
                  style: theme.typography.titleMedium,
                ),
                const SizedBox(height: LumesteadSpacing.xs),
                Text(
                  isManagement
                      ? '• Read & write access to Contents inside $repoName (no workflows, PRs, webhooks, or repo admin).\n'
                            '• Lumestead never changes a private repository to public and guards mass deletes.\n'
                            '• You can disable editing in Settings or remove access at github.com/settings/installations.'
                      : '• Read-only access to images, videos, folders, and `.lumestead/` album metadata inside $repoName.\n'
                            '• Lumestead never deletes files, modifies history, or changes a private repository to public.\n'
                            '• You can remove access anytime at github.com/settings/installations.',
                  style: theme.typography.caption,
                ),
                const SizedBox(height: LumesteadSpacing.sm),
                LumesteadButton(
                  label: 'Manage access on GitHub',
                  leadingIcon: LumesteadIcons.publicGlobe,
                  variant: LumesteadButtonVariant.secondary,
                  onPressed: onOpenInstallations,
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
                label: isManagement ? 'Back to settings' : 'Open my library',
                leadingIcon: LumesteadIcons.check,
                onPressed: onFinish,
              ),
              LumesteadButton(
                label: 'Choose a different repository',
                variant: LumesteadButtonVariant.secondary,
                onPressed: onChangeRepo,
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
                      '${repo.fullName} · ${repo.isPublic ? 'PUBLIC (warning required)' : 'Private'}',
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
              Text('Your Photo Library', style: theme.typography.titleMedium),
            ],
          ),
          const SizedBox(height: LumesteadSpacing.md),
          const _ArchLine(
            icon: LumesteadIcons.folder,
            label: 'Organized Folders',
            note: 'Originals stay in plain folders you control',
          ),
          const SizedBox(height: LumesteadSpacing.sm),
          const _ArchLine(
            icon: LumesteadIcons.albums,
            label: 'Curated & Smart Albums',
            note: 'Timeline, favourites, camera & EXIF filters',
          ),
          const SizedBox(height: LumesteadSpacing.sm),
          const _ArchLine(
            icon: LumesteadIcons.shield,
            label: 'Offline Ready Cache',
            note: 'Fast thumbnail browsing without storing duplicates',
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
