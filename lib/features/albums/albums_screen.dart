import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../design_system/components/pixora_button.dart';
import '../../design_system/components/pixora_cards.dart';
import '../../design_system/components/pixora_dialog.dart';
import '../../design_system/components/pixora_icon_button.dart';
import '../../design_system/components/pixora_input.dart';
import '../../design_system/components/pixora_state_view.dart';
import '../../design_system/icons/pixora_icons.dart';
import '../../design_system/theme/pixora_theme.dart';
import '../../design_system/tokens/pixora_spacing.dart';
import '../../domain/models/album.dart';
import '../../domain/models/media_item.dart';

class AlbumsScreen extends ConsumerWidget {
  const AlbumsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = PixoraTheme.of(context);
    final libraryAsync = ref.watch(libraryControllerProvider);
    final canWrite = ref.watch(storageProvider).capabilities.canWrite;
    final pad = theme.isCompact ? PixoraSpacing.md : PixoraSpacing.lg;

    return libraryAsync.when(
      loading: () => const Center(child: Text('Loading albums…')),
      error: (e, _) => PixoraStateView(
        kind: PixoraStateKind.error,
        title: 'Albums unavailable',
        message: 'Unable to load `.pixora/albums/` metadata.',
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
                  PixoraSpacing.lg,
                  pad,
                  PixoraSpacing.md,
                ),
                child: Wrap(
                  spacing: PixoraSpacing.md,
                  runSpacing: PixoraSpacing.sm,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Albums', style: theme.typography.displayHero),
                        Text(
                          'Curated collections, smart queries, and repository folders without duplicating files.',
                          style: theme.typography.caption,
                        ),
                      ],
                    ),
                    if (canWrite)
                      PixoraButton(
                        label: 'New album',
                        leadingIcon: PixoraIcons.add,
                        onPressed: () => _openCreateAlbumDialog(context, ref),
                      ),
                  ],
                ),
              ),
            ),
            ..._albumSection(
              context: context,
              title: 'Curated Collections',
              albums: curated,
              allItems: items,
              byId: byId,
              pad: pad,
            ),
            ..._albumSection(
              context: context,
              title: 'Smart Albums',
              albums: smart,
              allItems: items,
              byId: byId,
              pad: pad,
            ),
            ..._albumSection(
              context: context,
              title: 'Repository Folders',
              albums: folders,
              allItems: items,
              byId: byId,
              pad: pad,
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: PixoraSpacing.xxl),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _albumSection({
    required BuildContext context,
    required String title,
    required List<Album> albums,
    required List<MediaItem> allItems,
    required Map<String, MediaItem> byId,
    required double pad,
  }) {
    if (albums.isEmpty) return const [];
    final theme = PixoraTheme.of(context);
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            pad,
            PixoraSpacing.md,
            pad,
            PixoraSpacing.sm,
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
                crossAxisSpacing: PixoraSpacing.md,
                mainAxisSpacing: PixoraSpacing.md,
                childAspectRatio: 0.92,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final album = albums[index];
                final members = resolveAlbumItems(album, allItems);
                final cover = album.coverMediaId != null
                    ? byId[album.coverMediaId]
                    : (members.isNotEmpty ? members.first : null);
                return PixoraAlbumCard(
                  album: album,
                  itemCount: members.length,
                  coverItem: cover,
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

    showPixoraDialog<void>(
      context: context,
      title: 'Create album',
      body: StatefulBuilder(
        builder: (context, setState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PixoraTextField(
                controller: nameCtrl,
                label: 'Album name',
                placeholder: 'e.g. Tokyo Nights',
                errorText: error,
              ),
              const SizedBox(height: PixoraSpacing.sm),
              PixoraTextField(
                controller: descCtrl,
                label: 'Description (optional)',
                placeholder: 'Stored in .pixora/albums/<id>.json',
              ),
            ],
          );
        },
      ),
      actions: [
        PixoraButton(
          label: 'Cancel',
          variant: PixoraButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        PixoraButton(
          label: 'Create album',
          onPressed: () async {
            final trimmed = nameCtrl.text.trim();
            if (trimmed.isEmpty) return;
            Navigator.of(context).pop();
            await ref
                .read(libraryControllerProvider.notifier)
                .createAlbum(trimmed, description: descCtrl.text.trim());
            ref
                .read(toastQueueProvider.notifier)
                .show(
                  'Created album "$trimmed"',
                  tone: PixoraToastTone.success,
                );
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
    final theme = PixoraTheme.of(context);
    final snapshot = ref.watch(libraryControllerProvider).value;
    if (snapshot == null) return const SizedBox.shrink();

    final album = snapshot.albums.where((a) => a.id == albumId).firstOrNull;
    if (album == null) {
      return PixoraStateView(
        kind: PixoraStateKind.empty,
        title: 'Album not found',
        message: 'This album may have been removed in another client.',
        primaryActionLabel: 'Back to albums',
        onPrimaryAction: () => context.pop(),
      );
    }

    final members = resolveAlbumItems(album, snapshot.items);
    final canWrite = ref.watch(storageProvider).capabilities.canWrite;
    final pad = theme.isCompact ? PixoraSpacing.md : PixoraSpacing.lg;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              pad,
              PixoraSpacing.lg,
              pad,
              PixoraSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    PixoraIconButton(
                      icon: PixoraIcons.back,
                      tooltip: 'Back to albums',
                      onPressed: () => context.pop(),
                    ),
                    const SizedBox(width: PixoraSpacing.xs),
                    Expanded(
                      child: Text(
                        album.name,
                        style: theme.typography.headlineLarge,
                      ),
                    ),
                  ],
                ),
                if (album.description.isNotEmpty) ...[
                  const SizedBox(height: PixoraSpacing.xs),
                  Text(
                    album.description,
                    style: theme.typography.bodyMedium.copyWith(
                      color: theme.colors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: PixoraSpacing.xs),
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
            child: PixoraStateView(
              kind: PixoraStateKind.empty,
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
                    crossAxisSpacing: PixoraSpacing.xs,
                    mainAxisSpacing: PixoraSpacing.xs,
                    childAspectRatio: 1.15,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final item = members[index];
                    return PixoraMediaTile(
                      item: item,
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
        const SliverToBoxAdapter(child: SizedBox(height: PixoraSpacing.xxl)),
      ],
    );
  }
}
