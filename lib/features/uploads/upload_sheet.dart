import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../core/errors/user_facing_error.dart';
import '../../core/security/media_validator.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_cards.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_error_banner.dart';
import '../../design_system/components/lumestead_input.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';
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

  @override
  void initState() {
    super.initState();
    final year = DateTime.now().year;
    _folderController = TextEditingController(text: 'photos/$year');
  }

  @override
  void dispose() {
    _folderController.dispose();
    super.dispose();
  }

  Future<void> _pickAndEnqueue() async {
    final snapshot = ref.read(libraryControllerProvider).value;
    if (snapshot == null) return;
    final transfer = ref.read(fileTransferAdapterProvider);
    final picked = await transfer.pickMediaFiles();
    if (picked.isEmpty || !mounted) return;

    final folder =
        MediaValidator.normalizeRepoPath(_folderController.text) ?? 'photos';
    await ref
        .read(uploadQueueControllerProvider.notifier)
        .enqueueCandidates(
          repo: snapshot.repository,
          branch: snapshot.branch,
          candidates: picked,
          existingItems: snapshot.items,
          folderPrefix: folder,
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    final queue = ref.watch(uploadQueueControllerProvider);
    final snapshot = ref.watch(libraryControllerProvider).value;
    final stripGps = ref.watch(stripLocationExifProvider);
    final commitThumbs = ref.watch(commitRepoThumbsProvider);
    final canWrite = ref.watch(storageProvider).capabilities.canWrite;

    if (!canWrite) {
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (snapshot != null && snapshot.repository.isPublic) ...[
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
              onPressed: snapshot == null ? null : _pickAndEnqueue,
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
