import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

import 'package:url_launcher/url_launcher.dart';

import '../core/config/app_config.dart';
import '../data/providers/github/github_storage_provider.dart';
import '../data/providers/storage_provider.dart';
import '../design_system/components/lumestead_app_shell.dart';
import '../design_system/components/lumestead_state_view.dart';
import '../design_system/icons/lumestead_icons.dart';
import '../design_system/theme/lumestead_theme.dart';
import '../design_system/tokens/lumestead_spacing.dart';
import '../design_system/tokens/lumestead_typography.dart';
import '../features/albums/albums_screen.dart';
import '../features/component_catalogue/component_catalogue_screen.dart';
import '../features/library/library_screen.dart';
import '../features/onboarding/connect_flow_state.dart';
import '../features/onboarding/hosted_demo_widgets.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/repositories/repositories_sheet.dart';
import '../features/settings/settings_screen.dart';
import '../features/viewer/viewer_screen.dart';
import 'providers.dart';

final List<LumesteadNavDestination> _destinations = [
  const LumesteadNavDestination(
    id: 'library',
    label: 'Memories',
    icon: LumesteadIcons.library,
    activeIcon: LumesteadIcons.libraryFilled,
    routePath: '/',
  ),
  const LumesteadNavDestination(
    id: 'timeline',
    label: 'Timeline',
    icon: LumesteadIcons.timeline,
    activeIcon: LumesteadIcons.timeline,
    routePath: '/timeline',
  ),
  const LumesteadNavDestination(
    id: 'albums',
    label: 'Albums',
    icon: LumesteadIcons.albums,
    activeIcon: LumesteadIcons.albumsFilled,
    routePath: '/albums',
  ),
  const LumesteadNavDestination(
    id: 'favorites',
    label: 'Favourites',
    icon: LumesteadIcons.favorites,
    activeIcon: LumesteadIcons.favoritesFilled,
    routePath: '/favorites',
  ),
  const LumesteadNavDestination(
    id: 'settings',
    label: 'Settings',
    icon: LumesteadIcons.settings,
    activeIcon: LumesteadIcons.settingsFilled,
    routePath: '/settings',
  ),
  if (kDebugMode)
    const LumesteadNavDestination(
      id: 'catalogue',
      label: 'Design System',
      icon: LumesteadIcons.palette,
      activeIcon: LumesteadIcons.palette,
      routePath: '/catalogue',
    ),
];

class _RouterRefreshNotifier extends ChangeNotifier {
  void trigger() => notifyListeners();
}

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _RouterRefreshNotifier();
  ref.listen<bool>(
    onboardingCompletedProvider,
    (_, _) => refreshListenable.trigger(),
  );
  ref.listen<AuthState>(
    authControllerProvider,
    (_, _) => refreshListenable.trigger(),
  );
  ref.onDispose(refreshListenable.dispose);

  final initialOnboarded = ref.read(onboardingCompletedProvider);
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: initialOnboarded ? '/' : '/onboarding',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final path = state.uri.path;
      if (kDebugMode && path == '/catalogue') return null;
      final onboarded = ref.read(onboardingCompletedProvider);
      final clientId = ref.read(githubClientIdProvider);
      if (!onboarded && clientId.isEmpty && path == '/settings') return null;
      if (!onboarded && path != '/onboarding') {
        return '/onboarding';
      }
      return null;
    },
    routes: [
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/onboarding',
        builder: (_, _) => const OnboardingScreen(),
      ),
      if (!(AppConfig.isHostedPreviewMode && kIsWeb))
        GoRoute(
          parentNavigatorKey: _rootNavigatorKey,
          path: '/enable-editing',
          builder: (_, _) =>
              const OnboardingScreen(mode: ConnectAppMode.management),
        ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) {
          return _ShellHost(currentPath: state.uri.path, child: child);
        },
        routes: [
          GoRoute(path: '/', builder: (_, _) => const LibraryScreen()),
          GoRoute(
            path: '/timeline',
            builder: (_, _) => const LibraryScreen(timelineMode: true),
          ),
          GoRoute(path: '/albums', builder: (_, _) => const AlbumsScreen()),
          GoRoute(
            path: '/albums/:id',
            builder: (_, state) =>
                AlbumDetailScreen(albumId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/favorites',
            builder: (_, _) => const LibraryScreen(favoritesOnlyView: true),
          ),
          GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
          GoRoute(
            path: '/catalogue',
            builder: (_, _) => const ComponentCatalogueScreen(),
          ),
        ],
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: '/viewer/:id',
        builder: (_, state) =>
            ViewerScreen(mediaId: state.pathParameters['id']!),
      ),
    ],
  );
});

