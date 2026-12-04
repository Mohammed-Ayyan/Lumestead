import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_cards.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_icon_button.dart';
import '../../design_system/components/lumestead_input.dart';
import '../../design_system/components/lumestead_skeleton.dart';
import '../../design_system/components/lumestead_state_view.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';

class ComponentCatalogueScreen extends ConsumerStatefulWidget {
  const ComponentCatalogueScreen({super.key});

  @override
  ConsumerState<ComponentCatalogueScreen> createState() =>
      _ComponentCatalogueScreenState();
}

class _ComponentCatalogueScreenState
    extends ConsumerState<ComponentCatalogueScreen> {
  final TextEditingController _inputDefault = TextEditingController(
    text: 'Kyoto selects',
  );
  final TextEditingController _inputError = TextEditingController(
    text: '../invalid',
  );
  final TextEditingController _searchCtrl = TextEditingController();
  String _dropdownVal = 'newest';

  @override
  void dispose() {
    _inputDefault.dispose();
    _inputError.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final pad = theme.isCompact ? LumesteadSpacing.md : LumesteadSpacing.lg;

    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Component Catalogue',
                style: theme.typography.headlineLarge,
              ),
              const SizedBox(height: 4),
              Text(
                'Authoritative tokens, WCAG AA contrast pairs, typography, and 7-state primitives.',
                style: theme.typography.caption,
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              _Section(
                title: 'Colour Tokens (${theme.isDark ? 'Dark' : 'Light'})',
                child: Wrap(
                  spacing: LumesteadSpacing.sm,
                  runSpacing: LumesteadSpacing.sm,
                  children: [
                    _Swatch(
                      'Background',
                      colors.background,
                      colors.textPrimary,
                    ),
                    _Swatch('Surface', colors.surface, colors.textPrimary),
                    _Swatch('Raised', colors.surfaceRaised, colors.textPrimary),
                    _Swatch(
                      'Accent Green',
                      colors.accentPrimary,
                      colors.accentPrimaryInk,
                    ),
                    _Swatch(
                      'Accent Lavender',
                      colors.accentSecondary,
                      colors.accentSecondaryInk,
                    ),
                    _Swatch('Danger', colors.danger, colors.dangerInk),
                  ],
                ),
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              _Section(
                title: 'Typography Scale',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Display Hero — Fraunces 30/24',
                      style: theme.typography.displayHero,
                    ),
                    Text(
                      'Headline Large — Inter 24/20 SemiBold',
                      style: theme.typography.headlineLarge,
                    ),
                    Text(
                      'Title Medium — Inter 17 SemiBold',
                      style: theme.typography.titleMedium,
                    ),
                    Text(
                      'Body Medium — Inter 14 Regular for descriptions and settings.',
                      style: theme.typography.bodyMedium,
                    ),
                    Text(
                      'Label Medium — Inter 13 Medium',
                      style: theme.typography.labelMedium,
                    ),
                    Text(
                      'Caption — Inter 12 EXIF & timestamps',
                      style: theme.typography.caption,
                    ),
                    Text(
                      'MICRO — INTER 11 BADGE',
                      style: theme.typography.micro,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              _Section(
                title: 'Buttons — All 7 States',
                child: Wrap(
                  spacing: LumesteadSpacing.sm,
                  runSpacing: LumesteadSpacing.sm,
                  children: [
                    LumesteadButton(label: 'Default', onPressed: () {}),
                    LumesteadButton(
                      label: 'Hover',
                      forcedState: LumesteadControlVisualState.hover,
                      onPressed: () {},
                    ),
                    LumesteadButton(
                      label: 'Focus',
                      forcedState: LumesteadControlVisualState.focus,
                      onPressed: () {},
                    ),
                    LumesteadButton(
                      label: 'Pressed',
                      forcedState: LumesteadControlVisualState.pressed,
                      onPressed: () {},
                    ),
                    const LumesteadButton(label: 'Disabled', onPressed: null),
                    LumesteadButton(
                      label: 'Loading',
                      isLoading: true,
                      onPressed: () {},
                    ),
                    LumesteadButton(
                      label: 'Error',
                      variant: LumesteadButtonVariant.secondary,
                      hasError: true,
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              _Section(
                title: 'Icon Buttons, Dropdowns & Dialogs',
                child: Wrap(
                  spacing: LumesteadSpacing.sm,
                  runSpacing: LumesteadSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    LumesteadIconButton(
                      icon: LumesteadIcons.favorites,
                      tooltip: 'Default',
                      onPressed: () {},
                    ),
                    LumesteadIconButton(
                      icon: LumesteadIcons.favoritesFilled,
                      tooltip: 'Active tonal',
                      variant: LumesteadIconButtonVariant.tonal,
                      isActive: true,
                      onPressed: () {},
                    ),
                    LumesteadIconButton(
                      icon: LumesteadIcons.info,
                      tooltip: 'Focus ring',
                      forcedState: LumesteadControlVisualState.focus,
                      onPressed: () {},
                    ),
                    const LumesteadIconButton(
                      icon: LumesteadIcons.delete,
                      tooltip: 'Disabled',
                      onPressed: null,
                    ),
                    LumesteadDropdown<String>(
                      value: _dropdownVal,
                      options: const [
                        LumesteadDropdownOption(
                          value: 'newest',
                          label: 'Newest first',
                        ),
                        LumesteadDropdownOption(
                          value: 'oldest',
                          label: 'Oldest first',
                        ),
                      ],
                      onChanged: (v) => setState(() => _dropdownVal = v),
                    ),
                    LumesteadButton(
                      label: 'Show Toast',
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: () => ref
                          .read(toastQueueProvider.notifier)
                          .show(
                            'Synced `.lumestead/albums/` cleanly',
                            tone: LumesteadToastTone.success,
                          ),
                    ),
                    LumesteadButton(
                      label: 'Open Dialog',
                      variant: LumesteadButtonVariant.secondary,
                      onPressed: () => showLumesteadDialog<void>(
                        context: context,
                        title: 'Sample Editorial Dialog',
                        body: Text(
                          'Dialogs adapt tokens automatically across dark and light modes.',
                          style: theme.typography.bodyMedium,
                        ),
                        actions: [
                          LumesteadButton(
                            label: 'Close',
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              _Section(
                title: 'Inputs & Search Field',
                child: Column(
                  children: [
                    LumesteadSearchField(controller: _searchCtrl),
                    const SizedBox(height: LumesteadSpacing.sm),
                    LumesteadTextField(
                      controller: _inputDefault,
                      label: 'Album title (Default)',
                      helperText: 'Saved as .lumestead/albums/<uuid>.json',
                    ),
                    const SizedBox(height: LumesteadSpacing.sm),
                    LumesteadTextField(
                      controller: _inputError,
                      label: 'Target folder (Error)',
                      errorText: 'Relative path traversal (..) is not allowed.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LumesteadSpacing.lg),
              const _Section(
                title: 'Upload Progress & Skeletons',
                child: Column(
                  children: [
                    LumesteadUploadRow(
                      fileName: 'IMG_4821_kyoto.jpg',
                      sizeLabel: '4.2 MB',
                      statusLabel: 'Uploading blob…',
                      progress: 0.68,
                    ),
                    SizedBox(height: LumesteadSpacing.xs),
                    LumesteadUploadRow(
                      fileName: 'raw_video_archive.mov',
                      sizeLabel: '112 MB',
                      statusLabel:
                          'Blocked: exceeds Git 100 MiB per-file limit',
                      progress: 1.0,
                      isError: true,
                    ),
                    SizedBox(height: LumesteadSpacing.sm),
                    Row(
                      children: [
                        Expanded(child: LumesteadSkeleton(height: 64)),
                        SizedBox(width: LumesteadSpacing.sm),
                        Expanded(child: LumesteadSkeleton(height: 64)),
                      ],
                    ),
                  ],
                ),
              ),
              if (kDebugMode) ...[
                const SizedBox(height: LumesteadSpacing.lg),
                _Section(
                  title: 'Debug Library State Simulators',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Trigger simulated loading, empty, error, or rate-limited views in debug builds.',
                        style: theme.typography.caption,
                      ),
                      const SizedBox(height: LumesteadSpacing.sm),
                      Wrap(
                        spacing: LumesteadSpacing.xs,
                        runSpacing: LumesteadSpacing.xs,
                        children: [
                          for (final s in SimulatedLibraryState.values)
                            LumesteadButton(
                              label: s.name,
                              variant:
                                  ref.watch(simulatedLibraryStateProvider) == s
                                  ? LumesteadButtonVariant.primary
                                  : LumesteadButtonVariant.secondary,
                              onPressed: () {
                                ref
                                    .read(
                                      simulatedLibraryStateProvider.notifier,
                                    )
                                    .setStateValue(s);
                                context.go('/');
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: LumesteadSpacing.xxl),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(LumesteadSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: LumesteadRadius.mdAll,
        border: Border.all(color: colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.typography.titleMedium),
          const SizedBox(height: LumesteadSpacing.md),
          child,
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.bg, this.ink);
  final String name;
  final Color bg;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    return Container(
      width: 150,
      padding: const EdgeInsets.all(LumesteadSpacing.sm),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: LumesteadRadius.smAll,
        border: Border.all(color: theme.colors.hairline),
      ),
      child: Text(
        name,
        style: theme.typography.labelMedium.copyWith(color: ink),
      ),
    );
  }
}
