import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/core/utils/git_blob_hash.dart';
import 'package:lumestead/domain/models/media_item.dart';
import 'package:lumestead/features/uploads/upload_queue_service.dart';

void main() {
  test(
    'UploadQueuePlanner detects Git blob SHA-1 duplicates before upload',
    () {
      final bytes = Uint8List.fromList(utf8.encode('sample-photo-bytes'));
      final existingSha = GitBlobHash.computeGitBlobSha1(bytes);

      final existingItem = MediaItem(
        id: existingSha,
        blobSha: existingSha,
        path: 'photos/2026/existing.jpg',
        fileName: 'existing.jpg',
        title: 'existing',
        mediaType: MediaType.image,
        width: 1200,
        height: 800,
        sizeBytes: bytes.length,
        capturedAt: DateTime.utc(2026, 1, 1),
      );

      final dup = UploadQueuePlanner.prepareCandidate(
        id: 'q1',
        targetPath: 'photos/2026/copy.jpg',
        bytes: bytes,
        existingLibraryItems: [existingItem],
      );
      expect(dup.status, UploadItemStatus.duplicateSkipped);

      final freshBytes = Uint8List.fromList(utf8.encode('new-photo-bytes'));
      final fresh = UploadQueuePlanner.prepareCandidate(
        id: 'q2',
        targetPath: 'photos/2026/new.jpg',
        bytes: freshBytes,
        existingLibraryItems: [existingItem],
      );
      expect(fresh.status, UploadItemStatus.queued);
    },
  );
}
