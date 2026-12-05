import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/providers.dart';
import '../../core/config/app_config.dart';
import '../../core/errors/user_facing_error.dart';
import '../../core/security/media_validator.dart';
import '../../data/providers/github/github_storage_provider.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_input.dart';
import '../../design_system/components/lumestead_state_view.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';
import '../../domain/models/media_item.dart';

/// Shared UX & state actions for download, share, rename, move, add-to-album,
/// mass-delete safeguard, and Undo commit restoration across Library and Viewer.
class MediaActionsHelper {
  const MediaActionsHelper._();

  static Future<void> downloadItems(
    BuildContext context,
    WidgetRef ref,
    List<MediaItem> items,
  ) async {
    final snapshot = ref.read(libraryControllerProvider).value;
    if (snapshot == null || items.isEmpty) return;

    final storage = ref.read(storageProvider);
    final transfer = ref.read(fileTransferAdapterProvider);
    var savedCount = 0;

    for (final item in items) {
      try {
        final bytes = await storage.fetchMediaBytes(
          repo: snapshot.repository,
          item: item,
        );
        final saved = await transfer.saveOriginalFile(
          suggestedFileName: item.fileName,
          bytes: bytes,
          mimeType: item.isVideo ? 'video/mp4' : 'image/jpeg',
        );
        if (saved) savedCount++;
      } catch (e) {
        final err = LumesteadUserError.fromException(
          e,
          statusCode: e is GitHubStorageException ? e.statusCode : null,
        );
        ref
            .read(toastQueueProvider.notifier)
            .show(err.message, tone: LumesteadToastTone.danger);
        return;
      }
    }

    if (savedCount > 0) {
      ref
          .read(toastQueueProvider.notifier)
          .show(
            savedCount == 1
                ? 'Saved ${items.first.fileName}'
                : 'Saved $savedCount original files',
            tone: LumesteadToastTone.success,
          );
    }
  }

  static Future<void> shareItem(
    BuildContext context,
    WidgetRef ref,
    MediaItem item,
  ) async {
    final snapshot = ref.read(libraryControllerProvider).value;
    if (snapshot == null) return;
    try {
      final bytes = await ref
          .read(storageProvider)
          .fetchMediaBytes(repo: snapshot.repository, item: item);
      await ref
          .read(fileTransferAdapterProvider)
          .shareMedia(
            fileName: item.fileName,
            bytes: bytes,
            mimeType: item.isVideo ? 'video/mp4' : 'image/jpeg',
            text: item.title,
          );
    } catch (e) {
      final err = LumesteadUserError.fromException(
        e,
        statusCode: e is GitHubStorageException ? e.statusCode : null,
      );
      ref
          .read(toastQueueProvider.notifier)
          .show(err.message, tone: LumesteadToastTone.danger);
    }
  }

