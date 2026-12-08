import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../data/providers/storage_provider.dart';
import '../../design_system/components/lumestead_button.dart';
import '../../design_system/components/lumestead_cards.dart';
import '../../design_system/components/lumestead_dialog.dart';
import '../../design_system/components/lumestead_icon_button.dart';
import '../../design_system/components/lumestead_input.dart';
import '../../design_system/components/lumestead_state_view.dart';
import '../../design_system/icons/lumestead_icons.dart';
import '../../design_system/theme/lumestead_theme.dart';
import '../../design_system/tokens/lumestead_spacing.dart';
import '../../domain/models/album.dart';
import '../../domain/models/media_item.dart';
import '../library/media_actions_helper.dart';

class AlbumsScreen extends ConsumerWidget {
  const AlbumsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = LumesteadTheme.of(context);
    final libraryAsync = ref.watch(libraryControllerProvider);
    final canWrite = ref.watch(isActiveRepoWritableProvider);
    final pad = theme.isCompact ? LumesteadSpacing.md : LumesteadSpacing.lg;

    return libraryAsync.when(
      loading: () => const Center(child: Text('Loading albums…')),
      error: (e, _) => LumesteadStateView(
        kind: LumesteadStateKind.error,
        title: 'Albums unavailable',
        message: 'Unable to load `.lumestead/albums/` metadata.',
        primaryActionLabel: 'Retry',
        onPrimaryAction: () =>
            ref.read(libraryControllerProvider.notifier).refresh(),
      ),
      data: (snapshot) {
        if (snapshot == null) return const SizedBox.shrink();

        final items = snapshot.items;
        final byId = {for (final m in items) m.id: m};
        final curated = snapshot.albums
            .where((a) => a.kind == AlbumKind.curated)
            .toList();
        final smart = snapshot.albums
            .where((a) => a.kind == AlbumKind.smart)
            .toList();
        final folders = snapshot.albums
            .where((a) => a.kind == AlbumKind.folder)
            .toList();

        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  pad,
                  LumesteadSpacing.lg,
                  pad,
                  LumesteadSpacing.md,
                ),
                child: Wrap(
                  spacing: LumesteadSpacing.md,
                  runSpacing: LumesteadSpacing.sm,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Albums', style: theme.typography.headlineLarge),
                        Text(
                          'Curated collections, smart queries, and repository folders without duplicating files.',
                          style: theme.typography.caption,
                        ),
                      ],
                    ),
                    if (canWrite)
                      Wrap(
                        spacing: LumesteadSpacing.xs,
                        runSpacing: LumesteadSpacing.xs,
                        children: [
                          LumesteadButton(
                            label: 'New folder',
                            leadingIcon: LumesteadIcons.folder,
                            variant: LumesteadButtonVariant.secondary,
                            onPressed: () =>
                                MediaActionsHelper.showCreateFolderDialog(
                                  context,
                                  ref,
                                ),
                          ),
                          LumesteadButton(
                            label: 'New album',
                            leadingIcon: LumesteadIcons.add,
                            onPressed: () =>
                                _openCreateAlbumDialog(context, ref),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            ..._albumSection(
              context: context,
              ref: ref,
              repo: snapshot.repository,
              title: 'Curated Collections',
              albums: curated,
              allItems: items,
              byId: byId,
              pad: pad,
            ),
            ..._albumSection(
              context: context,
              ref: ref,
              repo: snapshot.repository,
              title: 'Smart Albums',
              albums: smart,
              allItems: items,
              byId: byId,
              pad: pad,
            ),
            ..._foldersSection(
              context: context,
              ref: ref,
              repo: snapshot.repository,
              folders: folders,
              allItems: items,
              byId: byId,
              pad: pad,
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: LumesteadSpacing.xxl),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _foldersSection({
    required BuildContext context,
    required WidgetRef ref,
    required RepositoryDescriptor repo,
    required List<Album> folders,
    required List<MediaItem> allItems,
    required Map<String, MediaItem> byId,
    required double pad,
  }) {
    if (folders.isNotEmpty) {
      return _albumSection(
        context: context,
        ref: ref,
        repo: repo,
        title: 'Repository Folders',
        albums: folders,
        allItems: allItems,
        byId: byId,
        pad: pad,
      );
    }
    final theme = LumesteadTheme.of(context);
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            pad,
            LumesteadSpacing.md,
            pad,
            LumesteadSpacing.sm,
          ),
          child: Text(
            'Repository Folders',
            style: theme.typography.titleMedium,
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: LumesteadStateView(
            kind: LumesteadStateKind.empty,
            title: 'No folders yet. Create one.',
            message: 'Folders are derived directly from your repository directory tree.',
            primaryActionLabel: 'New folder',
            onPrimaryAction: () =>
                MediaActionsHelper.showCreateFolderDialog(context, ref),
          ),
        ),
      ),
    ];
  }

