import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

  static bool ensureCanEditFolders(
    BuildContext context,
    WidgetRef ref, {
    required String actionLabel,
  }) {
    if (ref.read(isActiveRepoWritableProvider)) return true;
    const isHosted = AppConfig.isHostedPreviewMode && kIsWeb;
    if (isHosted) {
      ref
          .read(toastQueueProvider.notifier)
          .show(
            'Hosted web preview is read-only. Download Lumestead to $actionLabel.',
            tone: LumesteadToastTone.warning,
            actionLabel: 'Download app',
            onAction: () => launchUrl(
              Uri.parse(AppConfig.releasesDownloadUrl),
              mode: LaunchMode.externalApplication,
            ),
          );
      return false;
    }

    final mgmtAuth = ref.read(managementAuthControllerProvider);
    final msg = !mgmtAuth.isAuthenticated
        ? 'Editing is turned off. Enable editing to $actionLabel.'
        : 'Editing permission is missing for this repository. Review access to $actionLabel.';
    ref
        .read(toastQueueProvider.notifier)
        .show(
          msg,
          tone: LumesteadToastTone.warning,
          actionLabel: mgmtAuth.isAuthenticated
              ? 'Fix access'
              : 'Enable editing',
          onAction: () {
            if (context.mounted) context.go('/enable-editing');
          },
        );
    return false;
  }

  static void showActionError(
    BuildContext context,
    WidgetRef ref,
    Object error,
  ) {
    final err = LumesteadUserError.fromException(
      error,
      statusCode: error is GitHubStorageException ? error.statusCode : null,
      appSlug: ref.read(managementAppSlugProvider),
    );
    VoidCallback? fixAction;
    if (err.fixUrl != null) {
      fixAction = () =>
          launchUrl(err.fixUrl!, mode: LaunchMode.externalApplication);
    } else if (err.kind == LumesteadErrorKind.conflict) {
      fixAction = () => ref.read(libraryControllerProvider.notifier).refresh();
    } else if (err.kind == LumesteadErrorKind.protectedBranch) {
      final repoFullName =
          ref.read(libraryControllerProvider).value?.repository.fullName ?? '';
      fixAction = () => launchUrl(
        Uri.parse(
          repoFullName.isNotEmpty
              ? 'https://github.com/$repoFullName/settings/branches'
              : 'https://github.com/settings/repositories',
        ),
        mode: LaunchMode.externalApplication,
      );
    } else if (err.kind == LumesteadErrorKind.managementPermissionRequired ||
        err.kind == LumesteadErrorKind.managementPartialRepo ||
        err.kind == LumesteadErrorKind.managementPermissionNotAccepted ||
        err.kind == LumesteadErrorKind.revoked ||
        err.kind == LumesteadErrorKind.permission) {
      fixAction = () {
        if (context.mounted) context.go('/enable-editing');
      };
    }

    ref
        .read(toastQueueProvider.notifier)
        .show(
          err.message,
          tone: LumesteadToastTone.danger,
          actionLabel: fixAction != null ? err.primaryFixLabel : null,
          onAction: fixAction,
        );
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
          onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
        ),
        LumesteadButton(
          label: 'Rename',
          leadingIcon: LumesteadIcons.check,
          onPressed: () async {
            final nextName = controller.text.trim();
            if (nextName.isEmpty || nextName == item.fileName) {
              Navigator.of(context, rootNavigator: true).pop();
              return;
            }
            Navigator.of(context, rootNavigator: true).pop();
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
              if (context.mounted) showActionError(context, ref, e);
            }
          },
        ),
      ],
    ).whenComplete(controller.dispose);
  }

  static Future<String?> showCreateFolderDialog(
    BuildContext context,
    WidgetRef ref, {
    String? initialParent,
  }) async {
    if (!ensureCanEditFolders(context, ref, actionLabel: 'create folders')) {
      return null;
    }

    final prefix = (initialParent != null && initialParent.trim().isNotEmpty)
        ? '${initialParent.trim()}/'
        : '';
    final controller = TextEditingController(text: prefix);
    String? inlineError;
    var submitting = false;

    final created = await showLumesteadDialog<String>(
      context: context,
      title: 'New folder',
      body: StatefulBuilder(
        builder: (dialogCtx, setLocalState) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              LumesteadTextField(
                controller: controller,
                label: 'Folder path',
                placeholder: 'e.g. Trips/2026/Tokyo',
                errorText: inlineError,
                helperText: 'Commits a hidden .gitkeep placeholder so Git preserves empty folders.',
                leadingIcon: LumesteadIcons.folder,
                onChanged: (_) {
                  if (inlineError != null) {
                    setLocalState(() => inlineError = null);
                  }
                },
              ),
              const SizedBox(height: LumesteadSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  LumesteadButton(
                    label: 'Cancel',
                    variant: LumesteadButtonVariant.secondary,
                    onPressed: submitting
                        ? null
                        : () => Navigator.of(
                            dialogCtx,
                            rootNavigator: true,
                          ).pop(),
                  ),
                  const SizedBox(width: LumesteadSpacing.sm),
                  LumesteadButton(
                    label: 'Create folder',
                    leadingIcon: LumesteadIcons.folder,
                    isLoading: submitting,
                    onPressed: submitting
                        ? null
                        : () async {
                            final existing = ref.read(availableFoldersProvider);
                            final check = MediaValidator.validateFolderPath(
                              controller.text,
                              existingFolders: existing,
                            );
                            if (!check.isValid ||
                                check.normalizedPath == null) {
                              setLocalState(
                                () => inlineError =
                                    check.errorMessage ??
                                    'Invalid folder name.',
                              );
                              return;
                            }
                            setLocalState(() {
                              inlineError = null;
                              submitting = true;
                            });
                            try {
                              final res = await ref
                                  .read(libraryControllerProvider.notifier)
                                  .createFolder(check.normalizedPath!);
                              if (dialogCtx.mounted) {
                                Navigator.of(
                                  dialogCtx,
                                  rootNavigator: true,
                                ).pop(res?.folderPath);
                              }
                            } catch (e) {
                              final userErr = LumesteadUserError.fromException(
                                e,
                                statusCode: e is GitHubStorageException
                                    ? e.statusCode
                                    : null,
                                appSlug: ref.read(managementAppSlugProvider),
                              );
                              setLocalState(() {
                                submitting = false;
                                inlineError = userErr.message;
                              });
                              if (context.mounted) {
                                showActionError(context, ref, e);
                              }
                            }
                          },
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
    return created;
  }

  static Future<void> showMoveDialog(
    BuildContext context,
    WidgetRef ref,
    List<MediaItem> targets,
  ) async {
    if (targets.isEmpty) return;
    if (!ensureCanEditFolders(
      context,
      ref,
      actionLabel: 'move files between folders',
    )) {
      return;
    }

    final firstDir = targets.first.path.contains('/')
        ? targets.first.path.substring(0, targets.first.path.lastIndexOf('/'))
        : '';
    final controller = TextEditingController(text: firstDir);
    String? inlineError;
    var submitting = false;

    await showLumesteadDialog<void>(
      context: context,
      title: 'Move ${targets.length} item(s) to folder',
      body: StatefulBuilder(
        builder: (dialogCtx, setLocalState) {
          final theme = LumesteadTheme.of(dialogCtx);
          final colors = theme.colors;
          final folders = ref.read(folderTreeProvider);
          final typed = controller.text.trim();

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Repository folders',
                    style: theme.typography.labelMedium,
                  ),
                  LumesteadButton(
                    label: 'New folder',
                    leadingIcon: LumesteadIcons.add,
                    variant: LumesteadButtonVariant.secondary,
                    onPressed: submitting
                        ? null
                        : () async {
                            final newFolder = await showCreateFolderDialog(
                              dialogCtx,
                              ref,
                              initialParent: typed.isEmpty ? null : typed,
                            );
                            if (newFolder != null && dialogCtx.mounted) {
                              setLocalState(() {
                                controller.text = newFolder;
                                inlineError = null;
                              });
                            }
                          },
                  ),
                ],
              ),
              const SizedBox(height: LumesteadSpacing.xs),
              Container(
                constraints: const BoxConstraints(maxHeight: 200),
                decoration: BoxDecoration(
                  color: colors.surfaceRaised,
                  borderRadius: LumesteadRadius.mdAll,
                  border: Border.all(color: colors.hairline),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _FolderPickerRow(
                        label: 'Repository root (/)',
                        countLabel: '',
                        depth: 0,
                        selected: typed.isEmpty,
                        onTap: () => setLocalState(() {
                          controller.text = '';
                          inlineError = null;
                        }),
                      ),
                      for (final node in folders)
                        _FolderPickerRow(
                          label: node.name,
                          countLabel: '${node.recursiveMediaCount}',
                          depth: node.depth + 1,
                          selected: typed == node.path,
                          onTap: () => setLocalState(() {
                            controller.text = node.path;
                            inlineError = null;
                          }),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: LumesteadSpacing.sm),
              LumesteadTextField(
                controller: controller,
                label: 'Target folder',
                placeholder: 'Leave blank for repository root',
                errorText: inlineError,
                helperText: 'Commits tree updates in one batch keeping original Git blob SHAs (no re-upload).',
                leadingIcon: LumesteadIcons.folder,
                onChanged: (_) {
                  if (inlineError != null) {
                    setLocalState(() => inlineError = null);
                  } else {
                    setLocalState(() {});
                  }
                },
              ),
              const SizedBox(height: LumesteadSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  LumesteadButton(
                    label: 'Cancel',
                    variant: LumesteadButtonVariant.secondary,
                    onPressed: submitting
                        ? null
                        : () => Navigator.of(
                            dialogCtx,
                            rootNavigator: true,
                          ).pop(),
                  ),
                  const SizedBox(width: LumesteadSpacing.sm),
                  LumesteadButton(
                    label: 'Move files',
                    leadingIcon: LumesteadIcons.folder,
                    isLoading: submitting,
                    onPressed: submitting
                        ? null
                        : () async {
                            final rawInput = controller.text.trim();
                            var cleanFolder = '';
                            if (rawInput.isNotEmpty) {
                              final folderCheck =
                                  MediaValidator.validateFolderPath(rawInput);
                              if (!folderCheck.isValid ||
                                  folderCheck.normalizedPath == null) {
                                setLocalState(
                                  () => inlineError =
                                      folderCheck.errorMessage ??
                                      'Invalid destination folder.',
                                );
                                return;
                              }
                              cleanFolder = folderCheck.normalizedPath!;
                            }

                            final candidateMap = <MediaItem, String>{};
                            for (final t in targets) {
                              final rawDest = cleanFolder.isEmpty
                                  ? t.fileName
                                  : '$cleanFolder/${t.fileName}';
                              final destCheck =
                                  MediaValidator.validateMoveTargetPath(
                                    rawDest,
                                  );
                              if (!destCheck.isValid ||
                                  destCheck.normalizedPath == null) {
                                setLocalState(
                                  () => inlineError =
                                      destCheck.errorMessage ??
                                      'Invalid destination path for ${t.fileName}.',
                                );
                                return;
                              }
                              if (destCheck.normalizedPath != t.path) {
                                candidateMap[t] = destCheck.normalizedPath!;
                              }
                            }

                            if (candidateMap.isEmpty) {
                              setLocalState(
                                () => inlineError =
                                    'Selected file(s) are already in ${cleanFolder.isEmpty ? 'repository root' : cleanFolder}.',
                              );
                              return;
                            }

                            final snapshot = ref
                                .read(libraryControllerProvider)
                                .value;
                            final movingIds = targets.map((e) => e.id).toSet();
                            final occupied = <String>{
                              for (final m
                                  in snapshot?.items ?? const <MediaItem>[])
                                if (!movingIds.contains(m.id)) m.path,
                            };

                            final collisions = <String>[];
                            final lowerSeen = {
                              for (final p in occupied) p.toLowerCase(),
                            };
                            for (final dest in candidateMap.values) {
                              if (!lowerSeen.add(dest.toLowerCase())) {
                                collisions.add(dest);
                              }
                            }

                            Map<MediaItem, String> resolvedMap = candidateMap;
                            if (collisions.isNotEmpty) {
                              final choice = await _askMoveCollisionChoice(
                                dialogCtx,
                                collisions,
                              );
                              if (choice == _MoveCollisionChoice.cancel ||
                                  choice == null) {
                                return;
                              }
                              resolvedMap = <MediaItem, String>{};
                              final used = Set<String>.from(occupied);
                              for (final entry in candidateMap.entries) {
                                final exists = used.any(
                                  (p) =>
                                      p.toLowerCase() ==
                                      entry.value.toLowerCase(),
                                );
                                if (!exists) {
                                  resolvedMap[entry.key] = entry.value;
                                  used.add(entry.value);
                                } else if (choice ==
                                    _MoveCollisionChoice.keepBoth) {
                                  final unique =
                                      MediaValidator.resolveCollisionPath(
                                        entry.value,
                                        used,
                                      );
                                  resolvedMap[entry.key] = unique;
                                  used.add(unique);
                                }
                              }
                              if (resolvedMap.isEmpty) {
                                if (dialogCtx.mounted) {
                                  Navigator.of(
                                    dialogCtx,
                                    rootNavigator: true,
                                  ).pop();
                                }
                                ref
                                    .read(toastQueueProvider.notifier)
                                    .show(
                                      'Skipped all conflicting files; nothing moved.',
                                      tone: LumesteadToastTone.info,
                                    );
                                return;
                              }
                            }

                            setLocalState(() {
                              inlineError = null;
                              submitting = true;
                            });
                            final oldPathById = {
                              for (final e in resolvedMap.keys) e.id: e.path,
                            };
                            final repoFullName =
                                snapshot?.repository.fullName ?? '';
                            try {
                              final destLabel = cleanFolder.isEmpty
                                  ? 'repository root'
                                  : cleanFolder;
                              final result = await ref
                                  .read(libraryControllerProvider.notifier)
                                  .moveItemsWithReceipt(
                                    resolvedMap,
                                    action: 'Move',
                                    summary:
                                        'Moved ${resolvedMap.length} item(s) to $destLabel',
                                    showCommitToast: false,
                                  );
                              ref
                                  .read(selectedMediaIdsProvider.notifier)
                                  .clear();
                              if (dialogCtx.mounted) {
                                Navigator.of(
                                  dialogCtx,
                                  rootNavigator: true,
                                ).pop();
                              }

                              final inverseMap = <MediaItem, String>{
                                for (final moved in result.movedItems)
                                  if (oldPathById[moved.id] != null)
                                    moved: oldPathById[moved.id]!,
                              };
                              final commitUrl =
                                  result.commitSha != null &&
                                      result.commitSha!.isNotEmpty &&
                                      repoFullName.isNotEmpty
                                  ? Uri.parse(
                                      'https://github.com/$repoFullName/commit/${result.commitSha}',
                                    )
                                  : null;

                              ref
                                  .read(toastQueueProvider.notifier)
                                  .show(
                                    'Moved ${result.movedItems.length} item(s) to $destLabel',
                                    tone: LumesteadToastTone.success,
                                    actionLabel: inverseMap.isNotEmpty
                                        ? 'Undo'
                                        : null,
                                    onAction: inverseMap.isEmpty
                                        ? null
                                        : () async {
                                            try {
                                              await ref
                                                  .read(
                                                    libraryControllerProvider
                                                        .notifier,
                                                  )
                                                  .moveItemsWithReceipt(
                                                    inverseMap,
                                                    action: 'Undo',
                                                    summary:
                                                        'Moved ${inverseMap.length} item(s) back',
                                                    showCommitToast: true,
                                                  );
                                            } catch (e) {
                                              if (context.mounted) {
                                                showActionError(
                                                  context,
                                                  ref,
                                                  e,
                                                );
                                              }
                                            }
                                          },
                                    secondaryActionLabel: commitUrl != null
                                        ? 'View commit on GitHub'
                                        : null,
                                    onSecondaryAction: commitUrl != null
                                        ? () => launchUrl(
                                            commitUrl,
                                            mode:
                                                LaunchMode.externalApplication,
                                          )
                                        : null,
                                  );
                            } catch (e) {
                              final userErr = LumesteadUserError.fromException(
                                e,
                                statusCode: e is GitHubStorageException
                                    ? e.statusCode
                                    : null,
                                appSlug: ref.read(managementAppSlugProvider),
                              );
                              setLocalState(() {
                                submitting = false;
                                inlineError = userErr.message;
                              });
                              if (context.mounted) {
                                showActionError(context, ref, e);
                              }
                            }
                          },
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
  }

  static Future<_MoveCollisionChoice?> _askMoveCollisionChoice(
    BuildContext context,
    List<String> collisions,
  ) {
    return showLumesteadDialog<_MoveCollisionChoice>(
      context: context,
      title: 'File name already exists in folder',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${collisions.length} file(s) already exist at the destination:',
            style: LumesteadTheme.of(context).typography.bodyMedium,
          ),
          const SizedBox(height: LumesteadSpacing.xs),
          for (final path in collisions.take(4))
            Text(
              '• $path',
              style: LumesteadTheme.of(context).typography.caption,
            ),
          if (collisions.length > 4)
            Text(
              '…and ${collisions.length - 4} more',
              style: LumesteadTheme.of(context).typography.caption,
            ),
        ],
      ),
      actions: [
        LumesteadButton(
          label: 'Cancel',
          variant: LumesteadButtonVariant.secondary,
          onPressed: () => Navigator.of(
            context,
            rootNavigator: true,
          ).pop(_MoveCollisionChoice.cancel),
        ),
        LumesteadButton(
          label: 'Skip conflicting',
          variant: LumesteadButtonVariant.secondary,
          onPressed: () => Navigator.of(
            context,
            rootNavigator: true,
          ).pop(_MoveCollisionChoice.skip),
        ),
        LumesteadButton(
          label: 'Keep both',
          onPressed: () => Navigator.of(
            context,
            rootNavigator: true,
          ).pop(_MoveCollisionChoice.keepBoth),
        ),
      ],
    );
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
          onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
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
                          Navigator.of(context, rootNavigator: true).pop();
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

enum _MoveCollisionChoice { skip, keepBoth, cancel }

class _FolderPickerRow extends StatelessWidget {
  const _FolderPickerRow({
    required this.label,
    required this.countLabel,
    required this.depth,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String countLabel;
  final int depth;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = LumesteadTheme.of(context);
    final colors = theme.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: EdgeInsets.fromLTRB(
            LumesteadSpacing.sm + depth * 14.0,
            LumesteadSpacing.xs,
            LumesteadSpacing.sm,
            LumesteadSpacing.xs,
          ),
          color: selected ? colors.accentPrimarySubtle : null,
          child: Row(
            children: [
              Icon(
                LumesteadIcons.folder,
                size: 16,
                color: selected ? colors.accentPrimary : colors.textSecondary,
              ),
              const SizedBox(width: LumesteadSpacing.xs),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.typography.labelMedium.copyWith(
                    color: selected ? colors.accentPrimary : colors.textPrimary,
                  ),
                ),
              ),
              if (countLabel.isNotEmpty)
                Text(countLabel, style: theme.typography.caption),
            ],
          ),
        ),
      ),
    );
  }
}
