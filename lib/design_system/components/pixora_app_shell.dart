import 'package:flutter/widgets.dart';

import '../../core/config/app_config.dart';
import '../icons/pixora_icons.dart';
import '../theme/pixora_theme.dart';
import '../tokens/pixora_motion.dart';
import '../tokens/pixora_spacing.dart';
import 'pixora_icon_button.dart';

@immutable
class PixoraNavDestination {
  const PixoraNavDestination({
    required this.id,
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.routePath,
  });

  final String id;
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final String routePath;
}

/// Adaptive application chrome:
/// - Expanded (`>= 1024 px`): Persistent editorial sidebar + subtle top bar
/// - Medium (`600..1023 px`): Comfortable navigation rail + top bar
/// - Compact (`< 600 px`): Compact safe-area top bar + bottom navigation bar
class PixoraAppShell extends StatelessWidget {
  const PixoraAppShell({
    super.key,
    required this.destinations,
    required this.currentPath,
    required this.onNavigate,
    required this.repoLabel,
    required this.isReadOnlyPreview,
    required this.isDark,
    required this.onToggleBrightness,
    required this.onOpenRepoPicker,
    required this.child,
    this.toolbarTrailing,
  });

  final List<PixoraNavDestination> destinations;
  final String currentPath;
  final ValueChanged<String> onNavigate;
  final String repoLabel;
  final bool isReadOnlyPreview;
  final bool isDark;
  final VoidCallback onToggleBrightness;
  final VoidCallback onOpenRepoPicker;
  final Widget child;
  final Widget? toolbarTrailing;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;

    if (theme.isCompact) {
      return ColoredBox(
        color: colors.background,
        child: Column(
          children: [
            _CompactTopBar(
              repoLabel: repoLabel,
              isReadOnlyPreview: isReadOnlyPreview,
              isDark: isDark,
              onToggleBrightness: onToggleBrightness,
              onOpenRepoPicker: onOpenRepoPicker,
            ),
            Expanded(child: child),
            _MobileBottomBar(
              destinations: destinations.take(5).toList(),
              currentPath: currentPath,
              onNavigate: onNavigate,
            ),
          ],
        ),
      );
    }

