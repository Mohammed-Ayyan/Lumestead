import 'package:flutter/widgets.dart';

import '../../core/config/app_config.dart';
import '../icons/lumestead_icons.dart';
import '../theme/lumestead_theme.dart';
import '../tokens/lumestead_motion.dart';
import '../tokens/lumestead_spacing.dart';
import 'lumestead_icon_button.dart';

@immutable
class LumesteadNavDestination {
  const LumesteadNavDestination({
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
class LumesteadAppShell extends StatelessWidget {
  const LumesteadAppShell({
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
    this.isPublicRepo = false,
    this.syncLabel = 'Synced',
    this.toolbarTrailing,
    this.sidebarExtras,
  });

  final List<LumesteadNavDestination> destinations;
  final String currentPath;
  final ValueChanged<String> onNavigate;
  final String repoLabel;
  final bool isReadOnlyPreview;
  final bool isPublicRepo;
  final String syncLabel;
  final bool isDark;
  final VoidCallback onToggleBrightness;
  final VoidCallback onOpenRepoPicker;
  final Widget child;
  final Widget? toolbarTrailing;
  final Widget? sidebarExtras;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    if (theme.isCompact) {
      return ColoredBox(
        color: colors.background,
        child: Column(
          children: [
            _CompactTopBar(
              repoLabel: repoLabel,
              isReadOnlyPreview: isReadOnlyPreview,
              isPublicRepo: isPublicRepo,
              syncLabel: syncLabel,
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
              isPublicRepo: isPublicRepo,
              syncLabel: syncLabel,
              onOpenRepoPicker: onOpenRepoPicker,
              sidebarExtras: sidebarExtras,
            )
          else
            _TabletRail(
              destinations: destinations,
              currentPath: currentPath,
              onNavigate: onNavigate,
            ),
          Container(
            width: LumesteadSizes.borderHairline,
            color: colors.hairline,
          ),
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
                  height: LumesteadSizes.borderHairline,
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
    required this.isPublicRepo,
    required this.syncLabel,
    required this.onOpenRepoPicker,
    this.sidebarExtras,
  });

  final List<LumesteadNavDestination> destinations;
  final String currentPath;
  final ValueChanged<String> onNavigate;
  final String repoLabel;
  final bool isReadOnlyPreview;
  final bool isPublicRepo;
  final String syncLabel;
  final VoidCallback onOpenRepoPicker;
  final Widget? sidebarExtras;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final displayTitle = friendlyLibraryLabel(repoLabel);
    final quietStatus = isReadOnlyPreview
        ? 'Read-only preview'
        : '$syncLabel · ${isPublicRepo ? 'Public' : 'Private'}';

    return Container(
      width: LumesteadSizes.desktopSidebarWidth,
      color: colors.surface,
      padding: const EdgeInsets.symmetric(
        horizontal: LumesteadSpacing.sm,
        vertical: LumesteadSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: LumesteadSpacing.xs,
              vertical: LumesteadSpacing.xxs,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppConfig.appName, style: theme.typography.displayHero),
                const SizedBox(height: 2),
                Text('Private photo library', style: theme.typography.caption),
              ],
            ),
          ),
          const SizedBox(height: LumesteadSpacing.md),
          Expanded(
            child: ListView(
              children: [
                for (final dest in destinations)
                  _SidebarItem(
                    dest: dest,
                    selected: _isRouteMatch(currentPath, dest.routePath),
                    onTap: () => onNavigate(dest.routePath),
                  ),
                if (sidebarExtras != null) ...[
                  const SizedBox(height: LumesteadSpacing.sm),
                  Container(
                    height: LumesteadSizes.borderHairline,
                    color: colors.hairline,
                  ),
                  const SizedBox(height: LumesteadSpacing.sm),
                  sidebarExtras!,
                ],
              ],
            ),
          ),
          _QuietLibrarySwitcher(
            title: displayTitle,
            subtitle: quietStatus,
            tooltip: 'Switch library ($repoLabel)',
            isPublicRepo: isPublicRepo,
            onTap: onOpenRepoPicker,
          ),
        ],
      ),
    );
  }
}

