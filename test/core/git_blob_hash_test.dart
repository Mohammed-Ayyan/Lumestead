import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumestead/core/utils/git_blob_hash.dart';

void main() {
  test('computeGitBlobSha1 matches canonical Git hash-object output', () {
    // Verified: printf "hello" | git hash-object --stdin -> b6fc4c620b67d95f953a5c1c1230aaab5db5a1b0
    final bytes = Uint8List.fromList(utf8.encode('hello'));
    expect(
      GitBlobHash.computeGitBlobSha1(bytes),
      'b6fc4c620b67d95f953a5c1c1230aaab5db5a1b0',
    );
  });
}
