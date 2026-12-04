import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

import '../core/config/app_config.dart';
import '../design_system/components/pixora_app_shell.dart';
import '../design_system/components/pixora_state_view.dart';
import '../design_system/icons/pixora_icons.dart';
import '../design_system/theme/pixora_theme.dart';
import '../design_system/tokens/pixora_spacing.dart';
import '../design_system/tokens/pixora_typography.dart';
import '../features/albums/albums_screen.dart';
import '../features/component_catalogue/component_catalogue_screen.dart';
import '../features/library/library_screen.dart';
import '../features/repositories/repositories_sheet.dart';
import '../features/settings/settings_screen.dart';
import '../features/viewer/viewer_screen.dart';
import 'providers.dart';

const _destinations = [
  PixoraNavDestination(
    id: 'library',
    label: 'Memories',
    icon: PixoraIcons.library,
    activeIcon: PixoraIcons.libraryFilled,
    routePath: '/',
  ),
  PixoraNavDestination(
    id: 'timeline',
    label: 'Timeline',
    icon: PixoraIcons.timeline,
    activeIcon: PixoraIcons.timeline,
    routePath: '/timeline',
  ),
  PixoraNavDestination(
    id: 'albums',
    label: 'Albums',
    icon: PixoraIcons.albums,
    activeIcon: PixoraIcons.albumsFilled,
    routePath: '/albums',
  ),
  PixoraNavDestination(
    id: 'favorites',
    label: 'Favourites',
    icon: PixoraIcons.favorites,
    activeIcon: PixoraIcons.favoritesFilled,
    routePath: '/favorites',
  ),
  PixoraNavDestination(
    id: 'settings',
    label: 'Settings',
    icon: PixoraIcons.settings,
    activeIcon: PixoraIcons.settingsFilled,
    routePath: '/settings',
  ),
  PixoraNavDestination(
    id: 'catalogue',
    label: 'Design System',
    icon: PixoraIcons.palette,
    activeIcon: PixoraIcons.palette,
    routePath: '/catalogue',
  ),
];

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    routes: [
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

class PixoraApp extends ConsumerWidget {
  const PixoraApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final brightness = ref.watch(brightnessProvider);
    final router = ref.watch(routerProvider);

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth > 0 ? constraints.maxWidth : 1280.0;
        final themeData = PixoraThemeData.resolve(
          brightness: brightness,
          viewportWidth: width,
        );

        return PixoraTheme(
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
                      textScaler: PixoraTypographyTokens.clampTextScaler(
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeRepo = ref.watch(activeRepositoryProvider);
    final capabilities = ref.watch(storageProvider).capabilities;
    final brightness = ref.watch(brightnessProvider);

    return PixoraAppShell(
      destinations: _destinations,
      currentPath: currentPath,
      onNavigate: (path) => context.go(path),
      repoLabel: activeRepo?.fullName ?? 'Connecting…',
      isReadOnlyPreview: capabilities.isReadOnlyPreview,
      isDark: brightness == Brightness.dark,
      onToggleBrightness: () => ref.read(brightnessProvider.notifier).toggle(),
      onOpenRepoPicker: () => showRepositoryPickerSheet(context, ref),
      child: child,
    );
  }
}

class _ToastOverlay extends ConsumerWidget {
  const _ToastOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toasts = ref.watch(toastQueueProvider);
    if (toasts.isEmpty) return const SizedBox.shrink();
    final theme = PixoraTheme.of(context);

    return Positioned(
      right: PixoraSpacing.md,
      left: theme.isCompact ? PixoraSpacing.md : null,
      bottom: theme.isCompact ? 84 : PixoraSpacing.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final t in toasts)
            Padding(
              padding: const EdgeInsets.only(top: PixoraSpacing.xs),
              child: PixoraToastBanner(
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