class _QuietLibrarySwitcher extends StatefulWidget {
  const _QuietLibrarySwitcher({
    required this.title,
    required this.subtitle,
    required this.tooltip,
    required this.isPublicRepo,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String tooltip;
  final bool isPublicRepo;
  final VoidCallback onTap;

  @override
  State<_QuietLibrarySwitcher> createState() => _QuietLibrarySwitcherState();
}

class _QuietLibrarySwitcherState extends State<_QuietLibrarySwitcher> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;

    return Semantics(
      button: true,
      tooltip: widget.tooltip,
      label: '${widget.title}, ${widget.subtitle}. Switch library',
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
            duration: LumesteadMotion.effectiveDuration(
              context,
              LumesteadMotion.fast,
            ),
            constraints: const BoxConstraints(
              minHeight: LumesteadSizes.minTouchTarget,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: LumesteadSpacing.sm,
              vertical: LumesteadSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: _hovered ? colors.surfaceRaised : colors.surface,
              borderRadius: LumesteadRadius.smAll,
              border: Border.all(
                color: _focused ? colors.focusRing : colors.hairline,
                width: _focused
                    ? LumesteadSizes.focusRingWidth
                    : LumesteadSizes.borderHairline,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: widget.isPublicRepo
                        ? colors.warning
                        : colors.accentPrimary,
                    borderRadius: LumesteadRadius.pillAll,
                  ),
                ),
                const SizedBox(width: LumesteadSpacing.xs),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.labelMedium,
                      ),
                      Text(
                        widget.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.typography.caption,
                      ),
                    ],
                  ),
                ),
                Icon(
                  LumesteadIcons.chevronDown,
                  size: LumesteadSizes.iconSm,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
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

  final LumesteadNavDestination dest;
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
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final bg = widget.selected
        ? colors.accentPrimarySubtle
        : (_hovered ? colors.surfaceRaised : colors.surface);
    final fg = widget.selected ? colors.accentPrimary : colors.textPrimary;

    return Padding(
      padding: const EdgeInsets.only(bottom: LumesteadSpacing.xxs),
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
              duration: LumesteadMotion.effectiveDuration(
                context,
                LumesteadMotion.fast,
              ),
              constraints: const BoxConstraints(
                minHeight: LumesteadSizes.minTouchTarget,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: LumesteadSpacing.sm,
                vertical: LumesteadSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: LumesteadRadius.smAll,
                border: Border.all(
                  color: _focused
                      ? colors.focusRing
                      : colors.background.withValues(alpha: 0),
                  width: _focused ? LumesteadSizes.focusRingWidth : 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    widget.selected ? widget.dest.activeIcon : widget.dest.icon,
                    size: LumesteadSizes.iconMd,
                    color: widget.selected
                        ? colors.accentPrimary
                        : colors.textSecondary,
                  ),
                  const SizedBox(width: LumesteadSpacing.sm),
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

  final List<LumesteadNavDestination> destinations;
  final String currentPath;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final colors = LumesteadTheme.of(context).colors;
    return Container(
      width: LumesteadSizes.tabletRailWidth,
      color: colors.surface,
      padding: const EdgeInsets.symmetric(vertical: LumesteadSpacing.sm),
      child: SingleChildScrollView(
        child: Column(
          children: [
            for (final dest in destinations)
              Padding(
                padding: const EdgeInsets.only(bottom: LumesteadSpacing.xs),
                child: LumesteadIconButton(
                  icon: _isRouteMatch(currentPath, dest.routePath)
                      ? dest.activeIcon
                      : dest.icon,
                  tooltip: dest.label,
                  variant: LumesteadIconButtonVariant.tonal,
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
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Container(
      height: LumesteadSizes.topToolbarHeight,
      padding: const EdgeInsets.symmetric(horizontal: LumesteadSpacing.lg),
      color: colors.background,
      child: Row(
        children: [
          if (theme.isMedium) ...[
            Text(AppConfig.appName, style: theme.typography.titleMedium),
            const SizedBox(width: LumesteadSpacing.md),
          ],
          if (isReadOnlyPreview)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: LumesteadSpacing.sm,
                vertical: LumesteadSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: colors.accentSecondarySubtle,
                borderRadius: LumesteadRadius.pillAll,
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
            const SizedBox(width: LumesteadSpacing.xs),
          ],
          if (theme.isMedium)
            LumesteadIconButton(
              icon: LumesteadIcons.repo,
              tooltip: 'Switch repository ($repoLabel)',
              onPressed: onOpenRepoPicker,
            ),
          LumesteadIconButton(
            icon: isDark ? LumesteadIcons.lightMode : LumesteadIcons.darkMode,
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
    required this.isPublicRepo,
    required this.syncLabel,
    required this.isDark,
    required this.onToggleBrightness,
    required this.onOpenRepoPicker,
  });

  final String repoLabel;
  final bool isReadOnlyPreview;
  final bool isPublicRepo;
  final String syncLabel;
  final bool isDark;
  final VoidCallback onToggleBrightness;
  final VoidCallback onOpenRepoPicker;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final friendlyName = friendlyLibraryLabel(repoLabel);

    return Container(
      color: colors.surface,
      padding: const EdgeInsets.symmetric(
        horizontal: LumesteadSpacing.sm,
        vertical: LumesteadSpacing.xxs,
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: LumesteadSizes.minTouchTarget,
          child: Row(
            children: [
              const SizedBox(width: LumesteadSpacing.xxs),
              Text(AppConfig.appName, style: theme.typography.displayHero),
              const SizedBox(width: LumesteadSpacing.sm),
              Expanded(
                child: Semantics(
                  button: true,
                  label: '$friendlyName library, $syncLabel. Switch repository',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpenRepoPicker,
                    child: SizedBox(
                      height: LumesteadSizes.minTouchTarget,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: LumesteadSpacing.xs,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceRaised,
                            borderRadius: LumesteadRadius.pillAll,
                            border: Border.all(color: colors.hairline),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: isPublicRepo
                                      ? colors.warning
                                      : colors.accentPrimary,
                                  borderRadius: LumesteadRadius.pillAll,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  isReadOnlyPreview
                                      ? '$friendlyName · Preview'
                                      : friendlyName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.typography.caption.copyWith(
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              LumesteadIconButton(
                icon: isDark
                    ? LumesteadIcons.lightMode
                    : LumesteadIcons.darkMode,
                tooltip: isDark ? 'Light theme' : 'Dark theme',
                onPressed: onToggleBrightness,
              ),
            ],
          ),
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

  final List<LumesteadNavDestination> destinations;
  final String currentPath;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: LumesteadSizes.bottomNavHeight,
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

  final LumesteadNavDestination dest;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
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
          height: LumesteadSizes.bottomNavHeight,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? dest.activeIcon : dest.icon,
                size: LumesteadSizes.iconMd,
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

/// Converts a Git `owner/repo-name` slug into a calm, human-friendly library name
/// while leaving full owner/repo details inside the repository switcher sheet.
String friendlyLibraryLabel(String repoSlug) {
  final raw = repoSlug.contains('/') ? repoSlug.split('/').last : repoSlug;
  final words = raw
      .split(RegExp(r'[-_]+'))
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .toList();
  return words.isEmpty ? repoSlug : words.join(' ');
}
