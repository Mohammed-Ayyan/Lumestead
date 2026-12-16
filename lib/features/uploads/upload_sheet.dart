import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/errors/user_facing_error.dart';
import '../../core/security/media_validator.dart';
import '../../data/providers/composite_storage_provider.dart';
import '../../data/providers/google_drive/google_drive_models.dart';
import '../../data/providers/google_drive/google_drive_storage_provider.dart';
import '../../data/providers/storage_provider.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_cards.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_error_banner.dart';
import '../../design_system/components/lumestead_input.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';
import '../../platform/file_transfer/file_transfer_adapter.dart';
import 'upload_queue_controller.dart';
import 'upload_queue_service.dart';

void showUploadQueueSheet(BuildContext context, WidgetRef ref) {
  showLumesteadSheet<void>(
    context: context,
    title: 'Upload photos & videos',
    child: const _UploadQueueSheetBody(),
  );
}

class _UploadQueueSheetBody extends ConsumerStatefulWidget {
  const _UploadQueueSheetBody();

  @override
  ConsumerState<_UploadQueueSheetBody> createState() =>
      _UploadQueueSheetBodyState();
}

class _UploadQueueSheetBodyState extends ConsumerState<_UploadQueueSheetBody> {
  late final TextEditingController _folderController;
  String? _selectedDestinationRepoId;

  @override
  void initState() {
    super.initState();
    final year = DateTime.now().year;
    _folderController = TextEditingController(text: 'photos/$year');
    final active = ref.read(activeRepositoryProvider);
    if (active != null && !CompositeStorageProvider.isUnifiedRepo(active)) {
      _selectedDestinationRepoId = active.id;
    }
  }

  @override
  void dispose() {
    _folderController.dispose();
    super.dispose();
  }

  RepositoryDescriptor? _resolveDestinationRepo(
    List<RepositoryDescriptor> repos,
    LibrarySnapshot? snapshot,
  ) {
    final concrete = repos
        .where((r) => !CompositeStorageProvider.isUnifiedRepo(r))
        .toList();
    if (_selectedDestinationRepoId != null) {
      final match = concrete.cast<RepositoryDescriptor?>().firstWhere(
        (r) => r?.id == _selectedDestinationRepoId,
        orElse: () => null,
      );
      if (match != null) return match;
    }
    if (snapshot != null &&
        !CompositeStorageProvider.isUnifiedRepo(snapshot.repository)) {
      return snapshot.repository;
    }
    return concrete.isNotEmpty ? concrete.first : null;
  }

  Future<void> _pickAndEnqueue(RepositoryDescriptor targetRepo) async {
    final snapshot = ref.read(libraryControllerProvider).value;
    if (snapshot == null) return;
    final transfer = ref.read(fileTransferAdapterProvider);
    final picked = await transfer.pickMediaFiles();
    if (picked.isEmpty || !mounted) return;

    final folder =
        MediaValidator.normalizeRepoPath(_folderController.text) ?? 'photos';
    final isDriveTarget = GoogleDriveStorageProvider.isGoogleDriveRepo(
      targetRepo,
    );

    if (!isDriveTarget) {
      final oversized = picked
          .where((c) => MediaValidator.isOverGitHubSafetyThreshold(c.sizeBytes))
          .toList();
      if (oversized.isNotEmpty) {
        final compatible = picked
            .where(
              (c) => !MediaValidator.isOverGitHubSafetyThreshold(c.sizeBytes),
            )
            .toList();
        await _handleOversizedGitHubSelection(
          githubRepo: targetRepo,
          githubBranch: snapshot.branch,
          compatible: compatible,
          oversized: oversized,
          folder: folder,
          existingItems: snapshot.items,
        );
        return;
      }
    }

    final targetBranch = isDriveTarget
        ? const BranchDescriptor(
            name: 'drive',
            headCommitSha: 'drive-live',
            isDefault: true,
          )
        : snapshot.branch;

    await ref
        .read(uploadQueueControllerProvider.notifier)
        .enqueueCandidates(
          repo: targetRepo,
          branch: targetBranch,
          candidates: picked,
          existingItems: snapshot.items,
          folderPrefix: folder,
        );
  }