    return ColoredBox(
      color: colors.background,
      child: Row(
        children: [
          if (theme.isExpanded)
            _DesktopSidebar(
              destinations: destinations,
              currentPath: currentPath,
              onNavigate: onNavigate,
              repoLabel: repoLabel,
              isReadOnlyPreview: isReadOnlyPreview,
              onOpenRepoPicker: onOpenRepoPicker,
            )
          else
            _TabletRail(
              destinations: destinations,
              currentPath: currentPath,
              onNavigate: onNavigate,
            ),
          Container(width: PixoraSizes.borderHairline, color: colors.hairline),
          Expanded(
            child: Column(
              children: [
                _DesktopTopBar(
                  repoLabel: repoLabel,
                  isDark: isDark,
                  isReadOnlyPreview: isReadOnlyPreview,
                  onToggleBrightness: onToggleBrightness,
                  onOpenRepoPicker: onOpenRepoPicker,
                  trailing: toolbarTrailing,
                ),
                Container(
                  height: PixoraSizes.borderHairline,
                  color: colors.hairline,
                ),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.destinations,
    required this.currentPath,
    required this.onNavigate,
    required this.repoLabel,
    required this.isReadOnlyPreview,
    required this.onOpenRepoPicker,
  });

  final List<PixoraNavDestination> destinations;
  final String currentPath;
  final ValueChanged<String> onNavigate;
  final String repoLabel;
  final bool isReadOnlyPreview;
  final VoidCallback onOpenRepoPicker;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;

    return Container(
      width: PixoraSizes.desktopSidebarWidth,
      color: colors.surface,
      padding: const EdgeInsets.symmetric(
        horizontal: PixoraSpacing.sm,
        vertical: PixoraSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: PixoraSpacing.xs,
              vertical: PixoraSpacing.xs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppConfig.appName, style: theme.typography.headlineLarge),
                const SizedBox(height: 2),
                Text(
                  'Your storage · Your rules',
                  style: theme.typography.caption,
                ),
              ],
            ),
          ),
          const SizedBox(height: PixoraSpacing.md),
          Expanded(
            child: ListView(
              children: [
                for (final dest in destinations)
                  _SidebarItem(
                    dest: dest,
                    selected: _isRouteMatch(currentPath, dest.routePath),
                    onTap: () => onNavigate(dest.routePath),
                  ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onOpenRepoPicker,
            child: Container(
              padding: const EdgeInsets.all(PixoraSpacing.sm),
              decoration: BoxDecoration(
                color: colors.surfaceRaised,
                borderRadius: PixoraRadius.mdAll,
                border: Border.all(color: colors.hairline),
              ),
              child: Row(
                children: [
                  Icon(
                    PixoraIcons.lock,
                    size: PixoraSizes.iconSm,
                    color: colors.accentPrimary,
                  ),
                  const SizedBox(width: PixoraSpacing.xs),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          repoLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.typography.labelMedium,
                        ),
                        Text(
                          isReadOnlyPreview
                              ? 'Read-only web preview'
                              : 'Connected repository',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.typography.caption,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    PixoraIcons.chevronDown,
                    size: PixoraSizes.iconSm,
                    color: colors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarItem extends StatefulWidget {
  const _SidebarItem({
    required this.dest,
    required this.selected,
    required this.onTap,
  });

  final PixoraNavDestination dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    final bg = widget.selected
        ? colors.accentPrimarySubtle
        : (_hovered ? colors.surfaceRaised : colors.surface);
    final fg = widget.selected ? colors.accentPrimary : colors.textPrimary;

    return Padding(
      padding: const EdgeInsets.only(bottom: PixoraSpacing.xxs),
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: widget.dest.label,
        child: FocusableActionDetector(
          onShowHoverHighlight: (v) => setState(() => _hovered = v),
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          mouseCursor: SystemMouseCursors.click,
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap();
                return null;
              },
            ),
          },
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: PixoraMotion.effectiveDuration(
                context,
                PixoraMotion.fast,
              ),
              constraints: const BoxConstraints(
                minHeight: PixoraSizes.minTouchTarget,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: PixoraSpacing.sm,
                vertical: PixoraSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: PixoraRadius.smAll,
                border: Border.all(
                  color: _focused
                      ? colors.focusRing
                      : colors.background.withValues(alpha: 0),
                  width: _focused ? PixoraSizes.focusRingWidth : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    widget.selected ? widget.dest.activeIcon : widget.dest.icon,
                    size: PixoraSizes.iconMd,
                    color: widget.selected
                        ? colors.accentPrimary
                        : colors.textSecondary,
                  ),
                  const SizedBox(width: PixoraSpacing.sm),
                  Expanded(
                    child: Text(
                      widget.dest.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.typography.labelMedium.copyWith(color: fg),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabletRail extends StatelessWidget {
  const _TabletRail({
    required this.destinations,
    required this.currentPath,
    required this.onNavigate,
  });

  final List<PixoraNavDestination> destinations;
  final String currentPath;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final colors = PixoraTheme.of(context).colors;
    return Container(
      width: PixoraSizes.tabletRailWidth,
      color: colors.surface,
      padding: const EdgeInsets.symmetric(vertical: PixoraSpacing.sm),
      child: SingleChildScrollView(
        child: Column(
          children: [
            for (final dest in destinations)
              Padding(
                padding: const EdgeInsets.only(bottom: PixoraSpacing.xs),
                child: PixoraIconButton(
                  icon: _isRouteMatch(currentPath, dest.routePath)
                      ? dest.activeIcon
                      : dest.icon,
                  tooltip: dest.label,
                  variant: PixoraIconButtonVariant.tonal,
                  isActive: _isRouteMatch(currentPath, dest.routePath),
                  onPressed: () => onNavigate(dest.routePath),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DesktopTopBar extends StatelessWidget {
  const _DesktopTopBar({
    required this.repoLabel,
    required this.isDark,
    required this.isReadOnlyPreview,
    required this.onToggleBrightness,
    required this.onOpenRepoPicker,
    this.trailing,
  });

  final String repoLabel;
  final bool isDark;
  final bool isReadOnlyPreview;
  final VoidCallback onToggleBrightness;
  final VoidCallback onOpenRepoPicker;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    return Container(
      height: PixoraSizes.topToolbarHeight,
      padding: const EdgeInsets.symmetric(horizontal: PixoraSpacing.lg),
      color: colors.background,
      child: Row(
        children: [
          if (theme.isMedium) ...[
            Text(AppConfig.appName, style: theme.typography.titleMedium),
            const SizedBox(width: PixoraSpacing.md),
          ],
          if (isReadOnlyPreview)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: PixoraSpacing.sm,
                vertical: PixoraSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: colors.accentSecondarySubtle,
                borderRadius: PixoraRadius.pillAll,
              ),
              child: Text(
                'Read-only preview',
                style: theme.typography.caption.copyWith(
                  color: colors.accentSecondary,
                ),
              ),
            ),
          const Spacer(),
          if (trailing != null) ...[
            trailing!,
            const SizedBox(width: PixoraSpacing.xs),
          ],
          if (theme.isMedium)
            PixoraIconButton(
              icon: PixoraIcons.repo,
              tooltip: 'Switch repository ($repoLabel)',
              onPressed: onOpenRepoPicker,
            ),
          PixoraIconButton(
            icon: isDark ? PixoraIcons.lightMode : PixoraIcons.darkMode,
            tooltip: isDark ? 'Switch to light theme' : 'Switch to dark theme',
            onPressed: onToggleBrightness,
          ),
        ],
      ),
    );
  }
}

class _CompactTopBar extends StatelessWidget {
  const _CompactTopBar({
    required this.repoLabel,
    required this.isReadOnlyPreview,
    required this.isDark,
    required this.onToggleBrightness,
    required this.onOpenRepoPicker,
  });

  final String repoLabel;
  final bool isReadOnlyPreview;
  final bool isDark;
  final VoidCallback onToggleBrightness;
  final VoidCallback onOpenRepoPicker;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;

    return Container(
      color: colors.surface,
      padding: const EdgeInsets.symmetric(
        horizontal: PixoraSpacing.md,
        vertical: PixoraSpacing.xs,
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: onOpenRepoPicker,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      AppConfig.appName,
                      style: theme.typography.titleMedium,
                    ),
                    Text(
                      isReadOnlyPreview ? '$repoLabel · Read-only' : repoLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.typography.caption,
                    ),
                  ],
                ),
              ),
            ),
            PixoraIconButton(
              icon: PixoraIcons.repo,
              tooltip: 'Repositories',
              onPressed: onOpenRepoPicker,
            ),
            PixoraIconButton(
              icon: isDark ? PixoraIcons.lightMode : PixoraIcons.darkMode,
              tooltip: isDark ? 'Light theme' : 'Dark theme',
              onPressed: onToggleBrightness,
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileBottomBar extends StatelessWidget {
  const _MobileBottomBar({
    required this.destinations,
    required this.currentPath,
    required this.onNavigate,
  });

  final List<PixoraNavDestination> destinations;
  final String currentPath;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: PixoraSizes.bottomNavHeight,
          child: Row(
            children: [
              for (final dest in destinations)
                Expanded(
                  child: _BottomNavItem(
                    dest: dest,
                    selected: _isRouteMatch(currentPath, dest.routePath),
                    onTap: () => onNavigate(dest.routePath),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.dest,
    required this.selected,
    required this.onTap,
  });

  final PixoraNavDestination dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    final fg = selected ? colors.accentPrimary : colors.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: dest.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: PixoraSizes.bottomNavHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? dest.activeIcon : dest.icon,
                size: PixoraSizes.iconMd,
                color: fg,
              ),
              const SizedBox(height: 3),
              Text(
                dest.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.typography.micro.copyWith(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

bool _isRouteMatch(String currentPath, String targetPath) {
  if (targetPath == '/') return currentPath == '/';
  return currentPath.startsWith(targetPath);
}
