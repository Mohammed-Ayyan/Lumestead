import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/providers/storage_provider.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_state_view.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';

/// Opens the repository switcher sheet with Rule A6.4 blocking confirmation
/// whenever a public repository is selected.
Future<void> showRepositoryPickerSheet(BuildContext context, WidgetRef ref) {
  return showLumesteadSheet(
    context: context,
    title: 'Connected Repositories',
    child: _RepositoryListBody(ref: ref),
  );
}

class _RepositoryListBody extends ConsumerWidget {
  const _RepositoryListBody({required this.ref});
  final WidgetRef ref;

  @override
  Widget build(BuildContext context, WidgetRef widgetRef) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final reposAsync = widgetRef.watch(repositoriesProvider);
    final activeRepo = widgetRef.watch(activeRepositoryProvider);

    return reposAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(LumesteadSpacing.lg),
        child: Text('Loading repositories…'),
      ),
      error: (_, _) => const Text('Unable to load repositories.'),
      data: (repos) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Lumestead stores photos inside your own GitHub repositories. Private repositories are strongly recommended.',
              style: theme.typography.caption,
            ),
            const SizedBox(height: LumesteadSpacing.md),
            for (final repo in repos)
              Padding(
                padding: const EdgeInsets.only(bottom: LumesteadSpacing.xs),
                child: GestureDetector(
                  onTap: () => _handleRepoTap(context, widgetRef, repo),
                  child: Container(
                    padding: const EdgeInsets.all(LumesteadSpacing.md),
                    decoration: BoxDecoration(
                      color: activeRepo?.id == repo.id
                          ? colors.accentPrimarySubtle
                          : colors.surfaceRaised,
                      borderRadius: LumesteadRadius.mdAll,
                      border: Border.all(
                        color: activeRepo?.id == repo.id
                            ? colors.accentPrimary
                            : colors.hairline,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          repo.isPublic
                              ? LumesteadIcons.publicGlobe
                              : LumesteadIcons.lock,
                          size: LumesteadSizes.iconMd,
                          color: repo.isPublic
                              ? colors.warning
                              : colors.accentPrimary,
                        ),
                        const SizedBox(width: LumesteadSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                repo.fullName,
                                style: theme.typography.titleMedium,
                              ),
                              Text(
                                '${repo.isPublic ? 'PUBLIC' : 'PRIVATE'} · branch `${repo.defaultBranch}` · ${(repo.approxSizeBytes / (1024 * 1024)).round()} MB',
                                style: theme.typography.caption,
                              ),
                            ],
                          ),
                        ),
                        if (activeRepo?.id == repo.id)
                          Icon(
                            LumesteadIcons.check,
                            size: LumesteadSizes.iconMd,
                            color: colors.accentPrimary,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _handleRepoTap(
    BuildContext context,
    WidgetRef widgetRef,
    RepositoryDescriptor repo,
  ) async {
    if (!repo.isPublic) {
      widgetRef.read(selectedRepoOverrideProvider.notifier).select(repo);
      Navigator.of(context).pop();
      widgetRef
          .read(toastQueueProvider.notifier)
          .show(
            'Switched to ${repo.fullName}',
            tone: LumesteadToastTone.success,
          );
      return;
    }

    // Rule A6.4: Blocking warning before opening a public repository.
    final theme = LumesteadTheme.of(context);
    final confirmed = await showLumesteadDialog<bool>(
      context: context,
      barrierDismissible: false,
      title: 'Public Repository Warning',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '`${repo.fullName}` is a PUBLIC GitHub repository.',
            style: theme.typography.titleMedium.copyWith(
              color: theme.colors.warning,
            ),
          ),
          const SizedBox(height: LumesteadSpacing.sm),
          Text(
            'Every photo, video, and embedded EXIF metadata (including GPS coordinates and camera serial numbers) in a public repository is world-readable by anyone on the internet. Lumestead recommends stripping location EXIF before uploading.',
            style: theme.typography.bodyMedium,
          ),
        ],
      ),
      actions: [
        LumesteadButton(
          label: 'Cancel',
          variant: LumesteadButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        LumesteadButton(
          label: 'I understand, open public repo',
          variant: LumesteadButtonVariant.danger,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );

    if (confirmed == true && context.mounted) {
      widgetRef.read(selectedRepoOverrideProvider.notifier).select(repo);
      Navigator.of(context).pop();
      widgetRef
          .read(toastQueueProvider.notifier)
          .show(
            'Opened public repository ${repo.fullName}',
            tone: LumesteadToastTone.warning,
          );
    }
  }
}