class LumesteadApp extends ConsumerWidget {
  const LumesteadApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brightness = ref.watch(brightnessProvider);
    final router = ref.watch(routerProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth > 0 ? constraints.maxWidth : 1280.0;
        final themeData = LumesteadThemeData.resolve(
          brightness: brightness,
          viewportWidth: width,
        );

        return LumesteadTheme(
          data: themeData,
          child: MediaQuery.withClampedTextScaling(
            minScaleFactor: 1.0,
            maxScaleFactor: 2.0,
            child: DefaultTextStyle(
              style: themeData.typography.bodyMedium,
              child: WidgetsApp.router(
                title: AppConfig.appName,
                color: themeData.colors.accentPrimary,
                routerConfig: router,
                debugShowCheckedModeBanner: false,
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                supportedLocales: const [Locale('en', 'US')],
                builder: (context, child) {
                  return MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: LumesteadTypographyTokens.clampTextScaler(
                        MediaQuery.textScalerOf(context),
                      ),
                    ),
                    child: Stack(children: [?child, const _ToastOverlay()]),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ShellHost extends ConsumerWidget {
  const _ShellHost({required this.currentPath, required this.child});

  final String currentPath;
  final Widget child;

  Widget _wrapWithHostedBudgetChrome(
    BuildContext context,
    WidgetRef ref,
    Widget inner,
  ) {
    final isHostedPreview = ref.watch(hostedPreviewUiEnabledProvider);
    final isPublicDemo = ref.watch(publicDemoModeProvider);
    final budget = ref.watch(hostedBudgetProvider);
    if (!isHostedPreview || isPublicDemo || budget == null) {
      return inner;
    }

    void openDownload() => launchUrl(
      Uri.parse(
        budget.downloadUrl.isNotEmpty
            ? budget.downloadUrl
            : AppConfig.releasesDownloadUrl,
      ),
      mode: LaunchMode.externalApplication,
    );
    void switchToDemo() =>
        ref.read(publicDemoModeProvider.notifier).enterDemo();

    if (budget.isExceeded) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(LumesteadSpacing.lg),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: HostedLimitReachedView(
              onDownloadApp: openDownload,
              onTryDemo: switchToDemo,
              onSignOut: () async {
                await ref.read(authControllerProvider.notifier).disconnect();
                if (context.mounted) context.go('/onboarding');
              },
            ),
          ),
        ),
      );
    }

    if (budget.isWarning) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              LumesteadSpacing.md,
              LumesteadSpacing.md,
              LumesteadSpacing.md,
              0,
            ),
            child: HostedBudgetWarningBanner(
              budget: budget,
              onDownloadApp: openDownload,
              onTryDemo: switchToDemo,
            ),
          ),
          Expanded(child: inner),
        ],
      );
    }

    return inner;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeRepo = ref.watch(activeRepositoryProvider);
    final storage = ref.watch(storageProvider);
    final capabilities = storage.capabilities;
    final brightness = ref.watch(brightnessProvider);
    final snapshot = ref.watch(libraryControllerProvider).value;
    final baseSyncLabel = (snapshot?.isFromOfflineCache ?? false)
        ? 'Offline cache'
        : 'Synced';
    final framedChild = _wrapWithHostedBudgetChrome(context, ref, child);

    if (storage is GitHubStorageProvider) {
      return ValueListenableBuilder<RateLimitStatus?>(
        valueListenable: storage.rateLimitNotifier,
        builder: (context, rl, _) {
          final syncLabel = (rl != null && rl.remaining < 100)
              ? '$baseSyncLabel · API ${rl.remaining}/${rl.limit}'
              : baseSyncLabel;
          return LumesteadAppShell(
            destinations: _destinations,
            currentPath: currentPath,
            onNavigate: (path) => context.go(path),
            repoLabel: activeRepo?.fullName ?? 'Connecting…',
            isReadOnlyPreview: capabilities.isReadOnlyPreview,
            isPublicRepo: activeRepo?.isPublic ?? false,
            syncLabel: syncLabel,
            isDark: brightness == Brightness.dark,
            onToggleBrightness: () =>
                ref.read(brightnessProvider.notifier).toggle(),
            onOpenRepoPicker: () => showRepositoryPickerSheet(context, ref),
            child: framedChild,
          );
        },
      );
    }

    return LumesteadAppShell(
      destinations: _destinations,
      currentPath: currentPath,
      onNavigate: (path) => context.go(path),
      repoLabel: activeRepo?.fullName ?? 'Connecting…',
      isReadOnlyPreview: capabilities.isReadOnlyPreview,
      isPublicRepo: activeRepo?.isPublic ?? false,
      syncLabel: baseSyncLabel,
      isDark: brightness == Brightness.dark,
      onToggleBrightness: () => ref.read(brightnessProvider.notifier).toggle(),
      onOpenRepoPicker: () => showRepositoryPickerSheet(context, ref),
      child: framedChild,
    );
  }
}

class _ToastOverlay extends ConsumerWidget {
  const _ToastOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toasts = ref.watch(toastQueueProvider);
    if (toasts.isEmpty) return const SizedBox.shrink();
    final theme = LumesteadTheme.of(context);

    return Positioned(
      right: LumesteadSpacing.md,
      left: theme.isCompact ? LumesteadSpacing.md : null,
      bottom: theme.isCompact ? 84 : LumesteadSpacing.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final t in toasts)
            Padding(
              padding: const EdgeInsets.only(top: LumesteadSpacing.xs),
              child: LumesteadToastBanner(
                toast: t,
                onDismiss: () =>
                    ref.read(toastQueueProvider.notifier).dismiss(t.id),
              ),
            ),
        ],
      ),
    );
  }
}