  List<Widget> _albumSection({
    required BuildContext context,
    required WidgetRef ref,
    required RepositoryDescriptor repo,
    required String title,
    required List<Album> albums,
    required List<MediaItem> allItems,
    required Map<String, MediaItem> byId,
    required double pad,
  }) {
    if (albums.isEmpty) return const [];
    final theme = LumesteadTheme.of(context);
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            pad,
            LumesteadSpacing.md,
            pad,
            LumesteadSpacing.sm,
          ),
          child: Text(title, style: theme.typography.titleMedium),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.symmetric(horizontal: pad),
        sliver: SliverLayoutBuilder(
          builder: (context, constraints) {
            final cols = theme.isCompact
                ? 2
                : (constraints.crossAxisExtent / 250).floor().clamp(2, 5);
            return SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: LumesteadSpacing.md,
                mainAxisSpacing: LumesteadSpacing.md,
                childAspectRatio: 0.92,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final album = albums[index];
                final members = resolveAlbumItems(album, allItems);
                final cover = album.coverMediaId != null
                    ? byId[album.coverMediaId]
                    : (members.isNotEmpty ? members.first : null);
                return LumesteadAlbumCard(
                  album: album,
                  itemCount: members.length,
                  coverItem: cover,
                  coverBytesLoader: cover == null
                      ? null
                      : () => ref.read(
                          mediaBytesProvider((
                            repo: repo,
                            item: cover,
                            preferredSize: ThumbnailSize.card512,
                          )).future,
                        ),
                  onTap: () => context.push('/albums/${album.id}'),
                );
              }, childCount: albums.length),
            );
          },
        ),
      ),
    ];
  }

  void _openCreateAlbumDialog(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String? error;

    showLumesteadDialog<void>(
      context: context,
      title: 'Create album',
      body: StatefulBuilder(
        builder: (context, setState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LumesteadTextField(
                controller: nameCtrl,
                label: 'Album name',
                placeholder: 'e.g. Tokyo Nights',
                errorText: error,
              ),
              const SizedBox(height: LumesteadSpacing.sm),
              LumesteadTextField(
                controller: descCtrl,
                label: 'Description (optional)',
                placeholder: 'Stored in .lumestead/albums/<id>.json',
              ),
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
        LumesteadButton(
          label: 'Create album',
          onPressed: () async {
            final trimmed = nameCtrl.text.trim();
            if (trimmed.isEmpty) return;
            Navigator.of(context, rootNavigator: true).pop();
            await ref
                .read(libraryControllerProvider.notifier)
                .createAlbum(trimmed, description: descCtrl.text.trim());
            if (ref.read(storageProvider).capabilities.providerId != 'github') {
              ref
                  .read(toastQueueProvider.notifier)
                  .show(
                    'Created album "$trimmed"',
                    tone: LumesteadToastTone.success,
                  );
            }
          },
        ),
      ],
    );
  }
}

class AlbumDetailScreen extends ConsumerWidget {
  const AlbumDetailScreen({super.key, required this.albumId});

  final String albumId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = LumesteadTheme.of(context);
    final snapshot = ref.watch(libraryControllerProvider).value;
    if (snapshot == null) return const SizedBox.shrink();

    final album = snapshot.albums.where((a) => a.id == albumId).firstOrNull;
    if (album == null) {
      return LumesteadStateView(
        kind: LumesteadStateKind.empty,
        title: 'Album not found',
        message: 'This album may have been removed in another client.',
        primaryActionLabel: 'Back to albums',
        onPrimaryAction: () => context.pop(),
      );
    }

    final members = resolveAlbumItems(album, snapshot.items);
    final canWrite = ref.watch(isActiveRepoWritableProvider);
    final pad = theme.isCompact ? LumesteadSpacing.md : LumesteadSpacing.lg;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              pad,
              LumesteadSpacing.lg,
              pad,
              LumesteadSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    LumesteadIconButton(
                      icon: LumesteadIcons.back,
                      tooltip: 'Back to albums',
                      onPressed: () => context.pop(),
                    ),
                    const SizedBox(width: LumesteadSpacing.xs),
                    Expanded(
                      child: Text(
                        album.name,
                        style: theme.typography.headlineLarge,
                      ),
                    ),
                  ],
                ),
                if (album.description.isNotEmpty) ...[
                  const SizedBox(height: LumesteadSpacing.xs),
                  Text(
                    album.description,
                    style: theme.typography.bodyMedium.copyWith(
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: LumesteadSpacing.xs),
                Text(
                  '${members.length} ${members.length == 1 ? 'item' : 'items'}',
                  style: theme.typography.caption,
                ),
              ],
            ),
          ),
        ),
        if (members.isEmpty)
          const SliverFillRemaining(
            hasScrollBody: false,
            child: LumesteadStateView(
              kind: LumesteadStateKind.empty,
              title: 'Empty album',
              message:
                  'Select photos in All Memories to add them to this album.',
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final cols = theme.isCompact
                    ? 2
                    : (constraints.crossAxisExtent / 230).floor().clamp(3, 6);
                return SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: LumesteadSpacing.xs,
                    mainAxisSpacing: LumesteadSpacing.xs,
                    childAspectRatio: 1.15,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final item = members[index];
                    return LumesteadMediaTile(
                      item: item,
                      bytesLoader: () => ref.read(
                        mediaBytesProvider((
                          repo: snapshot.repository,
                          item: item,
                          preferredSize: ThumbnailSize.grid256,
                        )).future,
                      ),
                      onOpen: () => context.push('/viewer/${item.id}'),
                      onToggleFavorite: canWrite
                          ? () => ref
                                .read(libraryControllerProvider.notifier)
                                .toggleFavorite(item)
                          : null,
                    );
                  }, childCount: members.length),
                );
              },
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: LumesteadSpacing.xxl)),
      ],
    );
  }
}
