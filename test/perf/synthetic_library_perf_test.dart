import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/domain/models/album.dart';
import 'package:lumestead/domain/models/media_item.dart';

void main() {
  test('filters and groups 20,000 synthetic library items well within launch budget', () {
    final baseDate = DateTime.utc(2026, 12, 1);
    final items = List<MediaItem>.generate(20000, (i) {
      final isVideo = i % 20 == 0;
      return MediaItem(
        id: 'item-$i',
        blobSha: i.toRadixString(16).padLeft(40, '0'),
        path: 'photos/${2020 + (i % 7)}/img_$i.${isVideo ? 'mp4' : 'jpg'}',
        fileName: 'img_$i.${isVideo ? 'mp4' : 'jpg'}',
        title: 'Synthetic Memory $i',
        mediaType: isVideo ? MediaType.video : MediaType.image,
        width: i % 9 == 0 ? 2400 : 1200,
        height: 800,
        sizeBytes: 1500000 + (i % 500000),
        capturedAt: baseDate.subtract(Duration(hours: i)),
        isFavorite: i % 10 == 0,
      );
    });

    final sw = Stopwatch()..start();

    const panoramaQuery = SmartAlbumQuery(minAspectRatio: 2.0);
    final panoramas = items.where(panoramaQuery.matches).toList();
    final favorites = items.where((m) => m.isFavorite).toList();

    final groups = <String, List<MediaItem>>{};
    for (final item in items) {
      final key = '${item.capturedAt.year}-${item.capturedAt.month}';
      groups.putIfAbsent(key, () => []).add(item);
    }

    sw.stop();
    expect(panoramas, isNotEmpty);
    expect(favorites.length, 2000);
    expect(groups, isNotEmpty);
    // Target: well under 500 ms for in-memory 20,000-item grouping/filtering
    expect(sw.elapsedMilliseconds, lessThan(500));
  });
}
