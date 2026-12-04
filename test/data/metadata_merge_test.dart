import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/data/metadata/lumestead_metadata_codec.dart';

void main() {
  group('LumesteadMetadataMerger (two-client conflict resolution)', () {
    test(
      'merges concurrent album edits preserving newer adds and tombstones',
      () {
        final t1 = DateTime.utc(2026, 12, 1, 10, 0);
        final t2 = DateTime.utc(2026, 12, 1, 10, 5);
        final t3 = DateTime.utc(2026, 12, 1, 10, 10);

        final clientA = AlbumDocument(
          id: 'alb-1',
          name: 'Kyoto Autumn',
          createdAt: t1,
          updatedAt: t2,
          items: {
            'sha-a': MetadataItemEntry(
              path: 'photos/a.jpg',
              state: MembershipState.active,
              addedAt: t1,
              modifiedAt: t1,
              actor: 'win-a',
            ),
            'sha-b': MetadataItemEntry(
              path: 'photos/b.jpg',
              state: MembershipState.tombstone, // removed by Client A at t2
              modifiedAt: t2,
              actor: 'win-a',
            ),
          },
        );

        final clientB = AlbumDocument(
          id: 'alb-1',
          name: 'Kyoto Autumn Selects', // renamed later at t3
          createdAt: t1,
          updatedAt: t3,
          items: {
            'sha-a': MetadataItemEntry(
              path: 'photos/a.jpg',
              state: MembershipState.active,
              addedAt: t1,
              modifiedAt: t1,
              actor: 'win-a',
            ),
            'sha-b': MetadataItemEntry(
              path: 'photos/b.jpg',
              state: MembershipState.active,
              addedAt: t1,
              modifiedAt: t1,
              actor: 'android-b',
            ),
            'sha-c': MetadataItemEntry(
              path: 'photos/c.jpg',
              state: MembershipState.active, // added concurrently by Client B
              addedAt: t3,
              modifiedAt: t3,
              actor: 'android-b',
            ),
          },
        );

        final merged = LumesteadMetadataMerger.mergeAlbum(clientA, clientB);
        expect(merged.name, 'Kyoto Autumn Selects');
        expect(merged.items['sha-a']?.state, MembershipState.active);
        expect(merged.items['sha-b']?.state, MembershipState.tombstone);
        expect(merged.items['sha-c']?.state, MembershipState.active);
      },
    );
  });
}