  Future<void> _handleOversizedGitHubSelection({
    required RepositoryDescriptor githubRepo,
    required BranchDescriptor githubBranch,
    required List<PickedMediaCandidate> compatible,
    required List<PickedMediaCandidate> oversized,
    required String folder,
    required List<dynamic> existingItems,
  }) async {
    final hardRejected = oversized
        .where((c) => MediaValidator.isOverGitHubHardLimit(c.sizeBytes))
        .length;
    final accounts = ref.read(googleAccountsProvider);
    String? chosenAccountId = accounts.isNotEmpty
        ? accounts.first.accountId
        : null;

    final choice = await showLumesteadDialog<String>(
      context: context,
      title: 'File exceeds GitHub\'s 100 MB limit',
      body: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final currentAccounts = ref.watch(googleAccountsProvider);
          if (chosenAccountId == null && currentAccounts.isNotEmpty) {
            chosenAccountId = currentAccounts.first.accountId;
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hardRejected > 0
                    ? '$hardRejected file(s) exceed GitHub\'s strict 100 MB per-file limit (safety threshold: 95 MiB). GitHub will reject them without modifying your repository.'
                    : '${oversized.length} file(s) exceed the 95 MiB GitHub safety threshold (100 MB hard limit).',
              ),
              const SizedBox(height: LumesteadSpacing.sm),
              const Text(
                'Lumestead preserves original quality without recompressing. Route oversized files to Google Drive instead:',
              ),
              const SizedBox(height: LumesteadSpacing.sm),
              if (currentAccounts.isEmpty)
                LumesteadButton(
                  label: 'Connect Google Account',
                  leadingIcon: LumesteadIcons.add,
                  onPressed: () async {
                    try {
                      final connected = await ref
                          .read(googleAccountsProvider.notifier)
                          .connectNewAccount();
                      setDialogState(
                        () => chosenAccountId = connected.accountId,
                      );
                    } catch (_) {}
                  },
                )
              else
                Wrap(
                  spacing: LumesteadSpacing.xs,
                  runSpacing: LumesteadSpacing.xs,
                  children: [
                    for (final a in currentAccounts)
                      LumesteadButton(
                        label: a.email,
                        variant: chosenAccountId == a.accountId
                            ? LumesteadButtonVariant.primary
                            : LumesteadButtonVariant.secondary,
                        onPressed: () =>
                            setDialogState(() => chosenAccountId = a.accountId),
                      ),
                  ],
                ),
            ],
          );
        },
      ),
      actions: [
        LumesteadButton(
          label: 'Cancel',
          variant: LumesteadButtonVariant.ghost,
          onPressed: () =>
              Navigator.of(context, rootNavigator: true).pop('cancel'),
        ),
        if (compatible.isNotEmpty)
          LumesteadButton(
            label: 'Skip oversized (${compatible.length} to GitHub)',
            variant: LumesteadButtonVariant.secondary,
            onPressed: () =>
                Navigator.of(context, rootNavigator: true).pop('skip'),
          ),
        LumesteadButton(
          label: compatible.isNotEmpty
              ? 'Split: Drive + GitHub'
              : 'Upload to Google Drive',
          onPressed: () =>
              Navigator.of(context, rootNavigator: true).pop('route_drive'),
        ),
      ],
    );

    if (!mounted || choice == null || choice == 'cancel') return;
    if (choice == 'skip' && compatible.isNotEmpty) {
      await ref
          .read(uploadQueueControllerProvider.notifier)
          .enqueueCandidates(
            repo: githubRepo,
            branch: githubBranch,
            candidates: compatible,
            existingItems: const [],
            folderPrefix: folder,
          );
      return;
    }

    if (choice == 'route_drive' && chosenAccountId != null) {
      final acct = ref
          .read(googleAccountsProvider)
          .cast<GoogleAccountDescriptor?>()
          .firstWhere(
            (a) => a?.accountId == chosenAccountId,
            orElse: () => null,
          );
      if (acct == null) return;
      final driveRepo = RepositoryDescriptor(
        id: GoogleDriveStorageProvider.repoIdForAccount(acct.accountId),
        owner: acct.email,
        name: acct.effectiveName,
        defaultBranch: 'drive',
        visibility: RepositoryVisibility.privateRepo,
        approxSizeBytes: acct.quota?.usedBytes ?? 0,
      );
      const driveBranch = BranchDescriptor(
        name: 'drive',
        headCommitSha: 'drive-live',
        isDefault: true,
      );
      await ref
          .read(uploadQueueControllerProvider.notifier)
          .enqueueCandidates(
            repo: driveRepo,
            branch: driveBranch,
            candidates: oversized,
            existingItems: const [],
            folderPrefix: folder,
          );
      if (compatible.isNotEmpty) {
        await ref
            .read(uploadQueueControllerProvider.notifier)
            .enqueueCandidates(
              repo: githubRepo,
              branch: githubBranch,
              candidates: compatible,
              existingItems: const [],
              folderPrefix: folder,
            );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final queue = ref.watch(uploadQueueControllerProvider);
    final snapshot = ref.watch(libraryControllerProvider).value;
    final repos = ref.watch(repositoriesProvider).value ?? const [];
    final googleAccounts = ref.watch(googleAccountsProvider);
    final targetRepo = _resolveDestinationRepo(repos, snapshot);
    final isDriveDest =
        targetRepo != null &&
        GoogleDriveStorageProvider.isGoogleDriveRepo(targetRepo);
    final selectedDriveAccount = isDriveDest
        ? googleAccounts.cast<GoogleAccountDescriptor?>().firstWhere(
            (a) =>
                a?.accountId ==
                GoogleDriveStorageProvider.accountIdFromRepo(targetRepo),
            orElse: () => null,
          )
        : null;
    final stripGps = ref.watch(stripLocationExifProvider);
    final commitThumbs = ref.watch(commitRepoThumbsProvider);
    final canWrite =
        isDriveDest || ref.watch(storageProvider).capabilities.canWrite;

    if (!canWrite && googleAccounts.isEmpty) {
      return LumesteadErrorBanner(
        error: LumesteadUserError.fromKind(
          LumesteadErrorKind.managementPermissionRequired,
        ),
        onPrimaryFix: () {
          Navigator.of(context, rootNavigator: true).pop();
          context.go('/settings');
        },
      );
    }

    final destinationRepos = repos
        .where((r) => !CompositeStorageProvider.isUnifiedRepo(r))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (destinationRepos.isNotEmpty) ...[
          Text('Upload destination', style: theme.typography.labelMedium),
          const SizedBox(height: LumesteadSpacing.xs),
          Wrap(
            spacing: LumesteadSpacing.xs,
            runSpacing: LumesteadSpacing.xs,
            children: [
              for (final r in destinationRepos)
                LumesteadButton(
                  label: GoogleDriveStorageProvider.isGoogleDriveRepo(r)
                      ? 'Drive · ${r.owner}'
                      : 'GitHub · ${r.fullName}',
                  variant: targetRepo?.id == r.id
                      ? LumesteadButtonVariant.primary
                      : LumesteadButtonVariant.secondary,
                  onPressed: () =>
                      setState(() => _selectedDestinationRepoId = r.id),
                ),
            ],
          ),
          if (selectedDriveAccount?.quota != null) ...[
            const SizedBox(height: LumesteadSpacing.xs),
            Text(
              '${selectedDriveAccount!.quota!.summaryLabel} · ${DriveQuotaInfo.sharedStorageExplanation}',
              style: theme.typography.caption.copyWith(
                color: selectedDriveAccount.quota!.isApproachingLimit
                    ? colors.warning
                    : null,
              ),
            ),
          ],
          const SizedBox(height: LumesteadSpacing.sm),
        ],
        if (snapshot != null &&
            !isDriveDest &&
            snapshot.repository.isPublic) ...[
          Container(
            padding: const EdgeInsets.all(LumesteadSpacing.sm),
            decoration: BoxDecoration(
              color: colors.surfaceRaised,
              borderRadius: LumesteadRadius.mdAll,
              border: Border.all(color: colors.warning),
            ),
            child: Row(
              children: [
                Icon(
                  LumesteadIcons.warning,
                  size: LumesteadSizes.iconMd,
                  color: colors.warning,
                ),
                const SizedBox(width: LumesteadSpacing.sm),
                Expanded(
                  child: Text(
                    'Uploading to public repository ${snapshot.repository.fullName}. Keep GPS EXIF stripping on unless coordinates should be public.',
                    style: theme.typography.caption,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: LumesteadSpacing.sm),
        ],
        if (queue.activeError != null) ...[
          LumesteadErrorBanner(
            error: queue.activeError!,
            onPrimaryFix: () {
              if (snapshot == null) return;
              unawaited(() async {
                await ref.read(libraryControllerProvider.notifier).refresh();
                if (!mounted) return;
                await ref
                    .read(uploadQueueControllerProvider.notifier)
                    .retryFailed(
                      repo: snapshot.repository,
                      branch: snapshot.branch,
                      existingItems:
                          ref.read(libraryControllerProvider).value?.items ??
                          snapshot.items,
                    );
              }());
            },
          ),
          const SizedBox(height: LumesteadSpacing.sm),
        ],
        LumesteadTextField(
          controller: _folderController,
          label: 'Destination folder in repository',
          placeholder: 'photos/2026',
          helperText: 'Atomic commits are capped at 25 files / 50 MiB per commit. Non-JPEG GPS metadata is preserved with a notice.',
          leadingIcon: LumesteadIcons.folder,
        ),
        const SizedBox(height: LumesteadSpacing.sm),
        Wrap(
          spacing: LumesteadSpacing.xs,
          runSpacing: LumesteadSpacing.xs,
          children: [
            LumesteadButton(
              label: 'Select photos & videos',
              leadingIcon: LumesteadIcons.upload,
              onPressed: (snapshot == null || targetRepo == null)
                  ? null
                  : () => _pickAndEnqueue(targetRepo),
            ),
            LumesteadButton(
              label: stripGps ? 'GPS strip: On' : 'GPS strip: Off',
              leadingIcon: LumesteadIcons.lock,
              variant: stripGps
                  ? LumesteadButtonVariant.secondary
                  : LumesteadButtonVariant.ghost,
              onPressed: () =>
                  ref.read(stripLocationExifProvider.notifier).toggle(),
            ),
            LumesteadButton(
              label: commitThumbs ? 'Thumbs: Repo' : 'Thumbs: Local',
              leadingIcon: LumesteadIcons.albums,
              variant: LumesteadButtonVariant.ghost,
              onPressed: () =>
                  ref.read(commitRepoThumbsProvider.notifier).toggle(),
            ),
          ],
        ),
        if (queue.items.isNotEmpty) ...[
          const SizedBox(height: LumesteadSpacing.md),
          Wrap(
            spacing: LumesteadSpacing.xs,
            runSpacing: LumesteadSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${queue.items.length} file(s) · ${queue.completedCount} done · ${queue.pendingCount} pending',
                style: theme.typography.labelMedium,
              ),
              if (queue.pendingCount > 0 && !queue.isPaused)
                LumesteadButton(
                  label: 'Pause',
                  leadingIcon: LumesteadIcons.pause,
                  variant: LumesteadButtonVariant.secondary,
                  onPressed: () =>
                      ref.read(uploadQueueControllerProvider.notifier).pause(),
                ),
              if (queue.isPaused && snapshot != null)
                LumesteadButton(
                  label: 'Resume',
                  leadingIcon: LumesteadIcons.play,
                  onPressed: () => ref
                      .read(uploadQueueControllerProvider.notifier)
                      .resume(
                        repo: snapshot.repository,
                        branch: snapshot.branch,
                        existingItems: snapshot.items,
                      ),
                ),
              if (queue.failedCount > 0 && snapshot != null)
                LumesteadButton(
                  label: 'Retry failed',
                  leadingIcon: LumesteadIcons.refresh,
                  variant: LumesteadButtonVariant.secondary,
                  onPressed: () => ref
                      .read(uploadQueueControllerProvider.notifier)
                      .retryFailed(
                        repo: snapshot.repository,
                        branch: snapshot.branch,
                        existingItems: snapshot.items,
                      ),
                ),
              if (snapshot != null &&
                  (queue.completedCount > 0 ||
                      queue.items.any(
                        (i) =>
                            i.status == UploadItemStatus.duplicateSkipped ||
                            i.status == UploadItemStatus.canceled,
                      )))
                LumesteadButton(
                  label: 'Clear done',
                  variant: LumesteadButtonVariant.ghost,
                  onPressed: () => ref
                      .read(uploadQueueControllerProvider.notifier)
                      .clearFinished(snapshot.repository.id),
                ),
            ],
          ),
          const SizedBox(height: LumesteadSpacing.sm),
          for (final item in queue.items.reversed.take(20))
            Padding(
              padding: const EdgeInsets.only(bottom: LumesteadSpacing.xs),
              child: LumesteadUploadRow(
                fileName: item.targetPath,
                sizeLabel: _formatSize(item.sizeBytes),
                statusLabel: _statusLabel(item),
                progress: item.progress,
                isError: item.status == UploadItemStatus.failed,
                isDuplicate: item.status == UploadItemStatus.duplicateSkipped,
                onRetry:
                    item.status == UploadItemStatus.failed && snapshot != null
                    ? () => ref
                          .read(uploadQueueControllerProvider.notifier)
                          .retryFailed(
                            repo: snapshot.repository,
                            branch: snapshot.branch,
                            existingItems: snapshot.items,
                          )
                    : null,
                onCancel:
                    item.status == UploadItemStatus.queued ||
                        item.status == UploadItemStatus.validating ||
                        item.status == UploadItemStatus.uploading
                    ? () => ref
                          .read(uploadQueueControllerProvider.notifier)
                          .cancelItem(item.id)
                    : null,
              ),
            ),
        ],
      ],
    );
  }

  static String _statusLabel(UploadQueueItem item) {
    return switch (item.status) {
      UploadItemStatus.queued => 'Queued',
      UploadItemStatus.validating => 'Preparing & checking duplicates',
      UploadItemStatus.uploading =>
        item.warningMessage ?? 'Uploading to repository',
      UploadItemStatus.completed => 'Committed',
      UploadItemStatus.duplicateSkipped =>
        item.errorMessage ?? 'Skipped (duplicate SHA)',
      UploadItemStatus.failed => item.errorMessage ?? 'Upload failed',
      UploadItemStatus.canceled => 'Canceled',
    };
  }

  static String _formatSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
}