  static void showRenameDialog(
    BuildContext context,
    WidgetRef ref,
    MediaItem item,
  ) {
    final controller = TextEditingController(text: item.fileName);
    showLumesteadDialog<void>(
      context: context,
      title: 'Rename media file',
      body: LumesteadTextField(
        controller: controller,
        label: 'File name',
        placeholder: item.fileName,
        helperText: 'Keeps the file in its current folder and updates `.lumestead/` album path hints atomically.',
        leadingIcon: LumesteadIcons.edit,
      ),
      actions: [
        LumesteadButton(
          label: 'Cancel',
          variant: LumesteadButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        LumesteadButton(
          label: 'Rename',
          leadingIcon: LumesteadIcons.check,
          onPressed: () async {
            final nextName = controller.text.trim();
            if (nextName.isEmpty || nextName == item.fileName) {
              Navigator.of(context).pop();
              return;
            }
            Navigator.of(context).pop();
            try {
              final updated = await ref
                  .read(libraryControllerProvider.notifier)
                  .renameItem(item, nextName);
              ref.read(selectedMediaIdsProvider.notifier).clear();
              if (ref.read(storageProvider) is! GitHubStorageProvider) {
                ref
                    .read(toastQueueProvider.notifier)
                    .show(
                      'Renamed to ${updated?.fileName ?? nextName}',
                      tone: LumesteadToastTone.success,
                    );
              }
            } catch (e) {
              final err = LumesteadUserError.fromException(
                e,
                statusCode: e is GitHubStorageException ? e.statusCode : null,
              );
              ref
                  .read(toastQueueProvider.notifier)
                  .show(err.message, tone: LumesteadToastTone.danger);
            }
          },
        ),
      ],
    ).whenComplete(controller.dispose);
  }

  static void showMoveDialog(
    BuildContext context,
    WidgetRef ref,
    List<MediaItem> targets,
  ) {
    if (targets.isEmpty) return;
    final firstDir = targets.first.path.contains('/')
        ? targets.first.path.substring(0, targets.first.path.lastIndexOf('/'))
        : 'photos';
    final controller = TextEditingController(text: firstDir);
    final folders = ref.read(availableFoldersProvider);

    showLumesteadDialog<void>(
      context: context,
      title: 'Move ${targets.length} item(s) to folder',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          LumesteadTextField(
            controller: controller,
            label: 'Target folder',
            placeholder: 'photos/2026/trip',
            helperText: 'Commits new Git tree paths and updates `.lumestead/` metadata cleanly without re-uploading blobs.',
            leadingIcon: LumesteadIcons.folder,
          ),
          if (folders.isNotEmpty) ...[
            const SizedBox(height: LumesteadSpacing.sm),
            Wrap(
              spacing: LumesteadSpacing.xs,
              runSpacing: LumesteadSpacing.xs,
              children: [
                for (final f in folders.take(8))
                  LumesteadButton(
                    label: f,
                    variant: LumesteadButtonVariant.secondary,
                    onPressed: () => controller.text = f,
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        LumesteadButton(
          label: 'Cancel',
          variant: LumesteadButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        LumesteadButton(
          label: 'Move files',
          leadingIcon: LumesteadIcons.folder,
          onPressed: () async {
            final cleanDir = controller.text.trim().replaceFirst(
              RegExp(r'^/+|/+$'),
              '',
            );
            Navigator.of(context).pop();
            final destMap = <MediaItem, String>{};
            for (final t in targets) {
              final rawDest = cleanDir.isEmpty
                  ? t.fileName
                  : '$cleanDir/${t.fileName}';
              final norm = MediaValidator.normalizeRepoPath(rawDest);
              if (norm != null) {
                destMap[t] = norm;
              }
            }
            if (destMap.isEmpty) return;
            try {
              await ref
                  .read(libraryControllerProvider.notifier)
                  .moveItems(destMap);
              ref.read(selectedMediaIdsProvider.notifier).clear();
              if (ref.read(storageProvider) is! GitHubStorageProvider) {
                ref
                    .read(toastQueueProvider.notifier)
                    .show(
                      'Moved ${destMap.length} item(s) to ${cleanDir.isEmpty ? 'repository root' : cleanDir}',
                      tone: LumesteadToastTone.success,
                    );
              }
            } catch (e) {
              final err = LumesteadUserError.fromException(
                e,
                statusCode: e is GitHubStorageException ? e.statusCode : null,
              );
              ref
                  .read(toastQueueProvider.notifier)
                  .show(err.message, tone: LumesteadToastTone.danger);
            }
          },
        ),
      ],
    ).whenComplete(controller.dispose);
  }

  static void showDeleteDialog(
    BuildContext context,
    WidgetRef ref,
    List<MediaItem> targets, {
    VoidCallback? onDeleted,
  }) {
    if (targets.isEmpty) return;
    final totalLibraryCount =
        ref.read(libraryControllerProvider).value?.items.length ??
        targets.length;
    final dynamicThreshold = max(
      AppConfig.massDeleteConfirmThreshold,
      (totalLibraryCount * 0.10).ceil(),
    );
    final requiresTypedConfirm = targets.length > dynamicThreshold;
    final confirmController = TextEditingController();

    showLumesteadDialog<void>(
      context: context,
      title: 'Delete ${targets.length} file(s)?',
      body: StatefulBuilder(
        builder: (context, setLocalState) {
          final theme = LumesteadTheme.of(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Removes the selected file(s) from the current branch in a new commit. Note: Git history preserves older commits and blobs; Lumestead never rewrites history.',
                style: theme.typography.bodyMedium,
              ),
              const SizedBox(height: LumesteadSpacing.sm),
              for (final t in targets.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text('• ${t.path}', style: theme.typography.caption),
                ),
              if (targets.length > 5)
                Text(
                  '…and ${targets.length - 5} more file(s)',
                  style: theme.typography.caption,
                ),
              if (requiresTypedConfirm) ...[
                const SizedBox(height: LumesteadSpacing.md),
                Text(
                  'Mass-delete guard active (> $dynamicThreshold items). Type DELETE to confirm:',
                  style: theme.typography.caption.copyWith(
                    color: theme.colors.danger,
                  ),
                ),
                const SizedBox(height: LumesteadSpacing.xs),
                LumesteadTextField(
                  controller: confirmController,
                  label: 'Confirmation',
                  placeholder: 'Type DELETE',
                  onChanged: (_) => setLocalState(() {}),
                ),
              ],
            ],
          );
        },
      ),
      actions: [
        LumesteadButton(
          label: 'Cancel',
          variant: LumesteadButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        StatefulBuilder(
          builder: (context, _) {
            return ListenableBuilder(
              listenable: confirmController,
              builder: (context, _) {
                final allowed =
                    !requiresTypedConfirm ||
                    confirmController.text.trim().toUpperCase() == 'DELETE';
                return LumesteadButton(
                  label: 'Delete from branch',
                  variant: LumesteadButtonVariant.danger,
                  onPressed: !allowed
                      ? null
                      : () async {
                          Navigator.of(context).pop();
                          final ids = targets.map((e) => e.id).toSet();
                          try {
                            final repoFullName =
                                ref
                                    .read(libraryControllerProvider)
                                    .value
                                    ?.repository
                                    .fullName ??
                                '';
                            final receipt = await ref
                                .read(libraryControllerProvider.notifier)
                                .deleteByIds(ids);
                            ref.read(selectedMediaIdsProvider.notifier).clear();
                            onDeleted?.call();
                            final deleteCommitUrl =
                                receipt != null &&
                                    receipt.commitSha.isNotEmpty &&
                                    repoFullName.isNotEmpty
                                ? Uri.parse(
                                    'https://github.com/$repoFullName/commit/${receipt.commitSha}',
                                  )
                                : null;
                            ref
                                .read(toastQueueProvider.notifier)
                                .show(
                                  'Deleted ${targets.length} item(s) from branch',
                                  tone: LumesteadToastTone.warning,
                                  actionLabel: receipt == null ? null : 'Undo',
                                  onAction: receipt == null
                                      ? null
                                      : () async {
                                          try {
                                            await ref
                                                .read(
                                                  libraryControllerProvider
                                                      .notifier,
                                                )
                                                .undoDelete(receipt);
                                            if (ref.read(storageProvider)
                                                is! GitHubStorageProvider) {
                                              ref
                                                  .read(
                                                    toastQueueProvider.notifier,
                                                  )
                                                  .show(
                                                    'Restored ${receipt.deletedItems.length} item(s) in a new commit',
                                                    tone: LumesteadToastTone
                                                        .success,
                                                  );
                                            }
                                          } catch (e) {
                                            final err =
                                                LumesteadUserError.fromException(
                                                  e,
                                                  statusCode:
                                                      e is GitHubStorageException
                                                      ? e.statusCode
                                                      : null,
                                                );
                                            ref
                                                .read(
                                                  toastQueueProvider.notifier,
                                                )
                                                .show(
                                                  err.message,
                                                  tone:
                                                      LumesteadToastTone.danger,
                                                );
                                          }
                                        },
                                  secondaryActionLabel: deleteCommitUrl != null
                                      ? 'View commit on GitHub'
                                      : null,
                                  onSecondaryAction: deleteCommitUrl != null
                                      ? () => launchUrl(
                                          deleteCommitUrl,
                                          mode: LaunchMode.externalApplication,
                                        )
                                      : null,
                                );
                          } catch (e) {
                            final err = LumesteadUserError.fromException(
                              e,
                              statusCode: e is GitHubStorageException
                                  ? e.statusCode
                                  : null,
                            );
                            ref
                                .read(toastQueueProvider.notifier)
                                .show(
                                  err.message,
                                  tone: LumesteadToastTone.danger,
                                );
                          }
                        },
                );
              },
            );
          },
        ),
      ],
    ).whenComplete(confirmController.dispose);
  }
}
