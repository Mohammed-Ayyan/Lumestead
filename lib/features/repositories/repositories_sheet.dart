import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../data/providers/composite_storage_provider.dart';
import '../../data/providers/github/github_storage_provider.dart';
import '../../data/providers/google_drive/google_drive_storage_provider.dart';
import '../../data/providers/storage_provider.dart';
import '../../design_system/components/lumestead_app_shell.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_state_view.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';

/// Opens the repository switcher, branch selector, and folder filter sheet
/// with Rule A6.4 blocking confirmation whenever a public repository is chosen.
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
    final branchesAsync = widgetRef.watch(branchesProvider);
    final selectedBranch = widgetRef.watch(selectedBranchOverrideProvider);
    final folders = widgetRef.watch(availableFoldersProvider);
    final selectedRoot = widgetRef.watch(mediaRootPathProvider);
    final provider = widgetRef.watch(storageProvider);
    final gh = provider is CompositeStorageProvider
        ? provider.github
        : (provider is GitHubStorageProvider ? provider : null);
    final rateLimit = gh?.rateLimitNotifier.value;

    return reposAsync.when(
      loading: () => Padding(
        padding: const EdgeInsets.all(LumesteadSpacing.lg),
        child: Text(
          'Loading installations…',
          style: theme.typography.bodyMedium,
        ),
      ),
      error: (err, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Unable to load installed repositories: $err',
            style: theme.typography.bodyMedium,
          ),
          const SizedBox(height: LumesteadSpacing.sm),
          LumesteadButton(
            label: 'Retry',
            variant: LumesteadButtonVariant.secondary,
            onPressed: () => widgetRef.invalidate(repositoriesProvider),
          ),
        ],
      ),
      data: (repos) {
        final branches = branchesAsync.value ?? const <BranchDescriptor>[];
        final activeBranchName =
            selectedBranch ??
            (branches.isNotEmpty
                ? branches
                      .firstWhere(
                        (b) => b.isDefault,
                        orElse: () => branches.first,
                      )
                      .name
                : activeRepo?.defaultBranch ?? 'main');

        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Lumestead reads media directly from repositories where you installed the read-only GitHub App.',
                style: theme.typography.caption,
              ),
              const SizedBox(height: LumesteadSpacing.sm),
              Wrap(
                spacing: LumesteadSpacing.xs,
                runSpacing: LumesteadSpacing.xs,
                children: [
                  LumesteadButton(
                    label: 'Manage repo access on GitHub',
                    leadingIcon: LumesteadIcons.repo,
                    variant: LumesteadButtonVariant.secondary,
                    onPressed: () {
                      final installUrl = Uri.parse(
                        'https://github.com/apps/${AppConfig.githubAppSlug}/installations/new',
                      );
                      launchUrl(
                        installUrl,
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
                  LumesteadButton(
                    label: 'Refresh',
                    leadingIcon: LumesteadIcons.refresh,
                    variant: LumesteadButtonVariant.ghost,
                    onPressed: () => widgetRef.invalidate(repositoriesProvider),
                  ),
                ],
              ),
              const SizedBox(height: LumesteadSpacing.md),
              if (repos.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: LumesteadSpacing.md,
                  ),
                  child: Text(
                    'No repositories are installed yet. Click "Manage repo access on GitHub" above, grant access to your test repository, then click Refresh.',
                    style: theme.typography.bodyMedium,
                  ),
                ),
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
                                  CompositeStorageProvider.isUnifiedRepo(repo)
                                      ? 'All Libraries (Unified)'
                                      : GoogleDriveStorageProvider.isGoogleDriveRepo(
                                          repo,
                                        )
                                      ? 'Google Drive · ${repo.name}'
                                      : friendlyLibraryLabel(repo.fullName),
                                  style: theme.typography.titleMedium,
                                ),
                                Text(
                                  CompositeStorageProvider.isUnifiedRepo(repo)
                                      ? 'GitHub + all connected Google Drive accounts'
                                      : GoogleDriveStorageProvider.isGoogleDriveRepo(
                                          repo,
                                        )
                                      ? '${repo.owner} · ${(repo.approxSizeBytes / (1024 * 1024)).round()} MB used'
                                      : '${repo.fullName} · ${repo.isPublic ? 'PUBLIC' : 'PRIVATE'} · branch `${repo.defaultBranch}` · ${(repo.approxSizeBytes / (1024 * 1024)).round()} MB',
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
              if (activeRepo != null && branches.isNotEmpty) ...[
                const SizedBox(height: LumesteadSpacing.md),
                Text('Branch', style: theme.typography.labelMedium),
                const SizedBox(height: LumesteadSpacing.xs),
                LumesteadDropdown<String>(
                  label: 'Branch',
                  value: activeBranchName,
                  options: [
                    for (final b in branches)
                      LumesteadDropdownOption(
                        value: b.name,
                        label: b.isDefault ? '${b.name} (default)' : b.name,
                      ),
                  ],
                  onChanged: (nextBranch) => widgetRef
                      .read(selectedBranchOverrideProvider.notifier)
                      .select(nextBranch),
                ),
              ],
              if (activeRepo != null && folders.isNotEmpty) ...[
                const SizedBox(height: LumesteadSpacing.md),
                Text('Media Folder Scope', style: theme.typography.labelMedium),
                const SizedBox(height: LumesteadSpacing.xs),
                LumesteadDropdown<String>(
                  label: 'Folder',
                  value: selectedRoot,
                  options: [
                    const LumesteadDropdownOption(
                      value: '',
                      label: 'Entire repository',
                    ),
                    for (final f in folders)
                      LumesteadDropdownOption(value: f, label: f),
                  ],
                  onChanged: (nextFolder) => widgetRef
                      .read(mediaRootPathProvider.notifier)
                      .select(nextFolder),
                ),
              ],
              if (rateLimit != null) ...[
                const SizedBox(height: LumesteadSpacing.md),
                Text(
                  'GitHub API quota: ${rateLimit.remaining} / ${rateLimit.limit} requests remaining',
                  style: theme.typography.caption,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleRepoTap(
    BuildContext context,
    WidgetRef widgetRef,
    RepositoryDescriptor repo,
  ) async {
    final isSingleGithubRepo =
        !CompositeStorageProvider.isUnifiedRepo(repo) &&
        !GoogleDriveStorageProvider.isGoogleDriveRepo(repo);
    if (!repo.isPublic) {
      widgetRef.read(sourceFilterProvider.notifier).select(null);
      widgetRef
          .read(selectedRepoOverrideProvider.notifier)
          .select(repo, singleSourceOnly: isSingleGithubRepo);
      Navigator.of(context, rootNavigator: true).pop();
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
          onPressed: () =>
              Navigator.of(context, rootNavigator: true).pop(false),
        ),
        LumesteadButton(
          label: 'I understand, open public repo',
          variant: LumesteadButtonVariant.danger,
          onPressed: () => Navigator.of(context, rootNavigator: true).pop(true),
        ),
      ],
    );

    if (confirmed == true && context.mounted) {
      widgetRef.read(sourceFilterProvider.notifier).select(null);
      widgetRef
          .read(selectedRepoOverrideProvider.notifier)
          .select(repo, singleSourceOnly: isSingleGithubRepo);
      Navigator.of(context, rootNavigator: true).pop();
      widgetRef
          .read(toastQueueProvider.notifier)
          .show(
            'Opened public repository ${repo.fullName}',
            tone: LumesteadToastTone.warning,
          );
    }
  }
}
