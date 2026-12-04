import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../design_system/components/pixora_button.dart';
import '../../design_system/components/pixora_cards.dart';
import '../../design_system/components/pixora_dialog.dart';
import '../../design_system/components/pixora_icon_button.dart';
import '../../design_system/components/pixora_input.dart';
import '../../design_system/components/pixora_skeleton.dart';
import '../../design_system/components/pixora_state_view.dart';
import '../../design_system/icons/pixora_icons.dart';
import '../../design_system/theme/pixora_theme.dart';
import '../../design_system/tokens/pixora_spacing.dart';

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
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    final pad = theme.isCompact ? PixoraSpacing.md : PixoraSpacing.lg;

    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Component Catalogue', style: theme.typography.displayHero),
              const SizedBox(height: 4),
              Text(
                'Authoritative tokens, WCAG AA contrast pairs, typography, and 7-state primitives.',
                style: theme.typography.caption,
              ),
              const SizedBox(height: PixoraSpacing.lg),
              _Section(
                title: 'Colour Tokens (${theme.isDark ? 'Dark' : 'Light'})',
                child: Wrap(
                  spacing: PixoraSpacing.sm,
                  runSpacing: PixoraSpacing.sm,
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
              const SizedBox(height: PixoraSpacing.lg),
              _Section(
                title: 'Typography Scale',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Display Hero — Fraunces 36/28',
                      style: theme.typography.displayHero,
                    ),
                    Text(
                      'Headline Large — Fraunces 26/22',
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
              const SizedBox(height: PixoraSpacing.lg),
              _Section(
                title: 'Buttons — All 7 States',
                child: Wrap(
                  spacing: PixoraSpacing.sm,
                  runSpacing: PixoraSpacing.sm,
                  children: [
                    PixoraButton(label: 'Default', onPressed: () {}),
                    PixoraButton(
                      label: 'Hover',
                      forcedState: PixoraControlVisualState.hover,
                      onPressed: () {},
                    ),
                    PixoraButton(
                      label: 'Focus',
                      forcedState: PixoraControlVisualState.focus,
                      onPressed: () {},
                    ),
                    PixoraButton(
                      label: 'Pressed',
                      forcedState: PixoraControlVisualState.pressed,
                      onPressed: () {},
                    ),
                    const PixoraButton(label: 'Disabled', onPressed: null),
                    PixoraButton(
                      label: 'Loading',
                      isLoading: true,
                      onPressed: () {},
                    ),
                    PixoraButton(
                      label: 'Error',
                      variant: PixoraButtonVariant.secondary,
                      hasError: true,
                      onPressed: () {},
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PixoraSpacing.lg),
              _Section(
                title: 'Icon Buttons, Dropdowns & Dialogs',
                child: Wrap(
                  spacing: PixoraSpacing.sm,
                  runSpacing: PixoraSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PixoraIconButton(
                      icon: PixoraIcons.favorites,
                      tooltip: 'Default',
                      onPressed: () {},
                    ),
                    PixoraIconButton(
                      icon: PixoraIcons.favoritesFilled,
                      tooltip: 'Active tonal',
                      variant: PixoraIconButtonVariant.tonal,
                      isActive: true,
                      onPressed: () {},
                    ),
                    PixoraIconButton(
                      icon: PixoraIcons.info,
                      tooltip: 'Focus ring',
                      forcedState: PixoraControlVisualState.focus,
                      onPressed: () {},
                    ),
                    const PixoraIconButton(
                      icon: PixoraIcons.delete,
                      tooltip: 'Disabled',
                      onPressed: null,
                    ),
                    PixoraDropdown<String>(
                      value: _dropdownVal,
                      options: const [
                        PixoraDropdownOption(
                          value: 'newest',
                          label: 'Newest first',
                        ),
                        PixoraDropdownOption(
                          value: 'oldest',
                          label: 'Oldest first',
                        ),
                      ],
                      onChanged: (v) => setState(() => _dropdownVal = v),
                    ),
                    PixoraButton(
                      label: 'Show Toast',
                      variant: PixoraButtonVariant.secondary,
                      onPressed: () => ref
                          .read(toastQueueProvider.notifier)
                          .show(
                            'Synced `.pixora/albums/` cleanly',
                            tone: PixoraToastTone.success,
                          ),
                    ),
                    PixoraButton(
                      label: 'Open Dialog',
                      variant: PixoraButtonVariant.secondary,
                      onPressed: () => showPixoraDialog<void>(
                        context: context,
                        title: 'Sample Editorial Dialog',
                        body: Text(
                          'Dialogs adapt tokens automatically across dark and light modes.',
                          style: theme.typography.bodyMedium,
                        ),
                        actions: [
                          PixoraButton(
                            label: 'Close',
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PixoraSpacing.lg),
              _Section(
                title: 'Inputs & Search Field',
                child: Column(
                  children: [
                    PixoraSearchField(controller: _searchCtrl),
                    const SizedBox(height: PixoraSpacing.sm),
                    PixoraTextField(
                      controller: _inputDefault,
                      label: 'Album title (Default)',
                      helperText: 'Saved as .pixora/albums/<uuid>.json',
                    ),
                    const SizedBox(height: PixoraSpacing.sm),
                    PixoraTextField(
                      controller: _inputError,
                      label: 'Target folder (Error)',
                      errorText: 'Relative path traversal (..) is not allowed.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PixoraSpacing.lg),
              const _Section(
                title: 'Upload Progress & Skeletons',
                child: Column(
                  children: [
                    PixoraUploadRow(
                      fileName: 'IMG_4821_kyoto.jpg',
                      sizeLabel: '4.2 MB',
                      statusLabel: 'Uploading blob…',
                      progress: 0.68,
                    ),
                    SizedBox(height: PixoraSpacing.xs),
                    PixoraUploadRow(
                      fileName: 'raw_video_archive.mov',
                      sizeLabel: '112 MB',
                      statusLabel:
                          'Blocked: exceeds Git 100 MiB per-file limit',
                      progress: 1.0,
                      isError: true,
                    ),
                    SizedBox(height: PixoraSpacing.sm),
                    Row(
                      children: [
                        Expanded(child: PixoraSkeleton(height: 64)),
                        SizedBox(width: PixoraSpacing.sm),
                        Expanded(child: PixoraSkeleton(height: 64)),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: PixoraSpacing.xxl),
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
    final theme = PixoraTheme.of(context);
    final colors = theme.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(PixoraSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: PixoraRadius.mdAll,
        border: Border.all(color: colors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.typography.titleMedium),
          const SizedBox(height: PixoraSpacing.md),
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
    final theme = PixoraTheme.of(context);
    return Container(
      width: 150,
      padding: const EdgeInsets.all(PixoraSpacing.sm),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: PixoraRadius.smAll,
        border: Border.all(color: theme.colors.hairline),
      ),
      child: Text(
        name,
        style: theme.typography.labelMedium.copyWith(color: ink),
      ),
    );
  }
}
